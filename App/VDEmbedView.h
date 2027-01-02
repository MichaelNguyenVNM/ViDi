#import <UIKit/UIKit.h>

// Trình phát nhúng chính thức của YouTube (youtube.com/embed). Dùng khi ViDi không có luồng để tự phát.
// Trang được để nguyên như YouTube làm: không ẩn quảng cáo, logo hay nút nào, và không đặt gì đè lên.
// Thanh điều khiển của ViDi nằm riêng bên dưới.
@interface VDEmbedView : UIView
@property (nonatomic, copy, readonly) NSString *videoId;
@property (nonatomic, copy) void (^toggleFull)(void);
@property (nonatomic, assign) BOOL full;        // chỉ đổi hình của nút
+ (CGFloat)barHeight;
- (id)initWithVideoId:(NSString *)videoId;
- (NSTimeInterval)playingTime;      // giây đang phát; -1 khi chưa phát, tạm dừng, đang quảng cáo hoặc toàn màn hình
- (NSString *)quality;              // "360p", nil nếu chưa biết
- (void)close;      // dừng tiếng và gỡ khỏi màn hình
@end
