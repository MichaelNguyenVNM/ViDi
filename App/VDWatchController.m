#import "VDWatchController.h"
#import "VDMiniPlayer.h"
#import "VDParser.h"
#import "VDPlayer.h"
#import "VDSettings.h"
#import "VDTheme.h"

@interface VDWatchController () <UIGestureRecognizerDelegate>
@end

@implementation VDWatchController {
    VDVideo *_video;
    VDVideo *_shown;                    // video mà danh sách liên quan đang thuộc về
    UIView *_stage;                     // khung đen chứa trình phát
    UILabel *_status;
    UIActivityIndicatorView *_wait;
    UIButton *_retry;
    UILabel *_quality;                  // độ phân giải đang phát, góc phải thanh tiêu đề
    NSTimer *_clock;
}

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
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(drag:)];
    pan.delegate = self;
    pan.maximumNumberOfTouches = 1;
    [_stage addGestureRecognizer:pan];

    _quality = [[UILabel alloc] initWithFrame:CGRectMake(0, 0, 58, 30)];
    _quality.font = [UIFont boldSystemFontOfSize:14];
    _quality.textAlignment = NSTextAlignmentRight;
    _quality.textColor = [VDTheme accent];
    _quality.backgroundColor = [UIColor clearColor];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithCustomView:_quality];

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(playerChanged) name:VDPlayerDidChangeNotification object:nil];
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

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [_clock invalidate];   // timer giữ self, phải huỷ thì trang mới được giải phóng
    _clock = nil;
    // Khi vào toàn màn hình hàm này cũng chạy, nên chỉ thu nhỏ khi thật sự rời trang.
    if (![self isMovingFromParentViewController]) return;
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    VDPlayer *p = [VDPlayer shared];
    if (p.message || ![VDSettings mini]) [p close];
    else if (p.video) [[VDMiniPlayer shared] showFrom:[_stage convertRect:_stage.bounds toView:[VDMiniPlayer container]]];
    [self.navigationController setNavigationBarHidden:NO animated:animated];
}

#pragma mark Kéo xuống để thu nhỏ

- (BOOL)gestureRecognizerShouldBegin:(UIPanGestureRecognizer *)g {
    if (![VDSettings mini]) return NO;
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
    return UIInterfaceOrientationIsLandscape(o) && UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone;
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
    // bounds và center, vì frame không dùng được lúc khung đang bị kéo thu nhỏ.
    _stage.bounds = CGRectMake(0, 0, s.width, h);
    _stage.center = CGPointMake(s.width / 2, h / 2);
    _status.frame = CGRectMake(20, 8, s.width - 40, h - 62);
    _retry.frame = CGRectMake(s.width / 2 - 60, h - 50, 120, 38);
    _wait.center = CGPointMake(s.width / 2, h / 2);
    self.table.frame = CGRectMake(0, h, s.width, MAX(0, s.height - h));
}

#pragma mark Video

- (void)open:(VDVideo *)video {
    [[VDPlayer shared] open:video];
    [self playerChanged];
}

- (void)loadRelated {
    _shown = _video;
    [self.table setContentOffset:CGPointZero animated:NO];
    VDVideo *shown = _video;
    NSString *videoId = _video.videoId;
    self.emptyText = VDL(@"Không có video liên quan.", @"No related videos.");
    self.source = ^(NSString *next, VDListBlock done) {
        // Chỉ lấy một trang: token kế tiếp ở đây có thể thuộc phần bình luận.
        [VDAPI related:videoId completion:^(NSArray *v, NSString *n, NSError *e) {
            if (v && [VDPlayer shared].video == shown) [VDPlayer shared].related = v;
            done(v, nil, e);
        }];
    };
    [self reload];
}

- (void)playerChanged {
    VDPlayer *p = [VDPlayer shared];
    if (!p.video) return;
    _video = p.video;       // đổi khi người dùng chọn video khác hoặc app tự phát tiếp
    if (_shown != _video) [self loadRelated];
    if (p.loading) [_wait startAnimating]; else [_wait stopAnimating];
    _status.text = p.message;
    _retry.hidden = !p.message;
    self.title = _video.title;
    [self buildHeader];
    [self showQuality];
}

- (void)showQuality { _quality.text = [VDPlayer shared].quality; }

- (void)buildHeader {
    CGFloat w = self.view.bounds.size.width, y = 10;
    // Có sẵn bề rộng trước khi thêm nhãn, nếu không nhãn tự giãn gấp đôi và chữ bị cắt ở mép phải.
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, w, 1)];
    header.backgroundColor = [VDTheme panel];
    NSArray *rows = @[@[_video.title ?: @"", [UIFont boldSystemFontOfSize:16], [VDTheme text], @80],
                      @[_video.channel ?: @"", [UIFont boldSystemFontOfSize:13], [VDTheme accent], @20],
                      @[_video.meta ?: @"", [UIFont systemFontOfSize:12], [VDTheme dimText], @110]];
    for (NSArray *r in rows) {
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
