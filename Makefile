# SDK 9.3, chạy từ iOS 6.0, chỉ armv7 (mọi máy chạy iOS 6 đều hỗ trợ).
TARGET := iphone:clang:9.3:6.0
ARCHS := armv7
FINALPACKAGE := 1
THEOS_PLATFORM_DEB_COMPRESSION_TYPE := gzip

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME := ViDi
ViDi_FILES := $(wildcard App/*.m) $(wildcard Core/*.m)
ViDi_FRAMEWORKS := UIKit Foundation CoreGraphics QuartzCore MediaPlayer AVFoundation CoreMedia Security
ViDi_CFLAGS := -fobjc-arc -ICore -Wall -Wunguarded-availability -Wno-deprecated-declarations
# VD_TEST=1: bản thử, tự ghi log và chụp màn hình vào /tmp. Không dùng để phát hành.
ifneq ($(VD_TEST),)
ViDi_CFLAGS += -DVD_TEST
endif
# Từ iOS 7 trở đi Apple dời nhiều lớp (NSURLConnection, NSCache, NSUserDefaults...) sang thư viện
# khác. Nếu gán cứng theo SDK 9.3 thì iOS 6 báo "Symbol not found" và app văng khi mở.
ViDi_LDFLAGS := -Wl,-flat_namespace
ViDi_CODESIGN_FLAGS := -Sentitlements.plist

include $(THEOS_MAKE_PATH)/application.mk
