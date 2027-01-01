#import "VDMiniPlayer.h"
#import "VDPlayer.h"
#import "VDWatchController.h"
#import "VDTheme.h"
#import "VDSettings.h"
#import <QuartzCore/QuartzCore.h>

@implementation VDMiniPlayer {
    UIView *_stage;
    UIActivityIndicatorView *_wait;
    UIButton *_toggle, *_close;
    UILabel *_note;
    BOOL _shown;                // superview không đủ để biết: nó mất khi giao diện được dựng lại
}

+ (VDMiniPlayer *)shared {
    static VDMiniPlayer *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [[VDMiniPlayer alloc] initWithFrame:CGRectMake(0, 0, 160, 90)]; });
    return s;
}

+ (UITabBarController *)tabs {
    return (UITabBarController *)[[[UIApplication sharedApplication] delegate] window].rootViewController;
}
+ (UIView *)container { return [self tabs].view; }

- (UIButton *)button:(NSString *)title action:(SEL)action {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    [b setTitle:title forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont boldSystemFontOfSize:16];
    b.backgroundColor = [UIColor colorWithWhite:0 alpha:0.55];
    [b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:b];
    return b;
}

- (id)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [UIColor blackColor];
        self.clipsToBounds = YES;
        self.layer.borderColor = [VDTheme accent].CGColor;
        self.layer.borderWidth = 1;
        _stage = [[UIView alloc] initWithFrame:self.bounds];
        _stage.userInteractionEnabled = NO;     // mọi chạm thuộc về khung này, không phải trình phát
        [self addSubview:_stage];
        _note = [[UILabel alloc] initWithFrame:CGRectInset(self.bounds, 8, 36)];
        _note.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _note.numberOfLines = 2;
        _note.textAlignment = NSTextAlignmentCenter;
        _note.font = [UIFont systemFontOfSize:13];
        _note.textColor = [UIColor whiteColor];
        _note.backgroundColor = [UIColor clearColor];
        [self addSubview:_note];
        _wait = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleWhite];
        _wait.color = [VDTheme accent];
        [self addSubview:_wait];
        _toggle = [self button:@"❚❚" action:@selector(toggle)];
        _close = [self button:@"✕" action:@selector(shut)];
        [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(expand)]];
        [self addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(drag:)]];
        NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
        [nc addObserver:self selector:@selector(sync) name:VDPlayerDidChangeNotification object:nil];
        [nc addObserver:self selector:@selector(sync) name:MPMoviePlayerPlaybackStateDidChangeNotification object:nil];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize s = self.bounds.size;
    _stage.frame = self.bounds;
    _wait.center = CGPointMake(s.width / 2, s.height / 2);
    _toggle.frame = CGRectMake(0, 0, 40, 36);
    _close.frame = CGRectMake(s.width - 40, 0, 40, 36);
}

- (CGRect)dock {
    CGSize c = [VDMiniPlayer container].bounds.size;
    VDCorner corner = [VDSettings corner];
    BOOL left = corner == VDCornerBottomLeft || corner == VDCornerTopLeft, top = corner == VDCornerTopRight || corner == VDCornerTopLeft;
    static const CGFloat phone[] = { 144, 176, 224 }, pad[] = { 240, 320, 440 };
    NSInteger size = MAX(0, MIN(2, [VDSettings miniSize]));
    CGFloat w = UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPad ? pad[size] : phone[size], h = floorf(w * 9 / 16);
    CGFloat bar = [[UIDevice currentDevice].systemVersion floatValue] >= 7 ? 64 : 44;
    return CGRectMake(left ? 8 : c.width - w - 8, top ? bar + 8 : c.height - 49 - 8 - h, w, h);
}

- (void)settle {
    VDCorner corner = [VDSettings corner];
    BOOL left = corner == VDCornerBottomLeft || corner == VDCornerTopLeft, top = corner == VDCornerTopRight || corner == VDCornerTopLeft;
    self.autoresizingMask = (left ? UIViewAutoresizingFlexibleRightMargin : UIViewAutoresizingFlexibleLeftMargin) |
                            (top ? UIViewAutoresizingFlexibleBottomMargin : UIViewAutoresizingFlexibleTopMargin);
    [UIView animateWithDuration:0.3 delay:0 options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState animations:^{
        self.frame = [self dock];
        [self layoutIfNeeded];
    } completion:nil];
}

- (void)showFrom:(CGRect)start {
    _shown = YES;
    self.frame = start;
    [[VDMiniPlayer container] addSubview:self];
    [self layoutIfNeeded];
    [[VDPlayer shared] showIn:_stage controls:NO];
    [self sync];
    [self settle];
}

// Sau khi đổi góc hoặc cỡ trong cài đặt, hoặc khi giao diện được dựng lại.
- (void)refresh {
    if (!_shown) return;
    self.layer.borderColor = [VDTheme accent].CGColor;
    _wait.color = [VDTheme accent];
    [[VDMiniPlayer container] addSubview:self];
    [self settle];
}

- (void)hide {
    _shown = NO;
    [self.layer removeAllAnimations];
    [self removeFromSuperview];
}

- (void)sync {
    if (!self.superview) return;
    VDPlayer *p = [VDPlayer shared];
    if (!p.video) { [self hide]; return; }
    _note.text = VDL(@"Không phát được.\nChạm để thử lại.", @"Playback failed.\nTap to try again.");
    _note.hidden = !p.message;
    if (p.loading) [_wait startAnimating]; else [_wait stopAnimating];
    _toggle.hidden = !p.movie;
    [_toggle setTitle:(p.movie.playbackState == MPMoviePlaybackStatePlaying ? @"❚❚" : @"▶") forState:UIControlStateNormal];
}

- (void)toggle {
    MPMoviePlayerController *m = [VDPlayer shared].movie;
    if (m.playbackState == MPMoviePlaybackStatePlaying) [m pause]; else [m play];
}

- (void)shut {
    [self hide];
    if ([VDPlayer shared].video) [[VDPlayer shared] close];
}

- (void)expand {
    VDVideo *video = [VDPlayer shared].video;
    UINavigationController *nav = (UINavigationController *)[VDMiniPlayer tabs].selectedViewController;
    if (video) [nav pushViewController:[[VDWatchController alloc] initWithVideo:video] animated:YES];
}

- (void)drag:(UIPanGestureRecognizer *)g {
    UIView *c = [VDMiniPlayer container];
    CGPoint t = [g translationInView:c];
    [g setTranslation:CGPointZero inView:c];
    self.center = CGPointMake(self.center.x + t.x, self.center.y + t.y);
    if (g.state != UIGestureRecognizerStateEnded && g.state != UIGestureRecognizerStateCancelled) return;
    CGPoint v = [g velocityInView:c];       // vẩy tay thì tính cả đà
    BOOL left = self.center.x + v.x * 0.15 < c.bounds.size.width / 2, top = self.center.y + v.y * 0.15 < c.bounds.size.height / 2;
    [VDSettings setCorner:top ? (left ? VDCornerTopLeft : VDCornerTopRight) : (left ? VDCornerBottomLeft : VDCornerBottomRight)];
    [self settle];
}
@end
