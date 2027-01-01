#import <Foundation/Foundation.h>

extern NSString * const VDErrorDomain;
NSError *VDError(NSInteger code, NSString *message);

typedef void (^VDDataBlock)(NSData *data, NSInteger status, NSError *error);
typedef void (^VDJSONBlock)(id json, NSInteger status, NSError *error);

// Lớp mỏng trên NSURLConnection (NSURLSession chỉ có từ iOS 7). Callback luôn về main thread.
@interface VDNet : NSObject
+ (void)send:(NSURLRequest *)request completion:(VDDataBlock)completion;
+ (void)get:(NSString *)url userAgent:(NSString *)ua completion:(VDDataBlock)completion;
+ (void)postJSON:(id)body to:(NSString *)url headers:(NSDictionary *)headers completion:(VDJSONBlock)completion;
@end
