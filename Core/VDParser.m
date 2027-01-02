#import "VDParser.h"

@implementation VDVideo
@synthesize videoId = _videoId, title = _title, channel = _channel, meta = _meta, duration = _duration, avatar = _avatar;
@synthesize kind = _kind, channelId = _channelId, image = _image;
@end
@implementation VDDetails
@synthesize chapters = _chapters, likes = _likes, comments = _comments, avatar = _avatar, title = _title, channel = _channel, channelId = _channelId;
@end
@implementation VDComment
@synthesize author = _author, text = _text, info = _info, avatar = _avatar, replies = _replies, repliesText = _repliesText, isReply = _isReply;
@end

static BOOL IsDict(id o)  { return [o isKindOfClass:[NSDictionary class]]; }
static BOOL IsArray(id o) { return [o isKindOfClass:[NSArray class]]; }

// Nhánh không chứa danh sách chính (bình luận, menu...).
static BOOL SkipKey(NSString *key) {
    return [key isEqualToString:@"engagementPanels"] || [key isEqualToString:@"menu"] ||
           [key isEqualToString:@"frameworkUpdates"] || [key isEqualToString:@"showEngagementPanelEndpoint"] || [key isEqualToString:@"responseContext"];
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

static NSString *ChannelIdIn(id node) {
    id hit = [VDParser valueIn:FindFirst(node, @"browseEndpoint") path:@"browseId"];
    return [hit isKindOfClass:[NSString class]] && [hit hasPrefix:@"UC"] ? hit : nil;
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
    v.channelId = ChannelIdIn([r objectForKey:@"shortBylineText"]);
    v.duration = [self textFrom:[r objectForKey:@"lengthText"]];
    if (!v.duration)    // trực tiếp: "TRỰC TIẾP"
        v.duration = [self textFrom:[FindFirst([r objectForKey:@"thumbnailOverlays"], @"thumbnailOverlayTimeStatusRenderer") objectForKey:@"text"]];
    v.avatar = ImageURL(FindFirst([r objectForKey:@"channelThumbnail"], @"thumbnails"));
    NSMutableArray *parts = [NSMutableArray array];
    NSString *views = [self textFrom:[r objectForKey:@"shortViewCountText"]];
    AddPart(parts, views ? views : [self textFrom:[r objectForKey:@"viewCountText"]]);
    AddPart(parts, [self textFrom:[r objectForKey:@"publishedTimeText"]]);
    v.meta = [parts componentsJoinedByString:@" · "];
    return v;
}

+ (VDVideo *)channelFromRenderer:(NSDictionary *)r {
    VDVideo *v = [[VDVideo alloc] init];
    v.kind = VDKindChannel;
    v.videoId = v.channelId = [r objectForKey:@"channelId"];
    v.title = [self textFrom:[r objectForKey:@"title"]];
    v.avatar = v.image = ImageURL([self valueIn:r path:@"thumbnail.thumbnails"]);
    NSMutableArray *parts = [NSMutableArray array];
    AddPart(parts, [self textFrom:[r objectForKey:@"subscriberCountText"]]);
    AddPart(parts, [self textFrom:[r objectForKey:@"videoCountText"]]);
    v.meta = [parts componentsJoinedByString:@" · "];
    return v;
}

+ (VDVideo *)playlistFromRenderer:(NSDictionary *)r {
    VDVideo *v = [[VDVideo alloc] init];
    v.kind = VDKindPlaylist;
    v.videoId = [r objectForKey:@"playlistId"];
    v.title = [self textFrom:[r objectForKey:@"title"]];
    v.channel = [self textFrom:[r objectForKey:@"shortBylineText"]];
    v.duration = [self textFrom:[r objectForKey:@"videoCountText"]];
    id images = [self valueIn:r path:@"thumbnail.thumbnails"];
    v.image = ImageURL(IsArray(images) && [images count] > 1 ? [images subarrayWithRange:NSMakeRange(1, 1)] : images);
    return v;
}

+ (VDVideo *)shortFromLockup:(NSDictionary *)r {
    VDVideo *v = [[VDVideo alloc] init];
    v.kind = VDKindShort;
    v.videoId = [FindFirst([r objectForKey:@"onTap"], @"reelWatchEndpoint") objectForKey:@"videoId"];
    v.title = [self textFrom:[self valueIn:r path:@"overlayMetadata.primaryText"]];
    NSString *all = [r objectForKey:@"accessibilityText"];     // "Tên, 1,4 triệu lượt xem – phát video ngắn"
    if (![v.title length] && [all isKindOfClass:[NSString class]]) {
        NSRange cut = [all rangeOfString:@", " options:NSBackwardsSearch];
        v.title = cut.location == NSNotFound ? all : [all substringToIndex:cut.location];
    }
    v.meta = [self textFrom:[self valueIn:r path:@"overlayMetadata.secondaryText"]];
    if (!v.meta) v.meta = [self textFrom:[self valueIn:r path:@"overlayMetadata.secondRow.metadataParts.0.text"]];
    v.duration = @"Shorts";
    return v;
}

// TV, kiểu cũ
+ (VDVideo *)videoFromTile:(NSDictionary *)r {
    NSString *type = [r objectForKey:@"contentType"];
    BOOL channel = [type isEqual:@"TILE_CONTENT_TYPE_CHANNEL"], list = [type isEqual:@"TILE_CONTENT_TYPE_PLAYLIST"];
    if (type && !channel && !list && ![type isEqualToString:@"TILE_CONTENT_TYPE_VIDEO"]) return nil;
    VDVideo *v = [[VDVideo alloc] init];
    v.videoId = [self valueIn:r path:@"onSelectCommand.watchEndpoint.videoId"];
    if (channel || list) {
        v.kind = channel ? VDKindChannel : VDKindPlaylist;
        v.image = ImageURL([self valueIn:r path:@"header.tileHeaderRenderer.thumbnail.thumbnails"]);
    }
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
    if (channel) {
        v.channelId = v.videoId;
        v.avatar = v.image;
    } else if (!list && [parts count]) {      // danh sách phát: dòng đầu là "Riêng tư", không phải tên kênh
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
    BOOL list = [[r objectForKey:@"contentType"] isEqual:@"LOCKUP_CONTENT_TYPE_PLAYLIST"];
    if (!list && ![[r objectForKey:@"contentType"] isEqual:@"LOCKUP_CONTENT_TYPE_VIDEO"]) return nil;
    VDVideo *v = [[VDVideo alloc] init];
    if (list) {
        v.kind = VDKindPlaylist;
        v.image = ImageURL(FindFirst([r objectForKey:@"contentImage"], @"sources"));
    }
    v.channelId = ChannelIdIn([self valueIn:r path:@"metadata.lockupMetadataViewModel"]);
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
        } else if ([key isEqualToString:@"compactChannelRenderer"] || [key isEqualToString:@"channelRenderer"]) {
            v = [self channelFromRenderer:child];
        } else if ([key isEqualToString:@"compactPlaylistRenderer"] || [key isEqualToString:@"playlistRenderer"] || [key isEqualToString:@"gridPlaylistRenderer"]) {
            v = [self playlistFromRenderer:child];
        } else if ([key isEqualToString:@"shortsLockupViewModel"]) {
            v = [self shortFromLockup:child];
        } else {
            isCell = NO;
        }
        if (!isCell) {
            [self collect:child into:out seen:seen];
        } else if ([v.videoId isKindOfClass:[NSString class]] && ([v.videoId length] == 11 || v.kind == VDKindChannel || v.kind == VDKindPlaylist) &&
                   [v.title length] && ![seen containsObject:v.videoId]) {
            [seen addObject:v.videoId];
            [out addObject:v];
        }
    }
}

