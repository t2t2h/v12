#import "SH.h"

// النافذة تمرر اللمس للتطبيق إلا على الزر والقائمة
@interface SHPassWindow : UIWindow
@end
@implementation SHPassWindow
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    if (hit == self || hit == self.rootViewController.view) return nil;
    return hit;
}
@end

@interface SHMenuManager ()
@property (nonatomic, strong) UIWindow *floatingWindow;
@property (nonatomic, strong) UIButton *floatingButton;
@property (nonatomic, strong) UIView *menuPanel;
@property (nonatomic, strong) UISlider *volumeSlider;
@property (nonatomic, strong) UISwitch *audioSwitch;
@property (nonatomic, strong) UISwitch *ms0Switch;
@property (nonatomic, strong) UISwitch *forceSwitch;
@property (nonatomic, strong) UILabel *engineLabel;
@property (nonatomic, strong) UISwitch *ms0AgoraSwitch;
@property (nonatomic, strong) UISwitch *ms0ZegoSwitch;
@property (nonatomic, strong) UILabel *latencyLabel;
@property (nonatomic, strong) NSTimer *statusTimer;
@end

@implementation SHMenuManager

+ (instancetype)shared {
    static SHMenuManager *inst = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ inst = [[self alloc] init]; });
    return inst;
}

- (void)showFloatingButton {
    UIWindowScene *activeScene = nil;
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if ([scene isKindOfClass:[UIWindowScene class]] &&
            scene.activationState == UISceneActivationStateForegroundActive) {
            activeScene = (UIWindowScene *)scene;
            break;
        }
    }

    self.floatingWindow = [[SHPassWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    if (activeScene) {
        self.floatingWindow.windowScene = activeScene;
    } else if ([UIApplication sharedApplication].connectedScenes.count > 0) {
        // المشهد لم يصبح نشطاً بعد، نعيد المحاولة
        self.floatingWindow = nil;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 2),
                       dispatch_get_main_queue(), ^{ [self showFloatingButton]; });
        return;
    }
    self.floatingWindow.windowLevel = UIWindowLevelAlert + 10000;
    self.floatingWindow.backgroundColor = [UIColor clearColor];

    UIViewController *vc = [[UIViewController alloc] init];
    vc.view.backgroundColor = [UIColor clearColor];
    self.floatingWindow.rootViewController = vc;

    self.floatingButton = [UIButton buttonWithType:UIButtonTypeCustom];
    self.floatingButton.frame = CGRectMake(20, 100, 56, 56);
    self.floatingButton.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.95];
    self.floatingButton.layer.cornerRadius = 28;
    self.floatingButton.layer.borderWidth = 1;
    self.floatingButton.layer.borderColor = [UIColor colorWithRed:0.79 green:0.66 blue:0.42 alpha:1.0].CGColor;
    [self.floatingButton setTitle:@"SH" forState:UIControlStateNormal];
    [self.floatingButton setTitleColor:[UIColor colorWithRed:0.79 green:0.66 blue:0.42 alpha:1.0] forState:UIControlStateNormal];
    [self.floatingButton addTarget:self action:@selector(toggleMenu) forControlEvents:UIControlEventTouchUpInside];

    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)];
    [self.floatingButton addGestureRecognizer:pan];

    [vc.view addSubview:self.floatingButton];
    self.floatingWindow.hidden = NO;
}

- (void)handlePan:(UIPanGestureRecognizer *)pan {
    CGPoint translation = [pan translationInView:pan.view.superview];
    pan.view.center = CGPointMake(pan.view.center.x + translation.x, pan.view.center.y + translation.y);
    [pan setTranslation:CGPointZero inView:pan.view.superview];
}

- (void)toggleMenu {
    if (self.menuPanel) {
        [self.menuPanel removeFromSuperview];
        self.menuPanel = nil;
        [self.statusTimer invalidate];
        self.statusTimer = nil;
        return;
    }
    [self buildMenuPanel];
}

