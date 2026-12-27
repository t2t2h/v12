#import "SH.h"
#import <objc/runtime.h>
#import <AVFoundation/AVFoundation.h>

#define FAST_IO 0.005   // 5ms
#define MS0_IO  0.001   // أقل طلب، والنظام يرفعه لأقل قيمة يسمح بها الجهاز

static __weak id gEngine;          // محرك Agora الخاص بالتطبيق
static NSString *gDetectedEngine = @"جارِ الفحص...";
static BOOL  gEnabled;
static BOOL  gMs0;
static BOOL  gMs0Agora;   // مستقل عن gEnabled/gMs0
static BOOL  gMs0Zego;    // مستقل تماماً، نفس تأثير المخزن + محاولة آمنة لسيناريو Zego
static float gVolume = 1.0f;       // 1.0 = الصوت الأصلي، 2.0 = ضعف

static BOOL (*origIO)(id, SEL, NSTimeInterval, NSError **);
static int  (*origRole)(id, SEL, NSInteger);
static int  (*origMuteLocal)(id, SEL, BOOL);
static int  (*origMuteRemote)(id, SEL, BOOL);
static int  (*origRoleOpt)(id, SEL, NSInteger, id);
static int  (*origJoinInfo)(id, SEL, id, id, id, NSUInteger, id);
// مصحّح: الدالة القديمة "joinChannelByToken:channelId:uid:joinSuccess:" (4 معاملات)
// ما عادت موجودة بهيدر v4.7.1 الرسمي. الصحيحة الآن فيها mediaOptions زيادة (5 معاملات).
static int  (*origJoin)(id, SEL, id, id, NSUInteger, id, id);
static int  (*origEnableAudio)(id, SEL);
static int  (*origProfile)(id, SEL, NSInteger, NSInteger);

static NSTimeInterval gAppIO;     // آخر قيمة طلبها التطبيق نفسه
static BOOL gForcedIO;            // هل غيّرنا المخزن؟

static void applyNow(void) {
    AVAudioSession *s = [AVAudioSession sharedInstance];
    // لا نلمس المخزن إلا إذا فعّلنا أي من الميزات المرتبطة بالمخزن
    BOOL bufferActive = gEnabled || gMs0Agora || gMs0Zego;
    if (origIO && (bufferActive || gForcedIO)) {
        // أي من الخيارات الثلاثة (ms0 العادي، ms0 Agora المستقل، ms0 Zego المستقل)
        // يكفي لوحده عشان يطلب أصغر مخزن ممكن؛ غير هذا نطلب 5ms العادية
        BOOL wantMs0 = (gEnabled && gMs0) || gMs0Agora || gMs0Zego;
        NSTimeInterval target = bufferActive ? (wantMs0 ? MS0_IO : FAST_IO) : (gAppIO > 0 ? gAppIO : 0.02);
        // إعادة طلب نفس القيمة تجبر المحرك يعيد التهيئة، وهذا يسبب تقطيع لحظي.
        // نطلب فقط إذا الفرق عن القيمة الحالية ملموس (أكثر من 1ms).
        if (fabs(s.IOBufferDuration - target) > 0.001) {
            origIO(s, @selector(setPreferredIOBufferDuration:error:), target, NULL);
        }
        gForcedIO = bufferActive;
    }
    SEL vol = NSSelectorFromString(@"adjustPlaybackSignalVolume:");
    id engine = gEngine;
    if ([engine respondsToSelector:vol]) {
        int (*send)(id, SEL, NSInteger) = (int (*)(id, SEL, NSInteger))[engine methodForSelector:vol];
        send(engine, vol, gEnabled ? (NSInteger)(gVolume * 100) : 100);
    }
}

static void capture(id engine) {
    BOOL isNew = (gEngine != engine);
    gEngine = engine;
    if (isNew && gEnabled) dispatch_async(dispatch_get_main_queue(), ^{ applyNow(); });
}

