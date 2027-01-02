#import <Foundation/Foundation.h>

extern NSString * const VDThemeDidChangeNotification;

typedef NS_ENUM(NSInteger, VDCorner) { VDCornerBottomRight, VDCornerBottomLeft, VDCornerTopRight, VDCornerTopLeft };

// Mọi chữ hiển thị viết đủ hai thứ tiếng ngay tại chỗ dùng: VDL(tiếng Việt, tiếng Anh).
#define VDL(vi, en) ([VDSettings english] ? (en) : (vi))

// Các tuỳ chọn của người dùng, lưu trong NSUserDefaults.
@interface VDSettings : NSObject
+ (NSInteger)language;   + (void)setLanguage:(NSInteger)language;   // 0 theo máy, 1 tiếng Việt, 2 tiếng Anh
+ (BOOL)english;
+ (BOOL)light;           + (void)setLight:(BOOL)on;
+ (BOOL)autoplay;        + (void)setAutoplay:(BOOL)on;
+ (BOOL)keepSharp;       + (void)setKeepSharp:(BOOL)on;       // không để iOS hạ theo cỡ khung hình
+ (BOOL)background;      + (void)setBackground:(BOOL)on;      // phát tiếng khi ra khỏi app
+ (BOOL)hints;           + (void)setHints:(BOOL)on;           // gợi ý khi gõ tìm kiếm
+ (BOOL)mini;            + (void)setMini:(BOOL)on;
+ (VDCorner)corner;      + (void)setCorner:(VDCorner)corner;
+ (NSInteger)miniSize;   + (void)setMiniSize:(NSInteger)size;   // 0 nhỏ, 1 vừa, 2 lớn
+ (NSInteger)maxHeight;  + (void)setMaxHeight:(NSInteger)height;
+ (BOOL)history;         + (void)setHistory:(BOOL)on;         // lưu lịch sử trong máy
+ (NSInteger)skipAds;    + (void)setSkipAds:(NSInteger)level;   // SponsorBlock: 0 tắt, 1 tài trợ, 2 thêm mở đầu, kết thúc, kêu gọi
+ (BOOL)dislikes;        + (void)setDislikes:(BOOL)on;
+ (NSString *)captionLang;   + (void)setCaptionLang:(NSString *)code;   // rỗng: tắt phụ đề
+ (BOOL)fastChip;
@end
