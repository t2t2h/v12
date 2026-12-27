#import "SH.h"

@implementation SHSettingsManager

+ (instancetype)shared {
    static SHSettingsManager *inst = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ inst = [[self alloc] init]; });
    return inst;
}

- (void)load {
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    if ([d objectForKey:@"sh_audioEnabled"] == nil) {
        [d setBool:NO forKey:@"sh_audioEnabled"];
    }
    if ([d objectForKey:@"sh_volume"] == nil) {
        [d setFloat:1.0f forKey:@"sh_volume"];
    }
    if ([d objectForKey:@"sh_ringSize"] == nil) {
        [d setInteger:20 forKey:@"sh_ringSize"];
    }
    if ([d objectForKey:@"sh_ms0"] == nil) {
        [d setBool:NO forKey:@"sh_ms0"];
    }
    if ([d objectForKey:@"sh_forced"] == nil) {
        [d setBool:NO forKey:@"sh_forced"];
    }
    [d synchronize];
}

- (void)save {
    [[NSUserDefaults standardUserDefaults] synchronize];
}

- (BOOL)audioEnabled { return [[NSUserDefaults standardUserDefaults] boolForKey:@"sh_audioEnabled"]; }
- (void)setAudioEnabled:(BOOL)v { [[NSUserDefaults standardUserDefaults] setBool:v forKey:@"sh_audioEnabled"]; [self save]; }
- (BOOL)ms0 { return [[NSUserDefaults standardUserDefaults] boolForKey:@"sh_ms0"]; }
- (void)setMs0:(BOOL)v { [[NSUserDefaults standardUserDefaults] setBool:v forKey:@"sh_ms0"]; [self save]; }
- (BOOL)forced { return [[NSUserDefaults standardUserDefaults] boolForKey:@"sh_forced"]; }
- (void)setForced:(BOOL)v { [[NSUserDefaults standardUserDefaults] setBool:v forKey:@"sh_forced"]; [self save]; }
- (BOOL)ms0Agora { return [[NSUserDefaults standardUserDefaults] boolForKey:@"sh_ms0_agora"]; }
- (void)setMs0Agora:(BOOL)v { [[NSUserDefaults standardUserDefaults] setBool:v forKey:@"sh_ms0_agora"]; [self save]; }
- (BOOL)ms0Zego { return [[NSUserDefaults standardUserDefaults] boolForKey:@"sh_ms0_zego"]; }
- (void)setMs0Zego:(BOOL)v { [[NSUserDefaults standardUserDefaults] setBool:v forKey:@"sh_ms0_zego"]; [self save]; }
- (float)volume { return [[NSUserDefaults standardUserDefaults] floatForKey:@"sh_volume"]; }
- (void)setVolume:(float)v { [[NSUserDefaults standardUserDefaults] setFloat:v forKey:@"sh_volume"]; [self save]; }
- (int)ringSize { return (int)[[NSUserDefaults standardUserDefaults] integerForKey:@"sh_ringSize"]; }
- (void)setRingSize:(int)v { [[NSUserDefaults standardUserDefaults] setInteger:v forKey:@"sh_ringSize"]; [self save]; }

@end
