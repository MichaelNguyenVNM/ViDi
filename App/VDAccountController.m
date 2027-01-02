#import "VDAccountController.h"
#import "VDListController.h"
#import "VDAuth.h"
#import "VDMiniPlayer.h"
#import "VDSettings.h"
#import "VDLibrary.h"
#import "VDTheme.h"

@interface VDAccountController () <UIActionSheetDelegate>
@end

// Mỗi hàng là một NSDictionary:
//   title, value (chữ bên phải), choices (danh sách chọn), pick (nhận chỉ số), on + toggle (công tắc), tap.
@implementation VDAccountController {
    NSArray *_sections;         // @[tiêu đề, chú thích, các hàng]
    void (^_pick)(NSInteger);
}

- (id)init {
    if ((self = [super initWithStyle:UITableViewStyleGrouped])) self.title = VDL(@"Tài khoản", @"Account");
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.backgroundView = nil;
    self.tableView.backgroundColor = [VDTheme background];
    self.tableView.separatorColor = [VDTheme background];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(rebuild) name:VDAuthDidChangeNotification object:nil];
}

- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self rebuild];
}

static NSDictionary *Choice(NSString *title, NSArray *choices, NSInteger now, void (^pick)(NSInteger)) {
    return @{@"title": title, @"choices": choices, @"value": now >= 0 && now < (NSInteger)[choices count] ? choices[now] : @"", @"pick": [pick copy]};
}
static NSDictionary *Toggle(NSString *title, BOOL on, void (^toggle)(BOOL)) {
    return @{@"title": title, @"on": @(on), @"toggle": [toggle copy]};
}

