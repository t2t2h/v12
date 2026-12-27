#pragma once
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <AudioToolbox/AudioToolbox.h>

// ===== SHSettingsManager =====
@interface SHSettingsManager : NSObject
+ (instancetype)shared;
- (void)load;
- (void)save;
- (BOOL)audioEnabled;
- (void)setAudioEnabled:(BOOL)v;
- (BOOL)ms0;
- (void)setMs0:(BOOL)v;
- (BOOL)forced;
- (void)setForced:(BOOL)v;
- (BOOL)ms0Agora;
- (void)setMs0Agora:(BOOL)v;
- (BOOL)ms0Zego;
- (void)setMs0Zego:(BOOL)v;
- (float)volume;
- (void)setVolume:(float)v;
- (int)ringSize;
- (void)setRingSize:(int)v;
@end

// ===== SHOpusDecoder =====
@interface SHOpusDecoder : NSObject
- (instancetype)initWithSampleRate:(int)rate channels:(int)ch;
- (int)decode:(uint8_t *)data length:(int)len outPCM:(float *)pcm maxSamples:(int)max;
@end

// ===== SHAudioEngine =====
@interface SHAudioEngine : NSObject
+ (instancetype)shared;
- (void)setup;
- (void)start;
- (void)stop;
- (BOOL)isRunning;
- (void)setVolume:(float)v;
- (int)currentLatencyMs;
@end

// ===== SHRoomBoost (صوت غرف التطبيق) =====
@interface SHRoomBoost : NSObject
+ (void)install;
+ (void)setEnabled:(BOOL)on;
+ (void)setMs0:(BOOL)on;
+ (void)setForced:(BOOL)on;
+ (void)setMs0Agora:(BOOL)on;
+ (void)setMs0Zego:(BOOL)on;
+ (void)setVolume:(float)v;
+ (BOOL)engineFound;
+ (int)deviceLatencyMs;
+ (NSString *)detectedEngine;
+ (BOOL)zegoScenarioApplied;
@end

// ===== SHMenuManager =====
@interface SHMenuManager : NSObject
+ (instancetype)shared;
- (void)showFloatingButton;
@end
