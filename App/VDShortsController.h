#import <UIKit/UIKit.h>
@class VDVideo;

// Xem Shorts toàn khung: vuốt lên sang video kế, vuốt xuống về video trước, chạm để dừng.
@interface VDShortsController : UIViewController
- (id)initWithShorts:(NSArray *)shorts at:(VDVideo *)first;
- (void)step:(NSInteger)by;
@end
