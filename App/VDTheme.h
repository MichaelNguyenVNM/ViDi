#import <UIKit/UIKit.h>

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
- (void)showVideo:(NSString *)videoId large:(BOOL)large;
- (void)showAvatar:(NSString *)url;
@end
