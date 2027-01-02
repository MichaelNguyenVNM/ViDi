#import <Foundation/Foundation.h>

// VDKindVideo phải là 0: mọi danh sách cũ chỉ có video.
typedef enum { VDKindVideo, VDKindChannel, VDKindPlaylist, VDKindShort } VDKind;

// Một mục trong danh sách. Kênh và danh sách phát cũng dùng lớp này, khi đó videoId là mã kênh hoặc mã danh sách.
@interface VDVideo : NSObject {
    NSString *_videoId, *_title, *_channel, *_meta, *_duration, *_avatar, *_channelId, *_image;
    VDKind _kind;
}
@property (nonatomic, assign) VDKind kind;
@property (nonatomic, copy) NSString *channelId;
@property (nonatomic, copy) NSString *image;     // ảnh bìa riêng (danh sách phát, kênh); video thì suy ra từ videoId
@property (nonatomic, copy) NSString *videoId;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *channel;
@property (nonatomic, copy) NSString *meta;      // "1,4 Tr lượt xem · 3 năm trước"
@property (nonatomic, copy) NSString *duration;  // "12:43"
@property (nonatomic, copy) NSString *avatar;    // địa chỉ ảnh kênh, nil nếu YouTube không gửi kèm
@end

// Thông tin thêm của trang xem.
@interface VDDetails : NSObject {
    NSArray *_chapters;
    NSString *_likes, *_comments, *_avatar, *_title, *_channel, *_channelId;
}
@property (nonatomic, retain) NSArray *chapters;   // các cặp @[giây, tên]
@property (nonatomic, copy) NSString *title, *channel, *channelId;
@property (nonatomic, copy) NSString *likes;       // "2 Tr lượt thích"
@property (nonatomic, copy) NSString *comments;    // token trang bình luận đầu
@property (nonatomic, copy) NSString *avatar;
@end

@interface VDComment : NSObject {
    NSString *_author, *_text, *_info, *_avatar, *_replies, *_repliesText;
    BOOL _isReply;
}
@property (nonatomic, copy) NSString *author, *text, *info, *avatar;
@property (nonatomic, copy) NSString *replies, *repliesText;    // token và "42 phản hồi"
@property (nonatomic, assign) BOOL isReply;
@end

// Nguồn cấp RSS của một kênh. meta của mỗi video là ngày đăng dạng ISO.
@interface VDFeed : NSObject <NSXMLParserDelegate> {
    NSMutableArray *_videos;
    VDVideo *_now;
    NSMutableString *_text;
}
+ (NSArray *)videosFrom:(NSData *)xml;
@end

// Đọc JSON của InnerTube. Mỗi client trả một kiểu ô video khác nhau, nên parser
// duyệt cả cây và nhận ra từng kiểu thay vì phụ thuộc vào một đường dẫn cố định.
@interface VDParser : NSObject
+ (id)valueIn:(id)json path:(NSString *)path;
+ (NSString *)textFrom:(id)node;
+ (NSArray *)videosFrom:(id)json;       // chỉ video thường
+ (NSArray *)itemsFrom:(id)json;        // cả kênh, danh sách phát và Shorts
+ (VDDetails *)detailsFrom:(id)json;
+ (NSArray *)commentsFrom:(id)json;     // VDComment
+ (NSString *)pageTokenFrom:(id)json;   // trang bình luận hoặc phản hồi kế tiếp
// Các tab của trang kênh: @[tên, params]. Chỉ tab có video hoặc danh sách phát.
+ (NSArray *)tabsFrom:(id)json;
+ (VDVideo *)channelFrom:(id)json;      // tên, ảnh, số người đăng ký của trang kênh
// Phụ đề json3 thành các @[bắt đầu, kết thúc, chữ], tính bằng giây.
+ (NSArray *)captionsFrom:(id)json;
+ (NSString *)continuationFrom:(id)json;
// Các cặp @[clientId, clientSecret] mà trang youtube.com/tv tự công bố trong JS.
+ (NSArray *)tvClientsFromScript:(NSString *)script;
+ (NSString *)baseScriptPathFromTVPage:(NSString *)html;
@end
