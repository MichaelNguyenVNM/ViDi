#import "VDAPI.h"
#import "VDNet.h"
#import "VDAuth.h"
#import "VDParser.h"
#import "VDPlaylist.h"
#import "VDSettings.h"
#include <unistd.h>

@implementation VDStream
@end

static NSString * const kBase = @"https://www.youtube.com/youtubei/v1/";
static NSString * const kVisionAgent = @"Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15";
static NSString * const kTVAgent = @"Mozilla/5.0 (ChromiumStylePlatform) Cobalt/Version";

@implementation VDAPI

#pragma mark Ba client: MWEB (nhẹ, ẩn danh), TVHTML5 (có tài khoản), VISIONOS (trả HLS H.264)

+ (NSDictionary *)contextWith:(NSDictionary *)client {
    NSMutableDictionary *c = [client mutableCopy];
    c[@"hl"] = VDL(@"vi", @"en");       // ngôn ngữ của số lượt xem, ngày đăng và lời báo lỗi
    c[@"gl"] = [[NSLocale currentLocale] objectForKey:NSLocaleCountryCode] ?: @"VN";
    return @{@"client": c};
}

+ (void)call:(NSString *)endpoint client:(NSDictionary *)client params:(NSDictionary *)params headers:(NSDictionary *)headers completion:(VDJSONBlock)completion {
    NSMutableDictionary *body = [params mutableCopy];
    body[@"context"] = [self contextWith:client];
    NSString *url = [NSString stringWithFormat:@"%@%@?prettyPrint=false", kBase, endpoint];
    [VDNet postJSON:body to:url headers:headers completion:^(id json, NSInteger status, NSError *error) {
        if (!error && status >= 400)
            error = VDError(status, [VDParser valueIn:json path:@"error.message"] ?: [NSString stringWithFormat:VDL(@"YouTube báo lỗi HTTP %d.", @"YouTube returned HTTP error %d."), (int)status]);
        completion(json, status, error);
    }];
}

+ (void)deliver:(id)json error:(NSError *)error to:(VDListBlock)completion {
    if (error) { completion(nil, nil, error); return; }
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        NSArray *videos = [VDParser videosFrom:json];
        NSString *next = [VDParser continuationFrom:json];
        dispatch_async(dispatch_get_main_queue(), ^{ completion(videos, next, nil); });
    });
}

+ (NSDictionary *)mweb { return @{@"clientName": @"MWEB", @"clientVersion": @"2.20260205.04.01"}; }

+ (void)search:(NSString *)query next:(NSString *)next completion:(VDListBlock)completion {
    [self call:@"search" client:[self mweb] params:(next ? @{@"continuation": next} : @{@"query": query}) headers:nil
    completion:^(id json, NSInteger status, NSError *error) { [self deliver:json error:error to:completion]; }];
}

+ (void)hints:(NSString *)text completion:(void (^)(NSArray *))completion {
    NSString *q = CFBridgingRelease(CFURLCreateStringByAddingPercentEscapes(NULL, (__bridge CFStringRef)text, NULL,
                                                                            CFSTR("!*'();:@&=+$,/?%#[]"), kCFStringEncodingUTF8));
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:[@"https://suggestqueries.google.com/complete/search"
        "?client=firefox&ds=yt&gl=VN&ie=utf-8&oe=utf-8" stringByAppendingFormat:@"&hl=%@&q=%@", VDL(@"vi", @"en"), q ?: @""]]
        cachePolicy:NSURLRequestUseProtocolCachePolicy timeoutInterval:8];
    r.HTTPShouldHandleCookies = NO;
    [VDNet send:r completion:^(NSData *data, NSInteger status, NSError *error) {
        // Dạng ["chữ đã gõ", ["gợi ý 1", "gợi ý 2", ...], ...]
        id json = data && status == 200 ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
        id list = [json isKindOfClass:[NSArray class]] && [json count] > 1 ? json[1] : nil;
        if (![list isKindOfClass:[NSArray class]]) { completion(nil); return; }
        completion([list filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(id s, NSDictionary *b) {
            return [s isKindOfClass:[NSString class]] && [s length];
        }]]);
    }];
}

