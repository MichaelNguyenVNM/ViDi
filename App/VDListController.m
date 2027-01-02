#import "VDListController.h"
#import "VDWatchController.h"
#import "VDAuth.h"
#import "VDParser.h"
#import "VDTheme.h"
#import "VDSettings.h"
#import "VDLibrary.h"
#import "VDPlayer.h"
#import "VDShortsController.h"
#import <QuartzCore/QuartzCore.h>

@implementation VDVideoCell {
    VDImageView *_thumb;
    UIView *_seen;      // vạch đã xem tới đâu
    UILabel *_title, *_sub, *_time;
}

+ (CGFloat)height { return 84; }

static UILabel *Label(CGFloat size, BOOL bold, UIColor *color, NSInteger lines) {
    UILabel *l = [[UILabel alloc] init];
    l.font = bold ? [UIFont boldSystemFontOfSize:size] : [UIFont systemFontOfSize:size];
    l.textColor = color;
    l.backgroundColor = [UIColor clearColor];
    l.numberOfLines = lines;
    return l;
}

- (id)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    if ((self = [super initWithStyle:style reuseIdentifier:reuseIdentifier])) {
        self.backgroundColor = [VDTheme background];
        self.selectedBackgroundView = [[UIView alloc] init];
        self.selectedBackgroundView.backgroundColor = [VDTheme panel];
        _thumb = [[VDImageView alloc] init];
        _thumb.backgroundColor = [VDTheme panel];
        _thumb.layer.cornerRadius = 3;
        _title = Label(14, YES, [VDTheme text], 2);
        _sub = Label(12, NO, [VDTheme dimText], 2);
        _time = Label(11, YES, [UIColor whiteColor], 1);
        _time.backgroundColor = [UIColor colorWithWhite:0 alpha:0.75];
        _time.textAlignment = NSTextAlignmentCenter;
        _seen = [[UIView alloc] init];
        _seen.backgroundColor = [VDTheme accent];
        for (UIView *v in @[_thumb, _title, _sub, _time, _seen]) [self.contentView addSubview:v];
    }
    return self;
}

- (void)setVideo:(VDVideo *)video {
    _video = video;
    _thumb.backgroundColor = video.kind == VDKindChannel ? [UIColor clearColor] : [VDTheme panel];
    [_thumb showItem:video large:NO];
    _title.text = video.title;
    _sub.text = [video.meta length] && [video.channel length] ? [NSString stringWithFormat:@"%@\n%@", video.channel, video.meta] : [video.meta length] ? video.meta : video.channel;
    _time.text = video.duration;
    _time.hidden = ![video.duration length];
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.contentView.bounds.size.width, x = 8 + 121 + 10, tw = w - x - 8;
    _thumb.frame = CGRectMake(8, 8, 121, 68);
    CGFloat timeW = [_time.text sizeWithFont:_time.font].width + 8;
    _time.frame = CGRectMake(8 + 121 - timeW - 3, 8 + 68 - 16 - 6, timeW, 16);
    _seen.frame = CGRectMake(8, 8 + 68 - 3, floorf(121 * [[VDLibrary shared] progress:_video.videoId]), 3);
    CGFloat th = MIN([_title.text sizeWithFont:_title.font constrainedToSize:CGSizeMake(tw, 36)].height, 36);
    _title.frame = CGRectMake(x, 7, tw, th);
    CGFloat sh = [_sub.text sizeWithFont:_sub.font constrainedToSize:CGSizeMake(tw, 32)].height;
    _sub.frame = CGRectMake(x, 7 + th + 2, tw, MIN(sh, 84 - th - 12));
}
@end

// Thẻ lớn: ảnh, ảnh kênh tròn, tiêu đề hai dòng, kênh và lượt xem.
@interface VDCard : UIControl
@property (nonatomic, strong) VDVideo *video;
+ (CGFloat)heightFor:(CGFloat)width;
@end

@implementation VDCard {
    VDImageView *_thumb, *_face;
    UIView *_seen;
    UILabel *_title, *_sub, *_time, *_letter;
}

static const CGFloat kFace = 34, kText = 76;

+ (CGFloat)heightFor:(CGFloat)width { return floorf(width * 9 / 16) + kText; }

- (id)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _thumb = [[VDImageView alloc] init];
        _thumb.backgroundColor = [VDTheme panel];
        _letter = Label(16, YES, [UIColor whiteColor], 1);
        _letter.textAlignment = NSTextAlignmentCenter;
        _letter.layer.cornerRadius = kFace / 2;
        _face = [[VDImageView alloc] init];
        _title = Label(14, YES, [VDTheme text], 2);
        _sub = Label(12, NO, [VDTheme dimText], 2);
        _time = Label(11, YES, [UIColor whiteColor], 1);
        _time.textAlignment = NSTextAlignmentCenter;
        _time.layer.backgroundColor = [UIColor colorWithWhite:0 alpha:0.7].CGColor;
        _time.layer.cornerRadius = 4;
        _seen = [[UIView alloc] init];
        _seen.backgroundColor = [VDTheme accent];
        for (UIView *v in @[_thumb, _letter, _face, _title, _sub, _time, _seen]) [self addSubview:v];
    }
    return self;
}

