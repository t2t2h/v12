#import "SH.h"

__attribute__((constructor)) static void SHInit(void) {
    NSLog(@"[SayyidHusseinMenu] Loaded ✅ © Sayyid Hussein");

    [SHRoomBoost install];   // نركّب الربط مبكراً قبل دخول الغرفة

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 1 * NSEC_PER_SEC),
                   dispatch_get_main_queue(), ^{
        [[SHSettingsManager shared] load];
        [SHRoomBoost setVolume:[[SHSettingsManager shared] volume]];
        [SHRoomBoost setMs0:[[SHSettingsManager shared] ms0]];
        [SHRoomBoost setEnabled:[[SHSettingsManager shared] audioEnabled]];
        [SHRoomBoost setForced:[[SHSettingsManager shared] forced]];
        [SHRoomBoost setMs0Agora:[[SHSettingsManager shared] ms0Agora]];
        [SHRoomBoost setMs0Zego:[[SHSettingsManager shared] ms0Zego]];
        [[SHMenuManager shared] showFloatingButton];
    });
}
