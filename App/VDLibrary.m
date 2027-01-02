#import "VDLibrary.h"
#import "VDParser.h"
#import "VDSettings.h"
#import "VDAuth.h"

NSString * const VDLibraryDidChangeNotification = @"VDLibraryDidChange";
static const NSUInteger kMaxHistory = 300;

@implementation VDLibrary {
    NSMutableArray *_history, *_later, *_channels;
    NSMutableDictionary *_times;        // videoId → @[giây, độ dài]
    BOOL _dirty;
}

+ (VDLibrary *)shared {
    static VDLibrary *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [[VDLibrary alloc] init]; });
    return s;
}

// Bản .deb dùng chung thư mục Library với các app khác, nên đặt trong thư mục riêng.
+ (NSString *)path {
    NSString *dir = [[NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES) lastObject]
                     stringByAppendingPathComponent:[[NSBundle mainBundle] bundleIdentifier]];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:NULL];
    return [dir stringByAppendingPathComponent:@"library.plist"];
}

static NSArray *Keys(void) { return @[@"videoId", @"title", @"channel", @"channelId", @"meta", @"duration", @"avatar", @"image"]; }

static NSDictionary *Pack(VDVideo *v) {
    NSMutableDictionary *d = [NSMutableDictionary dictionaryWithObject:@(v.kind) forKey:@"kind"];
    for (NSString *k in Keys()) if ([v valueForKey:k]) d[k] = [v valueForKey:k];
    return d;
}

static NSMutableArray *Unpack(id list) {
    NSMutableArray *out = [NSMutableArray array];
    for (id d in [list isKindOfClass:[NSArray class]] ? list : nil) {
        if (![d isKindOfClass:[NSDictionary class]] || ![d[@"videoId"] isKindOfClass:[NSString class]]) continue;
        VDVideo *v = [[VDVideo alloc] init];
        v.kind = [d[@"kind"] intValue];
        for (NSString *k in Keys()) if ([d[k] isKindOfClass:[NSString class]]) [v setValue:d[k] forKey:k];
        [out addObject:v];
    }
    return out;
}

- (id)init {
    if ((self = [super init])) {
        NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:[VDLibrary path]];
        _history = Unpack(d[@"history"]);
        _later = Unpack(d[@"later"]);
        _channels = Unpack(d[@"channels"]);
        _accountChannels = [d[@"account"] isKindOfClass:[NSArray class]] ? d[@"account"] : nil;
        _times = [d[@"times"] isKindOfClass:[NSDictionary class]] ? [d[@"times"] mutableCopy] : [NSMutableDictionary dictionary];
    }
    return self;
}

- (void)save {
    if (!_dirty) return;
    _dirty = NO;
    NSArray *(^pack)(NSArray *) = ^(NSArray *list) {
        NSMutableArray *out = [NSMutableArray array];
        for (VDVideo *v in list) [out addObject:Pack(v)];
        return (NSArray *)out;
    };
    NSDictionary *all = @{@"history": pack(_history), @"later": pack(_later), @"channels": pack(_channels), @"account": _accountChannels ?: @[], @"times": _times};
    if (![all writeToFile:[VDLibrary path] atomically:YES]) NSLog(@"ViDi: không ghi được thư viện");
}

- (void)changed {
    _dirty = YES;
    [self save];
    [[NSNotificationCenter defaultCenter] postNotificationName:VDLibraryDidChangeNotification object:self];
}

// Trang xem ghép cả mô tả vào meta; thư viện chỉ giữ dòng đầu (lượt xem).
static NSString *FirstLine(NSString *s) { return [[s componentsSeparatedByString:@"\n"] objectAtIndex:0]; }

static VDVideo *Find(NSArray *list, NSString *videoId) {
    for (VDVideo *v in list) if ([v.videoId isEqualToString:videoId]) return v;
    return nil;
}

static void Put(NSMutableArray *list, VDVideo *v, BOOL on) {
    VDVideo *old = Find(list, v.videoId);
    if (old) [list removeObjectIdenticalTo:old];
    if (!on) return;
    VDVideo *copy = Unpack(@[Pack(v)])[0];
    copy.meta = FirstLine(v.meta);
    [list insertObject:copy atIndex:0];
}

- (void)watched:(VDVideo *)video {
    if (![VDSettings history] || ![video.videoId length] || ![video.title length]) return;
    Put(_history, video, YES);
    while ([_history count] > kMaxHistory) {
        [_times removeObjectForKey:[[_history lastObject] videoId]];
        [_history removeLastObject];
    }
    [self changed];
}

- (void)stoppedAt:(NSTimeInterval)time of:(NSTimeInterval)length video:(NSString *)videoId {
    if (!Find(_history, videoId) || !(time >= 0) || !(length > 0)) return;
    _times[videoId] = @[@((int)time), @((int)length)];
    _dirty = YES;
}

- (NSTimeInterval)resumeTime:(NSString *)videoId {
    NSArray *t = videoId ? _times[videoId] : nil;
    if ([t count] != 2) return 0;
    double at = [t[0] doubleValue], all = [t[1] doubleValue];
    return at < 15 || at > all * 0.95 || all - at < 15 ? 0 : at;
}

- (CGFloat)progress:(NSString *)videoId {
    NSArray *t = videoId ? _times[videoId] : nil;
    return [t count] == 2 && [t[1] doubleValue] > 0 ? MIN(1, [t[0] doubleValue] / [t[1] doubleValue]) : 0;
}

- (BOOL)isLater:(NSString *)videoId { return Find(_later, videoId) != nil; }
- (void)setLater:(BOOL)on video:(VDVideo *)video { Put(_later, video, on); [self changed]; }
- (void)setAccountChannels:(NSArray *)list {
    if (list == _accountChannels || [list isEqual:_accountChannels]) return;
    _accountChannels = [list copy];
    _dirty = YES;
    [self save];
}

- (BOOL)byAccount:(NSString *)channelId { return [VDAuth shared].signedIn && [_accountChannels containsObject:channelId]; }
- (BOOL)follows:(NSString *)channelId { return Find(_channels, channelId) || [self byAccount:channelId]; }

- (void)setFollows:(BOOL)on channel:(VDVideo *)channel {
    Put(_channels, channel, on);
    [self changed];
    if (on || ![self byAccount:channel.videoId]) return;
    [[[UIAlertView alloc] initWithTitle:VDL(@"Đăng ký bằng tài khoản YouTube", @"Subscribed on YouTube")
                                message:VDL(@"Kênh này nằm trong tài khoản YouTube của bạn. ViDi không sửa tài khoản, hãy bỏ đăng ký trên YouTube.", @"This channel belongs to your YouTube account. ViDi does not change your account; unsubscribe on YouTube.")
                               delegate:nil cancelButtonTitle:VDL(@"Đóng", @"Close") otherButtonTitles:nil] show];
}

- (void)removeHistory:(NSString *)videoId {
    if (videoId) {
        VDVideo *v = Find(_history, videoId);
        if (v) [_history removeObjectIdenticalTo:v];
        [_times removeObjectForKey:videoId];
    } else {
        [_history removeAllObjects];
        [_times removeAllObjects];
    }
    [self changed];
}
@end
