#import "VDAPI.h"
#import "VDNet.h"
#import "VDAuth.h"
#import "VDParser.h"
#import "VDPlaylist.h"
#import "VDSettings.h"
#import <CommonCrypto/CommonDigest.h>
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
    [self search:query filter:nil kind:VDKindVideo next:next completion:completion];
}

// Như deliver:, nhưng chọn được loại mục.
+ (void)deliver:(id)json kind:(NSInteger)kind error:(NSError *)error to:(VDListBlock)completion {
    if (error) { completion(nil, nil, error); return; }
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        NSArray *items = [[VDParser itemsFrom:json] filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(VDVideo *v, NSDictionary *b) {
            return kind < 0 ? v.kind != VDKindShort : (NSInteger)v.kind == kind;
        }]];
        NSString *next = [VDParser continuationFrom:json];
        dispatch_async(dispatch_get_main_queue(), ^{ completion(items, next, nil); });
    });
}

+ (void)search:(NSString *)query filter:(NSString *)filter kind:(NSInteger)kind next:(NSString *)next completion:(VDListBlock)completion {
    NSDictionary *params = next ? @{@"continuation": next} : filter ? @{@"query": query, @"params": filter} : @{@"query": query};
    [self call:@"search" client:[self mweb] params:params headers:nil
    completion:^(id json, NSInteger status, NSError *error) { [self deliver:json kind:kind error:error to:completion]; }];
}

+ (void)channel:(NSString *)channelId params:(NSString *)params next:(NSString *)next completion:(VDListBlock)completion {
    [self call:@"browse" client:[self mweb] params:(next ? @{@"continuation": next} : @{@"browseId": channelId, @"params": params}) headers:nil
    completion:^(id json, NSInteger status, NSError *error) {
        // Mỗi tab chỉ có một loại; lấy đúng loại để ô quảng bá xen giữa không lẫn vào.
        NSInteger kind = [params hasPrefix:@"EgZzaG9ydH"] ? VDKindShort : [params hasPrefix:@"EglwbGF5bGlzdH"] ? VDKindPlaylist : VDKindVideo;
        [self deliver:json kind:kind error:error to:^(NSArray *videos, NSString *token, NSError *e) {
            for (VDVideo *v in videos) if (!v.channelId) v.channelId = channelId;
            completion(videos, token, e);
        }];
    }];
}

+ (void)channel:(NSString *)channelId info:(void (^)(VDVideo *, NSArray *, NSError *))completion {
    [self call:@"browse" client:[self mweb] params:@{@"browseId": channelId} headers:nil completion:^(id json, NSInteger status, NSError *error) {
        VDVideo *c = [VDParser channelFrom:json];
        c.videoId = c.channelId = channelId;
        completion(c, [VDParser tabsFrom:json], error);
    }];
}

+ (void)playlist:(NSString *)listId next:(NSString *)next completion:(VDListBlock)completion {
    NSString *browseId = [listId hasPrefix:@"VL"] ? listId : [@"VL" stringByAppendingString:listId];
    [self call:@"browse" client:[self mweb] params:(next ? @{@"continuation": next} : @{@"browseId": browseId}) headers:nil
    completion:^(id json, NSInteger status, NSError *error) { [self deliver:json kind:VDKindVideo error:error to:completion]; }];
}

// Mỗi kênh một trang 15 video gần nhất kèm ngày giờ chính xác, nên trộn và xếp được theo thời gian.
+ (void)latestOf:(NSArray *)channels completion:(VDListBlock)completion {
    NSMutableArray *all = [NSMutableArray array];
    __block NSUInteger left = [channels count];
    __block NSError *failed = nil;
    if (!left) { completion(@[], nil, nil); return; }
    for (VDVideo *c in channels) {
        [VDNet get:[@"https://www.youtube.com/feeds/videos.xml?channel_id=" stringByAppendingString:c.videoId] userAgent:nil
        completion:^(NSData *data, NSInteger status, NSError *error) {
            if (data && status == 200) {
                for (VDVideo *v in [VDFeed videosFrom:data]) { v.channelId = c.videoId; v.avatar = c.avatar; [all addObject:v]; }
            } else failed = error ?: VDError(status, [NSString stringWithFormat:VDL(@"YouTube báo lỗi HTTP %d.", @"YouTube returned HTTP error %d."), (int)status]);
            if (--left) return;
            [all sortUsingDescriptors:@[[NSSortDescriptor sortDescriptorWithKey:@"meta" ascending:NO]]];    // lúc này meta là ngày dạng ISO
            NSArray *first = [all count] > 120 ? [all subarrayWithRange:NSMakeRange(0, 120)] : all;
            for (VDVideo *v in first) v.meta = [self ago:v.meta];
            completion(first, nil, [all count] ? nil : failed);
        }];
    }
}

