#import "VDEmbedView.h"
#import "VDSettings.h"
#import "VDTheme.h"

// YouTube yêu cầu trang nhúng cho biết nó nằm trong app nào, qua Referer là mã app.
static NSString * const kReferer = @"https://com.vidi.app";

@interface VDEmbedView () <UIWebViewDelegate>
@end

// Hình các nút, vẽ trong ô 24x24.
static UIImage *Glyph(NSString *name) {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(24, 24), NO, 0);
    [[UIColor whiteColor] set];
    UIBezierPath *b = [UIBezierPath bezierPath];
    if ([name isEqualToString:@"play"]) {
        [b moveToPoint:CGPointMake(7, 4)];
        [b addLineToPoint:CGPointMake(20, 12)];
        [b addLineToPoint:CGPointMake(7, 20)];
        [b fill];
    } else if ([name isEqualToString:@"pause"]) {
        UIRectFill(CGRectMake(6, 5, 4, 14));
        UIRectFill(CGRectMake(14, 5, 4, 14));
    } else {
        // Bốn góc: "full" quay ra ngoài, "small" quay vào trong.
        CGFloat near = [name isEqualToString:@"full"] ? 4 : 9, far = [name isEqualToString:@"full"] ? 9 : 4;
        for (int i = 0; i < 4; i++) {
            BOOL r = i & 1, d = i & 2;
            CGPoint (^at)(CGFloat, CGFloat) = ^(CGFloat x, CGFloat y) { return CGPointMake(r ? 24 - x : x, d ? 24 - y : y); };
            [b moveToPoint:at(near, far)];
            [b addLineToPoint:at(near, near)];
            [b addLineToPoint:at(far, near)];
        }
        b.lineWidth = 2;
        [b stroke];
    }
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

static NSString *Clock(double t) {
    int s = MAX(0, (int)t);
    return s >= 3600 ? [NSString stringWithFormat:@"%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60] : [NSString stringWithFormat:@"%d:%02d", s / 60, s % 60];
}

@implementation VDEmbedView {
    UIButton *_play, *_back, *_ahead, *_size;
    UISlider *_line;
    UILabel *_now, *_all;
    NSTimer *_clock;
    BOOL _dragging, _playing, _again;
    UIWebView *_web;
    UIActivityIndicatorView *_wait;
    UILabel *_error;
}

+ (CGFloat)barHeight { return 40; }

- (UIButton *)button:(NSString *)glyph label:(NSString *)label action:(SEL)action {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    if (glyph) [b setImage:Glyph(glyph) forState:UIControlStateNormal];
    b.accessibilityLabel = label;
    b.showsTouchWhenHighlighted = YES;
    [b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:b];
    return b;
}

- (UILabel *)timeLabel {
    UILabel *l = [[UILabel alloc] init];
    l.font = [UIFont systemFontOfSize:12];
    l.textColor = [UIColor whiteColor];
    l.backgroundColor = [UIColor clearColor];
    l.textAlignment = NSTextAlignmentCenter;
    l.adjustsFontSizeToFitWidth = YES;
    [self addSubview:l];
    return l;
}

- (void)buildBar {
    _play = [self button:@"play" label:VDL(@"Phát hoặc tạm dừng", @"Play or pause") action:@selector(playOrPause)];
    _size = [self button:@"full" label:VDL(@"Toàn màn hình", @"Full screen") action:@selector(tapSize)];
    _back = [self button:nil label:VDL(@"Lùi 10 giây", @"Back 10 seconds") action:@selector(skipBack)];
    _ahead = [self button:nil label:VDL(@"Tới 10 giây", @"Forward 10 seconds") action:@selector(skipAhead)];
    [_back setTitle:@"−10" forState:UIControlStateNormal];
    [_ahead setTitle:@"+10" forState:UIControlStateNormal];
    _back.titleLabel.font = _ahead.titleLabel.font = [UIFont boldSystemFontOfSize:14];
    _now = [self timeLabel];
    _all = [self timeLabel];
    _line = [[UISlider alloc] init];
    _line.minimumTrackTintColor = [VDTheme accent];
    _line.enabled = NO;
    [_line addTarget:self action:@selector(dragStart) forControlEvents:UIControlEventTouchDown];
    [_line addTarget:self action:@selector(dragMove) forControlEvents:UIControlEventValueChanged];
    [_line addTarget:self action:@selector(dragEnd) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
    [self addSubview:_line];
    _clock = [NSTimer scheduledTimerWithTimeInterval:0.5 target:self selector:@selector(tick) userInfo:nil repeats:YES];
}

- (id)initWithVideoId:(NSString *)videoId {
    if ((self = [super initWithFrame:CGRectZero])) {
        _videoId = [videoId copy];
        self.backgroundColor = [UIColor blackColor];
        // Dùng lại một khung web và đi thẳng sang video mới: dọn trang cũ đúng lúc tải trang mới thì trình phát không hiện.
        static UIWebView *shared;
        if (!shared) shared = [[UIWebView alloc] init];
        shared.userInteractionEnabled = YES;
        [NSObject cancelPreviousPerformRequestsWithTarget:shared];
        _web = shared;
        _web.backgroundColor = [UIColor blackColor];
        _web.opaque = NO;
        _web.scrollView.scrollEnabled = NO;
        _web.allowsInlineMediaPlayback = YES;
        _web.mediaPlaybackRequiresUserAction = NO;      // người dùng vừa bấm nút mở rồi
        _web.delegate = self;
        [self addSubview:_web];
        _error = [[UILabel alloc] init];
        _error.numberOfLines = 0;
        _error.textAlignment = NSTextAlignmentCenter;
        _error.font = [UIFont systemFontOfSize:13];
        _error.textColor = [UIColor whiteColor];
        _error.backgroundColor = [UIColor blackColor];
        _error.hidden = YES;
        [self addSubview:_error];
        _wait = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleWhiteLarge];
        _wait.color = [VDTheme accent];
        _wait.userInteractionEnabled = NO;
        [_wait startAnimating];
        [self addSubview:_wait];
        [self buildBar];
        NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:
            [NSString stringWithFormat:@"https://www.youtube.com/embed/%@?playsinline=1&autoplay=1&hl=%@", videoId, VDL(@"vi", @"en")]]];
        [r setValue:kReferer forHTTPHeaderField:@"Referer"];
        [_web loadRequest:r];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height - [VDEmbedView barHeight], c = h + [VDEmbedView barHeight] / 2;
    CGRect video = CGRectMake(0, 0, w, h);
    _web.frame = video;
    _error.frame = CGRectInset(video, 20, 8);
    _wait.center = CGPointMake(w / 2, h / 2);
    // Màn hình rộng 320 vẫn phải đủ chỗ cho thanh tua, nên các nút sát nhau hơn.
    CGFloat b = w < 400 ? 36 : 48, t = w < 400 ? 36 : 50;
    _play.frame = CGRectMake(0, c - 20, b, 40);
    _back.frame = CGRectMake(b, c - 20, b, 40);
    _ahead.frame = CGRectMake(2 * b, c - 20, b, 40);
    _now.frame = CGRectMake(3 * b, c - 10, t, 20);
    _size.frame = CGRectMake(w - b, c - 20, b, 40);
    _all.frame = CGRectMake(w - b - t, c - 10, t, 20);
    _line.frame = CGRectMake(3 * b + t + 2, c - 12, w - 4 * b - 2 * t - 4, 24);
}