+ (NSArray *)itemsFrom:(id)json {
    NSMutableArray *out = [NSMutableArray array];
    [self collect:json into:out seen:[NSMutableSet set]];
    return out;
}

+ (NSArray *)videosFrom:(id)json {
    NSMutableArray *out = [NSMutableArray array];
    for (VDVideo *v in [self itemsFrom:json]) if (v.kind == VDKindVideo) [out addObject:v];
    return out;
}

static void FindAll(id node, NSString *key, NSMutableArray *out) {
    if (IsDict(node)) {
        for (NSString *k in node) {
            if ([k isEqualToString:key]) [out addObject:[node objectForKey:k]];
            else FindAll([node objectForKey:k], key, out);
        }
    } else if (IsArray(node)) {
        for (id child in node) FindAll(child, key, out);
    }
}

// "1:02:03" hoặc "2:56"
static NSInteger Seconds(NSString *clock) {
    NSInteger t = 0;
    for (NSString *part in [clock componentsSeparatedByString:@":"]) t = t * 60 + [part integerValue];
    return t;
}

+ (VDDetails *)detailsFrom:(id)json {
    VDDetails *d = [[VDDetails alloc] init];
    d.likes = [self textFrom:[self valueIn:FindFirst(json, @"likeCountIfIndifferent") path:@"likeCount"]];
    id bar = FindFirst(json, @"compactChannelBarViewModel"), about = FindFirst(json, @"videoDescriptionHeaderRenderer");
    d.avatar = ImageURL(FindFirst(bar, @"sources"));
    d.channelId = ChannelIdIn(bar);
    d.title = [self textFrom:[self valueIn:about path:@"title"]];
    d.channel = [self textFrom:[self valueIn:about path:@"channel"]];
    id panels = [self valueIn:json path:@"engagementPanels"];
    NSMutableArray *chapters = [NSMutableArray array];
    for (id panel in IsArray(panels) ? panels : nil) {
        id p = [self valueIn:panel path:@"engagementPanelSectionListRenderer"];
        NSString *name = [self valueIn:p path:@"panelIdentifier"];
        if (![name isKindOfClass:[NSString class]]) continue;
        if ([name isEqualToString:@"engagement-panel-comments-section"]) d.comments = [self continuationFrom:[p objectForKey:@"content"]];
        // Chương do tác giả đặt được ưu tiên hơn chương tự động.
        if ([name rangeOfString:@"macro-markers"].location == NSNotFound) continue;
        if ([chapters count] && [name rangeOfString:@"auto"].location != NSNotFound) continue;
        [chapters removeAllObjects];
        NSMutableArray *marks = [NSMutableArray array];
        FindAll(p, @"macroMarkersListItemRenderer", marks);
        for (id m in marks) {
            NSString *title = [self textFrom:[self valueIn:m path:@"title"]], *time = [self textFrom:[self valueIn:m path:@"timeDescription"]];
            if ([title length] && [time length]) [chapters addObject:[NSArray arrayWithObjects:[NSNumber numberWithInteger:Seconds(time)], title, nil]];
        }
    }
    d.chapters = chapters;
    return d;
}

