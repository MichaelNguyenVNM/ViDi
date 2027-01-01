#import <Foundation/Foundation.h>

// Một video trong danh sách.
@interface VDVideo : NSObject {
    NSString *_videoId, *_title, *_channel, *_meta, *_duration, *_avatar;
}
@property (nonatomic, copy) NSString *videoId;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *channel;
@property (nonatomic, copy) NSString *meta;      // "1,4 Tr lượt xem · 3 năm trước"
@property (nonatomic, copy) NSString *duration;  // "12:43"
@property (nonatomic, copy) NSString *avatar;    // địa chỉ ảnh kênh, nil nếu YouTube không gửi kèm
@end

// Đọc JSON của InnerTube. Mỗi client trả một kiểu ô video khác nhau, nên parser
// duyệt cả cây và nhận ra từng kiểu thay vì phụ thuộc vào một đường dẫn cố định.
@interface VDParser : NSObject
+ (id)valueIn:(id)json path:(NSString *)path;
+ (NSString *)textFrom:(id)node;
+ (NSArray *)videosFrom:(id)json;
+ (NSString *)continuationFrom:(id)json;
// Các cặp @[clientId, clientSecret] mà trang youtube.com/tv tự công bố trong JS.
+ (NSArray *)tvClientsFromScript:(NSString *)script;
+ (NSString *)baseScriptPathFromTVPage:(NSString *)html;
@end