+ (void)related:(NSString *)videoId completion:(VDListBlock)completion {
    [self call:@"next" client:[self mweb] params:@{@"videoId": videoId} headers:nil
    completion:^(id json, NSInteger status, NSError *error) { [self deliver:json error:error to:completion]; }];
}

+ (void)personal:(NSString *)browseId next:(NSString *)next completion:(VDListBlock)completion {
    [self personal:browseId next:next retry:YES completion:completion];
}

+ (void)personal:(NSString *)browseId next:(NSString *)next retry:(BOOL)retry completion:(VDListBlock)completion {
    [[VDAuth shared] accessToken:^(NSString *token, NSError *error) {
        if (!token) { completion(nil, nil, error); return; }
        NSDictionary *client = @{@"clientName": @"TVHTML5", @"clientVersion": @"7.20261220.19.00"};
        NSDictionary *headers = @{@"Authorization": [@"Bearer " stringByAppendingString:token], @"User-Agent": kTVAgent};
        [self call:@"browse" client:client params:(next ? @{@"continuation": next} : @{@"browseId": browseId}) headers:headers
        completion:^(id json, NSInteger status, NSError *error) {
            if (status == 401 && retry) {
                [[VDAuth shared] expireAccessToken];
                [self personal:browseId next:next retry:NO completion:completion];
                return;
            }
            if (status == 401) error = VDError(401, VDL(@"YouTube từ chối phiên đăng nhập. Hãy đăng xuất rồi đăng nhập lại.", @"YouTube rejected this session. Please sign out and sign in again."));
            [self deliver:json error:error to:completion];
        }];
    }];
}

#pragma mark Phát

+ (NSMutableDictionary *)known {
    static NSMutableDictionary *d;
    if (!d) d = [NSMutableDictionary dictionary];
    return d;
}

+ (void)forget:(NSString *)videoId { if (videoId) [[self known] removeObjectForKey:videoId]; }

+ (BOOL)prepare:(VDStream *)s {
    s.playlist = [VDPlaylist rewrite:s.master maxHeight:[VDSettings maxHeight] maxFastHeight:([VDSettings fastChip] ? 720 : 0)];
    return s.playlist != nil;
}

// Địa chỉ luồng có dạng .../expire/1798813491/...; bỏ sớm một giờ để không hết hạn giữa chừng.
+ (void)remember:(VDStream *)s from:(NSString *)manifest videoId:(NSString *)videoId {
    NSRange r = [manifest rangeOfString:@"/expire/"];
    if (r.location == NSNotFound) return;
    s.expires = [[manifest substringFromIndex:NSMaxRange(r)] doubleValue] - 3600;
    NSMutableDictionary *known = [self known];
    if ([known count] >= 30) [known removeAllObjects];
    known[videoId] = s;
}
#ifdef VD_TEST
int VDStreamCalls;
#endif

+ (void)stream:(NSString *)videoId completion:(void (^)(VDStream *, NSError *))completion {
    // Mỗi lần mở app dùng đúng một mã khách. Bị YouTube từ chối thì báo cho người dùng, không đổi mã để thử tiếp.
    static NSString *visitor;
    VDStream *old = [self known][videoId];
    if (old && old.expires > [[NSDate date] timeIntervalSince1970] && [self prepare:old]) {
        dispatch_async(dispatch_get_main_queue(), ^{ completion(old, nil); });
        return;
    }
#ifdef VD_TEST
    VDStreamCalls++;
    if (access("/tmp/vd-robot", F_OK) == 0) {
        dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, VDError(VDErrorRobot, @"YouTube đang hỏi:\n“Đăng nhập để xác nhận bạn không phải là robot”")); });
        return;
    }
