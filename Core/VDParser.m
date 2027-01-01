#import "VDParser.h"

@implementation VDVideo
@synthesize videoId = _videoId, title = _title, channel = _channel, meta = _meta, duration = _duration, avatar = _avatar;
@end

static BOOL IsDict(id o)  { return [o isKindOfClass:[NSDictionary class]]; }
static BOOL IsArray(id o) { return [o isKindOfClass:[NSArray class]]; }

// Nhánh không chứa danh sách chính (bình luận, menu...).
static BOOL SkipKey(NSString *key) {
    return [key isEqualToString:@"engagementPanels"] || [key isEqualToString:@"menu"] ||
           [key isEqualToString:@"frameworkUpdates"] || [key isEqualToString:@"responseContext"];
}

static id FindFirst(id node, NSString *key) {
    if (IsDict(node)) {
        id hit = [node objectForKey:key];
        if (hit) return hit;
        for (NSString *k in node) {
            id r = FindFirst([node objectForKey:k], key);
            if (r) return r;
        }
    } else if (IsArray(node)) {
        for (id child in node) {
            id r = FindFirst(child, key);
            if (r) return r;
        }
    }
    return nil;
}

static void AddPart(NSMutableArray *parts, NSString *text) {
    NSString *t = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([t length] && ![t isEqualToString:@"•"] && ![t isEqualToString:@"·"]) [parts addObject:t];
}

@implementation VDParser

+ (id)valueIn:(id)json path:(NSString *)path {
    id node = json;
    for (NSString *step in [path componentsSeparatedByString:@"."]) {
        if (IsDict(node)) {
            node = [node objectForKey:step];
        } else if (IsArray(node)) {
            NSInteger i = [step integerValue];
            node = (i >= 0 && i < (NSInteger)[node count]) ? [node objectAtIndex:i] : nil;
        } else {
            return nil;
        }
    }
    return node == [NSNull null] ? nil : node;
}

+ (NSString *)textFrom:(id)node {
    if ([node isKindOfClass:[NSString class]]) return node;
    if (!IsDict(node)) return nil;
    id s = [node objectForKey:@"simpleText"];
    if (!s) s = [node objectForKey:@"content"];
    if ([s isKindOfClass:[NSString class]]) return s;
    id runs = [node objectForKey:@"runs"];
    if (!IsArray(runs)) return nil;
    NSMutableString *out = [NSMutableString string];
    for (id run in runs) {
        id t = IsDict(run) ? [run objectForKey:@"text"] : nil;
        if ([t isKindOfClass:[NSString class]]) [out appendString:t];
    }
    return out;
}

static NSString *ImageURL(id list) {
    id url = [VDParser valueIn:list path:@"0.url"];
    if (![url isKindOfClass:[NSString class]]) return nil;
    return [url hasPrefix:@"//"] ? [@"https:" stringByAppendingString:url] : url;
}

// MWEB, WEB, ANDROID
+ (VDVideo *)videoFromClassic:(NSDictionary *)r {
    VDVideo *v = [[VDVideo alloc] init];
    v.videoId = [r objectForKey:@"videoId"];
    v.title = [self textFrom:[r objectForKey:@"headline"]];
    if (!v.title) v.title = [self textFrom:[r objectForKey:@"title"]];
    v.channel = [self textFrom:[r objectForKey:@"shortBylineText"]];
    if (!v.channel) v.channel = [self textFrom:[r objectForKey:@"longBylineText"]];
    v.duration = [self textFrom:[r objectForKey:@"lengthText"]];
    v.avatar = ImageURL(FindFirst([r objectForKey:@"channelThumbnail"], @"thumbnails"));
    NSMutableArray *parts = [NSMutableArray array];
    NSString *views = [self textFrom:[r objectForKey:@"shortViewCountText"]];
    AddPart(parts, views ? views : [self textFrom:[r objectForKey:@"viewCountText"]]);
    AddPart(parts, [self textFrom:[r objectForKey:@"publishedTimeText"]]);
    v.meta = [parts componentsJoinedByString:@" · "];
    return v;
}

// TV, kiểu cũ
+ (VDVideo *)videoFromTile:(NSDictionary *)r {
    NSString *type = [r objectForKey:@"contentType"];
    if (type && ![type isEqualToString:@"TILE_CONTENT_TYPE_VIDEO"]) return nil;
    VDVideo *v = [[VDVideo alloc] init];
    v.videoId = [self valueIn:r path:@"onSelectCommand.watchEndpoint.videoId"];
    if (!v.videoId) v.videoId = [r objectForKey:@"contentId"];
    v.title = [self textFrom:[self valueIn:r path:@"metadata.tileMetadataRenderer.title"]];
    NSMutableArray *parts = [NSMutableArray array];
    id lines = [self valueIn:r path:@"metadata.tileMetadataRenderer.lines"];
    if (IsArray(lines)) {
        for (id line in lines) {
            id items = [self valueIn:line path:@"lineRenderer.items"];
            if (!IsArray(items)) continue;
            for (id item in items)
                AddPart(parts, [self textFrom:[self valueIn:item path:@"lineItemRenderer.text"]]);
        }
    }
    if ([parts count]) {
        v.channel = [parts objectAtIndex:0];
        [parts removeObjectAtIndex:0];
    }
    v.meta = [parts componentsJoinedByString:@" · "];
    v.duration = [self textFrom:[FindFirst([r objectForKey:@"header"], @"thumbnailOverlayTimeStatusRenderer")
                                 objectForKey:@"text"]];
    return v;
}