- (NSString *)js:(NSString *)code {
    return [_web stringByEvaluatingJavaScriptFromString:[NSString stringWithFormat:@"(function(){var p=document.getElementById('movie_player');if(!p||!p.getPlayerState)return '';%@})()", code]];
}

- (void)tick {
    NSArray *a = [[self js:@"return [p.getPlayerState(),p.getCurrentTime(),p.getDuration(),p.getVideoData&&p.getVideoData().isLive?1:0,/ad-(showing|interrupting)/.test(p.className)?1:0].join(' ')"] componentsSeparatedByString:@" "];
    // Đang xem thì chạm vào hình không làm gì, đã có thanh điều khiển. Lúc có quảng cáo, chưa chạy được
    // hoặc báo lỗi thì vẫn chạm được, để bấm các nút của YouTube (bỏ qua quảng cáo...).
    _web.userInteractionEnabled = [a count] < 5 || [a[0] intValue] < 0 || [a[0] intValue] == 5 || [a[4] boolValue];
    if ([a count] < 5) return;
    BOOL playing = [a[0] intValue] == 1 || [a[0] intValue] == 3;
    if (playing != _playing) [_play setImage:Glyph(playing ? @"pause" : @"play") forState:UIControlStateNormal];
    _playing = playing;
    double all = [a[2] doubleValue];
    BOOL known = all > 0 && isfinite(all) && ![a[3] boolValue];
    _line.enabled = known;
    _all.text = known ? Clock(all) : VDL(@"Trực tiếp", @"Live");
    if (!known || _dragging) return;
    _line.maximumValue = all;
    _line.value = [a[1] doubleValue];
    _now.text = Clock([a[1] doubleValue]);
}

- (void)playOrPause { [self js:_playing ? @"p.pauseVideo()" : @"p.playVideo()"]; }
- (void)tapSize { if (self.toggleFull) self.toggleFull(); }
- (void)dragStart { _dragging = YES; }
- (void)dragMove { _now.text = Clock(_line.value); }

