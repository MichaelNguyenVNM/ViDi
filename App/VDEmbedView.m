#import "VDEmbedView.h"
#import "VDSettings.h"
#import "VDTheme.h"
#import <QuartzCore/QuartzCore.h>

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
    UIButton *_play, *_back, *_ahead, *_size, *_off;
    UISlider *_line;
    UILabel *_now, *_all;
    NSTimer *_clock;
    BOOL _dragging, _playing, _resume;
    NSInteger _reloads, _still;         // số lần đã tải lại trang trống; số nhịp trình phát đứng yên chưa chạy
    NSTimeInterval _lastPlaying;        // lần cuối thấy video đang chạy; 0 khi người dùng bấm dừng hoặc đã hết video
    UIWebView *_web;
    UIActivityIndicatorView *_wait;
    UILabel *_error, *_said;
    // iOS 6: tua lúc video chưa kịp chạy thì trình phát tưởng đã tới nơi mà hình vẫn ở chỗ cũ. Nhớ chỗ muốn tới, tua lại cho tới khi hình tới thật.
    NSTimeInterval _want;               // -1: không chờ tua
    NSInteger _hold, _tries;
    CGFloat _aspect;                    // rộng chia cao của video
    BOOL _ready;                        // hình đã chạy được một giây, tua là ăn
    BOOL _idle;                         // đã xin iOS đừng tự tắt màn hình
}

+ (CGFloat)barHeight { return 40; }

// Trang YouTube luôn dựng theo bề rộng của máy.
+ (CGFloat)pageWidth {
    CGSize screen = [UIScreen mainScreen].bounds.size;
    BOOL wide = UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPad && UIInterfaceOrientationIsLandscape([UIApplication sharedApplication].statusBarOrientation);
    return wide ? MAX(screen.width, screen.height) : MIN(screen.width, screen.height);
}

- (CGSize)smallSize:(CGFloat)width {
    CGFloat h = width * 9 / 16, w = MIN(width, h * _aspect);        // hẹp hơn 16:9 thì giữ chiều cao, rộng hơn thì giữ bề rộng
    w = MAX(w, 120);            // đủ chỗ cho ba nút
    return CGSizeMake(ceilf(w), ceilf(w / _aspect) + (_below ? [VDEmbedView barHeight] : 0));
}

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
    _off = [self button:nil label:VDL(@"Tắt", @"Close") action:@selector(tapShut)];
    [_off setTitle:@"✕" forState:UIControlStateNormal];
    _off.hidden = YES;
    _said = [self timeLabel];
    _said.hidden = YES;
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

- (id)initWithVideoId:(NSString *)videoId from:(NSTimeInterval)start {
    if ((self = [super initWithFrame:CGRectZero])) {
        _videoId = [videoId copy];
        _want = start > 0 ? start : -1;
        _time = MAX(0, start);
        _aspect = 16 / 9.0;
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
        NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
        [nc addObserver:self selector:@selector(leaving) name:UIApplicationWillResignActiveNotification object:nil];
        [nc addObserver:self selector:@selector(back) name:UIApplicationDidBecomeActiveNotification object:nil];
        NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:
            [NSString stringWithFormat:@"https://www.youtube.com/embed/%@?playsinline=1&autoplay=1&hl=%@", videoId, VDL(@"vi", @"en")]]];
        [r setValue:kReferer forHTTPHeaderField:@"Referer"];
        [_web loadRequest:r];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height - (_small && !_below ? 0 : [VDEmbedView barHeight]), c = h + [VDEmbedView barHeight] / 2;
    CGRect video = CGRectMake(0, 0, w, h);
    // Khung hẹp hơn trang thì giữ cỡ trang rồi thu cả khung web lại cho vừa.
    // YouTube yêu cầu trình phát rộng và cao ít nhất 200, tính theo trang, nên khung dẹt thì trang phải rộng hơn.
    CGFloat page = MAX([VDEmbedView pageWidth], h > 0 ? 200 * w / h : 0), k = _small && w > 0 && w < page ? w / page : 1;
    _web.transform = CGAffineTransformIdentity;
    _web.bounds = CGRectMake(0, 0, w / k, h / k);
    _web.center = CGPointMake(w / 2, h / 2);
    _web.transform = CGAffineTransformMakeScale(k, k);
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
    _said.frame = CGRectMake(3 * b, c - 10, w - 4 * b, 20);
    if (!_small) return;
    CGFloat y = _below ? h + 4 : h - 40, x = _below ? 0 : 4;
    _play.frame = CGRectMake(x, y, 36, 36);
    _size.frame = CGRectMake(floorf(w / 2) - 18, y, 36, 36);
    _off.frame = CGRectMake(w - 36 - x, y, 36, 36);
}

