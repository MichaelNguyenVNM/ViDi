#import "VDWatchController.h"
#import "VDMiniPlayer.h"
#import "VDParser.h"
#import "VDPlayer.h"
#import "VDSettings.h"
#import "VDTheme.h"
#import "VDAPI.h"
#import "VDLibrary.h"
#import "VDPanel.h"
#import "VDEmbedView.h"

@interface VDWatchController () <UIGestureRecognizerDelegate>
@end

@implementation VDWatchController {
    VDVideo *_video;
    VDVideo *_shown;                    // video mà danh sách liên quan đang thuộc về
    UIView *_stage;                     // khung đen chứa trình phát
    UILabel *_status;
    UIActivityIndicatorView *_wait;
    UIButton *_retry, *_official;
    VDEmbedView *_embed;                // trình phát của YouTube, khi ViDi không có luồng
    BOOL _full, _keepFull;              // trình phát YouTube đang phủ cả màn hình; đổi về trình phát ViDi thì giữ toàn màn hình
    NSString *_own;                     // video mà người dùng đã chọn quay lại trình phát ViDi
    UILabel *_quality;                  // độ phân giải đang phát, góc phải thanh tiêu đề
    NSTimer *_clock;
    VDDetails *_details;
    NSNumber *_dislikes;
    VDPanel *_panel;
    VDChips *_bar;
    CGFloat _scrolled;
    NSArray *_actions;                  // việc của từng nút dưới tiêu đề
}

static __weak VDWatchController *Newest;     // trang xem mở sau cùng

- (id)initWithVideo:(VDVideo *)video {
    if ((self = [super init])) {
        _video = video;
        self.plain = YES;
        self.hidesBottomBarWhenPushed = YES;
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    _stage = [[UIView alloc] init];
    _stage.backgroundColor = [UIColor blackColor];
    [self.view addSubview:_stage];
    _status = [[UILabel alloc] init];
    _status.numberOfLines = 0;
    _status.textAlignment = NSTextAlignmentCenter;
    _status.font = [UIFont systemFontOfSize:UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPad ? 14 : 12];
    _status.textColor = [UIColor whiteColor];
    _status.backgroundColor = [UIColor clearColor];
    [_stage addSubview:_status];
    _wait = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleWhiteLarge];
    _wait.color = [VDTheme accent];
    _wait.hidesWhenStopped = YES;
    _wait.userInteractionEnabled = NO;
    [_stage addSubview:_wait];
    _retry = [VDTheme buttonWithTitle:VDL(@"Thử lại", @"Try again") target:[VDPlayer shared] action:@selector(retry)];
    _retry.hidden = YES;
    [_stage addSubview:_retry];
    _official = [VDTheme buttonWithTitle:VDL(@"Mở bằng trình phát YouTube", @"Open in YouTube player") target:self action:@selector(openEmbed)];
    _official.titleLabel.font = _retry.titleLabel.font = [UIFont boldSystemFontOfSize:14];
    _official.hidden = YES;
    [_stage addSubview:_official];
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(drag:)];
    pan.delegate = self;
    pan.maximumNumberOfTouches = 1;
    [_stage addGestureRecognizer:pan];
    UITapGestureRecognizer *twice = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapTwice:)];
    twice.numberOfTapsRequired = 2;
    twice.delegate = self;
    [_stage addGestureRecognizer:twice];

    _quality = [[UILabel alloc] initWithFrame:CGRectMake(0, 0, 58, 30)];
    _quality.font = [UIFont boldSystemFontOfSize:14];
    _quality.textAlignment = NSTextAlignmentRight;
    _quality.textColor = [VDTheme accent];
    _quality.backgroundColor = [UIColor clearColor];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithCustomView:_quality];

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(playerChanged) name:VDPlayerDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(messageChanged) name:VDPlayerMessageDidChangeNotification object:nil];
    Newest = self;
    [self open:_video];
}

- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self applyOrientation:self.interfaceOrientation];
    [[VDMiniPlayer shared] hide];
    [[VDPlayer shared] showIn:_stage controls:YES];
    [self playerChanged];
    [_clock invalidate];
    _clock = [NSTimer scheduledTimerWithTimeInterval:2 target:self selector:@selector(showQuality) userInfo:nil repeats:YES];
}

// Lúc viewWillAppear trang chưa có cửa sổ nên chưa tự mở trình phát YouTube được.
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self playerChanged];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [_clock invalidate];   // timer giữ self, phải huỷ thì trang mới được giải phóng
    _clock = nil;
    // Khi vào toàn màn hình hàm này cũng chạy, nên chỉ thu nhỏ khi thật sự rời trang.
    if (![self isMovingFromParentViewController] || [self.navigationController.viewControllers containsObject:self]) return;
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [self closeEmbed];
    if (Newest != self) return;         // trang xem khác đã thay chỗ, trình phát là của trang đó
    VDPlayer *p = [VDPlayer shared];
    if (p.message || ![VDSettings mini]) [p close];
    else if (p.video) [[VDMiniPlayer shared] showFrom:[_stage convertRect:_stage.bounds toView:[VDMiniPlayer container]]];
    [self.navigationController setNavigationBarHidden:NO animated:animated];
}

#pragma mark Chạm hai lần để tua 10 giây

- (void)tapTwice:(UITapGestureRecognizer *)g {
    CGFloat x = [g locationInView:_stage].x, w = _stage.bounds.size.width;
    if (x > w * 0.35 && x < w * 0.65) return;      // giữa khung: để dành cho nút phát của iOS
    [self skip:x < w / 2 ? -10 : 10];
}

- (void)skip:(NSInteger)seconds {
    VDPlayer *p = [VDPlayer shared];
    if (p.loading || p.message) return;
    [p seekTo:p.time + seconds];
    UILabel *l = [[UILabel alloc] init];
    l.text = seconds < 0 ? VDL(@"◀◀ 10 giây", @"◀◀ 10 sec") : VDL(@"10 giây ▶▶", @"10 sec ▶▶");
    l.font = [UIFont boldSystemFontOfSize:15];
    l.textColor = [UIColor whiteColor];
    l.textAlignment = NSTextAlignmentCenter;
    l.backgroundColor = [UIColor colorWithWhite:0 alpha:0.6];
    l.userInteractionEnabled = NO;
    CGSize s = _stage.bounds.size;
    l.frame = CGRectMake(seconds < 0 ? s.width * 0.18 - 55 : s.width * 0.82 - 55, s.height / 2 - 18, 110, 36);
    [_stage addSubview:l];
    [UIView animateWithDuration:0.3 delay:0.5 options:0 animations:^{ l.alpha = 0; } completion:^(BOOL done) { [l removeFromSuperview]; }];
}

// Trình phát của iOS có cử chỉ chạm riêng; cho cả hai cùng nhận.
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other {
    return [g isKindOfClass:[UITapGestureRecognizer class]];
}

#pragma mark Trình phát của YouTube

// Tự mở khi ViDi không có luồng. Người dùng đã chọn "Dùng trình phát ViDi" thì để nguyên thông báo và hai nút.
- (void)openEmbed {
    VDPlayer *p = [VDPlayer shared];
    if (_embed || !p.message || !p.noStream) return;
    _embed = [[VDEmbedView alloc] initWithVideoId:p.video.videoId];
    __weak VDWatchController *weak = self;
    _embed.toggleFull = ^{ [weak toggleFull]; };
    __weak VDEmbedView *embed = _embed;
    [p giveWay:^NSTimeInterval { return embed ? [embed playingTime] : -1; }];
    [_stage addSubview:_embed];
    [self.view setNeedsLayout];
    [self playerChanged];
}

- (void)toggleFull {
    _full = !_full;
    _embed.full = _full;
    [[UIApplication sharedApplication] setStatusBarHidden:_full withAnimation:UIStatusBarAnimationNone];
    [self applyOrientation:self.interfaceOrientation];
}

