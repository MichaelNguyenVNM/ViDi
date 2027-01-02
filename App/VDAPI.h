#import <Foundation/Foundation.h>

@interface VDStream : NSObject
@property (nonatomic, copy) NSString *playlist;   // playlist đã viết lại cho máy cũ
@property (nonatomic, copy) NSString *title, *author, *details;
@property (nonatomic, copy) NSString *channelId;
@property (nonatomic, copy) NSArray *captions;    // các @{name, code, url, auto}
@property (nonatomic, assign) BOOL live;
@property (nonatomic, assign) long long views;
@property (nonatomic, copy) NSString *master;     // playlist gốc, để viết lại khi đổi chất lượng tối đa
@property (nonatomic, assign) NSTimeInterval expires;
@end

@class VDDetails, VDVideo;
typedef void (^VDListBlock)(NSArray *videos, NSString *next, NSError *error);

// Mã lỗi khi YouTube không cấp luồng phát cho chính video đó (thử lại cũng vậy).
// VDErrorRobot: YouTube đang hỏi người xem có phải robot không; thường tự hết sau ít phút.
enum { VDErrorNoStream = 12, VDErrorRobot = 13 };

@interface VDAPI : NSObject
+ (void)search:(NSString *)query next:(NSString *)next completion:(VDListBlock)completion;
// filter là params của YouTube, kind: chỉ giữ loại đó, -1 là mọi loại trừ Shorts.
+ (void)search:(NSString *)query filter:(NSString *)filter kind:(NSInteger)kind next:(NSString *)next completion:(VDListBlock)completion;
// Một tab của kênh (params nil: trang đầu, kèm thông tin kênh và danh sách tab) hoặc một danh sách phát.
+ (void)channel:(NSString *)channelId params:(NSString *)params next:(NSString *)next completion:(VDListBlock)completion;
+ (void)channel:(NSString *)channelId info:(void (^)(VDVideo *channel, NSArray *tabs, NSError *error))completion;
+ (void)playlist:(NSString *)listId next:(NSString *)next completion:(VDListBlock)completion;
// Video mới của các kênh đăng ký trong máy, mới nhất trước.
+ (void)latestOf:(NSArray *)channels completion:(VDListBlock)completion;
+ (void)comments:(NSString *)token completion:(void (^)(NSArray *comments, NSString *next, NSError *error))completion;
+ (void)captions:(NSDictionary *)track completion:(void (^)(NSArray *cues))completion;
// Dịch vụ của cộng đồng, chỉ gọi khi người dùng bật trong cài đặt.
+ (void)sponsorParts:(NSString *)videoId completion:(void (^)(NSArray *parts))completion;    // các @[bắt đầu, kết thúc]
+ (void)dislikes:(NSString *)videoId completion:(void (^)(NSNumber *count))completion;
// Từ khoá gợi ý cho chữ đang gõ; nil nếu lỗi.
+ (void)hints:(NSString *)text completion:(void (^)(NSArray *hints))completion;
+ (void)related:(NSString *)videoId completion:(VDListBlock)completion;
+ (void)details:(NSString *)videoId completion:(void (^)(NSArray *related, VDDetails *details, NSError *error))completion;
// Trang cá nhân, cần đăng nhập: FEwhat_to_watch, FEsubscriptions, FEhistory
// kind: một VDKind, hoặc -1 cho mọi loại trừ Shorts.
+ (void)personal:(NSString *)browseId kind:(NSInteger)kind next:(NSString *)next completion:(VDListBlock)completion;
+ (void)personal:(NSString *)browseId next:(NSString *)next completion:(VDListBlock)completion;
// Luồng đã lấy được nhớ tới gần lúc hết hạn, nên mở lại video cũ không phải hỏi YouTube lần nữa.
+ (void)stream:(NSString *)videoId completion:(void (^)(VDStream *stream, NSError *error))completion;
+ (BOOL)hasStream:(NSString *)videoId;       // còn nhớ luồng, mở lại không cần hỏi YouTube
+ (void)forget:(NSString *)videoId;     // luồng đã nhớ không phát được nữa
@end