- (NSString *)js:(NSString *)code {
    // Khung web dùng chung: trang của video trước còn đó cho tới khi trang mới tới, không được đọc nhầm.
    return [_web stringByEvaluatingJavaScriptFromString:[NSString stringWithFormat:
        @"(function(){var p=document.getElementById('movie_player');if(location.pathname!='/embed/%@'||!p||!p.getPlayerState)return '';%@})()", _videoId, code]];
}

- (void)tick {
    NSArray *a = [[self js:@"var v=document.getElementsByTagName('video')[0],l=p.getVideoData&&p.getVideoData().isLive;return [p.getPlayerState(),v&&!l?v.currentTime:p.getCurrentTime(),p.getDuration(),l?1:0,/ad-(showing|interrupting)/.test(p.className)?1:0,document.querySelector('.ytp-error')?1:0,v&&v.videoHeight?v.videoWidth/v.videoHeight:0].join(' ')"] componentsSeparatedByString:@" "];
    // Đang xem thì chạm vào hình không làm gì, đã có thanh điều khiển. Lúc có quảng cáo, chưa chạy được
    // hoặc báo lỗi thì vẫn chạm được, để bấm các nút của YouTube (bỏ qua quảng cáo...).
    _web.userInteractionEnabled = [a count] < 6 || [a[5] boolValue] || [a[0] intValue] < 0 || [a[0] intValue] == 5 || [a[4] boolValue];
    if ([a count] < 6) return;
    _failed = [a[5] boolValue];
    // Trang phải tải lại thì YouTube có khi không tự phát; bấm phát giúp đúng một lần.
    _still = [a[0] intValue] < 0 && !_failed ? _still + 1 : 0;
    if (_still == 8 && _reloads) [self js:@"p.playVideo()"];
    BOOL playing = [a[0] intValue] == 1 || [a[0] intValue] == 3;
    if (playing != _playing) [_play setImage:Glyph(playing ? @"pause" : @"play") forState:UIControlStateNormal];
    _playing = playing;
    if (playing) _lastPlaying = [NSDate timeIntervalSinceReferenceDate];
    else if ([a[0] intValue] == 0) _lastPlaying = 0;
    [self keepAwake:playing];
    // Đang quảng cáo hay báo lỗi thì ba nút xuống dưới hình, để không che nút của YouTube.
    BOOL below = [a[4] boolValue] || _failed;
    if (below != _below) {
        _below = below;
        [self setNeedsLayout];
        if (self.reshaped) self.reshaped();
    }
    CGFloat aspect = [a count] > 6 && ![a[4] boolValue] ? [a[6] doubleValue] : 0;
    if (aspect > 0.3 && aspect < 4 && fabs(aspect - _aspect) > 0.02) {
        _aspect = aspect;
        if (self.reshaped) self.reshaped();
    }
    double all = [a[2] doubleValue];
    _live = [a[3] boolValue];
    BOOL known = all > 0 && isfinite(all) && !_live, ad = [a[4] boolValue];
    int state = [a[0] intValue];
    _running = state == 1 && !ad;
    _ended = state == 0 && !ad;
    if (!ad && (state == 1 || state == 2 || state == 0)) {
        NSTimeInterval at = [a[1] doubleValue];
        _length = known ? all : 0;
        if (_want >= 0 && (fabs(at - _want) < 3 || state == 0 || _tries > 5)) _want = -1;
        if (state == 1 && at >= 1) _ready = YES;
        if (_want < 0) _time = at;
        else if (state == 1 && _ready && --_hold <= 0) {
            [self jump];
            _tries++;
        }
    }
    _line.enabled = known;
    _all.text = known ? Clock(all) : VDL(@"Trực tiếp", @"Live");
    if (!known || _dragging) return;
    _line.maximumValue = all;
    if (ad) return;
    _line.value = _time;
    _now.text = Clock(_time);
}