- (void)buildMenuPanel {
    CGFloat w = 300, h = 440;
    CGRect screen = [UIScreen mainScreen].bounds;
    self.menuPanel = [[UIView alloc] initWithFrame:CGRectMake((screen.size.width-w)/2,
                                                             (screen.size.height-h)/2, w, h)];
    self.menuPanel.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.96];
    self.menuPanel.layer.cornerRadius = 20;
    self.menuPanel.layer.borderWidth = 1;
    self.menuPanel.layer.borderColor = [UIColor colorWithRed:0.79 green:0.66 blue:0.42 alpha:0.4].CGColor;

    // إمكانية تحريك اللوحة
    UIPanGestureRecognizer *panelPan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePanelPan:)];
    [self.menuPanel addGestureRecognizer:panelPan];

    // العنوان
    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(20, 15, 220, 30)];
    title.text = @"Sayyid Hussein";
    title.textColor = [UIColor colorWithRed:0.79 green:0.66 blue:0.42 alpha:1.0];
    title.font = [UIFont boldSystemFontOfSize:18];
    [self.menuPanel addSubview:title];

    // زر الإغلاق X
    UIButton *closeBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    closeBtn.frame = CGRectMake(w-45, 12, 32, 32);
    [closeBtn setTitle:@"✕" forState:UIControlStateNormal];
    [closeBtn setTitleColor:[UIColor colorWithRed:0.79 green:0.66 blue:0.42 alpha:1.0] forState:UIControlStateNormal];
    [closeBtn addTarget:self action:@selector(toggleMenu) forControlEvents:UIControlEventTouchUpInside];
    [self.menuPanel addSubview:closeBtn];

    // سطر الحالة
    self.latencyLabel = [[UILabel alloc] initWithFrame:CGRectMake(20, 50, w-40, 24)];
    self.latencyLabel.text = @"● متوقف | Latency: -- ms";
    self.latencyLabel.textColor = [UIColor lightGrayColor];
    self.latencyLabel.font = [UIFont systemFontOfSize:13];
    [self.menuPanel addSubview:self.latencyLabel];

    // مفتاح تشغيل الصوت
    self.audioSwitch = [[UISwitch alloc] initWithFrame:CGRectMake(20, 90, 60, 30)];
    self.audioSwitch.onTintColor = [UIColor colorWithRed:0.79 green:0.66 blue:0.42 alpha:1.0];
    self.audioSwitch.on = [[SHSettingsManager shared] audioEnabled];
    [self.audioSwitch addTarget:self action:@selector(audioSwitchChanged:) forControlEvents:UIControlEventValueChanged];
    [self.menuPanel addSubview:self.audioSwitch];

    UILabel *swLabel = [[UILabel alloc] initWithFrame:CGRectMake(90, 90, 180, 30)];
    swLabel.text = @"الصوت اللحظي";
    swLabel.textColor = [UIColor whiteColor];
    swLabel.font = [UIFont systemFontOfSize:15];
    [self.menuPanel addSubview:swLabel];

    // شريط الصوت
    UILabel *volLabel = [[UILabel alloc] initWithFrame:CGRectMake(20, 140, 100, 24)];
    volLabel.text = @"مستوى الصوت";
    volLabel.textColor = [UIColor whiteColor];
    volLabel.font = [UIFont systemFontOfSize:14];
    [self.menuPanel addSubview:volLabel];

    self.volumeSlider = [[UISlider alloc] initWithFrame:CGRectMake(20, 165, w-40, 30)];
    self.volumeSlider.maximumValue = 2.0f;
    self.volumeSlider.value = [[SHSettingsManager shared] volume];
    self.volumeSlider.minimumTrackTintColor = [UIColor colorWithRed:0.79 green:0.66 blue:0.42 alpha:1.0];
    [self.volumeSlider addTarget:self action:@selector(volumeChanged:) forControlEvents:UIControlEventValueChanged];
    [self.menuPanel addSubview:self.volumeSlider];

    // خيار ms0
    self.ms0Switch = [[UISwitch alloc] initWithFrame:CGRectMake(20, 215, 60, 30)];
    self.ms0Switch.onTintColor = [UIColor colorWithRed:0.79 green:0.66 blue:0.42 alpha:1.0];
    self.ms0Switch.on = [[SHSettingsManager shared] ms0];
    [self.ms0Switch addTarget:self action:@selector(ms0Changed:) forControlEvents:UIControlEventValueChanged];
    [self.menuPanel addSubview:self.ms0Switch];

    UILabel *ms0Label = [[UILabel alloc] initWithFrame:CGRectMake(90, 215, 180, 30)];
    ms0Label.text = @"ms0 (أقل تأخير)";
    ms0Label.textColor = [UIColor whiteColor];
    ms0Label.font = [UIFont systemFontOfSize:15];
    [self.menuPanel addSubview:ms0Label];

    // الخيار الثالث: الوضع الإجباري (مقفول على التشغيل)
    self.forceSwitch = [[UISwitch alloc] initWithFrame:CGRectMake(20, 255, 60, 30)];
    self.forceSwitch.onTintColor = [UIColor colorWithRed:0.79 green:0.66 blue:0.42 alpha:1.0];
    self.forceSwitch.on = [[SHSettingsManager shared] forced];
    [self.forceSwitch addTarget:self action:@selector(forceChanged:) forControlEvents:UIControlEventValueChanged];
    [self.menuPanel addSubview:self.forceSwitch];

    UILabel *forceLabel = [[UILabel alloc] initWithFrame:CGRectMake(90, 255, 180, 30)];
    forceLabel.text = @"الوضع الإجباري";
    forceLabel.textColor = [UIColor whiteColor];
    forceLabel.font = [UIFont systemFontOfSize:15];
    [self.menuPanel addSubview:forceLabel];

    // خيار مستقل: ms0 Agora (لا يعتمد على مفتاح الصوت اللحظي، يفرض أصغر مخزن صوت لحاله)
    self.ms0AgoraSwitch = [[UISwitch alloc] initWithFrame:CGRectMake(20, 295, 60, 30)];
    self.ms0AgoraSwitch.onTintColor = [UIColor colorWithRed:0.79 green:0.66 blue:0.42 alpha:1.0];
    self.ms0AgoraSwitch.on = [[SHSettingsManager shared] ms0Agora];
    [self.ms0AgoraSwitch addTarget:self action:@selector(ms0AgoraChanged:) forControlEvents:UIControlEventValueChanged];
    [self.menuPanel addSubview:self.ms0AgoraSwitch];

    UILabel *ms0AgoraLabel = [[UILabel alloc] initWithFrame:CGRectMake(90, 295, 180, 30)];
    ms0AgoraLabel.text = @"ms0 Agora (مستقل)";
    ms0AgoraLabel.textColor = [UIColor whiteColor];
    ms0AgoraLabel.font = [UIFont systemFontOfSize:15];
    [self.menuPanel addSubview:ms0AgoraLabel];

    // خيار مستقل: ms0 Zego (نفس عمل ms0 Agora، بس لحاله ومستقل تماماً)
    self.ms0ZegoSwitch = [[UISwitch alloc] initWithFrame:CGRectMake(20, 335, 60, 30)];
    self.ms0ZegoSwitch.onTintColor = [UIColor colorWithRed:0.79 green:0.66 blue:0.42 alpha:1.0];
    self.ms0ZegoSwitch.on = [[SHSettingsManager shared] ms0Zego];
    [self.ms0ZegoSwitch addTarget:self action:@selector(ms0ZegoChanged:) forControlEvents:UIControlEventValueChanged];
    [self.menuPanel addSubview:self.ms0ZegoSwitch];

    UILabel *ms0ZegoLabel = [[UILabel alloc] initWithFrame:CGRectMake(90, 335, 180, 30)];
    ms0ZegoLabel.text = @"ms0 Zego (مستقل)";
    ms0ZegoLabel.textColor = [UIColor whiteColor];
    ms0ZegoLabel.font = [UIFont systemFontOfSize:15];
    [self.menuPanel addSubview:ms0ZegoLabel];

    // زر إعادة تعيين
    UIButton *resetBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    resetBtn.frame = CGRectMake(20, h-60, w-40, 40);
    [resetBtn setTitle:@"إعادة تعيين الإعدادات" forState:UIControlStateNormal];
    [resetBtn setTitleColor:[UIColor colorWithRed:0.79 green:0.66 blue:0.42 alpha:1.0] forState:UIControlStateNormal];
    [resetBtn addTarget:self action:@selector(resetSettings) forControlEvents:UIControlEventTouchUpInside];
    [self.menuPanel addSubview:resetBtn];

    // حقوق
    UILabel *footer = [[UILabel alloc] initWithFrame:CGRectMake(20, h-25, w-40, 16)];
    footer.text = @"© Sayyid Hussein";
    footer.textColor = [UIColor grayColor];
    footer.font = [UIFont systemFontOfSize:10];
    footer.textAlignment = NSTextAlignmentCenter;
    [self.menuPanel addSubview:footer];

    [self.floatingWindow.rootViewController.view addSubview:self.menuPanel];

    // تحديث الحالة دورياً
    self.statusTimer = [NSTimer scheduledTimerWithTimeInterval:0.5
                                                        target:self
                                                      selector:@selector(updateStatus)
                                                      userInfo:nil
                                                       repeats:YES];
}

