#import "VDNet.h"
#import "VDSettings.h"
#import <UIKit/UIKit.h>

NSString * const VDErrorDomain = @"ViDi";

NSError *VDError(NSInteger code, NSString *message) {
    return [NSError errorWithDomain:VDErrorDomain code:code userInfo:@{NSLocalizedDescriptionKey: message ?: VDL(@"Lỗi không xác định", @"Unknown error")}];
}

static NSInteger gActive;

@implementation VDNet

+ (NSOperationQueue *)queue {
    static NSOperationQueue *q;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        q = [[NSOperationQueue alloc] init];
        q.maxConcurrentOperationCount = 2;
    });
    return q;
}

+ (void)track:(NSInteger)delta {
    gActive += delta;
    [UIApplication sharedApplication].networkActivityIndicatorVisible = gActive > 0;
}

// transform chạy ở nền, để việc đọc JSON lớn không làm đứng giao diện.
+ (void)send:(NSURLRequest *)request transform:(id (^)(NSData *))transform
  completion:(void (^)(id result, NSInteger status, NSError *error))completion {
    [self track:1];
    [NSURLConnection sendAsynchronousRequest:request queue:[self queue]
                           completionHandler:^(NSURLResponse *response, NSData *data, NSError *error) {
        NSInteger status = [response isKindOfClass:[NSHTTPURLResponse class]] ? [(NSHTTPURLResponse *)response statusCode] : 0;
        // NSURLConnection báo HTTP 401 dưới dạng lỗi "đã huỷ xác thực" thay vì trả mã trạng thái.
        if ([error.domain isEqualToString:NSURLErrorDomain] &&
            (error.code == NSURLErrorUserCancelledAuthentication || error.code == NSURLErrorUserAuthenticationRequired)) status = 401;
        id result = data ? (transform ? transform(data) : data) : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            [self track:-1];
            completion(result, status, error);
        });
    }];
}

+ (void)send:(NSURLRequest *)request completion:(VDDataBlock)completion {
    [self send:request transform:nil completion:completion];
}

+ (void)get:(NSString *)url userAgent:(NSString *)ua completion:(VDDataBlock)completion {
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:url]
                                                     cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:30];
    if (ua) [r setValue:ua forHTTPHeaderField:@"User-Agent"];
    [self send:r completion:completion];
}

+ (void)postJSON:(id)body to:(NSString *)url headers:(NSDictionary *)headers completion:(VDJSONBlock)completion {
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:url]
                                                     cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:30];
    r.HTTPMethod = @"POST";
    r.HTTPShouldHandleCookies = NO;
    r.HTTPBody = [NSJSONSerialization dataWithJSONObject:body options:0 error:NULL];
    [r setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    for (NSString *k in headers) [r setValue:headers[k] forHTTPHeaderField:k];
    [self send:r transform:^id(NSData *data) {
        return [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
    } completion:^(id json, NSInteger status, NSError *error) {
        if (!json && !error) error = VDError(status, [NSString stringWithFormat:VDL(@"Máy chủ trả về dữ liệu lạ (HTTP %d).", @"The server returned unexpected data (HTTP %d)."), (int)status]);
        completion(json, status, error);
    }];
}
@end
