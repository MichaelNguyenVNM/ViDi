#import <Foundation/Foundation.h>

// Viết lại playlist HLS chính cho máy cũ: chỉ giữ H.264, giới hạn độ phân giải,
// bỏ phụ đề và các bản lồng tiếng, xếp bản nét nhất lên đầu để trình phát bắt đầu từ đó.
@interface VDPlaylist : NSObject
+ (NSDictionary *)attributesOf:(NSString *)line;
// maxFastHeight: mức cao nhất cho bản trên 30 khung hình/giây. nil nếu không có bản phát được.
+ (NSString *)rewrite:(NSString *)master maxHeight:(NSInteger)maxHeight maxFastHeight:(NSInteger)maxFastHeight;
// Từ playlist đã viết lại, lấy riêng bản tiếng của dòng nét nhất. nil nếu tiếng nằm chung với hình.
+ (NSString *)audioOnly:(NSString *)playlist;
// Băng thông (bit/giây) của từng mức độ phân giải trong playlist đã viết lại, nét nhất trước, mỗi mức một số.
+ (NSArray *)levels:(NSString *)playlist;
// Playlist chỉ còn đúng bản có băng thông đó, để trình phát không tự hạ.
+ (NSString *)only:(NSInteger)bandwidth in:(NSString *)playlist;
// "854x480" của bản có băng thông gần nhất, nil nếu chưa biết.
+ (NSString *)resolutionForBandwidth:(double)bandwidth in:(NSString *)playlist;
@end
