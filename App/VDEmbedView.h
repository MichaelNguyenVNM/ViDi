#import <UIKit/UIKit.h>

// Trình phát nhúng chính thức của YouTube (youtube.com/embed). Dùng khi ViDi không có luồng để tự phát.
// Trang được để nguyên như YouTube làm: không ẩn quảng cáo, logo hay nút nào. Chỉ khung thu nhỏ có ba nút nằm trong hình, và lúc quảng cáo thì chúng xuống dưới.
// Thanh điều khiển của ViDi nằm riêng bên dưới.
@interface VDEmbedView : UIView
@property (nonatomic, copy, readonly) NSString *videoId;
@property (nonatomic, copy) void (^toggleFull)(void);
@property (nonatomic, copy) void (^shut)(void);         // nút ✕, chỉ hiện trong khung thu nhỏ
@property (nonatomic, assign) BOOL full;        // chỉ đổi hình của nút
@property (nonatomic, assign) BOOL small;       // khung thu nhỏ: thanh dưới chỉ còn phát, mở to và tắt
// Đọc từ trình phát mỗi nửa giây. Lúc quảng cáo đang chạy thì giữ số của video, không lấy số của quảng cáo.
@property (nonatomic, readonly) NSTimeInterval time, length;    // 0 nếu chưa biết; trực tiếp không có độ dài
@property (nonatomic, readonly) BOOL live, running, ended, failed;
+ (CGFloat)barHeight;
- (id)initWithVideoId:(NSString *)videoId from:(NSTimeInterval)start;      // start: giây bắt đầu, 0 là từ đầu
- (CGSize)smallSize:(CGFloat)width;     // cỡ khung thu nhỏ đúng tỉ lệ video
@property (nonatomic, readonly) BOOL below;     // ba nút của khung thu nhỏ đang nằm dưới hình (quảng cáo, báo lỗi)
@property (nonatomic, copy) void (^reshaped)(void);     // cỡ khung thu nhỏ vừa đổi
- (void)seekTo:(NSTimeInterval)time;
- (void)skip:(NSInteger)seconds;
- (void)say:(NSString *)text;       // báo ngắn trên thanh điều khiển, không đè lên hình
- (NSArray *)captions;              // các @{name, code, auto}; nil nếu YouTube chưa cho biết
- (void)showCaption:(NSDictionary *)track;      // nil là tắt
- (BOOL)webOwns:(UIView *)view;     // chạm vào đây là của trang YouTube (quảng cáo, báo lỗi)
- (NSTimeInterval)playingTime;      // giây đang phát; -1 khi chưa phát, tạm dừng, đang quảng cáo hoặc toàn màn hình
- (NSString *)quality;              // "360p", nil nếu chưa biết
- (void)close;      // dừng tiếng và gỡ khỏi màn hình
@end
