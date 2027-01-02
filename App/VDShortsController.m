#import "VDShortsController.h"
#import "VDMiniPlayer.h"
#import "VDParser.h"
#import "VDPlayer.h"
#import "VDSettings.h"
#import "VDTheme.h"
#import <QuartzCore/QuartzCore.h>

@implementation VDShortsController {
    NSArray *_shorts;
    VDVideo *_first;
    UIView *_stage;
    UILabel *_title, *_status, *_paused;
    UIActivityIndicatorView *_wait;
}

- (id)initWithShorts:(NSArray *)shorts at:(VDVideo *)first {
    if ((self = [super init])) {
        _shorts = [shorts copy];
        _first = first;
        self.title = @"Shorts";
        self.hidesBottomBarWhenPushed = YES;
    }
    return self;
}

- (UILabel *)label:(CGFloat)size {
    UILabel *l = [[UILabel alloc] init];
    l.font = [UIFont boldSystemFontOfSize:size];
    l.textColor = [UIColor whiteColor];
    l.backgroundColor = [UIColor clearColor];
    l.shadowColor = [UIColor blackColor];
    l.shadowOffset = CGSizeMake(0, 1);
    l.numberOfLines = 0;
    [self.view addSubview:l];
    return l;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    if ([self respondsToSelector:NSSelectorFromString(@"setEdgesForExtendedLayout:")]) [self setValue:@0 forKey:@"edgesForExtendedLayout"];
    self.view.backgroundColor = [UIColor blackColor];
    _stage = [[UIView alloc] initWithFrame:self.view.bounds];
    _stage.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _stage.userInteractionEnabled = NO;
    [self.view addSubview:_stage];
    _title = [self label:14];
    _status = [self label:14];
    _status.textAlignment = NSTextAlignmentCenter;
    _paused = [self label:54];
    _paused.textAlignment = NSTextAlignmentCenter;
    _paused.text = @"▶";
    _paused.hidden = YES;
    _wait = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleWhiteLarge];
    _wait.color = [VDTheme accent];
    [self.view addSubview:_wait];
    for (NSNumber *way in @[@(UISwipeGestureRecognizerDirectionUp), @(UISwipeGestureRecognizerDirectionDown)]) {
        UISwipeGestureRecognizer *g = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(swipe:)];
        g.direction = [way integerValue];
        [self.view addGestureRecognizer:g];
    }
    [self.view addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tap)]];
    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:self selector:@selector(sync) name:VDPlayerDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(messageChanged) name:VDPlayerMessageDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(sync) name:MPMoviePlayerPlaybackStateDidChangeNotification object:nil];
    [[VDMiniPlayer shared] hide];
    [VDPlayer shared].list = _shorts;
    [[VDPlayer shared] open:_first];
}

- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [VDPlayer shared].embeds = NO;
    [[VDPlayer shared] showIn:_stage controls:NO];
    [self sync];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    if (![self isMovingFromParentViewController]) return;
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [[VDPlayer shared] close];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGSize s = self.view.bounds.size;
    _status.frame = CGRectMake(20, 20, s.width - 40, s.height - 120);
    _paused.frame = CGRectMake(0, s.height / 2 - 40, s.width, 80);
    _wait.center = CGPointMake(s.width / 2, s.height / 2);
    CGFloat h = MIN(60, [_title.text sizeWithFont:_title.font constrainedToSize:CGSizeMake(s.width - 24, 60)].height);
    _title.frame = CGRectMake(12, s.height - h - 14, s.width - 24, h);
}

- (void)messageChanged { _status.text = [VDPlayer shared].message; }

- (void)sync {
    VDPlayer *p = [VDPlayer shared];
    if (!p.video) return;
    _title.text = [p.video.channel length] ? [NSString stringWithFormat:@"%@\n%@", p.video.channel, p.video.title ?: @""] : p.video.title;
    _status.text = p.message;
    if (p.loading) [_wait startAnimating]; else [_wait stopAnimating];
    _paused.hidden = p.loading || p.message || p.movie.playbackState != MPMoviePlaybackStatePaused;
    [self.view setNeedsLayout];
}

- (void)tap {
    VDPlayer *p = [VDPlayer shared];
    if (p.message) { [p retry]; return; }
    if (p.movie.playbackState == MPMoviePlaybackStatePlaying) [p.movie pause]; else [p.movie play];
}

- (void)swipe:(UISwipeGestureRecognizer *)g { [self step:g.direction == UISwipeGestureRecognizerDirectionUp ? 1 : -1]; }

- (void)step:(NSInteger)by {
    if (![[VDPlayer shared] step:by]) return;
    CATransition *t = [CATransition animation];
    t.type = kCATransitionPush;
    t.subtype = by > 0 ? kCATransitionFromTop : kCATransitionFromBottom;
    t.duration = 0.25;
    [_stage.layer addAnimation:t forKey:nil];
}
@end
