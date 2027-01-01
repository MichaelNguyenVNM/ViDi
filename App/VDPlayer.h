#import <UIKit/UIKit.h>
#import <MediaPlayer/MediaPlayer.h>
@class VDVideo;

extern NSString * const VDPlayerDidChangeNotification;

// Trình phát duy nhất của app. Nó sống độc lập với màn hình xem, nên video vẫn chạy
// khi khung hình chuyển từ màn hình xem sang khung thu nhỏ và ngược lại.
@interface VDPlayer : NSObject
+ (VDPlayer *)shared;
@property (nonatomic, readonly) VDVideo *video;
@property (nonatomic, readonly) MPMoviePlayerController *movie;
@property (nonatomic, readonly) BOOL loading;
@property (nonatomic, readonly) NSString *message;   // lý do không phát được
@property (nonatomic, readonly) BOOL audioOnly;      // đang phát nền, không tải hình
@property (nonatomic, readonly) NSString *quality;   // "1080p", nil nếu chưa biết

// Danh sách liên quan của video đang mở; khi hết video, app phát tiếp từ đây.
@property (nonatomic, copy) NSArray *related;

- (void)open:(VDVideo *)video;     // đang mở đúng video này thì giữ nguyên, không tải lại
- (void)retry;
- (void)close;
- (void)remote:(UIEventSubtype)button;
- (void)showIn:(UIView *)host controls:(BOOL)controls;
@end
