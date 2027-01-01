#import <Foundation/Foundation.h>

@interface VDStream : NSObject
@property (nonatomic, copy) NSString *playlist;   // playlist đã viết lại cho máy cũ
@property (nonatomic, copy) NSString *title, *author, *details;
@property (nonatomic, assign) long long views;
@property (nonatomic, copy) NSString *master;     // playlist gốc, để viết lại khi đổi chất lượng tối đa
@property (nonatomic, assign) NSTimeInterval expires;
@end

typedef void (^VDListBlock)(NSArray *videos, NSString *next, NSError *error);

// Mã lỗi khi YouTube không cấp luồng phát cho chính video đó (thử lại cũng vậy).
// VDErrorRobot: YouTube đang hỏi người xem có phải robot không; thường tự hết sau ít phút.
enum { VDErrorNoStream = 12, VDErrorRobot = 13 };

@interface VDAPI : NSObject
+ (void)search:(NSString *)query next:(NSString *)next completion:(VDListBlock)completion;
// Từ khoá gợi ý cho chữ đang gõ; nil nếu lỗi.
+ (void)hints:(NSString *)text completion:(void (^)(NSArray *hints))completion;
+ (void)related:(NSString *)videoId completion:(VDListBlock)completion;
// Trang cá nhân, cần đăng nhập: FEwhat_to_watch, FEsubscriptions, FEhistory
+ (void)personal:(NSString *)browseId next:(NSString *)next completion:(VDListBlock)completion;
// Luồng đã lấy được nhớ tới gần lúc hết hạn, nên mở lại video cũ không phải hỏi YouTube lần nữa.
+ (void)stream:(NSString *)videoId completion:(void (^)(VDStream *stream, NSError *error))completion;
+ (void)forget:(NSString *)videoId;     // luồng đã nhớ không phát được nữa
@end
