#import <UIKit/UIKit.h>
@class VDVideo;

extern NSString * const VDLibraryDidChangeNotification;

// Lịch sử, xem sau và kênh đăng ký, chỉ lưu trong máy, không cần tài khoản.
@interface VDLibrary : NSObject
+ (VDLibrary *)shared;
@property (nonatomic, readonly) NSArray *history, *later, *channels;    // VDVideo, mới nhất trước

// Mã các kênh mà tài khoản YouTube đang đăng ký, để nút Đăng ký hiện đúng.
@property (nonatomic, copy) NSArray *accountChannels;

- (void)watched:(VDVideo *)video;
- (void)stoppedAt:(NSTimeInterval)time of:(NSTimeInterval)length video:(NSString *)videoId;
- (NSTimeInterval)resumeTime:(NSString *)videoId;    // 0: xem từ đầu
- (CGFloat)progress:(NSString *)videoId;             // 0...1

- (BOOL)isLater:(NSString *)videoId;
- (void)setLater:(BOOL)on video:(VDVideo *)video;
- (BOOL)follows:(NSString *)channelId;
- (void)setFollows:(BOOL)on channel:(VDVideo *)channel;

- (void)removeHistory:(NSString *)videoId;           // nil: xoá hết
- (void)save;
@end