- (void)setVideo:(VDVideo *)video {
    _video = video;
    self.hidden = !video;
    if (!video) return;
    _thumb.backgroundColor = video.kind == VDKindChannel ? [UIColor clearColor] : [VDTheme panel];
    [_thumb showItem:video large:YES];
    [_face showAvatar:video.avatar];
    NSString *name = [video.channel length] ? video.channel : video.title;
    _letter.text = [[name substringWithRange:[name rangeOfComposedCharacterSequenceAtIndex:0]] uppercaseString];
    NSUInteger sum = 0;
    for (NSUInteger i = 0; i < [name length]; i++) sum = sum * 31 + [name characterAtIndex:i];
    _letter.layer.backgroundColor = [UIColor colorWithHue:(sum % 12) / 12.0 saturation:0.55 brightness:0.55 alpha:1].CGColor;
    _title.text = video.title;
    _sub.text = [video.meta length] && [video.channel length] ? [NSString stringWithFormat:@"%@\n%@", video.channel, video.meta] : [video.meta length] ? video.meta : video.channel;
    _time.text = video.duration;
    _time.hidden = ![video.duration length];
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width, h = floorf(w * 9 / 16), x = kFace + 10, tw = w - x;
    _thumb.frame = CGRectMake(0, 0, w, h);
    _thumb.layer.cornerRadius = w * 0.025;
    CGFloat timeW = [_time.text sizeWithFont:_time.font].width + 10;
    _time.frame = CGRectMake(w - timeW - 6, h - 26, timeW, 18);
    _seen.frame = CGRectMake(0, h - 3, floorf(w * [[VDLibrary shared] progress:_video.videoId]), 3);
    _letter.frame = _face.frame = CGRectMake(0, h + 9, kFace, kFace);
    CGFloat th = MIN([_title.text sizeWithFont:_title.font constrainedToSize:CGSizeMake(tw, 36)].height, 36);
    _title.frame = CGRectMake(x, h + 7, tw, th);
    _sub.frame = CGRectMake(x, h + 7 + th + 1, tw, MIN([_sub.text sizeWithFont:_sub.font constrainedToSize:CGSizeMake(tw, 32)].height, 32));
}

- (void)setHighlighted:(BOOL)on {
    [super setHighlighted:on];
    self.alpha = on ? 0.6 : 1;
}
@end

// Một hàng của lưới.
@interface VDCardRow : UITableViewCell
@property (nonatomic, strong, readonly) NSArray *cards;
@end

@implementation VDCardRow

+ (CGFloat)gap { return UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPad ? 12 : 8; }

- (id)initWithColumns:(NSInteger)columns reuseIdentifier:(NSString *)reuseIdentifier target:(id)target action:(SEL)action {
    if ((self = [super initWithStyle:UITableViewCellStyleDefault reuseIdentifier:reuseIdentifier])) {
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        NSMutableArray *cards = [NSMutableArray array];
        for (NSInteger i = 0; i < columns; i++) {
            VDCard *card = [[VDCard alloc] init];
            [card addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
            [self.contentView addSubview:card];
            [cards addObject:card];
        }
        _cards = cards;
    }
    return self;
}

+ (CGFloat)cardWidth:(CGFloat)width columns:(NSInteger)n { return floorf((width - [self gap] * (n + 1)) / n); }

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat gap = [VDCardRow gap], w = [VDCardRow cardWidth:self.bounds.size.width columns:[_cards count]], x = gap;
    for (VDCard *card in _cards) {
        card.frame = CGRectMake(x, 0, w, [VDCard heightFor:w]);
        x += w + gap;
    }
}
@end

@implementation VDListController {
    CGFloat _width;      // bề rộng mà lưới đang được xếp theo
    NSMutableArray *_videos;
    NSString *_next;
    BOOL _loading;
    NSInteger _round;    // bỏ kết quả của lần tải cũ
    UILabel *_message;
    UIActivityIndicatorView *_spinner;
    UIRefreshControl *_refresh;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    if ([self respondsToSelector:NSSelectorFromString(@"setEdgesForExtendedLayout:")]) [self setValue:@0 forKey:@"edgesForExtendedLayout"];
    _videos = [NSMutableArray array];
    self.view.backgroundColor = [VDTheme background];
    _table = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStylePlain];
    _table.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _table.backgroundColor = [VDTheme background];
    _table.separatorColor = [VDTheme panel];
    self.plain = _plain;
    _table.tableFooterView = [[UIView alloc] init];
    _table.dataSource = self;
    _table.delegate = self;
    [self.view addSubview:_table];
    _refresh = [[UIRefreshControl alloc] init];
    _refresh.tintColor = [VDTheme accent];
    [_refresh addTarget:self action:@selector(reload) forControlEvents:UIControlEventValueChanged];
    [_table addSubview:_refresh];

    _message = [[UILabel alloc] initWithFrame:CGRectInset(self.view.bounds, 24, 0)];
    _message.autoresizingMask = _table.autoresizingMask;
    _message.numberOfLines = 0;
    _message.textAlignment = NSTextAlignmentCenter;
    _message.textColor = [VDTheme dimText];
    _message.backgroundColor = [UIColor clearColor];
    _message.userInteractionEnabled = NO;
    [self.view addSubview:_message];
    _spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleWhiteLarge];
    _spinner.color = [VDTheme accent];
    _spinner.hidesWhenStopped = YES;
    _spinner.center = CGPointMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds));
    _spinner.autoresizingMask = UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin |
                                UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
    [self.view addSubview:_spinner];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    NSIndexPath *p = [_table indexPathForSelectedRow];
    if (p) [_table deselectRowAtIndexPath:p animated:animated];
}

