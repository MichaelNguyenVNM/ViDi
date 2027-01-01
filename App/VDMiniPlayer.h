#import <UIKit/UIKit.h>

// Khung phát thu nhỏ nổi trên mọi tab. Chạm để mở lại, kéo để đổi góc.
@interface VDMiniPlayer : UIView
+ (VDMiniPlayer *)shared;
- (void)showFrom:(CGRect)start;   // toạ độ trong container; thu dần từ đó về góc
- (void)refresh;
- (void)hide;
+ (UIView *)container;
@end