// iOS dừng trình phát YouTube khi app vào nền. Lúc rời app đang phát thì quay lại phát tiếp; đang tạm dừng thì để yên.
// iPhone dừng video trước khi báo rời app, nên video vừa dừng trong 3 giây mà không do nút dừng cũng tính là đang phát.
- (void)leaving { _resume = [NSDate timeIntervalSinceReferenceDate] - _lastPlaying < 3; }

- (void)back {
    if (_resume) [self performSelector:@selector(playAgain) withObject:nil afterDelay:0.5];
    _resume = NO;
}

// Chuyển giữa trang xem và khung thu nhỏ có lúc khung web rời cửa sổ, iOS có thể dừng hình.
- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window && [NSDate timeIntervalSinceReferenceDate] - _lastPlaying < 3) [self performSelector:@selector(playAgain) withObject:nil afterDelay:0.5];
}

// Chỉ đụng tới khi trạng thái đổi, vì trang đăng nhập cũng dùng cờ này.
- (void)keepAwake:(BOOL)on {
    if (on == _idle) return;
    _idle = on;
    [UIApplication sharedApplication].idleTimerDisabled = on;
}

- (void)playAgain { [self js:@"if(p.getPlayerState()==2)p.playVideo()"]; }

- (void)playOrPause {
    [self js:_playing ? @"p.pauseVideo()" : @"p.playVideo()"];
    if (!_playing) return;
    [self tick];
    _lastPlaying = 0;
}
- (void)tapSize { if (self.toggleFull) self.toggleFull(); }
- (void)tapShut { if (self.shut) self.shut(); }
- (void)dragStart { _dragging = YES; }
- (void)dragMove { _now.text = Clock(_line.value); }

- (void)dragEnd {
    _dragging = NO;
    [self seekTo:_line.value];
}

- (void)seekTo:(NSTimeInterval)time {
    if (_live) { [self js:[NSString stringWithFormat:@"p.seekTo(%.1f,true)", time]]; return; }
    _want = MAX(0, _length > 0 ? MIN(time, _length - 1) : time);
    _tries = 0;
    _time = _want;
    _hold = 0;
    if (_ready) [self jump];
}

- (void)jump {
    _hold = 4;         // nhịp 0,5 giây: đợi 2 giây mới tua lại
    // Trình phát đã tưởng mình ở đó thì bỏ qua lệnh tua, nên những lần sau tua thẳng khung hình.
    [self js:[NSString stringWithFormat:_tries > 0 ? @"document.getElementsByTagName('video')[0].currentTime=%.1f" : @"p.seekTo(%.1f,true)", _want]];
}

- (void)arrange {
    _back.hidden = _ahead.hidden = _small;
    _off.hidden = !_small;
    _now.hidden = _all.hidden = _line.hidden = _small || !_said.hidden;
    [self setNeedsLayout];
}

- (void)setSmall:(BOOL)small {
    if (small == _small) return;
    _small = small;
    // Thu nhỏ thì ba nút là hình tròn nằm trong hình, sát mép dưới.
    self.backgroundColor = small ? [UIColor clearColor] : [UIColor blackColor];
    for (UIButton *b in @[_play, _size, _off]) {
        b.backgroundColor = small ? [UIColor colorWithWhite:0 alpha:0.55] : [UIColor clearColor];
        b.layer.cornerRadius = small ? 18 : 0;
    }
    [self unsay];
}