// iOS 6 không tự bỏ tham chiếu: bảng còn trên màn hình mà trang đã mất thì app sập.
- (void)dealloc {
    _table.dataSource = nil;
    _table.delegate = nil;
}

- (void)setPlain:(BOOL)plain {
    _plain = plain;
    _table.separatorStyle = plain ? UITableViewCellSeparatorStyleSingleLine : UITableViewCellSeparatorStyleNone;
}

- (void)clearWithMessage:(NSString *)message {
    _round++;
    _loading = NO;
    _next = nil;
    [_videos removeAllObjects];
    [_table reloadData];
    [_spinner stopAnimating];
    [_refresh endRefreshing];
    _message.text = message;
}

- (void)reload {
    if (!self.source) { [_refresh endRefreshing]; return; }
    _round++;
    _loading = NO;
    _next = nil;
    _message.text = nil;
    if (!_refresh.refreshing) {
        [_videos removeAllObjects];
        [_table reloadData];
        [_spinner startAnimating];
    }
    [self loadPage:nil];
}

- (void)loadPage:(NSString *)next {
    if (_loading) return;
    _loading = YES;
    NSInteger round = _round;
    self.source(next, ^(NSArray *videos, NSString *token, NSError *error) {
        if (round != self->_round) return;
        self->_loading = NO;
        [self->_spinner stopAnimating];
        [self->_refresh endRefreshing];
        if (error) {
            self->_next = nil;
            if (![self->_videos count]) self->_message.text = [NSString stringWithFormat:VDL(@"%@\n\nKéo xuống để thử lại.", @"%@\n\nPull down to try again."), error.localizedDescription];
            return;
        }
        if (!next) [self->_videos removeAllObjects];
        NSSet *known = [NSSet setWithArray:[self->_videos valueForKey:@"videoId"]];
        NSUInteger before = [self->_videos count];
        for (VDVideo *v in videos) if (![known containsObject:v.videoId]) [self->_videos addObject:v];
        // Trang không có gì mới thì dừng, tránh tải vòng lặp vô tận.
        self->_next = [self->_videos count] > before ? token : nil;
        [self->_table reloadData];
        self->_message.text = [self->_videos count] ? nil : (self.emptyText ?: VDL(@"Không có video nào.", @"No videos."));
    });
}

// iPad ngang 3 cột, iPad dọc 2; iPhone ngang 2, iPhone dọc 1.
- (NSInteger)columns {
    CGFloat least = UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPad ? 300 : 230;
    return self.plain ? 1 : MAX(1, (NSInteger)(_table.bounds.size.width / least));
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (self.plain || _width == _table.bounds.size.width) return;
    _width = _table.bounds.size.width;
    [_table reloadData];
}

- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s {
    NSInteger n = [self columns];
    return ([_videos count] + n - 1) / n;
}

- (CGFloat)tableView:(UITableView *)t heightForRowAtIndexPath:(NSIndexPath *)p {
    if (self.plain) return [VDVideoCell height];
    return [VDCard heightFor:[VDCardRow cardWidth:t.bounds.size.width columns:[self columns]]] + 8;
}

- (void)tapCard:(VDCard *)card { [self openItem:card.video]; }

- (void)openItem:(VDVideo *)item {
    UIViewController *next;
    if (item.kind == VDKindChannel) next = [[VDChannelController alloc] initWithChannel:item];
    else if (item.kind == VDKindPlaylist) next = [[VDPlaylistController alloc] initWithPlaylist:item];
    else if (item.kind == VDKindShort) {
        NSArray *shorts = [_videos filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"kind == %d", VDKindShort]];
        next = [[VDShortsController alloc] initWithShorts:shorts at:item];
    } else {
        // Chính _videos chứ không phải bản sao: cuộn tải thêm thì danh sách phát cũng dài thêm.
        [VDPlayer shared].list = self.sequential ? _videos : nil;
        next = [[VDWatchController alloc] initWithVideo:item];
    }
    [self.navigationController pushViewController:next animated:YES];
}

- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p {
    if (!self.plain) {
        NSInteger n = [self columns];
        NSString *kind = [NSString stringWithFormat:@"cards%d", (int)n];
        VDCardRow *row = [t dequeueReusableCellWithIdentifier:kind];
        if (!row) row = [[VDCardRow alloc] initWithColumns:n reuseIdentifier:kind target:self action:@selector(tapCard:)];
        for (NSInteger i = 0; i < n; i++) {
            NSUInteger k = p.row * n + i;
            [row.cards[i] setVideo:k < [_videos count] ? _videos[k] : nil];
        }
        return row;
    }
    VDVideoCell *c = [t dequeueReusableCellWithIdentifier:@"video"];
    if (!c) c = [[VDVideoCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"video"];
    c.video = _videos[p.row];
    return c;
}

- (void)tableView:(UITableView *)t willDisplayCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)p {
    cell.backgroundColor = [VDTheme background];
    if (_next && !_loading && (p.row + 3) * [self columns] >= (NSInteger)[_videos count]) [self loadPage:_next];
}