// "2026-10-24T15:00:07+00:00" → "2 ngày trước"
+ (NSString *)ago:(NSString *)iso {
    if ([iso length] < 19) return nil;
    NSDateFormatter *f = [[NSDateFormatter alloc] init];
    f.locale = [[NSLocale alloc] initWithLocaleIdentifier:@"en_US_POSIX"];
    f.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
    f.dateFormat = @"yyyy-MM-dd'T'HH:mm:ss";
    NSTimeInterval s = -[[f dateFromString:[iso substringToIndex:19]] timeIntervalSinceNow];
    NSArray *units = @[@[@31536000, @"năm", @"year"], @[@2592000, @"tháng", @"month"], @[@604800, @"tuần", @"week"],
                       @[@86400, @"ngày", @"day"], @[@3600, @"giờ", @"hour"], @[@60, @"phút", @"minute"]];
    for (NSArray *u in units) {
        int n = (int)(s / [u[0] doubleValue]);
        if (n > 0) return [VDSettings english] ? [NSString stringWithFormat:@"%d %@%@ ago", n, u[2], n > 1 ? @"s" : @""] : [NSString stringWithFormat:@"%d %@ trước", n, u[1]];
    }
    return VDL(@"vừa xong", @"just now");
}

+ (void)comments:(NSString *)token completion:(void (^)(NSArray *, NSString *, NSError *))completion {
    [self call:@"next" client:[self mweb] params:@{@"continuation": token} headers:nil completion:^(id json, NSInteger status, NSError *error) {
        if (error) { completion(nil, nil, error); return; }
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            NSArray *list = [VDParser commentsFrom:json];
            // Token của từng chuỗi phản hồi nằm trong commentThreadRenderer; token cả trang nằm ở mục cuối.
            NSString *next = [VDParser pageTokenFrom:json];
            dispatch_async(dispatch_get_main_queue(), ^{ completion(list, next, nil); });
        });
    }];
}

+ (void)captions:(NSDictionary *)track completion:(void (^)(NSArray *))completion {
    [VDNet get:[track[@"url"] stringByAppendingString:@"&fmt=json3"] userAgent:nil completion:^(NSData *data, NSInteger status, NSError *error) {
        id json = data && status < 400 ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
        completion(json ? [VDParser captionsFrom:json] : nil);
    }];
}