// نمنع التطبيق من تكبير مخزن الصوت لما تكون الميزة مفعّلة
static BOOL newIO(id self, SEL _cmd, NSTimeInterval d, NSError **err) {
    gAppIO = d;
    BOOL bufferActive = gEnabled || gMs0Agora || gMs0Zego;
    BOOL wantMs0 = (gEnabled && gMs0) || gMs0Agora || gMs0Zego;
    return origIO(self, _cmd, bufferActive ? MIN(d, wantMs0 ? MS0_IO : FAST_IO) : d, err);
}
static int newRole(id self, SEL _cmd, NSInteger role) {
    capture(self);
    int r = origRole(self, _cmd, role);
    if (gEnabled) dispatch_async(dispatch_get_main_queue(), ^{ applyNow(); });
    return r;
}
static int newMuteLocal(id self, SEL _cmd, BOOL m)  { capture(self); return origMuteLocal(self, _cmd, m); }
static int newMuteRemote(id self, SEL _cmd, BOOL m) { capture(self); return origMuteRemote(self, _cmd, m); }

// نلتقط المحرك ونعيد تطبيق الإعدادات بعد دخول الغرفة (حتى للمستمع)
static void reapply(id engine) {
    capture(engine);
    if (gEnabled) dispatch_async(dispatch_get_main_queue(), ^{ applyNow(); });
}
static int newRoleOpt(id self, SEL _cmd, NSInteger role, id opt) {
    int r = origRoleOpt(self, _cmd, role, opt); reapply(self); return r;
}
static int newJoinInfo(id self, SEL _cmd, id token, id ch, id info, NSUInteger uid, id block) {
    int r = origJoinInfo(self, _cmd, token, ch, info, uid, block); reapply(self); return r;
}
static int newJoin(id self, SEL _cmd, id token, id ch, NSUInteger uid, id opts, id block) {
    int r = origJoin(self, _cmd, token, ch, uid, opts, block); reapply(self); return r;
}
static int newEnableAudio(id self, SEL _cmd) {
    int r = origEnableAudio(self, _cmd); reapply(self); return r;
}
// مصحّح حسب هيدر Agora الرسمي v4.7.1 (AgoraEnumerates.h):
// Default=0, GameStreaming=3 (جودة موسيقى عالية، مو تأخير قليل!), ChatRoom=5,
// Chorus=7 (تأخير شبه لحظي، موثق رسمياً: "يحتاج شبكة جيدة وتأخير فائق القلة")، Meeting=8.
// القيمة الصح لتقليل التأخير هي 7 (Chorus)، مو 3 كما كان بالنسخ السابقة (كان خطأ).
#define SH_LOW_LATENCY_SCENARIO 7

// الدالة الحديثة المنفصلة (موثقة بهيدر v4.7.1): "- (int)setAudioScenario:(AgoraAudioScenario)scenario;"
// تطبيقات حديثة تستخدمها بدل setAudioProfile:scenario: المهجورة، فنربطها كمان لضمان التغطية.
static int (*origAudioScenario)(id, SEL, NSInteger);
static int newAudioScenario(id self, SEL _cmd, NSInteger scenario) {
    NSInteger forced = gEnabled ? SH_LOW_LATENCY_SCENARIO : scenario;
    int r = origAudioScenario(self, _cmd, forced);
    reapply(self);
    return r;
}

static int newProfile(id self, SEL _cmd, NSInteger profile, NSInteger scenario) {
    // التطبيق يطلب سيناريو معين (مثلاً غناء)؛ نفرض الأقل تأخيراً بدلاً عنه
    NSInteger forced = gEnabled ? SH_LOW_LATENCY_SCENARIO : scenario;
    int r = origProfile(self, _cmd, profile, forced);
    reapply(self);
    return r;
}

static void hook(Class cls, NSString *name, IMP newImp, void *orig) {
    Method m = class_getInstanceMethod(cls, NSSelectorFromString(name));
    if (!m || *(IMP *)orig) return;
    *(IMP *)orig = method_getImplementation(m);
    method_setImplementation(m, newImp);
}

