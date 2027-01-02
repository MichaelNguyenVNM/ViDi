#import "VDSettings.h"
#include <sys/sysctl.h>

NSString * const VDThemeDidChangeNotification = @"VDThemeDidChange";

@implementation VDSettings

+ (NSUserDefaults *)store {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        [[NSUserDefaults standardUserDefaults] registerDefaults:@{@"light": @NO, @"autoplay": @YES, @"hints": @YES, @"background": @YES, @"keepSharp": @YES, @"mini": @YES, @"history": @YES,
            @"corner": @(VDCornerBottomRight), @"miniSize": @1, @"maxHeight": ([self fastChip] ? @1080 : @720)}];
    });
    return [NSUserDefaults standardUserDefaults];
}

// Chip hai nhân (A5, A6 trở lên) giải mã được 1080p30 và 720p60 (1080p60 cần H.264 level 4.2);
// iPhone 3GS, iPhone 4, iPod touch 4 thì chỉ tới 720p.
+ (BOOL)fastChip {
    int cores = 1;
    size_t size = sizeof cores;
    sysctlbyname("hw.ncpu", &cores, &size, NULL, 0);
    return cores >= 2;
}

+ (NSInteger)language { return MAX(0, MIN(2, [[self store] integerForKey:@"language"])); }
+ (void)setLanguage:(NSInteger)language {
    if (language == [self language]) return;
    [[self store] setInteger:language forKey:@"language"];
    [[NSNotificationCenter defaultCenter] postNotificationName:VDThemeDidChangeNotification object:nil];    // dựng lại giao diện
}
// Theo máy: máy tiếng Việt thì tiếng Việt, mọi ngôn ngữ khác thì tiếng Anh.
+ (BOOL)english {
    NSInteger l = [self language];
    if (l) return l == 2;
    NSArray *langs = [NSLocale preferredLanguages];
    return ![langs count] || ![langs[0] hasPrefix:@"vi"];
}

+ (BOOL)light { return [[self store] boolForKey:@"light"]; }
+ (void)setLight:(BOOL)on {
    if (on == [self light]) return;
    [[self store] setBool:on forKey:@"light"];
    [[NSNotificationCenter defaultCenter] postNotificationName:VDThemeDidChangeNotification object:nil];
}
+ (BOOL)autoplay { return [[self store] boolForKey:@"autoplay"]; }
+ (void)setAutoplay:(BOOL)on { [[self store] setBool:on forKey:@"autoplay"]; }
+ (BOOL)keepSharp { return [[self store] boolForKey:@"keepSharp"]; }
+ (void)setKeepSharp:(BOOL)on { [[self store] setBool:on forKey:@"keepSharp"]; }
+ (BOOL)background { return [[self store] boolForKey:@"background"]; }
+ (void)setBackground:(BOOL)on { [[self store] setBool:on forKey:@"background"]; }
+ (BOOL)hints { return [[self store] boolForKey:@"hints"]; }
+ (void)setHints:(BOOL)on { [[self store] setBool:on forKey:@"hints"]; }
+ (BOOL)mini { return [[self store] boolForKey:@"mini"]; }
+ (void)setMini:(BOOL)on { [[self store] setBool:on forKey:@"mini"]; }
+ (VDCorner)corner { return [[self store] integerForKey:@"corner"]; }
+ (void)setCorner:(VDCorner)corner { [[self store] setInteger:corner forKey:@"corner"]; }
+ (NSInteger)miniSize { return [[self store] integerForKey:@"miniSize"]; }
+ (void)setMiniSize:(NSInteger)size { [[self store] setInteger:size forKey:@"miniSize"]; }
+ (NSInteger)maxHeight { return [[self store] integerForKey:@"maxHeight"]; }
+ (void)setMaxHeight:(NSInteger)height { [[self store] setInteger:height forKey:@"maxHeight"]; }
+ (BOOL)history { return [[self store] boolForKey:@"history"]; }
+ (void)setHistory:(BOOL)on { [[self store] setBool:on forKey:@"history"]; }
+ (NSInteger)skipAds { return MAX(0, MIN(2, [[self store] integerForKey:@"skipAds"])); }
+ (void)setSkipAds:(NSInteger)level { [[self store] setInteger:level forKey:@"skipAds"]; }
+ (BOOL)dislikes { return [[self store] boolForKey:@"dislikes"]; }
+ (void)setDislikes:(BOOL)on { [[self store] setBool:on forKey:@"dislikes"]; }
+ (NSString *)captionLang { return [[self store] stringForKey:@"captionLang"] ?: @""; }
+ (void)setCaptionLang:(NSString *)code { [[self store] setObject:code ?: @"" forKey:@"captionLang"]; }
@end