// Chỉ gửi 4 ký tự đầu của mã băm, nên máy chủ SponsorBlock không biết chính xác đang xem video nào.
+ (void)sponsorParts:(NSString *)videoId completion:(void (^)(NSArray *))completion {
    NSData *d = [videoId dataUsingEncoding:NSUTF8StringEncoding];
    unsigned char hash[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256([d bytes], (CC_LONG)[d length], hash);
    NSString *cats = [VDSettings skipAds] > 1 ? @"%5B%22sponsor%22%2C%22selfpromo%22%2C%22interaction%22%2C%22intro%22%2C%22outro%22%5D" : @"%5B%22sponsor%22%5D";
    NSString *url = [NSString stringWithFormat:@"https://sponsor.ajay.app/api/skipSegments/%02x%02x?categories=%@", hash[0], hash[1], cats];
    [VDNet get:url userAgent:@"ViDi" completion:^(NSData *data, NSInteger status, NSError *error) {
        id json = data && status == 200 ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
        NSMutableArray *out = [NSMutableArray array];
        for (id v in [json isKindOfClass:[NSArray class]] ? json : nil) {
            if (![[VDParser valueIn:v path:@"videoID"] isEqual:videoId]) continue;
            id segments = [VDParser valueIn:v path:@"segments"];
            for (id s in [segments isKindOfClass:[NSArray class]] ? segments : nil) {
                id pair = [VDParser valueIn:s path:@"segment"], action = [VDParser valueIn:s path:@"actionType"];
                if ([pair isKindOfClass:[NSArray class]] && [pair count] == 2 && (!action || [action isEqual:@"skip"])) [out addObject:pair];
            }
        }
        completion(out);
    }];
}

+ (void)dislikes:(NSString *)videoId completion:(void (^)(NSNumber *))completion {
    [VDNet get:[@"https://returnyoutubedislikeapi.com/votes?videoId=" stringByAppendingString:videoId] userAgent:@"ViDi"
    completion:^(NSData *data, NSInteger status, NSError *error) {
        id json = data && status == 200 ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
        id n = [VDParser valueIn:json path:@"dislikes"];
        completion([n isKindOfClass:[NSNumber class]] ? n : nil);
    }];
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

+ (void)details:(NSString *)videoId completion:(void (^)(NSArray *, VDDetails *, NSError *))completion {
    [self call:@"next" client:[self mweb] params:@{@"videoId": videoId} headers:nil completion:^(id json, NSInteger status, NSError *error) {
        if (error) { completion(nil, nil, error); return; }
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            NSArray *videos = [VDParser videosFrom:json];
            VDDetails *d = [VDParser detailsFrom:json];
            dispatch_async(dispatch_get_main_queue(), ^{ completion(videos, d, nil); });
        });
    }];
}

+ (void)personal:(NSString *)browseId next:(NSString *)next completion:(VDListBlock)completion {
    [self personal:browseId kind:VDKindVideo next:next retry:YES completion:completion];
}

+ (void)personal:(NSString *)browseId kind:(NSInteger)kind next:(NSString *)next completion:(VDListBlock)completion {
    [self personal:browseId kind:kind next:next retry:YES completion:completion];
}

+ (void)personal:(NSString *)browseId kind:(NSInteger)kind next:(NSString *)next retry:(BOOL)retry completion:(VDListBlock)completion {
    [[VDAuth shared] accessToken:^(NSString *token, NSError *error) {
        if (!token) { completion(nil, nil, error); return; }
        NSDictionary *client = @{@"clientName": @"TVHTML5", @"clientVersion": @"7.20261220.19.00"};
        NSDictionary *headers = @{@"Authorization": [@"Bearer " stringByAppendingString:token], @"User-Agent": kTVAgent};
        [self call:@"browse" client:client params:(next ? @{@"continuation": next} : @{@"browseId": browseId}) headers:headers
        completion:^(id json, NSInteger status, NSError *error) {
            if (status == 401 && retry) {
                [[VDAuth shared] expireAccessToken];
                [self personal:browseId kind:kind next:next retry:NO completion:completion];
                return;
            }
#ifdef VD_TEST
            if (json) [[NSJSONSerialization dataWithJSONObject:json options:0 error:NULL] writeToFile:[NSString stringWithFormat:@"/tmp/vd-raw-%@%@.json", browseId, next ? @"-2" : @""] atomically:YES];
#endif
            if (status == 401) error = VDError(401, VDL(@"YouTube từ chối phiên đăng nhập. Hãy đăng xuất rồi đăng nhập lại.", @"YouTube rejected this session. Please sign out and sign in again."));
            [self deliver:json kind:kind error:error to:completion];
        }];
    }];
}

#pragma mark Phát

+ (NSMutableDictionary *)known {
    static NSMutableDictionary *d;
    if (!d) d = [NSMutableDictionary dictionary];
    return d;
}