- (void)rebuild {
    __weak VDAccountController *weak = self;
    BOOL signedIn = [VDAuth shared].signedIn;
    NSArray *account;
    if (signedIn) {
        account = @[@{@"title": VDL(@"Lịch sử xem", @"Watch history"), @"tap": [^{
            [weak.navigationController pushViewController:[[VDPersonalController alloc] initWithTitle:VDL(@"Lịch sử xem", @"Watch history") browseId:@"FEhistory"] animated:YES];
        } copy]}, @{@"title": VDL(@"Đăng xuất", @"Sign out"), @"destructive": VDL(@"Đăng xuất khỏi máy này?", @"Sign out of this device?"), @"choices": @[VDL(@"Đăng xuất", @"Sign out")], @"pick": [^(NSInteger i) { [[VDAuth shared] signOut]; } copy]}];
    } else {
        account = @[@{@"title": VDL(@"Đăng nhập bằng mã", @"Sign in with a code"), @"tap": [^{
            [weak.navigationController pushViewController:[[VDCodeController alloc] init] animated:YES];
        } copy]}];
    }
    NSString *accountNote = !signedIn ? VDL(@"Không cần đăng nhập để tìm và xem video.", @"You can search and watch without signing in.") :
        [VDAuth shared].persisted ? @"" : VDL(@"Máy không cho lưu phiên đăng nhập, bạn sẽ phải đăng nhập lại khi mở app lần sau.", @"This device could not save your session. You will need to sign in again next time.");

    NSArray *heights = @[@240, @360, @480, @720, @1080], *names = @[@"240p", @"360p", @"480p", @"720p", @"1080p"];
    NSArray *playback = @[
        Choice(VDL(@"Chất lượng tối đa", @"Maximum quality"), names, [heights indexOfObject:@([VDSettings maxHeight])], ^(NSInteger i) { [VDSettings setMaxHeight:[heights[i] integerValue]]; }),
        Toggle(VDL(@"Luôn giữ nét nhất", @"Keep it sharp"), [VDSettings keepSharp], ^(BOOL on) { [VDSettings setKeepSharp:on]; }),
        Toggle(VDL(@"Tự phát video tiếp theo", @"Autoplay next"), [VDSettings autoplay], ^(BOOL on) { [VDSettings setAutoplay:on]; }),
        Toggle(VDL(@"Phát tiếng ở nền", @"Background audio"), [VDSettings background], ^(BOOL on) { [VDSettings setBackground:on]; })];
    NSArray *extras = @[
        Choice(VDL(@"Bỏ qua đoạn tài trợ", @"Skip sponsor segments"), @[VDL(@"Tắt", @"Off"), VDL(@"Chỉ tài trợ", @"Sponsors"), VDL(@"Tất cả", @"All")], [VDSettings skipAds], ^(NSInteger i) { [VDSettings setSkipAds:i]; }),
        Toggle(VDL(@"Số lượt không thích", @"Dislike counts"), [VDSettings dislikes], ^(BOOL on) { [VDSettings setDislikes:on]; })];
    NSArray *history = @[
        Toggle(VDL(@"Lưu lịch sử trong máy", @"Keep history here"), [VDSettings history], ^(BOOL on) { [VDSettings setHistory:on]; }),
        @{@"title": VDL(@"Xoá lịch sử trong máy", @"Clear history"), @"destructive": VDL(@"Xoá toàn bộ lịch sử trong máy?", @"Clear all history on this device?"),
          @"choices": @[VDL(@"Xoá lịch sử", @"Clear history")], @"pick": [^(NSInteger i) { [[VDLibrary shared] removeHistory:nil]; } copy]}];

    NSMutableArray *mini = [@[Toggle(VDL(@"Thu nhỏ khi lùi ra", @"Shrink on going back"), [VDSettings mini], ^(BOOL on) {
        [VDSettings setMini:on];
        // Đợi công tắc chạy xong hiệu ứng rồi mới hiện hoặc ẩn các hàng bên dưới.
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 3), dispatch_get_main_queue(), ^{ [weak rebuild]; });
    })] mutableCopy];
    if ([VDSettings mini]) {
        [mini addObject:Choice(VDL(@"Vị trí", @"Position"), @[VDL(@"Dưới, bên phải", @"Bottom right"), VDL(@"Dưới, bên trái", @"Bottom left"), VDL(@"Trên, bên phải", @"Top right"), VDL(@"Trên, bên trái", @"Top left")], [VDSettings corner], ^(NSInteger i) {
            [VDSettings setCorner:i];
            [[VDMiniPlayer shared] refresh];
        })];
        [mini addObject:Choice(VDL(@"Kích thước", @"Size"), @[VDL(@"Nhỏ", @"Small"), VDL(@"Vừa", @"Medium"), VDL(@"Lớn", @"Large")], [VDSettings miniSize], ^(NSInteger i) {
            [VDSettings setMiniSize:i];
            [[VDMiniPlayer shared] refresh];
        })];
    }
    NSString *version = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
    _sections = @[
        @[VDL(@"Tài khoản", @"Account"), accountNote, account],
        @[VDL(@"Giao diện", @"Appearance"), @"", @[
            Choice(VDL(@"Ngôn ngữ", @"Language"), @[VDL(@"Tự động", @"Automatic"), @"Tiếng Việt", @"English"], [VDSettings language], ^(NSInteger i) { [VDSettings setLanguage:i]; }),
            Choice(VDL(@"Màu nền", @"Theme"), @[VDL(@"Tối", @"Dark"), VDL(@"Sáng", @"Light")], [VDSettings light], ^(NSInteger i) { [VDSettings setLight:i == 1]; })]],
        @[VDL(@"Phát video", @"Playback"), VDL(@"Giữ nét nhất: app tự hạ khi mạng chậm và tự nâng khi mạng khoẻ, nhưng tốn dữ liệu hơn. Áp dụng từ video kế tiếp.", @"Keep it sharp: quality drops only when the network is slow and rises again when it recovers. Uses more data. Applies from the next video."), playback],
        @[VDL(@"Tiện ích cộng đồng", @"Community add-ons"), VDL(@"Dữ liệu từ SponsorBlock và Return YouTube Dislike. Khi bật, app hỏi hai dịch vụ này về video bạn mở. “Tất cả” gồm cả mở đầu, kết thúc và lời kêu gọi đăng ký.", @"Data from SponsorBlock and Return YouTube Dislike. When on, the app asks these services about the videos you open. “All” includes intros, outros and subscribe reminders."), extras],
        @[VDL(@"Lịch sử", @"History"), VDL(@"Dùng để xem tiếp chỗ đang dở. Chỉ lưu trong máy này.", @"Used to resume where you stopped. Stored only on this device."), history],
        @[VDL(@"Tìm kiếm", @"Search"), VDL(@"Khi bật, chữ bạn đang gõ được gửi tới Google để lấy gợi ý.", @"When on, what you type is sent to Google to get suggestions."),
          @[Toggle(VDL(@"Gợi ý khi gõ", @"Suggestions"), [VDSettings hints], ^(BOOL on) { [VDSettings setHints:on]; })]],
        @[VDL(@"Trình phát thu nhỏ", @"Mini player"), [VDSettings mini] ? @"" : VDL(@"Đang tắt: lùi ra khỏi video thì video dừng.", @"Off: leaving a video stops it."), mini],
        @[VDL(@"Thông tin", @"About"), @"", @[@{@"title": VDL(@"Phiên bản", @"Version"), @"value": version ?: @""}]]];
    [self.tableView reloadData];
    // Chừa chỗ để cuộn được các hàng cuối ra khỏi khung phát thu nhỏ.
    VDMiniPlayer *player = [VDMiniPlayer shared];
    self.tableView.contentInset = UIEdgeInsetsMake(0, 0, player.superview ? player.bounds.size.height + 16 : 0, 0);
}