- (void)closeEmbed {
    if (!_embed) return;
    if (_full) [self toggleFull];
    [_embed close];
    _embed = nil;
    [self.view setNeedsLayout];
}

- (void)useOwnPlayer {
    _own = _video.videoId;
    [[VDPlayer shared] retry];
}

#pragma mark Kéo xuống để thu nhỏ

- (BOOL)gestureRecognizerShouldBegin:(UIPanGestureRecognizer *)g {
    if (![g isKindOfClass:[UIPanGestureRecognizer class]]) return YES;
    if (![VDSettings mini] || _embed) return NO;       // trình phát YouTube có thao tác kéo riêng
    CGPoint v = [g velocityInView:self.view];
    return v.y > 0 && v.y > fabsf(v.x) * 1.5;   // kéo ngang là tua, không phải thu nhỏ
}

- (void)drag:(UIPanGestureRecognizer *)g {
    CGFloat y = MAX(0, [g translationInView:self.view].y), k = MIN(1, y / MAX(1, self.view.bounds.size.height));
    if (g.state == UIGestureRecognizerStateChanged) {
        _stage.transform = CGAffineTransformScale(CGAffineTransformMakeTranslation(0, y), 1 - k * 0.5, 1 - k * 0.5);
        self.table.alpha = 1 - k;
    } else if (g.state == UIGestureRecognizerStateEnded && (y > 90 || [g velocityInView:self.view].y > 700)) {
        [self.navigationController popViewControllerAnimated:NO];
    } else if (g.state == UIGestureRecognizerStateEnded || g.state == UIGestureRecognizerStateCancelled) {
        [UIView animateWithDuration:0.2 animations:^{
            self->_stage.transform = CGAffineTransformIdentity;
            self.table.alpha = 1;
        }];
    }
}

#pragma mark Bố cục

- (BOOL)fillsScreen:(UIInterfaceOrientation)o {
    return _full || (UIInterfaceOrientationIsLandscape(o) && UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone);
}

- (void)applyOrientation:(UIInterfaceOrientation)o {
    [self.navigationController setNavigationBarHidden:[self fillsScreen:o] animated:NO];
    [self.view setNeedsLayout];
}

- (void)willAnimateRotationToInterfaceOrientation:(UIInterfaceOrientation)o duration:(NSTimeInterval)d {
    [super willAnimateRotationToInterfaceOrientation:o duration:d];
    [self applyOrientation:o];
    [self buildHeader];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGSize s = self.view.bounds.size;
    CGFloat h = [self fillsScreen:self.interfaceOrientation] ? s.height : floorf(MIN(s.width * 9 / 16, s.height * 0.6));
    BOOL fills = [self fillsScreen:self.interfaceOrientation];
    if (_embed && !fills) h = MAX(h, 200) + [VDEmbedView barHeight];        // YouTube yêu cầu khung nhúng cao ít nhất 200
    // bounds và center, vì frame không dùng được lúc khung đang bị kéo thu nhỏ.
    _stage.bounds = CGRectMake(0, 0, s.width, h);
    _stage.center = CGPointMake(s.width / 2, h / 2);
    // Điện thoại cầm dọc mà bấm toàn màn hình thì xoay khung, để video rộng hết chiều dài máy.
    if (_full && s.height > s.width && UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone) {
        _stage.bounds = CGRectMake(0, 0, s.height, s.width);
        _stage.transform = CGAffineTransformMakeRotation(M_PI_2);
    } else if (_embed) _stage.transform = CGAffineTransformIdentity;
    _status.frame = CGRectMake(20, 8, s.width - 40, h - 62);
    CGFloat a = 84, b = _official.hidden ? 0 : 212, x = (s.width - a - b - (b ? 8 : 0)) / 2;
    _retry.frame = CGRectMake(x, h - 50, a, 38);
    _official.frame = CGRectMake(x + a + 8, h - 50, b, 38);
    _embed.frame = _stage.bounds;
    _wait.center = CGPointMake(s.width / 2, h / 2);
    self.table.frame = CGRectMake(0, h, s.width, MAX(0, s.height - h));
    _panel.frame = self.table.frame;
}