+ (NSArray *)commentsFrom:(id)json {
    NSMutableArray *out = [NSMutableArray array], *nodes = [NSMutableArray array];
    FindAll(json, @"commentThreadRenderer", nodes);
    BOOL threads = [nodes count] > 0;
    if (!threads) FindAll(json, @"commentRenderer", nodes);
    for (id node in nodes) {
        id r = threads ? [self valueIn:node path:@"comment.commentRenderer"] : node;
        if (!IsDict(r)) continue;
        VDComment *c = [[VDComment alloc] init];
        c.isReply = !threads;
        c.author = [self textFrom:[r objectForKey:@"authorText"]];
        c.text = [self textFrom:[r objectForKey:@"contentText"]];
        c.avatar = ImageURL([self valueIn:r path:@"authorThumbnail.thumbnails"]);
        NSMutableArray *info = [NSMutableArray array];
        AddPart(info, [self textFrom:[r objectForKey:@"publishedTimeText"]]);
        NSString *votes = [self textFrom:[r objectForKey:@"voteCount"]];
        if ([votes length]) AddPart(info, [@"♥ " stringByAppendingString:votes]);
        c.info = [info componentsJoinedByString:@" · "];
        id token = threads ? [FindFirst([node objectForKey:@"replies"], @"continuationCommand") objectForKey:@"token"] : nil;
        if ([token isKindOfClass:[NSString class]]) {
            c.replies = token;
            c.repliesText = [self textFrom:[r objectForKey:@"repliesCount"]];
        }
        if ([c.author length] && [c.text length]) [out addObject:c];
    }
    return out;
}

+ (NSString *)pageTokenFrom:(id)node {
    if (IsArray(node)) {
        for (id child in [node reverseObjectEnumerator]) {
            NSString *t = [self pageTokenFrom:child];
            if (t) return t;
        }
        return nil;
    }
    if (!IsDict(node)) return nil;
    id item = [node objectForKey:@"continuationItemRenderer"];
    if (item) {
        id t = [FindFirst(item, @"continuationCommand") objectForKey:@"token"];
        return [t isKindOfClass:[NSString class]] ? t : nil;
    }
    for (NSString *k in node) {
        // Đầu trang bình luận có menu sắp xếp, cũng mang token nhưng là token của trang đầu.
        if (SkipKey(k) || [k isEqualToString:@"commentThreadRenderer"] || [k isEqualToString:@"commentsHeaderRenderer"]) continue;
        NSString *t = [self pageTokenFrom:[node objectForKey:k]];
        if (t) return t;
    }
    return nil;
}