- (NSDictionary *)rowAt:(NSIndexPath *)p { return _sections[p.section][2][p.row]; }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return [_sections count]; }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return [_sections[s][2] count]; }

// Tự vẽ tiêu đề và chú thích: chữ mặc định của iOS 6 có bóng trắng, khó đọc trên nền tối.
- (UIView *)labelWith:(NSString *)text bold:(BOOL)bold height:(CGFloat)h {
    if (![text length]) return nil;
    CGFloat x = UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPad ? 54 : 20, w = self.tableView.bounds.size.width;
    UIView *box = [[UIView alloc] initWithFrame:CGRectMake(0, 0, w, h)];
    UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(x, 0, w - 2 * x, h)];
    l.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    l.text = text;
    l.numberOfLines = 0;
    l.font = bold ? [UIFont boldSystemFontOfSize:15] : [UIFont systemFontOfSize:13];
    l.textColor = [VDTheme dimText];
    l.backgroundColor = [UIColor clearColor];
    [box addSubview:l];
    return box;
}
- (UIView *)tableView:(UITableView *)t viewForHeaderInSection:(NSInteger)s { return [self labelWith:_sections[s][0] bold:YES height:36]; }
- (UIView *)tableView:(UITableView *)t viewForFooterInSection:(NSInteger)s { return [self labelWith:_sections[s][1] bold:NO height:[self tableView:t heightForFooterInSection:s]]; }
- (CGFloat)tableView:(UITableView *)t heightForHeaderInSection:(NSInteger)s { return 36; }
- (CGFloat)tableView:(UITableView *)t heightForFooterInSection:(NSInteger)s {
    if (![_sections[s][1] length]) return 6;
    CGFloat x = UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPad ? 54 : 20;
    return MAX(40, [_sections[s][1] sizeWithFont:[UIFont systemFontOfSize:13] constrainedToSize:CGSizeMake(t.bounds.size.width - 2 * x, 200)].height + 10);
}

- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p {
    NSDictionary *row = [self rowAt:p];
    UITableViewCell *c = [t dequeueReusableCellWithIdentifier:@"row"];
    if (!c) c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"row"];
    c.backgroundColor = [VDTheme panel];
    c.textLabel.backgroundColor = c.detailTextLabel.backgroundColor = [UIColor clearColor];
    c.textLabel.textColor = [VDTheme text];
    c.detailTextLabel.textColor = [VDTheme accent];
    c.textLabel.text = row[@"title"];
    c.detailTextLabel.text = row[@"value"];
    c.accessoryView = nil;
    c.accessoryType = row[@"tap"] || (row[@"choices"] && !row[@"destructive"]) ? UITableViewCellAccessoryDisclosureIndicator : UITableViewCellAccessoryNone;
    c.selectionStyle = row[@"tap"] || row[@"choices"] ? UITableViewCellSelectionStyleGray : UITableViewCellSelectionStyleNone;
    if (row[@"toggle"]) {
        UISwitch *sw = [[UISwitch alloc] init];
        sw.onTintColor = [VDTheme accent];
        sw.on = [row[@"on"] boolValue];
        sw.tag = p.section * 100 + p.row;
        [sw addTarget:self action:@selector(flip:) forControlEvents:UIControlEventValueChanged];
        c.accessoryView = sw;
    }
    return c;
}

- (void)flip:(UISwitch *)sw {
    void (^toggle)(BOOL) = [self rowAt:[NSIndexPath indexPathForRow:sw.tag % 100 inSection:sw.tag / 100]][@"toggle"];
    if (toggle) toggle(sw.on);
}

- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)p {
    [t deselectRowAtIndexPath:p animated:YES];
    NSDictionary *row = [self rowAt:p];
    if (row[@"tap"]) { ((void (^)(void))row[@"tap"])(); return; }
    if (!row[@"choices"]) return;
    BOOL destructive = row[@"destructive"] != nil;
    UIActionSheet *s = [[UIActionSheet alloc] init];
    s.delegate = self;
    s.title = destructive ? row[@"destructive"] : row[@"title"];
    for (NSString *choice in row[@"choices"]) [s addButtonWithTitle:choice];
    if (destructive) s.destructiveButtonIndex = 0;
    s.cancelButtonIndex = [s addButtonWithTitle:VDL(@"Huỷ", @"Cancel")];
    _pick = row[@"pick"];
    if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPad) [s showFromRect:[t rectForRowAtIndexPath:p] inView:t animated:YES];
    else [s showFromTabBar:self.tabBarController.tabBar];
}