+ (BOOL)hasStream:(NSString *)videoId {
    VDStream *s = videoId ? [self known][videoId] : nil;
    return s && s.expires > [[NSDate date] timeIntervalSince1970];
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
    // /tmp/vd-sample.m3u8: luồng mẫu, để thử trình phát mà không hỏi YouTube.
    NSString *sample = [NSString stringWithContentsOfFile:@"/tmp/vd-sample.m3u8" encoding:NSUTF8StringEncoding error:NULL];
    if (sample) {
        VDStream *s = [[VDStream alloc] init];
        s.master = sample;
        s.title = [@"Mẫu " stringByAppendingString:videoId];
        s.author = @"Apple";
        s.channelId = @"UCsXVk37bltHxD1rDPwtNM8Q";
        s.views = 1234567;
        s.captions = @[@{@"name": @"Tiếng Anh (tự động)", @"code": @"en", @"url": @"file:///tmp/vd-cap.json#", @"auto": @YES},
                       @{@"name": @"Tiếng Anh", @"code": @"en", @"url": @"file:///tmp/vd-cap.json#", @"auto": @NO}];
        BOOL ok = [self prepare:s];
        dispatch_async(dispatch_get_main_queue(), ^{ completion(ok ? s : nil, ok ? nil : VDError(1, @"mau hong")); });
        return;
    }
    if (access("/tmp/vd-kids", F_OK) == 0) {
        dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, VDError(VDErrorNoStream, @"thu khong co luong")); });
        return;
    }
    if (access("/tmp/vd-net", F_OK) == 0) {
        dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, [NSError errorWithDomain:NSURLErrorDomain code:-1009 userInfo:nil]); });
        return;
    }
    if (access("/tmp/vd-robot", F_OK) == 0) {
        dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, VDError(VDErrorRobot, @"thu robot")); });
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
                completion(nil, VDError(VDErrorRobot, why));
                return;
            }
            if (login)
                why = [NSString stringWithFormat:VDL(
                       @"YouTube không cho xem ẩn danh video này:\n“%@”\n\nViDi luôn phát ẩn danh, kể cả khi đã đăng nhập. Hãy xem video này trong app hoặc trang YouTube.",
                       @"YouTube does not allow this video anonymously:\n“%@”\n\nViDi always plays anonymously, even when you are signed in. Watch this one in the YouTube app or site."), why ?: VDL(@"Cần đăng nhập", @"Sign-in required")];
            if ([[VDParser valueIn:json path:@"playabilityStatus.status"] isEqual:@"UNPLAYABLE"]) {
                completion(nil, VDError(VDErrorNoStream, [NSString stringWithFormat:VDL(
                    @"YouTube không cấp luồng phát của video này cho ViDi:\n“%@”\n\nThường gặp ở video dành cho trẻ em.",
                    @"YouTube does not give ViDi a stream for this video:\n“%@”\n\nCommon with videos made for kids."), why ?: VDL(@"Không phát được", @"Playback failed")]));
                return;
            }
            completion(nil, VDError(10, why ?: VDL(@"Video này không có luồng mà máy cũ phát được.", @"This video has no stream that older devices can play.")));
            return;
        }
        VDStream *s = [[VDStream alloc] init];
        s.title = [VDParser valueIn:json path:@"videoDetails.title"];
        s.author = [VDParser valueIn:json path:@"videoDetails.author"];
        s.details = [VDParser valueIn:json path:@"videoDetails.shortDescription"];
        s.channelId = [VDParser valueIn:json path:@"videoDetails.channelId"];
        s.live = [[VDParser valueIn:json path:@"videoDetails.isLive"] boolValue];
        NSMutableArray *captions = [NSMutableArray array];
        id tracks = [VDParser valueIn:json path:@"captions.playerCaptionsTracklistRenderer.captionTracks"];
        for (id t in [tracks isKindOfClass:[NSArray class]] ? tracks : nil) {
            NSString *name = [VDParser textFrom:[VDParser valueIn:t path:@"name"]], *code = [VDParser valueIn:t path:@"languageCode"], *url = [VDParser valueIn:t path:@"baseUrl"];
            if (name && code && url) [captions addObject:@{@"name": name, @"code": code, @"url": url, @"auto": @([[VDParser valueIn:t path:@"kind"] isEqual:@"asr"])}];
        }
        s.captions = captions;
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