- (void)openAt:(NSInteger)index {
    if (index >= 0 && index < (NSInteger)[_videos count]) [self openItem:_videos[index]];
}

- (BOOL)tableView:(UITableView *)t canEditRowAtIndexPath:(NSIndexPath *)p {
    return self.plain && self.remove && p.row < (NSInteger)[_videos count] && (!self.canRemove || self.canRemove(_videos[p.row]));
}
- (NSString *)tableView:(UITableView *)t titleForDeleteConfirmationButtonForRowAtIndexPath:(NSIndexPath *)p { return VDL(@"Xoá", @"Delete"); }
- (void)tableView:(UITableView *)t commitEditingStyle:(UITableViewCellEditingStyle)style forRowAtIndexPath:(NSIndexPath *)p {
    if (style != UITableViewCellEditingStyleDelete || p.row >= (NSInteger)[_videos count]) return;
    VDVideo *gone = _videos[p.row];
    [_videos removeObjectAtIndex:p.row];
    [t deleteRowsAtIndexPaths:@[p] withRowAnimation:UITableViewRowAnimationLeft];
    self.remove(gone);
}

- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)p { if (self.plain) [self openAt:p.row]; }
@end

#pragma mark - Trang chủ

@implementation VDHomeController {
    VDChips *_chips;
    NSArray *_topics;     // @[tên, từ khoá]; từ khoá rỗng là trang đề xuất cá nhân
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.title = @"ViDi";     // vẫn cần cho nút lùi của màn hình xem
    self.navigationItem.titleView = [[UIView alloc] init];
    UIView *logo = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 110, 32)];
    UIImageView *mark = [[UIImageView alloc] initWithImage:[UIImage imageNamed:@"Icon.png"]];
    mark.frame = CGRectMake(0, 2, 28, 28);
    UILabel *name = Label(21, YES, [VDTheme text], 1);
    name.text = @"ViDi";
    name.frame = CGRectMake(35, 0, 75, 32);
    [logo addSubview:mark];
    [logo addSubview:name];
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithCustomView:logo];
    UIButton *find = [UIButton buttonWithType:UIButtonTypeCustom];
    find.frame = CGRectMake(0, 0, 44, 44);
    find.accessibilityLabel = VDL(@"Tìm kiếm", @"Search");
    [find setImage:[VDTheme icon:@"tab-search"] forState:UIControlStateNormal];
    [find addTarget:self action:@selector(goSearch) forControlEvents:UIControlEventTouchUpInside];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithCustomView:find];
    _chips = [[VDChips alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, [VDChips height])];
    __weak VDHomeController *weak = self;
    _chips.pick = ^(NSInteger i) { [weak loadTopic]; };
    self.table.tableHeaderView = _chips;
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(rebuild) name:VDAuthDidChangeNotification object:nil];
    [self rebuild];
}

- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }

- (void)rebuild {
    NSMutableArray *t = [@[@[VDL(@"Âm nhạc", @"Music"), VDL(@"nhạc mới", @"new music")], @[VDL(@"Tin tức", @"News"), VDL(@"tin tức hôm nay", @"news today")], @[VDL(@"Bóng đá", @"Football"), VDL(@"highlight bóng đá", @"football highlights")],
                           @[VDL(@"Trò chơi", @"Gaming"), @"gameplay"], @[VDL(@"Hài", @"Comedy"), VDL(@"hài mới", @"comedy")], @[VDL(@"Công nghệ", @"Tech"), VDL(@"đánh giá công nghệ", @"tech review")],
                           @[VDL(@"Nấu ăn", @"Cooking"), VDL(@"nấu ăn ngon", @"cooking")], @[VDL(@"Máy cũ", @"Old devices"), VDL(@"iOS 6 iPhone cũ", @"old iPhone iOS 6")]] mutableCopy];
    if ([VDAuth shared].signedIn) [t insertObject:@[VDL(@"Đề xuất", @"For you"), @""] atIndex:0];
    _topics = t;
    _chips.titles = VDNames(t);
    _chips.selected = 0;
    [self loadTopic];
}

- (void)goSearch { self.tabBarController.selectedIndex = 1; }

- (void)loadTopic {
    NSString *query = _topics[_chips.selected][1];
    self.source = ^(NSString *next, VDListBlock done) {
        if ([query length]) [VDAPI search:query next:next completion:done];
        else [VDAPI personal:@"FEwhat_to_watch" next:next completion:done];
    };
    [self reload];
}
@end

#pragma mark - Tìm kiếm

// youtu.be/ID, watch?v=ID, shorts/ID, live/ID
static NSString *VideoIdInLink(NSString *text) {
    if ([text rangeOfString:@"youtu"].location == NSNotFound) return nil;
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:@"(?:youtu\\.be/|[?&]v=|/shorts/|/live/|/embed/)([A-Za-z0-9_-]{11})" options:0 error:NULL];
    NSTextCheckingResult *m = [re firstMatchInString:text options:0 range:NSMakeRange(0, [text length])];
    return m ? [text substringWithRange:[m rangeAtIndex:1]] : nil;
}