#pragma mark Video

- (void)open:(VDVideo *)video {
    [[VDPlayer shared] open:video];
    [self playerChanged];
}

- (void)loadRelated {
    _shown = _video;
    _details = nil;
    _dislikes = nil;
    [self showPanel:nil];
    [self.table setContentOffset:CGPointZero animated:NO];
    VDVideo *shown = _video;
    NSString *videoId = _video.videoId;
    self.emptyText = VDL(@"Không có video liên quan.", @"No related videos.");
    __weak VDWatchController *weak = self;
    self.source = ^(NSString *next, VDListBlock done) {
        // Chỉ lấy một trang: token kế tiếp ở đây có thể thuộc phần bình luận.
        [VDAPI details:videoId completion:^(NSArray *v, VDDetails *details, NSError *e) {
            if (v && [VDPlayer shared].video == shown) [VDPlayer shared].related = v;
            done(v, nil, e);
            [weak got:details dislikes:nil for:shown];
        }];
    };
    [self reload];
    if ([VDSettings dislikes]) [VDAPI dislikes:videoId completion:^(NSNumber *n) { [weak got:nil dislikes:n for:shown]; }];
}

- (void)got:(VDDetails *)details dislikes:(NSNumber *)dislikes for:(VDVideo *)video {
    if (video != _shown) return;
    if (details) _details = details;
    if (dislikes) _dislikes = dislikes;
    if (details.avatar) _video.avatar = details.avatar;
    // Mở bằng liên kết mà không có luồng phát thì tên chỉ có ở đây.
    if (details && ![_video.title length]) self.title = _video.title = details.title;
    if (details && ![_video.channel length]) _video.channel = details.channel;
    if (details && ![_video.channelId length]) _video.channelId = details.channelId;
    [self buildHeader];
}

#pragma mark Nút dưới tiêu đề

- (void)showPanel:(VDPanel *)panel {
    [_panel close];
    _panel = panel;
    if (!panel) return;
    panel.frame = self.table.frame;
    [self.view insertSubview:panel belowSubview:_stage];
}

static NSString *Clock(NSInteger t) {
    return t >= 3600 ? [NSString stringWithFormat:@"%d:%02d:%02d", (int)t / 3600, (int)t / 60 % 60, (int)t % 60] : [NSString stringWithFormat:@"%d:%02d", (int)t / 60, (int)t % 60];
}

- (void)openComments { [self showPanel:[[VDCommentsPanel alloc] initWithToken:_details.comments]]; }

- (void)openChapters {
    VDPlayer *p = [VDPlayer shared];
    NSArray *chapters = _details.chapters;
    NSMutableArray *rows = [NSMutableArray array];
    NSInteger now = -1;
    for (NSArray *c in chapters) {
        if ([c[0] doubleValue] <= p.time + 0.5) now = [rows count];
        [rows addObject:[NSString stringWithFormat:@"%@   %@", Clock([c[0] integerValue]), c[1]]];
    }
    [self showPanel:[[VDPickPanel alloc] initWithTitle:VDL(@"Chương", @"Chapters") rows:rows selected:now pick:^(NSInteger i) { [p seekTo:[chapters[i][0] doubleValue]]; }]];
}

- (void)openCaptions {
    VDPlayer *p = [VDPlayer shared];
    NSMutableArray *rows = [NSMutableArray arrayWithObject:VDL(@"Tắt phụ đề", @"Captions off")];
    for (NSDictionary *c in p.captions) [rows addObject:c[@"name"]];
    __weak VDWatchController *weak = self;
    [self showPanel:[[VDPickPanel alloc] initWithTitle:VDL(@"Phụ đề", @"Captions") rows:rows selected:p.caption + 1 pick:^(NSInteger i) {
        [p showCaption:i - 1];
        [weak showPanel:nil];
    }]];
}

