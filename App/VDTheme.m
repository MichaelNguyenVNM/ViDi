#import "VDTheme.h"
#import "VDSettings.h"
#import "VDParser.h"
#import <QuartzCore/QuartzCore.h>

static UIColor *RGB(int hex) {
    return [UIColor colorWithRed:((hex >> 16) & 255) / 255.0 green:((hex >> 8) & 255) / 255.0 blue:(hex & 255) / 255.0 alpha:1];
}

static UIImage *Flat(UIColor *color) {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(4, 4), YES, 0);
    [color setFill];
    UIRectFill(CGRectMake(0, 0, 4, 4));
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return [img resizableImageWithCapInsets:UIEdgeInsetsMake(1, 1, 1, 1)];
}

@implementation VDTheme
+ (UIColor *)background { return RGB([VDSettings light] ? 0xEDF1F3 : 0x0F0F0F); }
+ (UIColor *)bar        { return RGB([VDSettings light] ? 0xFFFFFF : 0x0F0F0F); }
+ (UIColor *)panel      { return RGB([VDSettings light] ? 0xFFFFFF : 0x272727); }
+ (UIColor *)accent     { return RGB([VDSettings light] ? 0xB5610A : 0xF2A93B); }
+ (UIColor *)text       { return RGB([VDSettings light] ? 0x1B2A33 : 0xF1F1F1); }
+ (UIColor *)dimText    { return RGB([VDSettings light] ? 0x566975 : 0xAAAAAA); }

+ (UIImage *)icon:(NSString *)name {
    UIImage *mask = [UIImage imageNamed:name];
    CGRect r = { CGPointZero, mask.size };
    UIGraphicsBeginImageContextWithOptions(r.size, NO, mask.scale);
    [mask drawInRect:r];
    [[self text] setFill];
    UIRectFillUsingBlendMode(r, kCGBlendModeSourceIn);
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

+ (void)apply {
    UINavigationBar *nav = [UINavigationBar appearance];
    [nav setBackgroundImage:Flat([self bar]) forBarMetrics:UIBarMetricsDefault];
    [nav setBackgroundImage:Flat([self bar]) forBarMetrics:UIBarMetricsLandscapePhone];
    [nav setShadowImage:[[UIImage alloc] init]];
    [nav setTitleTextAttributes:@{UITextAttributeTextColor: [self text], UITextAttributeTextShadowColor: [UIColor clearColor]}];
    [[UIBarButtonItem appearance] setTintColor:RGB([VDSettings light] ? 0x7F98A6 : 0x3A3A3A)];
    UITabBar *tab = [UITabBar appearance];
    [tab setBackgroundImage:Flat([self bar])];
    [tab setSelectionIndicatorImage:[[UIImage alloc] init]];
    [tab setSelectedImageTintColor:[self accent]];
    UITabBarItem *item = [UITabBarItem appearance];
    [item setTitleTextAttributes:@{UITextAttributeTextColor: [self dimText]} forState:UIControlStateNormal];
    [item setTitleTextAttributes:@{UITextAttributeTextColor: [self text]} forState:UIControlStateSelected];
}

+ (UIButton *)buttonWithTitle:(NSString *)title target:(id)target action:(SEL)action {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    [b setTitle:title forState:UIControlStateNormal];
    [b setTitleColor:[self background] forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont boldSystemFontOfSize:16];
    [b setBackgroundImage:Flat([self accent]) forState:UIControlStateNormal];
    b.layer.cornerRadius = 6;
    b.clipsToBounds = YES;
    [b addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
    return b;
}
@end

@implementation VDImageView

// Cắt đúng tỉ lệ và bo góc sẵn ở nền: cuộn mượt hơn nhiều so với bo bằng layer trên máy cũ.
static UIImage *Cut(UIImage *img, CGFloat aspect, CGFloat radius) {
    CGFloat w = img.size.width * img.scale, h = img.size.height * img.scale, ch = MIN(h, w / aspect), cw = MIN(w, ch * aspect);
    if (cw < 1 || ch < 1) return nil;
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(cw, ch), NO, 1);
    [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, cw, ch) cornerRadius:cw * radius] addClip];
    [img drawInRect:CGRectMake((cw - w) / 2, (ch - h) / 2, w, h)];
    UIImage *out = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return out;
}