+ (NSArray *)tabsFrom:(id)json {
    NSMutableArray *nodes = [NSMutableArray array], *out = [NSMutableArray array];
    FindAll([self valueIn:json path:@"contents"], @"tabRenderer", nodes);
    for (id t in nodes) {
        NSString *title = [self textFrom:[self valueIn:t path:@"title"]], *params = [self valueIn:t path:@"endpoint.browseEndpoint.params"];
        if (![title length] || ![params isKindOfClass:[NSString class]]) continue;
        // Phần đầu của params là base64 của "videos", "shorts", "streams", "playlists".
        for (NSString *kind in [NSArray arrayWithObjects:@"EgZ2aWRlb3", @"EgZzaG9ydH", @"EgdzdHJlYW1z", @"EglwbGF5bGlzdH", nil])
            if ([params hasPrefix:kind]) [out addObject:[NSArray arrayWithObjects:title, params, nil]];
    }
    return out;
}

+ (VDVideo *)channelFrom:(id)json {
    id h = [self valueIn:json path:@"header.pageHeaderRenderer"];
    if (!IsDict(h)) return nil;
    VDVideo *v = [[VDVideo alloc] init];
    v.kind = VDKindChannel;
    v.title = [self textFrom:[h objectForKey:@"pageTitle"]];
    v.avatar = v.image = ImageURL(FindFirst(FindFirst(h, @"avatarViewModel"), @"sources"));
    NSMutableArray *parts = [NSMutableArray array];
    id rows = [FindFirst(h, @"contentMetadataViewModel") objectForKey:@"metadataRows"];
    for (id row in IsArray(rows) ? rows : nil) {
        id cells = [self valueIn:row path:@"metadataParts"];
        for (id cell in IsArray(cells) ? cells : nil) AddPart(parts, [self textFrom:[self valueIn:cell path:@"text"]]);
    }
    v.meta = [parts componentsJoinedByString:@" · "];
    return v;
}

+ (NSArray *)captionsFrom:(id)json {
    NSMutableArray *out = [NSMutableArray array];
    id events = [self valueIn:json path:@"events"];
    for (id e in IsArray(events) ? events : nil) {
        id segs = [self valueIn:e path:@"segs"];
        if (!IsArray(segs)) continue;
        NSMutableString *text = [NSMutableString string];
        for (id s in segs) {
            id t = [self valueIn:s path:@"utf8"];
            if ([t isKindOfClass:[NSString class]]) [text appendString:t];
        }
        NSString *clean = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (![clean length]) continue;
        double from = [[self valueIn:e path:@"tStartMs"] doubleValue] / 1000, to = from + [[self valueIn:e path:@"dDurationMs"] doubleValue] / 1000;
        // Phụ đề tự động gối lên nhau; cắt câu trước khi câu sau bắt đầu để mỗi lúc chỉ hiện một câu.
        NSArray *last = [out lastObject];
        if (last && [[last objectAtIndex:1] doubleValue] > from)
            [out replaceObjectAtIndex:[out count] - 1 withObject:[NSArray arrayWithObjects:[last objectAtIndex:0], [NSNumber numberWithDouble:from], [last objectAtIndex:2], nil]];
        [out addObject:[NSArray arrayWithObjects:[NSNumber numberWithDouble:from], [NSNumber numberWithDouble:to], clean, nil]];
    }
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

@implementation VDFeed

+ (NSArray *)videosFrom:(NSData *)xml {
    VDFeed *f = [[VDFeed alloc] init];
    f->_videos = [[NSMutableArray alloc] init];
    NSXMLParser *p = [[NSXMLParser alloc] initWithData:xml];
    [p setDelegate:f];
    [p parse];
    return f->_videos;
}

- (void)parser:(NSXMLParser *)p didStartElement:(NSString *)name namespaceURI:(NSString *)uri qualifiedName:(NSString *)q attributes:(NSDictionary *)a {
    if ([name isEqualToString:@"entry"]) _now = [[VDVideo alloc] init];
    _text = [[NSMutableString alloc] init];
}

- (void)parser:(NSXMLParser *)p foundCharacters:(NSString *)s { [_text appendString:s]; }

- (void)parser:(NSXMLParser *)p didEndElement:(NSString *)name namespaceURI:(NSString *)uri qualifiedName:(NSString *)q {
    if (!_now) return;
    if ([name isEqualToString:@"yt:videoId"]) _now.videoId = _text;
    else if ([name isEqualToString:@"title"]) _now.title = _text;
    else if ([name isEqualToString:@"name"]) _now.channel = _text;
    else if ([name isEqualToString:@"published"]) _now.meta = _text;
    else if ([name isEqualToString:@"entry"]) {
        if ([_now.videoId length] == 11 && [_now.title length]) [_videos addObject:_now];
        _now = nil;
    }
}
@end