// ربط آمن: يتحقق أن الدالة موجودة فعلاً بنفس عدد المعاملات المتوقع قبل التبديل.
// لو ما انطبق (SDK مختلف أو توقيع مختلف)، يرجع NO بدون أي تعديل ولا كراش.
static BOOL hookChecked(Class cls, NSString *name, NSUInteger expectedArgs, IMP newImp, void *orig, NSString *outTag) {
    if (!cls) return NO;
    SEL sel = NSSelectorFromString(name);
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return NO;
    // method_getNumberOfArguments يشمل self و _cmd ضمن العدّ
    if (method_getNumberOfArguments(m) != expectedArgs + 2) return NO;
    if (*(IMP *)orig) return YES; // مربوط أصلاً
    *(IMP *)orig = method_getImplementation(m);
    method_setImplementation(m, newImp);
    NSLog(@"[SayyidHusseinMenu] Zego: ربط %@ %@", name, outTag);
    return YES;
}

static BOOL gZegoScenarioHooked;
// مصحّح: الهيدر الرسمي (ZegoExpressEngine.h) يؤكد "- (void)setRoomScenario:(ZegoScenario)scenario;"
// نوع الإرجاع void وليس int كما كان مفترضاً سابقاً بدون هيدر حقيقي.
static void (*origZegoScenario)(id, SEL, NSInteger);

// مصحّح حسب هيدر ZegoExpressDefines.h الرسمي (القيم الحقيقية مختلفة عن أي رقم خمّناه قبل):
// General=0(قديم) Communication=1(قديم) Live=2(قديم) Default=3 StandardVideoCall=4
// HighQualityVideoCall=5 StandardChatroom=6 HighQualityChatroom=7 Broadcast=8
// Karaoke=9 StandardVoiceCall=10
// Karaoke موثق رسمياً بالهيدر: "optimized delay... ultra-low delay when multiple people chorus"
// وهذا أقرب سيناريو لغرفة صوتية بعدة أشخاص تحتاج أقل تأخير ممكن.
#define SH_ZEGO_LOW_LATENCY_SCENARIO 9

// ملاحظة مهمة من نفس الهيدر: "Once you log in to the room, you are no longer allowed
// to modify the room scenario" — لهذا نعترض طلب التطبيق نفسه قبل ما يسجل دخول
// (مو نستدعيها إحنا لحالنا بعد الدخول، وهذا بالضبط اللي يسويه هذا الربط).
static void newZegoScenario(id self, SEL _cmd, NSInteger scenario) {
    NSInteger forced = gMs0Zego ? SH_ZEGO_LOW_LATENCY_SCENARIO : scenario;
    origZegoScenario(self, _cmd, forced);
}

static void installZego(void) {
    if (gZegoScenarioHooked) return;
    // ZegoExpressEngine فقط (SDK حديث)؛ ZegoLiveRoom القديم له API مختلف كلياً وما نخمنه
    Class zego = NSClassFromString(@"ZegoExpressEngine");
    if (!zego) return; // أكيد ما يصير كراش، بس يعني الميزة ما انطبقت على SDK هذا
    gZegoScenarioHooked = hookChecked(zego, @"setRoomScenario:", 1,
                                       (IMP)newZegoScenario, &origZegoScenario, @"(scenario)");
}

// الوضع الإجباري: نعيد فرض الإعدادات كل ثانية وبعد تغيير السماعة أو المقاطعة
static void forceNow(void) {
    if (!gEnabled) return;
    AVAudioSession *s = [AVAudioSession sharedInstance];
    // نفس المبدأ: لا نعيد طلب التردد إلا إذا فعلاً تغير، لتفادي إعادة تهيئة المحرك
    if (fabs(s.preferredSampleRate - 48000.0) > 1.0) [s setPreferredSampleRate:48000 error:NULL];
    applyNow();
}

static NSTimer *gForceTimer;
static id gRouteObserver;
static id gInterruptObserver;

static void startForce(void) {
    if (gForceTimer) return;
    // كل 5 ثواني يكفي لاكتشاف ورجوع أي تغيير يسويه التطبيق، وتفادي تكرار التهيئة كل ثانية
    gForceTimer = [NSTimer scheduledTimerWithTimeInterval:5.0 repeats:YES block:^(NSTimer *t) { forceNow(); }];
    gRouteObserver = [[NSNotificationCenter defaultCenter] addObserverForName:AVAudioSessionRouteChangeNotification object:nil
        queue:[NSOperationQueue mainQueue]
        usingBlock:^(NSNotification *note) { forceNow(); }];
    gInterruptObserver = [[NSNotificationCenter defaultCenter] addObserverForName:AVAudioSessionInterruptionNotification object:nil
        queue:[NSOperationQueue mainQueue]
        usingBlock:^(NSNotification *note) { forceNow(); }];
    forceNow();
}