- (void)handlePanelPan:(UIPanGestureRecognizer *)pan {
    CGPoint translation = [pan translationInView:pan.view.superview];
    pan.view.center = CGPointMake(pan.view.center.x + translation.x, pan.view.center.y + translation.y);
    [pan setTranslation:CGPointZero inView:pan.view.superview];
}

- (void)ms0Changed:(UISwitch *)sw {
    [[SHSettingsManager shared] setMs0:sw.isOn];
    [SHRoomBoost setMs0:sw.isOn];
    if (sw.isOn) {   // ms0 يشغل الصوت اللحظي تلقائياً
        self.audioSwitch.on = YES;
        [self audioSwitchChanged:self.audioSwitch];
    }
}

- (void)audioSwitchChanged:(UISwitch *)sw {
    if (!sw.isOn) {
        [[SHSettingsManager shared] setMs0:NO];
        [SHRoomBoost setMs0:NO];
        self.ms0Switch.on = NO;
    }
    [[SHSettingsManager shared] setAudioEnabled:sw.isOn];
    [SHRoomBoost setEnabled:sw.isOn];
}

- (void)forceChanged:(UISwitch *)sw {
    [[SHSettingsManager shared] setForced:sw.isOn];
    [SHRoomBoost setForced:sw.isOn];
}

