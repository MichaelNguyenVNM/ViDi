#import "VDPlaylist.h"

@implementation VDPlaylist

// Tách KEY=giá trị, giữ nguyên dấu phẩy nằm trong ngoặc kép.
+ (NSDictionary *)attributesOf:(NSString *)line {
    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    NSRange colon = [line rangeOfString:@":"];
    if (colon.location == NSNotFound) return out;
    NSScanner *sc = [NSScanner scannerWithString:[line substringFromIndex:colon.location + 1]];
    [sc setCharactersToBeSkipped:nil];
    while (![sc isAtEnd]) {
        NSString *key = nil, *value = nil;
        if (![sc scanUpToString:@"=" intoString:&key] || ![sc scanString:@"=" intoString:NULL]) break;
        if ([sc scanString:@"\"" intoString:NULL]) {
            [sc scanUpToString:@"\"" intoString:&value];
            [sc scanString:@"\"" intoString:NULL];
        } else {
            [sc scanUpToString:@"," intoString:&value];
        }
        [out setObject:(value ? value : @"") forKey:key];
        [sc scanString:@"," intoString:NULL];
    }
    return out;
}

// Cạnh ngắn, để video dọc 360x640 vẫn được tính là 360p.
+ (NSInteger)heightOf:(NSDictionary *)attrs {
    NSArray *wh = [[attrs objectForKey:@"RESOLUTION"] componentsSeparatedByString:@"x"];
    if ([wh count] != 2) return 0;
    return MIN([[wh objectAtIndex:0] integerValue], [[wh objectAtIndex:1] integerValue]);
}

static NSInteger SharpestFirst(id x, id y, void *unused) {
    NSDictionary *a = [x objectAtIndex:0], *b = [y objectAtIndex:0];
    NSInteger d = [VDPlaylist heightOf:b] - [VDPlaylist heightOf:a];
    if (!d) d = [[b objectForKey:@"BANDWIDTH"] integerValue] - [[a objectForKey:@"BANDWIDTH"] integerValue];
    return d < 0 ? NSOrderedAscending : d > 0 ? NSOrderedDescending : NSOrderedSame;
}

+ (BOOL)audio:(NSDictionary *)a betterThan:(NSDictionary *)b {
    if (!b) return YES;
    BOOL aOrig = [[a objectForKey:@"NAME"] rangeOfString:@"original"].location != NSNotFound;
    BOOL bOrig = [[b objectForKey:@"NAME"] rangeOfString:@"original"].location != NSNotFound;
    if (aOrig != bOrig) return aOrig;
    return [[a objectForKey:@"DEFAULT"] isEqual:@"YES"] && ![[b objectForKey:@"DEFAULT"] isEqual:@"YES"];
}

+ (NSString *)rewrite:(NSString *)master maxHeight:(NSInteger)maxHeight maxFastHeight:(NSInteger)maxFastHeight {
    NSMutableArray *variants = [NSMutableArray array];          // @[attrs, url]
    NSMutableDictionary *audio = [NSMutableDictionary dictionary]; // group -> attrs
    NSDictionary *pending = nil;

    for (NSString *raw in [master componentsSeparatedByString:@"\n"]) {
        NSString *line = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (![line length]) continue;
        if ([line hasPrefix:@"#EXT-X-STREAM-INF:"]) {
            pending = [self attributesOf:line];
        } else if ([line hasPrefix:@"#EXT-X-MEDIA:"]) {
            NSDictionary *a = [self attributesOf:line];
            NSString *group = [a objectForKey:@"GROUP-ID"];
            if ([[a objectForKey:@"TYPE"] isEqual:@"AUDIO"] && group && [a objectForKey:@"URI"] &&
                [self audio:a betterThan:[audio objectForKey:group]])
                [audio setObject:a forKey:group];
        } else if (![line hasPrefix:@"#"] && pending) {
            NSString *codecs = [pending objectForKey:@"CODECS"];
            if (!codecs || [codecs rangeOfString:@"avc1"].location != NSNotFound)
                [variants addObject:[NSArray arrayWithObjects:pending, line, nil]];
            pending = nil;
        }
    }
    if (![variants count]) return nil;

    // Nới dần điều kiện cho tới khi còn ít nhất một bản.
    NSMutableArray *keep = [NSMutableArray array];
    NSInteger lowest = NSIntegerMax;
    for (NSArray *v in variants) lowest = MIN(lowest, [self heightOf:[v objectAtIndex:0]]);
    for (int pass = 0; pass < 3 && ![keep count]; pass++) {
        for (NSArray *v in variants) {
            NSDictionary *a = [v objectAtIndex:0];
            NSInteger h = [self heightOf:a];
            BOOL slow = [[a objectForKey:@"FRAME-RATE"] doubleValue] <= 31.0;
            if ((pass == 0 && h <= maxHeight && (slow || h <= maxFastHeight)) || (pass == 1 && h <= maxHeight) || (pass == 2 && h == lowest))
                [keep addObject:v];
        }
    }

    // Trình phát bắt đầu từ bản đầu tiên rồi mới tự đổi theo mạng.
    [keep sortUsingFunction:SharpestFirst context:NULL];

    NSMutableString *media = [NSMutableString string], *streams = [NSMutableString string];
    NSMutableSet *written = [NSMutableSet set];
    for (NSArray *v in keep) {
        NSDictionary *a = [v objectAtIndex:0];
        NSString *bandwidth = [a objectForKey:@"BANDWIDTH"];
        [streams appendFormat:@"#EXT-X-STREAM-INF:PROGRAM-ID=1,BANDWIDTH=%@", bandwidth ? bandwidth : @"500000"];
        if ([a objectForKey:@"CODECS"]) [streams appendFormat:@",CODECS=\"%@\"", [a objectForKey:@"CODECS"]];
        if ([a objectForKey:@"RESOLUTION"]) [streams appendFormat:@",RESOLUTION=%@", [a objectForKey:@"RESOLUTION"]];
        NSString *group = [a objectForKey:@"AUDIO"];
        NSDictionary *track = group ? [audio objectForKey:group] : nil;
        if (track) {
            [streams appendFormat:@",AUDIO=\"%@\"", group];
            if (![written containsObject:group]) {
                [written addObject:group];
                [media appendFormat:@"#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID=\"%@\",NAME=\"Default\",DEFAULT=YES,AUTOSELECT=YES,URI=\"%@\"\n",
                                    group, [track objectForKey:@"URI"]];
            }
        }
        [streams appendFormat:@"\n%@\n", [v objectAtIndex:1]];
    }
    return [NSString stringWithFormat:@"#EXTM3U\n#EXT-X-VERSION:4\n%@%@", media, streams];
}