static void stopForce(void) {
    [gForceTimer invalidate];
    gForceTimer = nil;
    if (gRouteObserver) { [[NSNotificationCenter defaultCenter] removeObserver:gRouteObserver]; gRouteObserver = nil; }
    if (gInterruptObserver) { [[NSNotificationCenter defaultCenter] removeObserver:gInterruptObserver]; gInterruptObserver = nil; }
}

@implementation SHRoomBoost

+ (void)setForced:(BOOL)on { if (on) startForce(); else stopForce(); }
+ (void)setMs0Agora:(BOOL)on { gMs0Agora = on; applyNow(); }
+ (void)setMs0Zego:(BOOL)on  { gMs0Zego = on; applyNow(); if (on) installZego(); }

+ (void)install {
    hook([AVAudioSession class], @"setPreferredIOBufferDuration:error:", (IMP)newIO, &origIO);
    Class agora = NSClassFromString(@"AgoraRtcEngineKit");

    // كشف تشخيصي فقط (ما نربط بيه، بس نعرف نفسر سبب "بانتظار الغرفة")
    // أسماء شائعة لمحرك Zego بإصداراته المختلفة؛ وجود الصنف لا يعني تطابق أسماء الدوال
    NSArray *zegoNames = @[@"ZegoLiveRoom", @"ZegoExpressEngine", @"ZegoEngine"];
    Class zego = nil;
    for (NSString *name in zegoNames) {
        Class c = NSClassFromString(name);
        if (c) { zego = c; break; }
    }
    if (gMs0Zego) installZego();   // نحاول كل مرة يعاد فحص التثبيت، بأمان

    if (agora && zego)      gDetectedEngine = @"Agora + Zego (كلاهما موجود بالتطبيق)";
    else if (agora)         gDetectedEngine = @"Agora";
    else if (zego)          gDetectedEngine = @"Zego (غير مدعوم حالياً)";
    else                    gDetectedEngine = @"غير معروف";

    if (!agora) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC),
                       dispatch_get_main_queue(), ^{ [SHRoomBoost install]; });
        return;
    }
    hook(agora, @"setClientRole:options:", (IMP)newRoleOpt, &origRoleOpt);
    hook(agora, @"joinChannelByToken:channelId:info:uid:joinSuccess:", (IMP)newJoinInfo, &origJoinInfo);
    hook(agora, @"joinChannelByToken:channelId:uid:mediaOptions:joinSuccess:", (IMP)newJoin, &origJoin);
    hook(agora, @"enableAudio", (IMP)newEnableAudio, &origEnableAudio);
    hook(agora, @"setAudioProfile:scenario:", (IMP)newProfile, &origProfile);
    hook(agora, @"setAudioScenario:", (IMP)newAudioScenario, &origAudioScenario);
    hook(agora, @"setClientRole:", (IMP)newRole, &origRole);
    hook(agora, @"muteLocalAudioStream:", (IMP)newMuteLocal, &origMuteLocal);
    hook(agora, @"muteAllRemoteAudioStreams:", (IMP)newMuteRemote, &origMuteRemote);
}

+ (void)setEnabled:(BOOL)on { gEnabled = on; applyNow(); }
+ (void)setMs0:(BOOL)on     { gMs0 = on; applyNow(); }
+ (void)setVolume:(float)v  { gVolume = v; if (gEnabled) applyNow(); }
+ (BOOL)engineFound { return gEngine != nil; }
+ (NSString *)detectedEngine { return gDetectedEngine; }
+ (BOOL)zegoScenarioApplied { return gZegoScenarioHooked; }
+ (int)deviceLatencyMs {
    AVAudioSession *s = [AVAudioSession sharedInstance];
    return (int)((s.outputLatency + s.IOBufferDuration) * 1000);
}

@end