#endif
    NSMutableDictionary *client = [@{@"clientName": @"VISIONOS", @"clientVersion": @"1.02", @"osName": @"visionOS",
                                     @"osVersion": @"26.5.23O471", @"userAgent": kVisionAgent} mutableCopy];
    if (visitor) client[@"visitorData"] = visitor;
    [self call:@"player" client:client params:@{@"videoId": videoId, @"contentCheckOk": @YES, @"racyCheckOk": @YES}
       headers:@{@"User-Agent": kVisionAgent} completion:^(id json, NSInteger status, NSError *error) {
        if (error) { completion(nil, error); return; }
        NSString *manifest = [VDParser valueIn:json path:@"streamingData.hlsManifestUrl"];
        // Giữ mã khách ngay từ câu trả lời đầu tiên, kể cả khi đã có luồng, để video sau khỏi phải hỏi hai lần.
        NSString *fresh = [VDParser valueIn:json path:@"responseContext.visitorData"];
        BOOL first = !visitor && fresh;
        if (first) visitor = [fresh copy];
        if (!manifest) {
            // Lần gọi đầu chưa có mã khách nên YouTube chỉ cấp mã; gọi lại kèm mã đó.
            if (first) {
                [self stream:videoId completion:completion];
                return;
            }
            NSString *why = [VDParser valueIn:json path:@"playabilityStatus.reason"];
            BOOL login = [[VDParser valueIn:json path:@"playabilityStatus.status"] isEqual:@"LOGIN_REQUIRED"];
            if (login && why && [why rangeOfString:@"bot" options:NSCaseInsensitiveSearch].location != NSNotFound) {
                completion(nil, VDError(VDErrorRobot, [NSString stringWithFormat:VDL(@"YouTube đang hỏi:\n“%@”", @"YouTube is asking:\n“%@”"), why]));
                return;
            }
            if (login)
                why = [NSString stringWithFormat:VDL(
                       @"YouTube không cho xem ẩn danh video này:\n“%@”\n\nViDi luôn phát ẩn danh, kể cả khi đã đăng nhập. Hãy xem video này trong app hoặc trang YouTube.",
                       @"YouTube does not allow this video anonymously:\n“%@”\n\nViDi always plays anonymously, even when you are signed in. Watch this one in the YouTube app or site."), why ?: VDL(@"Cần đăng nhập", @"Sign-in required")];
            if ([[VDParser valueIn:json path:@"playabilityStatus.status"] isEqual:@"UNPLAYABLE"]) {
                completion(nil, VDError(VDErrorNoStream, [NSString stringWithFormat:VDL(
                    @"YouTube không cấp luồng phát của video này cho ViDi:\n“%@”\n\nThường gặp ở video dành cho trẻ em: chỉ xem được trong app và trang web YouTube.",
                    @"YouTube does not give ViDi a stream for this video:\n“%@”\n\nCommon with videos made for kids: they only play in the YouTube app and site."), why ?: VDL(@"Không phát được", @"Playback failed")]));
                return;
            }
            completion(nil, VDError(10, why ?: VDL(@"Video này không có luồng mà máy cũ phát được.", @"This video has no stream that older devices can play.")));
            return;
        }
        VDStream *s = [[VDStream alloc] init];
        s.title = [VDParser valueIn:json path:@"videoDetails.title"];
        s.author = [VDParser valueIn:json path:@"videoDetails.author"];
        s.details = [VDParser valueIn:json path:@"videoDetails.shortDescription"];
        s.views = [[VDParser valueIn:json path:@"videoDetails.viewCount"] longLongValue];
        [VDNet get:manifest userAgent:nil completion:^(NSData *data, NSInteger status, NSError *error) {
            s.master = data && status < 400 ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : nil;
            if (s.master && [self prepare:s]) {
                [self remember:s from:manifest videoId:videoId];
                completion(s, nil);
            }
            else completion(nil, error ?: VDError(11, VDL(@"Không đọc được danh sách phát của video.", @"Could not read this video's playlist.")));
        }];
    }];
}
@end