// Danh sách từ khoá gợi ý, phủ lên kết quả khi đang gõ.
@interface VDHintTable : UITableView <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, copy) NSArray *hints;
@property (nonatomic, copy) void (^pick)(NSString *hint);
@end

@implementation VDHintTable

- (id)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame style:UITableViewStylePlain])) {
        self.backgroundColor = [VDTheme background];
        self.separatorColor = [VDTheme panel];
        self.tableFooterView = [[UIView alloc] init];
        self.dataSource = self;
        self.delegate = self;
        self.hidden = YES;
    }
    return self;
}

- (void)setHints:(NSArray *)hints {
    _hints = [hints copy];
    self.hidden = ![hints count];
    [self reloadData];
    self.contentOffset = CGPointZero;
}

- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return [_hints count]; }

- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p {
    UITableViewCell *c = [t dequeueReusableCellWithIdentifier:@"hint"];
    if (!c) {
        c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"hint"];
        c.textLabel.font = [UIFont systemFontOfSize:16];
        c.textLabel.textColor = c.textLabel.highlightedTextColor = [VDTheme text];
        c.textLabel.backgroundColor = [UIColor clearColor];
        c.selectedBackgroundView = [[UIView alloc] init];
        c.selectedBackgroundView.backgroundColor = [VDTheme panel];
    }
    c.textLabel.text = _hints[p.row];
    return c;
}

- (void)tableView:(UITableView *)t willDisplayCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)p {
    cell.backgroundColor = [VDTheme background];
}

- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)p { if (_pick) _pick(_hints[p.row]); }
@end

@implementation VDSearchController {
    UISearchBar *_bar;
    VDHintTable *_hints;
    VDChips *_chips;
    NSString *_query;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = VDL(@"Tìm kiếm", @"Search");
    _bar = [[UISearchBar alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 44)];
    _bar.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    _bar.barStyle = [VDSettings light] ? UIBarStyleDefault : UIBarStyleBlack;
    _bar.tintColor = [VDTheme panel];
    _bar.placeholder = VDL(@"Tìm video hoặc dán liên kết", @"Search or paste a link");
    _bar.autocorrectionType = UITextAutocorrectionTypeNo;
    _bar.delegate = self;
    [self.view addSubview:_bar];
    CGRect f = self.view.bounds;
    f.origin.y = 44;
    f.size.height -= 44;
    _chips = [[VDChips alloc] initWithFrame:CGRectMake(0, 44, f.size.width, [VDChips height])];
    _chips.titles = VDNames([VDSearchController filters]);
    __weak VDSearchController *me = self;
    _chips.pick = ^(NSInteger i) { [me runQuery]; };
    [self.view addSubview:_chips];
    self.table.frame = CGRectMake(0, 44 + [VDChips height], f.size.width, f.size.height - [VDChips height]);
    [self clearWithMessage:VDL(@"Nhập từ khoá để bắt đầu.", @"Type something to start.")];

    _hints = [[VDHintTable alloc] initWithFrame:f];
    _hints.autoresizingMask = self.table.autoresizingMask;
    __weak VDSearchController *weak = self;
    _hints.pick = ^(NSString *hint) { [weak searchFor:hint]; };
    [self.view addSubview:_hints];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(keyboardMoved:) name:UIKeyboardDidChangeFrameNotification object:nil];
}

- (void)dealloc {
    _bar.delegate = nil;
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

// Chừa phần bị bàn phím che, để cuộn tới được gợi ý cuối.
- (void)keyboardMoved:(NSNotification *)n {
    CGRect k = [_hints.superview convertRect:[n.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue] fromView:nil];
    CGRect covered = CGRectIntersection(_hints.frame, k);
    _hints.contentInset = _hints.scrollIndicatorInsets = UIEdgeInsetsMake(0, 0, CGRectIsNull(covered) ? 0 : covered.size.height, 0);
}

- (void)searchBar:(UISearchBar *)bar textDidChange:(NSString *)text { [self scheduleHints]; }
- (void)searchBarTextDidBeginEditing:(UISearchBar *)bar { [self scheduleHints]; }
- (void)searchBarTextDidEndEditing:(UISearchBar *)bar {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(loadHints) object:nil];
    _hints.hints = nil;
}

// Đợi ngừng gõ một chút rồi mới hỏi, để không gửi yêu cầu cho từng phím.
- (void)scheduleHints {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(loadHints) object:nil];
    if ([self hintText]) [self performSelector:@selector(loadHints) withObject:nil afterDelay:0.25];
    else _hints.hints = nil;
}

