#import <UIKit/UIKit.h>
#import <MediaPlayer/MediaPlayer.h>
@class VDVideo;

extern NSString * const VDPlayerDidChangeNotification;
extern NSString * const VDPlayerMessageDidChangeNotification;     // chỉ dòng báo đổi (đồng hồ đếm ngược)

// Trình phát duy nhất của app. Nó sống độc lập với màn hình xem, nên video vẫn chạy
// khi khung hình chuyển từ màn hình xem sang khung thu nhỏ và ngược lại.
@interface VDPlayer : NSObject
+ (VDPlayer *)shared;
@property (nonatomic, readonly) VDVideo *video;
@property (nonatomic, readonly) MPMoviePlayerController *movie;
@property (nonatomic, readonly) BOOL loading;
@property (nonatomic, readonly) NSString *message;   // lý do không phát được
@property (nonatomic, readonly) BOOL noStream;       // message là do YouTube không cấp luồng, không phải lỗi mạng
@property (nonatomic, readonly) BOOL away;           // app đang ở nền
@property (nonatomic, readonly) BOOL audioOnly;      // đang phát nền, không tải hình
@property (nonatomic, readonly) NSString *quality;   // "1080p", nil nếu chưa biết

// Danh sách liên quan của video đang mở; khi hết video, app phát tiếp từ đây.
@property (nonatomic, copy) NSArray *related;
// Danh sách phát, xem sau hoặc Shorts: phát lần lượt theo thứ tự này, hết thì dừng. nil: không có.
@property (nonatomic, strong) NSArray *list;

@property (nonatomic, readonly) NSTimeInterval time, length;    // 0 nếu chưa biết; trực tiếp không có độ dài
@property (nonatomic, readonly) NSTimeInterval resumed;         // lần mở này bắt đầu từ giây nào, 0 là từ đầu
@property (nonatomic, readonly) NSArray *captions;              // các @{name, code, url, auto}
@property (nonatomic, readonly) NSInteger caption;              // phụ đề đang bật, -1 là tắt

- (void)open:(VDVideo *)video;     // đang mở đúng video này thì giữ nguyên, không tải lại
- (BOOL)step:(NSInteger)by;        // video kế (1) hoặc trước (-1) trong list; NO nếu hết
- (void)seekTo:(NSTimeInterval)time;
- (void)showCaption:(NSInteger)index;
- (void)retry;
// Trình phát YouTube phát thay. Hết giờ nghỉ thì hỏi lại YouTube; có luồng thì phát tiếp bằng ViDi từ giây mà playing trả về.
// playing trả về -1 khi chưa nên chuyển (tạm dừng, quảng cáo...).
- (void)giveWay:(NSTimeInterval (^)(void))playing;
- (void)close;
- (void)remote:(UIEventSubtype)button;
- (void)showIn:(UIView *)host controls:(BOOL)controls;
@end
