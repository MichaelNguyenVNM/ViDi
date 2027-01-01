#import <Foundation/Foundation.h>

// Máy chủ HTTP tí hon, chỉ nghe trên 127.0.0.1, đưa playlist đã viết lại cho trình phát.
@interface VDLocalServer : NSObject {
    NSData *_body;
    int _fd;
    int _generation;
    unsigned short _port;
}
- (BOOL)serve:(NSString *)playlist;
- (BOOL)restart;   // iOS thu hồi socket khi app ngủ; mở lại trên đúng cổng cũ
- (void)stop;
- (NSURL *)URL;
@end
