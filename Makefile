TARGET := iphone:clang:latest:14.0
ARCHS := arm64 arm64e

include $(THEOS)/makefiles/common.mk

LIBRARY_NAME := SayyidHusseinMenu

SayyidHusseinMenu_FILES := Tweak.m SHMenuManager.m SHRoomBoost.m SHSettingsManager.m
SayyidHusseinMenu_CFLAGS := -fobjc-arc -Wno-deprecated-declarations -Wno-error
SayyidHusseinMenu_FRAMEWORKS := Foundation UIKit AVFoundation AudioToolbox

include $(THEOS_MAKE_PATH)/library.mk