- (void)load:(NSString *)url aspect:(CGFloat)aspect radius:(CGFloat)radius {
    static NSCache *cache;
    static NSOperationQueue *queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        cache = [[NSCache alloc] init];
        cache.totalCostLimit = 24 << 20;
        queue = [[NSOperationQueue alloc] init];
        queue.maxConcurrentOperationCount = 3;
    });
    if (url && self.image && [url isEqualToString:_url]) return;
    _url = [url copy];
    self.image = url ? [cache objectForKey:url] : nil;
    NSURL *address = url && !self.image ? [NSURL URLWithString:url] : nil;
    if (!address) return;
    __weak VDImageView *weak = self;
    [NSURLConnection sendAsynchronousRequest:[NSURLRequest requestWithURL:address] queue:queue
                           completionHandler:^(NSURLResponse *r, NSData *data, NSError *e) {
        UIImage *raw = data ? [UIImage imageWithData:data] : nil, *img = raw ? Cut(raw, aspect, radius) : nil;
        if (!img) return;
        [cache setObject:img forKey:url cost:(NSUInteger)(img.size.width * img.size.height * 4)];
        dispatch_async(dispatch_get_main_queue(), ^{
            VDImageView *me = weak;
            if ([me.url isEqualToString:url]) me.image = img;
        });
    }];
}

- (void)showItem:(VDVideo *)item large:(BOOL)large {
    self.contentMode = UIViewContentModeScaleAspectFit;
    if (item.kind == VDKindChannel) { [self load:item.image aspect:1 radius:0.5]; return; }
    if (item.kind == VDKindPlaylist && item.image) { [self load:item.image aspect:16 / 9.0 radius:0.025]; return; }
    NSString *videoId = item.videoId;
    // hqdefault là 4:3 có viền đen trên dưới, Cut bỏ phần viền đó.
    [self load:videoId ? [NSString stringWithFormat:@"https://i.ytimg.com/vi/%@/%@.jpg", videoId, large ? @"hqdefault" : @"mqdefault"] : nil
        aspect:16 / 9.0 radius:0.025];
}

- (void)showAvatar:(NSString *)url { [self load:url aspect:1 radius:0.5]; }
@end

NSArray *VDNames(NSArray *pairs) {
    NSMutableArray *names = [NSMutableArray array];
    for (NSArray *pair in pairs) [names addObject:pair[0]];
    return names;
}

@implementation VDChips

+ (CGFloat)height { return 48; }

- (id)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.showsHorizontalScrollIndicator = NO;
        self.scrollsToTop = NO;
        self.backgroundColor = [VDTheme background];
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    }
    return self;
}

- (void)setTitles:(NSArray *)titles { _titles = [titles copy]; [self draw]; }
- (void)setSelected:(NSInteger)selected { _selected = selected; [self draw]; }

- (void)draw {
    for (UIView *v in [self.subviews copy]) if ([v isKindOfClass:[UIButton class]]) [v removeFromSuperview];
    CGFloat x = UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPad ? 12 : 8;
    for (NSUInteger i = 0; i < [_titles count]; i++) {
        UIButton *b = [VDTheme buttonWithTitle:_titles[i] target:self action:@selector(tap:)];
        b.titleLabel.font = [UIFont boldSystemFontOfSize:13];
        BOOL on = (NSInteger)i == _selected;
        [b setBackgroundImage:nil forState:UIControlStateNormal];
        b.backgroundColor = on ? [VDTheme text] : [VDTheme panel];
        if (_selected < 0) b.backgroundColor = [VDTheme background];      // nằm trên nền panel
        [b setTitleColor:on ? [VDTheme background] : [VDTheme text] forState:UIControlStateNormal];
        [b setTitleColor:[VDTheme accent] forState:UIControlStateHighlighted];
        CGFloat w = [_titles[i] sizeWithFont:b.titleLabel.font].width + 24;
        b.frame = CGRectMake(x, 9, w, 30);
        b.tag = i;
        [self addSubview:b];
        x += w + 8;
    }
    self.contentSize = CGSizeMake(x, 48);
    for (UIButton *b in self.subviews)
        if (_selected >= 0 && [b isKindOfClass:[UIButton class]] && b.tag == _selected) [self scrollRectToVisible:CGRectInset(b.frame, -40, 0) animated:YES];
}

- (void)tap:(UIButton *)sender {
    NSInteger i = sender.tag;
    if (_selected >= 0) self.selected = i;
    if (_pick) _pick(i);
}
@end
