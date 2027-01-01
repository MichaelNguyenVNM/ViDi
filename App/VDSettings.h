#import <Foundation/Foundation.h>

extern NSString * const VDThemeDidChangeNotification;

typedef NS_ENUM(NSInteger, VDCorner) { VDCornerBottomRight, VDCornerBottomLeft, VDCornerTopRight, VDCornerTopLeft };

// Các tuỳ chọn của người dùng, lưu trong NSUserDefaults.
@interface VDSettings : NSObject
+ (BOOL)light;           + (void)setLight:(BOOL)on;
+ (BOOL)autoplay;        + (void)setAutoplay:(BOOL)on;
+ (BOOL)keepSharp;       + (void)setKeepSharp:(BOOL)on;       // không để iOS hạ theo cỡ khung hình
+ (BOOL)background;      + (void)setBackground:(BOOL)on;      // phát tiếng khi ra khỏi app
+ (BOOL)hints;           + (void)setHints:(BOOL)on;           // gợi ý khi gõ tìm kiếm
+ (BOOL)mini;            + (void)setMini:(BOOL)on;
+ (VDCorner)corner;      + (void)setCorner:(VDCorner)corner;
+ (NSInteger)miniSize;   + (void)setMiniSize:(NSInteger)size;   // 0 nhỏ, 1 vừa, 2 lớn
+ (NSInteger)maxHeight;  + (void)setMaxHeight:(NSInteger)height;
+ (BOOL)fastChip;
@end