- (void)toggleLater {
    VDLibrary *lib = [VDLibrary shared];
    [lib setLater:![lib isLater:_video.videoId] video:_video];
    [self buildHeader];
}

- (void)toggleFollow {
    VDLibrary *lib = [VDLibrary shared];
    VDVideo *c = [[VDVideo alloc] init];
    c.kind = VDKindChannel;
    c.videoId = c.channelId = _video.channelId;
    c.title = _video.channel;
    c.avatar = c.image = _video.avatar;
    [lib setFollows:![lib follows:c.videoId] channel:c];
    [self buildHeader];
}

- (void)restart {
    [[VDPlayer shared] seekTo:0];
    [self buildHeader];
}

// Rời trang xem (video thu nhỏ hoặc dừng, tuỳ cài đặt) rồi mới mở trang kênh.
- (void)openChannel {
    if (![_video.channelId length]) return;
    VDVideo *c = [[VDVideo alloc] init];
    c.kind = VDKindChannel;
    c.videoId = _video.channelId;
    c.title = _video.channel;
    UINavigationController *nav = self.navigationController;
    [nav popViewControllerAnimated:NO];
    UIViewController *top = nav.topViewController;
    if ([top isKindOfClass:[VDChannelController class]] && [top.title isEqualToString:c.title]) return;    // vừa đi từ kênh này sang
    [nav pushViewController:[[VDChannelController alloc] initWithChannel:c] animated:YES];
}

- (VDChips *)actionBar:(CGFloat)w {
    VDPlayer *p = [VDPlayer shared];
    VDLibrary *lib = [VDLibrary shared];
    NSMutableArray *names = [NSMutableArray array], *actions = [NSMutableArray array];
    void (^add)(NSString *, SEL) = ^(NSString *name, SEL action) { [names addObject:name]; [actions addObject:NSStringFromSelector(action)]; };
    if (_embed) add(VDL(@"Dùng trình phát ViDi", @"Use ViDi player"), @selector(useOwnPlayer));
    if (p.resumed > 0) add(VDL(@"Xem từ đầu", @"Start over"), @selector(restart));
    if (_details.comments) add(VDL(@"Bình luận", @"Comments"), @selector(openComments));
    if ([_details.chapters count]) add(VDL(@"Chương", @"Chapters"), @selector(openChapters));
    if ([p.captions count]) add(VDL(@"Phụ đề", @"Captions"), @selector(openCaptions));
    add([lib isLater:_video.videoId] ? VDL(@"✓ Xem sau", @"✓ Watch later") : VDL(@"Xem sau", @"Watch later"), @selector(toggleLater));
    if ([_video.channelId length]) {
        add([lib follows:_video.channelId] ? VDL(@"✓ Đã đăng ký", @"✓ Subscribed") : VDL(@"Đăng ký", @"Subscribe"), @selector(toggleFollow));
        add(VDL(@"Trang kênh", @"Channel"), @selector(openChannel));
    }
    _actions = actions;
    VDChips *bar = [[VDChips alloc] initWithFrame:CGRectMake(0, 0, w, [VDChips height])];
    bar.backgroundColor = [UIColor clearColor];
    bar.selected = -1;
    bar.titles = names;
    __weak VDWatchController *weak = self;
    bar.pick = ^(NSInteger i) { [weak act:i]; };
    return bar;
}

- (void)act:(NSInteger)i {
    if (i < 0 || i >= (NSInteger)[_actions count]) return;
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
    [self performSelector:NSSelectorFromString(_actions[i])];
#pragma clang diagnostic pop
}

- (void)messageChanged { _status.text = [VDPlayer shared].message; }