// مستقلان تماماً عن بعض وعن باقي المفاتيح: كل وحد يفرض أصغر مخزن صوت لحاله
- (void)ms0AgoraChanged:(UISwitch *)sw {
    [[SHSettingsManager shared] setMs0Agora:sw.isOn];
    [SHRoomBoost setMs0Agora:sw.isOn];
}

- (void)ms0ZegoChanged:(UISwitch *)sw {
    [[SHSettingsManager shared] setMs0Zego:sw.isOn];
    [SHRoomBoost setMs0Zego:sw.isOn];
}

- (void)volumeChanged:(UISlider *)sl {
    [[SHSettingsManager shared] setVolume:sl.value];
    [SHRoomBoost setVolume:sl.value];
}

- (void)resetSettings {
    // يرجع كل الخيارات لوضعها الافتراضي: الصوت اللحظي وms0 والإجباري مطفيين
    [[SHSettingsManager shared] setAudioEnabled:NO];
    [[SHSettingsManager shared] setMs0:NO];
    [[SHSettingsManager shared] setForced:NO];
    [[SHSettingsManager shared] setMs0Agora:NO];
    [[SHSettingsManager shared] setMs0Zego:NO];
    [[SHSettingsManager shared] setVolume:1.0f];
    [[SHSettingsManager shared] setRingSize:20];
    [SHRoomBoost setEnabled:NO];
    [SHRoomBoost setMs0:NO];
    [SHRoomBoost setForced:NO];
    [SHRoomBoost setMs0Agora:NO];
    [SHRoomBoost setMs0Zego:NO];
    [SHRoomBoost setVolume:1.0f];
    self.audioSwitch.on = NO;
    self.ms0Switch.on = NO;
    self.forceSwitch.on = NO;
    self.ms0AgoraSwitch.on = NO;
    self.ms0ZegoSwitch.on = NO;
    self.volumeSlider.value = 1.0f;
}

- (void)updateStatus {
    BOOL on = [[SHSettingsManager shared] audioEnabled];
    BOOL found = [SHRoomBoost engineFound];
    self.latencyLabel.text = [NSString stringWithFormat:@"%@ | %@ | %d ms",
                              on ? @"● مفعّل" : @"● متوقف",
                              found ? @"الغرفة مربوطة" : @"بانتظار الغرفة",
                              [SHRoomBoost deviceLatencyMs]];
    self.latencyLabel.textColor = on ? [UIColor colorWithRed:0.79 green:0.66 blue:0.42 alpha:1.0]
                                     : [UIColor lightGrayColor];

    // سطر تشخيصي ثاني: أي محرك صوت موجود فعلاً بالتطبيق (Agora/Zego)
    if (!self.engineLabel) {
        self.engineLabel = [[UILabel alloc] initWithFrame:CGRectMake(20, 74, 272, 16)];
        self.engineLabel.font = [UIFont systemFontOfSize:11];
        self.engineLabel.textColor = [UIColor grayColor];
        [self.menuPanel addSubview:self.engineLabel];
    }
    NSString *zegoStatus = @"";
    if ([[SHSettingsManager shared] ms0Zego]) {
        zegoStatus = [SHRoomBoost zegoScenarioApplied]
            ? @" | سيناريو Zego: انطبق"
            : @" | سيناريو Zego: لم ينطبق (مخزن الصوت فقط شغال)";
    }
    self.engineLabel.text = [NSString stringWithFormat:@"المحرك المكتشف: %@%@", [SHRoomBoost detectedEngine], zegoStatus];
}

@end