- (void)dragEnd {
    _dragging = NO;
    [self js:[NSString stringWithFormat:@"p.seekTo(%.1f,true)", _line.value]];
}

- (void)setFull:(BOOL)full {
    _full = full;
    [_size setImage:Glyph(full ? @"small" : @"full") forState:UIControlStateNormal];
}

- (void)close {
    [_clock invalidate];        // timer giữ self
    _clock = nil;
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
    if (_web.delegate == self) {
        _web.delegate = nil;
        // Gỡ khung thì tiếng vẫn còn, nên dừng ngay; dọn trang sau, nếu không có video nào mở tiếp.
        [_web stringByEvaluatingJavaScriptFromString:@"(function(){var v=document.getElementsByTagName('video')[0];if(v)v.pause()})()"];
        [_web performSelector:@selector(loadRequest:) withObject:[NSURLRequest requestWithURL:[NSURL URLWithString:@"about:blank"]] afterDelay:1];
        [_web removeFromSuperview];
    }
    [self removeFromSuperview];
}

- (void)dealloc { if (_web.delegate == self) _web.delegate = nil; }

- (void)skip:(NSInteger)seconds {
    [self js:[NSString stringWithFormat:@"p.seekTo(Math.max(0,p.getCurrentTime()+(%d)),true)", (int)seconds]];
}

- (void)skipBack { [self skip:-10]; }
- (void)skipAhead { [self skip:10]; }

// Theo khung hình đang phát thật. Phim màn ảnh rộng (640x268) vẫn là mức 360p, nên tính cả bề rộng.
- (NSString *)quality {
    NSString *q = [self js:@"var v=document.getElementsByTagName('video')[0],w=v?v.videoWidth:0,h=v?v.videoHeight:0;if(!w||!h)return '';return (w<h?w:Math.max(h,Math.round(w*9/16)))+'p'"];
    return [q length] ? q : nil;
}

- (NSTimeInterval)playingTime {
    NSString *t = [_web stringByEvaluatingJavaScriptFromString:
        @"(function(){var p=document.getElementById('movie_player'),v=document.getElementsByTagName('video')[0];"
         "if(!p||!v||!p.getPlayerState||p.getPlayerState()!=1||/ad-(showing|interrupting)/.test(p.className)||v.webkitDisplayingFullscreen)return -1;return p.getCurrentTime()})()"];
    return [t length] ? [t doubleValue] : -1;
}

// Bấm logo hay tên video trong trình phát là sang trang YouTube: mở bằng Safari, khung này chỉ giữ trình phát.
- (BOOL)webView:(UIWebView *)web shouldStartLoadWithRequest:(NSURLRequest *)r navigationType:(UIWebViewNavigationType)type {
    BOOL page = [r.URL isEqual:r.mainDocumentURL], http = [r.URL.scheme hasPrefix:@"http"];
    if (!page || !http || [r.URL.path hasPrefix:@"/embed/"]) return YES;
    [[UIApplication sharedApplication] openURL:r.URL];
    return NO;
}

- (void)webViewDidFinishLoad:(UIWebView *)web {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(check) object:nil];
    [self performSelector:@selector(check) withObject:nil afterDelay:1.5];
}

// Trên iOS 6, đổi video lúc video trước đang chạy thì có khi trang tải xong mà trình phát không hiện. Tải lại đúng một lần.
- (void)check {
    [_wait stopAnimating];
    if (_again || ![[_web stringByEvaluatingJavaScriptFromString:@"location.pathname.indexOf('/embed/')==0&&!document.getElementById('movie_player')?'1':''"] length]) return;
#ifdef VD_TEST
    FILE *f = fopen("/tmp/vd.log", "a");
    if (f) { fprintf(f, "JS trang trong: %s\n", [[_web stringByEvaluatingJavaScriptFromString:
        @"location.pathname"] UTF8String]); fclose(f); }
#endif
    _again = YES;
    [_wait startAnimating];
    [_web reload];
}

- (void)webView:(UIWebView *)web didFailLoadWithError:(NSError *)e {
    [_wait stopAnimating];
    if (e.code == NSURLErrorCancelled || ![e.domain isEqualToString:NSURLErrorDomain]) return;
    // Khung con (quảng cáo, thống kê) lỗi thì trình phát vẫn chạy; chỉ báo khi chính trang chưa tải được.
    if ([[web stringByEvaluatingJavaScriptFromString:@"!!document.getElementById('player')+''"] isEqualToString:@"true"]) return;
    _error.text = [NSString stringWithFormat:VDL(@"Không tải được trình phát YouTube.\n%@", @"Could not load the YouTube player.\n%@"), e.localizedDescription];
    _error.hidden = NO;
}
@end