+ (NSArray *)levels:(NSString *)playlist {
    NSMutableArray *out = [NSMutableArray array];
    NSInteger last = 0;
    for (NSString *line in [playlist componentsSeparatedByString:@"\n"]) {
        if (![line hasPrefix:@"#EXT-X-STREAM-INF:"]) continue;
        NSDictionary *a = [self attributesOf:line];
        NSInteger h = [self heightOf:a];
        if (!h || h == last) continue;
        last = h;
        [out addObject:[NSNumber numberWithInteger:[[a objectForKey:@"BANDWIDTH"] integerValue]]];
    }
    return out;
}

+ (NSString *)only:(NSInteger)bandwidth in:(NSString *)playlist {
    NSMutableArray *out = [NSMutableArray array];
    BOOL found = NO, skip = NO;
    for (NSString *line in [playlist componentsSeparatedByString:@"\n"]) {
        if ([line hasPrefix:@"#EXT-X-STREAM-INF:"]) {
            skip = found || [[[self attributesOf:line] objectForKey:@"BANDWIDTH"] integerValue] != bandwidth;
            if (!skip) found = YES;
        }
        if (!skip) [out addObject:line];
    }
    return found ? [[out componentsJoinedByString:@"\n"] stringByAppendingString:@"\n"] : nil;
}

+ (NSString *)audioOnly:(NSString *)playlist {
    NSMutableDictionary *tracks = [NSMutableDictionary dictionary];
    for (NSString *line in [playlist componentsSeparatedByString:@"\n"]) {
        NSDictionary *a = [line hasPrefix:@"#EXT-X-"] ? [self attributesOf:line] : nil;
        if ([line hasPrefix:@"#EXT-X-MEDIA:"] && [a objectForKey:@"GROUP-ID"] && [a objectForKey:@"URI"]) {
            [tracks setObject:[a objectForKey:@"URI"] forKey:[a objectForKey:@"GROUP-ID"]];
        } else if ([line hasPrefix:@"#EXT-X-STREAM-INF:"]) {
            NSString *group = [a objectForKey:@"AUDIO"], *uri = group ? [tracks objectForKey:group] : nil, *codec = @"mp4a.40.2";
            if (!uri) return nil;
            for (NSString *c in [[a objectForKey:@"CODECS"] componentsSeparatedByString:@","])
                if ([c hasPrefix:@"mp4a"]) codec = c;
            return [NSString stringWithFormat:@"#EXTM3U\n#EXT-X-STREAM-INF:PROGRAM-ID=1,BANDWIDTH=150000,CODECS=\"%@\"\n%@\n", codec, uri];
        }
    }
    return nil;
}

+ (NSString *)resolutionForBandwidth:(double)bandwidth in:(NSString *)playlist {
    if (!(bandwidth > 0)) return nil;
    NSString *best = nil;
    double gap = 0;
    for (NSString *line in [playlist componentsSeparatedByString:@"\n"]) {
        if (![line hasPrefix:@"#EXT-X-STREAM-INF:"]) continue;
        NSDictionary *a = [self attributesOf:line];
        NSString *size = [a objectForKey:@"RESOLUTION"];
        double d = [[a objectForKey:@"BANDWIDTH"] doubleValue] - bandwidth;
        if (d < 0) d = -d;
        if (size && (!best || d < gap)) { best = size; gap = d; }
    }
    return best;
}
@end