- (void)say:(NSString *)text {
    if (_small) return;
    _said.text = text;
    _said.hidden = NO;
    [self arrange];
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(unsay) object:nil];
    [self performSelector:@selector(unsay) withObject:nil afterDelay:2];
}

- (void)unsay {
    _said.hidden = YES;
    [self arrange];
}

- (BOOL)webOwns:(UIView *)view { return [view isDescendantOfView:_web]; }

// Phụ đề của chính trình phát YouTube, qua các lệnh mà trang của nó có sẵn.
- (NSArray *)captions {
    NSString *s = [self js:@"if(!p.getOption||!p.loadModule)return '';var l=p.getOption('captions','tracklist');"
        "if(!l||!l.length){if(!p.vdAsked){p.vdAsked=1;p.loadModule('captions')}return ''}"
        "return JSON.stringify(l.map(function(t){return {name:t.displayName||t.languageName||t.languageCode,code:t.languageCode,auto:t.kind=='asr'}}))"];
    NSArray *list = [s length] ? [NSJSONSerialization JSONObjectWithData:[s dataUsingEncoding:NSUTF8StringEncoding] options:0 error:NULL] : nil;
    return [list isKindOfClass:[NSArray class]] && [list count] ? list : nil;
}

- (void)showCaption:(NSDictionary *)track {
    NSString *pick = @"{}";
    if (track) {
        NSData *d = [NSJSONSerialization dataWithJSONObject:@[track[@"code"], track[@"auto"]] options:0 error:NULL];
        pick = [NSString stringWithFormat:@"(p.getOption('captions','tracklist')||[]).filter(function(t){var w=%@;return t.languageCode==w[0]&&(t.kind=='asr')==!!w[1]})[0]||{}",
            [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding]];
    }
    [self js:[NSString stringWithFormat:@"p.setOption('captions','track',%@)", pick]];
}

- (void)setFull:(BOOL)full {
    _full = full;
    [_size setImage:Glyph(full ? @"small" : @"full") forState:UIControlStateNormal];
}

- (void)close {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_clock invalidate];        // timer giữ self
    [self keepAwake:NO];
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

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    if (_web.delegate == self) _web.delegate = nil;
}

- (void)skip:(NSInteger)seconds {
    if (_live) [self js:[NSString stringWithFormat:@"p.seekTo(Math.max(0,p.getCurrentTime()+(%d)),true)", (int)seconds]];
    else if (_length > 0) [self seekTo:_time + seconds];
}

- (void)skipBack { [self skip:-10]; }
- (void)skipAhead { [self skip:10]; }

// Theo khung hình đang phát thật. Phim màn ảnh rộng (640x268) vẫn là mức 360p, nên tính cả bề rộng.
- (NSString *)quality {
    NSString *q = [self js:@"var v=document.getElementsByTagName('video')[0],w=v?v.videoWidth:0,h=v?v.videoHeight:0;if(!w||!h)return '';return (w<h?w:Math.max(h,Math.round(w*9/16)))+'p'"];
    return [q length] ? q : nil;
}

- (NSTimeInterval)playingTime {
    NSString *t = [self js:@"var v=document.getElementsByTagName('video')[0];"
        "if(!v||p.getPlayerState()!=1||/ad-(showing|interrupting)/.test(p.className)||v.webkitDisplayingFullscreen)return -1;return 1"];
    return [t intValue] == 1 ? _time : -1;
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

// Trên iOS 6, đổi video lúc video trước đang chạy thì có khi trang tải xong mà trình phát không hiện. Tải lại tối đa ba lần.
- (void)check {
    [_wait stopAnimating];
    if (_reloads >= 3 || ![[_web stringByEvaluatingJavaScriptFromString:@"location.pathname.indexOf('/embed/')==0&&!document.getElementById('movie_player')?'1':''"] length]) return;
#ifdef VD_TEST
    FILE *f = fopen("/tmp/vd.log", "a");
    if (f) { fprintf(f, "JS trang trong: %s\n", [[_web stringByEvaluatingJavaScriptFromString:
        @"location.pathname"] UTF8String]); fclose(f); }
#endif
    _reloads++;
    _still = 0;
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