// TV và WEB, kiểu mới
+ (VDVideo *)videoFromLockup:(NSDictionary *)r {
    if (![[r objectForKey:@"contentType"] isEqual:@"LOCKUP_CONTENT_TYPE_VIDEO"]) return nil;
    VDVideo *v = [[VDVideo alloc] init];
    v.videoId = [r objectForKey:@"contentId"];
    v.title = [self textFrom:[self valueIn:r path:@"metadata.lockupMetadataViewModel.title"]];
    v.avatar = ImageURL(FindFirst([self valueIn:r path:@"metadata.lockupMetadataViewModel.image"], @"sources"));
    NSMutableArray *parts = [NSMutableArray array];
    id rows = [self valueIn:r path:@"metadata.lockupMetadataViewModel.metadata.contentMetadataViewModel.metadataRows"];
    if (IsArray(rows)) {
        for (id row in rows) {
            id cells = [self valueIn:row path:@"metadataParts"];
            if (!IsArray(cells)) continue;
            for (id cell in cells) {
                NSString *label = [self valueIn:cell path:@"accessibilityLabel"];
                // Tên kênh luôn đứng đầu và lấy đúng chữ hiển thị.
                if (![label isKindOfClass:[NSString class]] || ![parts count])
                    label = [self textFrom:[self valueIn:cell path:@"text"]];
                AddPart(parts, label);
            }
        }
    }
    if ([parts count]) {
        v.channel = [parts objectAtIndex:0];
        [parts removeObjectAtIndex:0];
    }
    v.meta = [parts componentsJoinedByString:@" · "];
    v.duration = [self textFrom:[FindFirst([r objectForKey:@"contentImage"], @"thumbnailBadgeViewModel")
                                 objectForKey:@"text"]];
    return v;
}

+ (void)collect:(id)node into:(NSMutableArray *)out seen:(NSMutableSet *)seen {
    if (IsArray(node)) {
        for (id child in node) [self collect:child into:out seen:seen];
        return;
    }
    if (!IsDict(node)) return;
    for (NSString *key in node) {
        if (SkipKey(key)) continue;
        id child = [node objectForKey:key];
        VDVideo *v = nil;
        BOOL isCell = YES;
        if (!IsDict(child)) {
            isCell = NO;
        } else if ([key isEqualToString:@"videoWithContextRenderer"] || [key isEqualToString:@"compactVideoRenderer"] ||
                   [key isEqualToString:@"videoRenderer"] || [key isEqualToString:@"gridVideoRenderer"]) {
            v = [self videoFromClassic:child];
        } else if ([key isEqualToString:@"tileRenderer"]) {
            v = [self videoFromTile:child];
        } else if ([key isEqualToString:@"lockupViewModel"]) {
            v = [self videoFromLockup:child];
        } else {
            isCell = NO;
        }
        if (!isCell) {
            [self collect:child into:out seen:seen];
        } else if ([v.videoId isKindOfClass:[NSString class]] && [v.videoId length] == 11 &&
                   [v.title length] && ![seen containsObject:v.videoId]) {
            [seen addObject:v.videoId];
            [out addObject:v];
        }
    }
}

+ (NSArray *)videosFrom:(id)json {
    NSMutableArray *out = [NSMutableArray array];
    [self collect:json into:out seen:[NSMutableSet set]];
    return out;
}

// Token của cả trang, bỏ qua token của từng hàng ngang.
+ (NSString *)continuationFrom:(id)node {
    if (IsArray(node)) {
        for (id child in node) {
            NSString *t = [self continuationFrom:child];
            if (t) return t;
        }
        return nil;
    }
    if (!IsDict(node)) return nil;
    NSString *token = [self valueIn:node path:@"continuationItemRenderer.continuationEndpoint.continuationCommand.token"];
    if (!token) token = [self valueIn:node path:@"continuations.0.nextContinuationData.continuation"];
    if ([token isKindOfClass:[NSString class]]) return token;
    for (NSString *key in node) {
        if (SkipKey(key) || [key isEqualToString:@"horizontalListRenderer"]) continue;
        NSString *t = [self continuationFrom:[node objectForKey:key]];
        if (t) return t;
    }
    return nil;
}

+ (NSArray *)matches:(NSString *)pattern in:(NSString *)text {
    NSMutableArray *out = [NSMutableArray array];
    if (!text) return out;
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:pattern options:0 error:NULL];
    for (NSTextCheckingResult *m in [re matchesInString:text options:0 range:NSMakeRange(0, [text length])]) {
        NSMutableArray *groups = [NSMutableArray array];
        for (NSUInteger i = 1; i < [m numberOfRanges]; i++)
            [groups addObject:[text substringWithRange:[m rangeAtIndex:i]]];
        [out addObject:groups];
    }
    return out;
}

+ (NSArray *)tvClientsFromScript:(NSString *)script {
    return [self matches:@"clientId:\"([^\"]+)\",[^{}:\"]{1,40}:\"([^\"]+)\"" in:script];
}

+ (NSString *)baseScriptPathFromTVPage:(NSString *)html {
    NSArray *m = [self matches:@"id=\"base-js\"[^>]*src=\"([^\"]+)\"" in:html];
    return [m count] ? [[m objectAtIndex:0] objectAtIndex:0] : nil;
}
@end