// Đợi bảng chọn đóng hẳn, vì đổi màu nền sẽ dựng lại toàn bộ giao diện.
- (void)actionSheet:(UIActionSheet *)s didDismissWithButtonIndex:(NSInteger)i {
    void (^pick)(NSInteger) = _pick;
    _pick = nil;
    if (i < 0 || i == s.cancelButtonIndex || !pick) return;
    VDAccountController *me = self;     // đổi màu nền sẽ giải phóng màn hình này ngay trong pick
    pick(i);
    [me rebuild];
}
@end

@implementation VDCodeController {
    UILabel *_hint, *_url, *_code, *_state;
    UIActivityIndicatorView *_wait;
    UIButton *_again;
}

- (UILabel *)label:(CGFloat)size bold:(BOOL)bold color:(UIColor *)color {
    UILabel *l = [[UILabel alloc] init];
    l.font = bold ? [UIFont boldSystemFontOfSize:size] : [UIFont systemFontOfSize:size];
    l.textColor = color;
    l.textAlignment = NSTextAlignmentCenter;
    l.backgroundColor = [UIColor clearColor];
    l.numberOfLines = 0;
    [self.view addSubview:l];
    return l;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = VDL(@"Đăng nhập", @"Sign in");
    if ([self respondsToSelector:NSSelectorFromString(@"setEdgesForExtendedLayout:")]) [self setValue:@0 forKey:@"edgesForExtendedLayout"];
    self.view.backgroundColor = [VDTheme background];
    _hint = [self label:15 bold:NO color:[VDTheme dimText]];
    _hint.text = VDL(@"Trên điện thoại khác hoặc máy tính, mở trang này:", @"On another phone or a computer, open this page:");
    _url = [self label:20 bold:YES color:[VDTheme text]];
    _code = [self label:38 bold:YES color:[VDTheme accent]];
    _code.numberOfLines = 1;
    _code.adjustsFontSizeToFitWidth = YES;
    _state = [self label:14 bold:NO color:[VDTheme dimText]];
    _wait = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleWhite];
    _wait.color = [VDTheme accent];
    [self.view addSubview:_wait];
    _again = [VDTheme buttonWithTitle:VDL(@"Lấy mã mới", @"Get a new code") target:self action:@selector(start)];
    [self.view addSubview:_again];
    [self start];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = self.view.bounds.size.width, h = self.view.bounds.size.height, y = MAX(8, (h - 260) / 2);
    _hint.frame  = CGRectMake(20, y, w - 40, 40);
    _url.frame   = CGRectMake(20, y + 40, w - 40, 30);
    _code.frame  = CGRectMake(20, y + 80, w - 40, 54);
    _state.frame = CGRectMake(20, y + 140, w - 40, 56);
    _wait.center = CGPointMake(w / 2, y + 214);
    _again.frame = CGRectMake(w / 2 - 80, y + 200, 160, 42);
}

- (void)start {
    _again.hidden = YES;
    _url.text = nil;
    _code.text = nil;
    _state.text = VDL(@"Đang lấy mã…", @"Getting a code…");
    [_wait startAnimating];
    __weak VDCodeController *weak = self;
    [[VDAuth shared] beginWithCode:^(NSString *code, NSString *url) {
        [weak showCode:code url:url];
    } finished:^(NSError *error) {
        [weak done:error];
    }];
}

- (void)showCode:(NSString *)code url:(NSString *)url {
    for (NSString *prefix in @[@"https://", @"www."]) if ([url hasPrefix:prefix]) url = [url substringFromIndex:[prefix length]];
    _url.text = url;
    _code.text = code;
    _state.text = VDL(@"Nhập mã trên rồi chọn tài khoản.\nMàn hình này tự chuyển khi bạn xong.", @"Enter the code above, then pick an account.\nThis screen moves on when you are done.");
    [UIApplication sharedApplication].idleTimerDisabled = YES;
}

- (void)done:(NSError *)error {
    [UIApplication sharedApplication].idleTimerDisabled = NO;
    [_wait stopAnimating];
    if (!error) { [self.navigationController popViewControllerAnimated:YES]; return; }
    _code.text = nil;
    _state.text = error.localizedDescription;
    _again.hidden = NO;
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [UIApplication sharedApplication].idleTimerDisabled = NO;
    if ([self isMovingFromParentViewController]) [[VDAuth shared] cancel];
}
@end