- (void)playerChanged {
    VDPlayer *p = [VDPlayer shared];
    if (!p.video) return;
    _video = p.video;       // đổi khi người dùng chọn video khác hoặc app tự phát tiếp
    if (_embed && (!p.message || ![_embed.videoId isEqualToString:_video.videoId])) {
        _keepFull = _full && [_embed.videoId isEqualToString:_video.videoId];
        [self closeEmbed];
        _stage.transform = CGAffineTransformIdentity;
    }
    if (_keepFull && !p.loading) {
        _keepFull = NO;
        if (!p.message) [p.movie setFullscreen:YES animated:NO];
    }
    if (_shown != _video) [self loadRelated];
    if (p.loading) [_wait startAnimating]; else [_wait stopAnimating];
    _status.text = p.message;
    _retry.hidden = !p.message;
    _official.hidden = !p.message || !p.noStream;
    [self.view setNeedsLayout];
    if (p.noStream && !_embed && !p.away && self.view.window && ![_own isEqualToString:_video.videoId]) { [self openEmbed]; return; }
    self.title = _video.title;
    [self buildHeader];
    [self showQuality];
}

- (void)showQuality { _quality.text = _embed ? [_embed quality] : [VDPlayer shared].quality; }

- (void)buildHeader {
    CGFloat w = self.view.bounds.size.width, y = 10;
    _scrolled = _bar.contentOffset.x;       // dựng lại thì giữ chỗ đang cuộn
    // Có sẵn bề rộng trước khi thêm nhãn, nếu không nhãn tự giãn gấp đôi và chữ bị cắt ở mép phải.
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, w, 1)];
    header.backgroundColor = [VDTheme panel];
    // "123 lượt xem" và lượt thích chung một dòng, mô tả ở dưới.
    NSMutableArray *meta = [[(_video.meta ?: @"") componentsSeparatedByString:@"\n"] mutableCopy];
    NSMutableArray *counts = [NSMutableArray array];
    if ([meta[0] length]) [counts addObject:meta[0]];
    if ([_details.likes length]) [counts addObject:_details.likes];
    if (_dislikes) {
        NSNumberFormatter *f = [[NSNumberFormatter alloc] init];
        f.numberStyle = NSNumberFormatterDecimalStyle;
        [counts addObject:[NSString stringWithFormat:VDL(@"%@ không thích", @"%@ dislikes"), [f stringFromNumber:_dislikes]]];
    }
    meta[0] = [counts componentsJoinedByString:@" · "];
    NSArray *rows = @[@[_video.title ?: @"", [UIFont boldSystemFontOfSize:16], [VDTheme text], @80],
                      @[_video.channel ?: @"", [UIFont boldSystemFontOfSize:13], [VDTheme accent], @20],
                      @[@"", @"", @"", @0],
                      @[[meta componentsJoinedByString:@"\n"], [UIFont systemFontOfSize:12], [VDTheme dimText], @110]];
    for (NSArray *r in rows) {
        if ([r[3] integerValue] == 0) {
            VDChips *bar = [self actionBar:w];
            bar.contentOffset = CGPointMake(MAX(0, MIN(_scrolled, bar.contentSize.width - w)), 0);
            _bar = bar;
            bar.frame = CGRectMake(0, y - 7, w, [VDChips height]);
            [header addSubview:bar];
            y += [VDChips height] - 9;
            continue;
        }
        if (![r[0] length]) continue;
        CGFloat h = [r[0] sizeWithFont:r[1] constrainedToSize:CGSizeMake(w - 20, [r[3] floatValue])].height;
        UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(10, y, w - 20, h)];
        l.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        l.numberOfLines = 0;
        l.text = r[0];
        l.font = r[1];
        l.textColor = r[2];
        l.backgroundColor = [UIColor clearColor];
        [header addSubview:l];
        y += h + 5;
    }
    header.frame = CGRectMake(0, 0, w, y + 5);
    self.table.tableHeaderView = header;
}

- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)p {
    VDVideo *v = [(VDVideoCell *)[t cellForRowAtIndexPath:p] video];
    if (v) [self open:v];
}
@end
