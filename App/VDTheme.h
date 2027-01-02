#import <UIKit/UIKit.h>
@class VDVideo;

@interface VDTheme : NSObject
+ (void)apply;
+ (UIColor *)background;
+ (UIColor *)panel;
+ (UIColor *)bar;         // thanh tiêu đề và thanh tab
+ (UIColor *)accent;
+ (UIColor *)text;
+ (UIColor *)dimText;
+ (UIImage *)icon:(NSString *)name;   // ảnh đơn sắc, tô theo màu chữ
+ (UIButton *)buttonWithTitle:(NSString *)title target:(id)target action:(SEL)action;
@end

// Ảnh từ mạng: tải và bo góc ở nền, giữ trong NSCache.
@interface VDImageView : UIImageView
@property (nonatomic, copy, readonly) NSString *url;
- (void)showItem:(VDVideo *)item large:(BOOL)large;
- (void)showAvatar:(NSString *)url;
@end

// Phần tử đầu (tên) của từng cặp.
NSArray *VDNames(NSArray *pairs);

// Dải nút cuộn ngang: chủ đề, bộ lọc, tab của kênh.
@interface VDChips : UIScrollView
@property (nonatomic, copy) NSArray *titles;
@property (nonatomic, assign) NSInteger selected;      // -1: chỉ là các nút bấm, không có mục đang chọn
@property (nonatomic, copy) void (^pick)(NSInteger index);
+ (CGFloat)height;
@end