// nil nếu không nên hỏi gợi ý: ô trống, liên kết, đã tắt trong cài đặt, hoặc không còn gõ.
- (NSString *)hintText {
    NSString *text = [_bar.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    return [VDSettings hints] && [_bar isFirstResponder] && [text length] && [text rangeOfString:@"://"].location == NSNotFound && !VideoIdInLink(text) ? text : nil;
}

- (void)loadHints {
    NSString *text = [self hintText];
    if (!text) return;
    [VDAPI hints:text completion:^(NSArray *hints) {
        // Chữ đã đổi thì bỏ; lỗi mạng thì giữ gợi ý cũ.
        if (hints && [text isEqualToString:[self hintText]]) self->_hints.hints = hints;
    }];
}

- (void)searchFor:(NSString *)query {
    _bar.text = query;
    [self searchBarSearchButtonClicked:_bar];
}

- (void)searchBarSearchButtonClicked:(UISearchBar *)bar {
    [bar resignFirstResponder];
    NSString *query = [bar.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (![query length]) return;
    NSString *linked = VideoIdInLink(query);
    if (linked) {
        VDVideo *v = [[VDVideo alloc] init];
        v.videoId = linked;
        [self.navigationController pushViewController:[[VDWatchController alloc] initWithVideo:v] animated:YES];
        return;
    }
    _query = query;
    [self runQuery];
}

// @[tên, params của YouTube, loại mục giữ lại (-1: tất cả trừ Shorts)]
+ (NSArray *)filters {
    return @[@[VDL(@"Tất cả", @"All"), @"", @-1], @[VDL(@"Xem nhiều", @"Most viewed"), @"CAM%3D", @(VDKindVideo)],
             @[VDL(@"Hôm nay", @"Today"), @"EgIIAg%3D%3D", @(VDKindVideo)], @[VDL(@"Tuần này", @"This week"), @"EgIIAw%3D%3D", @(VDKindVideo)],
             @[VDL(@"Tháng này", @"This month"), @"EgIIBA%3D%3D", @(VDKindVideo)], @[VDL(@"Dài trên 20 phút", @"Over 20 min"), @"EgIYAg%3D%3D", @(VDKindVideo)],
             @[VDL(@"Trực tiếp", @"Live"), @"EgJAAQ%3D%3D", @(VDKindVideo)], @[VDL(@"Kênh", @"Channels"), @"EgIQAg%3D%3D", @(VDKindChannel)],
             @[VDL(@"Danh sách phát", @"Playlists"), @"EgIQAw%3D%3D", @(VDKindPlaylist)], @[@"Shorts", @"EgIYAQ%3D%3D", @(VDKindShort)]];
}

- (void)runQuery {
    NSString *query = _query;
    if (!query) return;
    NSArray *f = [VDSearchController filters][_chips.selected];
    NSString *params = [f[1] length] ? f[1] : nil;
    NSInteger kind = [f[2] integerValue];
    self.source = ^(NSString *next, VDListBlock done) { [VDAPI search:query filter:params kind:kind next:next completion:done]; };
    self.emptyText = [NSString stringWithFormat:VDL(@"Không tìm thấy video nào cho “%@”.", @"No videos found for “%@”."), query];
    [self reload];
}

- (void)scrollViewWillBeginDragging:(UIScrollView *)scrollView { [_bar resignFirstResponder]; }
@end

#pragma mark - Kênh và danh sách phát

@implementation VDChannelController {
    VDVideo *_channel;
    NSArray *_tabs;
    VDChips *_chips;
    UIButton *_follow;
}

- (id)initWithChannel:(VDVideo *)channel {
    if ((self = [super init])) {
        _channel = channel;
        self.title = channel.kind == VDKindChannel ? channel.title : channel.channel;
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    __weak VDChannelController *weak = self;
    NSString *channelId = _channel.videoId;
    // Lần tải đầu lấy thông tin kênh và các tab, rồi mới tải tab video.
    self.source = ^(NSString *next, VDListBlock done) {
        [VDAPI channel:channelId info:^(VDVideo *channel, NSArray *tabs, NSError *error) {
            if (error || ![tabs count]) { done(error ? nil : @[], nil, error); return; }
            [weak show:channel tabs:tabs];
        }];
    };
    [self reload];
}

- (void)show:(VDVideo *)channel tabs:(NSArray *)tabs {
    _channel = channel;
    _tabs = tabs;
    self.title = channel.title;
    CGFloat w = self.view.bounds.size.width;
    UIView *head = [[UIView alloc] initWithFrame:CGRectMake(0, 0, w, 72 + [VDChips height])];
    VDImageView *face = [[VDImageView alloc] initWithFrame:CGRectMake(12, 10, 56, 56)];
    [face showAvatar:channel.avatar];
    [head addSubview:face];
    _follow = [VDTheme buttonWithTitle:@"" target:self action:@selector(toggleFollow)];
    _follow.titleLabel.font = [UIFont boldSystemFontOfSize:13];
    _follow.frame = CGRectMake(w - 112, 22, 100, 32);
    _follow.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    [head addSubview:_follow];
    UILabel *name = Label(16, YES, [VDTheme text], 1), *sub = Label(12, NO, [VDTheme dimText], 2);
    name.frame = CGRectMake(78, 12, w - 78 - 122, 20);
    sub.frame = CGRectMake(78, 33, w - 78 - 122, 32);
    name.autoresizingMask = sub.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    name.text = channel.title;
    sub.text = channel.meta;
    [head addSubview:name];
    [head addSubview:sub];
    _chips = [[VDChips alloc] initWithFrame:CGRectMake(0, 72, w, [VDChips height])];
    _chips.titles = VDNames(tabs);
    __weak VDChannelController *weak = self;
    _chips.pick = ^(NSInteger i) { [weak loadTab]; };
    [head addSubview:_chips];
    self.table.tableHeaderView = head;
    [self showFollow];
    [self loadTab];
}

- (void)showFollow {
    BOOL on = [[VDLibrary shared] follows:_channel.videoId];
    [_follow setTitle:on ? VDL(@"Đã đăng ký", @"Subscribed") : VDL(@"Đăng ký", @"Subscribe") forState:UIControlStateNormal];
    _follow.alpha = on ? 0.6 : 1;
}

- (void)toggleFollow {
    [[VDLibrary shared] setFollows:![[VDLibrary shared] follows:_channel.videoId] channel:_channel];
    [self showFollow];
}

- (void)loadTab {
    NSString *channelId = _channel.videoId, *params = _tabs[_chips.selected][1], *name = _channel.title, *avatar = _channel.avatar;
    self.source = ^(NSString *next, VDListBlock done) {
        [VDAPI channel:channelId params:params next:next completion:^(NSArray *videos, NSString *token, NSError *error) {
            // Trang kênh không ghi lại tên kênh ở từng video.
            for (VDVideo *v in videos) { if (![v.channel length]) v.channel = name; if (!v.avatar) v.avatar = avatar; }
            done(videos, token, error);
        }];
    };
    [self reload];
}
@end

@implementation VDPlaylistController {
    VDVideo *_list;
}

- (id)initWithPlaylist:(VDVideo *)list {
    if ((self = [super init])) {
        _list = list;
        self.title = list.title;
        self.plain = YES;
        self.sequential = YES;
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    NSString *listId = _list.videoId;
    BOOL mine = self.mine;
    self.source = ^(NSString *next, VDListBlock done) {
        if (mine) [VDAPI personal:[listId hasPrefix:@"VL"] ? listId : [@"VL" stringByAppendingString:listId] next:next completion:done];
        else [VDAPI playlist:listId next:next completion:done];
    };
    [self reload];
}
@end

#pragma mark - Thư viện trong máy

@implementation VDLibraryController {
    VDChips *_chips;
    NSArray *_parts;      // tên các phần, theo thứ tự nút
    BOOL _stale;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = VDL(@"Thư viện", @"Library");
    _chips = [[VDChips alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, [VDChips height])];
    __weak VDLibraryController *weak = self;
    _chips.pick = ^(NSInteger i) { [weak load]; };
    self.table.tableHeaderView = _chips;
    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:self selector:@selector(rebuild) name:VDAuthDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(libraryChanged) name:VDLibraryDidChangeNotification object:nil];
    [self rebuild];
}

- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }

- (void)rebuild {
    NSMutableArray *parts = [@[@[VDL(@"Video mới", @"New videos"), @"new"], @[VDL(@"Kênh đăng ký", @"Subscriptions"), @"channels"],
                               @[VDL(@"Xem sau", @"Watch later"), @"later"], @[VDL(@"Lịch sử", @"History"), @"history"]] mutableCopy];
    if ([VDAuth shared].signedIn) [parts insertObject:@[VDL(@"Danh sách phát", @"Playlists"), @"lists"] atIndex:2];
    else [VDLibrary shared].accountChannels = nil;
    if ([VDAuth shared].signedIn) [VDAPI personal:@"FEchannels" kind:VDKindChannel next:nil completion:^(NSArray *c, NSString *next, NSError *error) {
        if (!error && [VDAuth shared].signedIn) [VDLibrary shared].accountChannels = [c valueForKey:@"videoId"];
    }];
    _parts = parts;
    _chips.titles = VDNames(parts);
    _chips.selected = 0;
    [self load];
}

// Chỉ tải lại khi người dùng quay về đây: danh sách không nhảy lúc đang vuốt xoá.
- (void)libraryChanged { if (!self.view.window) _stale = YES; }

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    if (_stale) [self load];
    _stale = NO;
    [self.table reloadData];     // vạch đã xem
}

- (NSString *)part { return _parts[_chips.selected][1]; }

// Mỗi mục gồm phần lưu trong máy, rồi tới phần của tài khoản YouTube nếu đã đăng nhập.
// Video xem bằng ViDi không vào lịch sử tài khoản, nên bỏ bên nào cũng thiếu.
- (void)show:(NSArray *(^)(void))local account:(NSString *)browseId kind:(NSInteger)kind {
    BOOL signedIn = [VDAuth shared].signedIn;
    self.canRemove = ^BOOL(VDVideo *v) { return [[local() valueForKey:@"videoId"] containsObject:v.videoId]; };
    self.source = ^(NSString *next, VDListBlock done) {
        if (!signedIn) { done(local(), nil, nil); return; }
        [VDAPI personal:browseId kind:kind next:next completion:^(NSArray *items, NSString *token, NSError *error) {
            NSArray *mine = next ? @[] : local();
            if (!error && kind == VDKindChannel) [VDLibrary shared].accountChannels = [items valueForKey:@"videoId"];
            if (error && [mine count]) { done(mine, nil, nil); return; }      // mất mạng vẫn xem được phần trong máy
            if (error) { done(nil, nil, error); return; }
            NSSet *known = [NSSet setWithArray:[mine valueForKey:@"videoId"]];
            NSMutableArray *all = [mine mutableCopy];
            for (VDVideo *v in items) if (![known containsObject:v.videoId]) [all addObject:v];
            done(all, token, nil);
        }];
    };
}

- (void)load {
    NSString *part = [self part];
    VDLibrary *lib = [VDLibrary shared];
    BOOL signedIn = [VDAuth shared].signedIn;
    self.plain = ![part isEqualToString:@"new"] && ![part isEqualToString:@"lists"];
    self.sequential = [part isEqualToString:@"later"];
    self.remove = nil;
    self.canRemove = nil;
    if ([part isEqualToString:@"new"]) {
        self.emptyText = signedIn || [lib.channels count] ? nil : VDL(@"Mở một kênh và bấm Đăng ký để thấy video mới ở đây.\nHoặc đăng nhập ở tab Tài khoản để lấy các kênh bạn đã đăng ký.", @"Open a channel and tap Subscribe to see its new videos here.\nOr sign in on the Account tab to use your YouTube subscriptions.");
        self.source = ^(NSString *next, VDListBlock done) {
            NSArray *own = [lib.channels filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(VDVideo *c, NSDictionary *b) { return ![lib.accountChannels containsObject:c.videoId]; }]];
            if (!signedIn) { [VDAPI latestOf:own completion:done]; return; }
            [VDAPI personal:@"FEsubscriptions" next:next completion:^(NSArray *items, NSString *token, NSError *error) {
                if (next || ![own count]) { done(items, token, error); return; }
                [VDAPI latestOf:own completion:^(NSArray *extra, NSString *none, NSError *e) {
                    if (error) { done([extra count] ? extra : nil, nil, [extra count] ? nil : error); return; }
                    // Cả hai đều mới nhất trước: xen kẽ từng video.
                    NSMutableArray *all = [NSMutableArray array];
                    NSMutableSet *seen = [NSMutableSet set];
                    for (NSUInteger i = 0; i < MAX([items count], [extra count]); i++)
                        for (NSArray *side in @[items ?: @[], extra ?: @[]])
                            if (i < [side count] && ![seen containsObject:[side[i] videoId]]) { [all addObject:side[i]]; [seen addObject:[side[i] videoId]]; }
                    done(all, token, nil);
                }];
            }];
        };
    } else if ([part isEqualToString:@"channels"]) {
        self.emptyText = VDL(@"Chưa đăng ký kênh nào.", @"No subscriptions yet.");
        [self show:^{ return lib.channels; } account:@"FEchannels" kind:VDKindChannel];
        self.remove = ^(VDVideo *v) { [lib setFollows:NO channel:v]; };
    } else if ([part isEqualToString:@"lists"]) {
        self.emptyText = VDL(@"Tài khoản chưa có danh sách phát nào.", @"This account has no playlists yet.");
        [self show:^{ return @[]; } account:@"FEplaylist_aggregation" kind:VDKindPlaylist];
    } else if ([part isEqualToString:@"later"]) {
        self.emptyText = VDL(@"Bấm “Xem sau” ở trang xem video để lưu vào đây.", @"Tap “Watch later” on a video page to save it here.");
        [self show:^{ return lib.later; } account:@"VLWL" kind:VDKindVideo];
        self.remove = ^(VDVideo *v) { [lib setLater:NO video:v]; };
    } else {
        self.emptyText = [VDSettings history] ? VDL(@"Chưa xem video nào.", @"Nothing watched yet.") : VDL(@"Lịch sử trong máy đang tắt.", @"On-device history is off.");
        [self show:^{ return lib.history; } account:@"FEhistory" kind:VDKindVideo];
        self.remove = ^(VDVideo *v) { [lib removeHistory:v.videoId]; };
    }
    [self reload];
}

// Danh sách phát của tài khoản có thể ở chế độ riêng tư, nên phải mở bằng tài khoản.
- (void)openItem:(VDVideo *)item {
    if (item.kind != VDKindPlaylist) { [super openItem:item]; return; }
    VDPlaylistController *next = [[VDPlaylistController alloc] initWithPlaylist:item];
    next.mine = YES;
    [self.navigationController pushViewController:next animated:YES];
}
@end

#pragma mark - Trang cá nhân

@implementation VDPersonalController {
    NSString *_browseId;
}

- (id)initWithTitle:(NSString *)title browseId:(NSString *)browseId {
    if ((self = [super init])) {
        self.title = title;
        _browseId = [browseId copy];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(authChanged) name:VDAuthDidChangeNotification object:nil];
    [self authChanged];
}

- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }

- (void)authChanged {
    if (![VDAuth shared].signedIn) {
        self.source = nil;
        [self clearWithMessage:VDL(@"Hãy đăng nhập ở tab Tài khoản để xem mục này.", @"Sign in on the Account tab to see this.")];
        return;
    }
    NSString *browseId = _browseId;
    self.source = ^(NSString *next, VDListBlock done) { [VDAPI personal:browseId next:next completion:done]; };
    [self reload];
}
@end
