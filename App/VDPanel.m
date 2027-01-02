#import "VDPanel.h"
#import "VDAPI.h"
#import "VDParser.h"
#import "VDSettings.h"
#import "VDTheme.h"

@implementation VDPanel

- (id)initWithTitle:(NSString *)title {
    if ((self = [super initWithFrame:CGRectMake(0, 0, 320, 200)])) {
        self.backgroundColor = [VDTheme background];
        UIView *bar = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 40)];
        bar.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        bar.backgroundColor = [VDTheme panel];
        UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(12, 0, 250, 40)];
        l.font = [UIFont boldSystemFontOfSize:15];
        l.textColor = [VDTheme text];
        l.backgroundColor = [UIColor clearColor];
        l.text = title;
        [bar addSubview:l];
        UIButton *x = [UIButton buttonWithType:UIButtonTypeCustom];
        x.frame = CGRectMake(320 - 50, 0, 50, 40);
        x.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
        x.accessibilityLabel = VDL(@"Đóng", @"Close");
        [x setTitle:@"✕" forState:UIControlStateNormal];
        [x setTitleColor:[VDTheme text] forState:UIControlStateNormal];
        [x addTarget:self action:@selector(close) forControlEvents:UIControlEventTouchUpInside];
        [bar addSubview:x];
        [self addSubview:bar];
        _table = [[UITableView alloc] initWithFrame:CGRectMake(0, 40, 320, 160) style:UITableViewStylePlain];
        _table.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _table.backgroundColor = [VDTheme background];
        _table.separatorColor = [VDTheme panel];
        _table.tableFooterView = [[UIView alloc] init];
        _table.dataSource = self;
        _table.delegate = self;
        [self addSubview:_table];
    }
    return self;
}

- (void)dealloc {
    _table.dataSource = nil;
    _table.delegate = nil;
}

- (void)close { [self removeFromSuperview]; }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return 0; }
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p { return nil; }
- (void)tableView:(UITableView *)t willDisplayCell:(UITableViewCell *)c forRowAtIndexPath:(NSIndexPath *)p { c.backgroundColor = [VDTheme background]; }
@end

@implementation VDPickPanel {
    NSArray *_rows;
    NSInteger _selected;
    void (^_pick)(NSInteger);
}

- (id)initWithTitle:(NSString *)title rows:(NSArray *)rows selected:(NSInteger)selected pick:(void (^)(NSInteger))pick {
    if ((self = [super initWithTitle:title])) {
        _rows = [rows copy];
        _selected = selected;
        _pick = [pick copy];
        [self.table reloadData];
    }
    return self;
}

- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return [_rows count]; }

- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p {
    UITableViewCell *c = [t dequeueReusableCellWithIdentifier:@"row"];
    if (!c) {
        c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"row"];
        c.textLabel.font = [UIFont systemFontOfSize:15];
        c.textLabel.backgroundColor = [UIColor clearColor];
        c.selectedBackgroundView = [[UIView alloc] init];
        c.selectedBackgroundView.backgroundColor = [VDTheme panel];
    }
    c.textLabel.text = _rows[p.row];
    c.textLabel.textColor = c.textLabel.highlightedTextColor = p.row == _selected ? [VDTheme accent] : [VDTheme text];
    return c;
}

- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)p {
    _selected = p.row;
    [t reloadData];
    _pick(p.row);
}
@end

@interface VDCommentCell : UITableViewCell
@property (nonatomic, strong) VDComment *comment;
+ (CGFloat)heightOf:(VDComment *)c width:(CGFloat)w;
@end

@implementation VDCommentCell {
    VDImageView *_face;
    UILabel *_author, *_text, *_more;
}

static UIFont *TextFont(void) { return [UIFont systemFontOfSize:14]; }
static CGFloat Left(VDComment *c) { return c.isReply ? 92 : 54; }
static CGFloat TextHeight(VDComment *c, CGFloat w) { return ceilf([c.text sizeWithFont:TextFont() constrainedToSize:CGSizeMake(w - Left(c) - 12, 4000)].height); }

+ (CGFloat)heightOf:(VDComment *)c width:(CGFloat)w { return 10 + 17 + TextHeight(c, w) + (c.replies ? 24 : 0) + 10; }

- (UILabel *)label:(UIFont *)font color:(UIColor *)color {
    UILabel *l = [[UILabel alloc] init];
    l.font = font;
    l.textColor = color;
    l.backgroundColor = [UIColor clearColor];
    [self.contentView addSubview:l];
    return l;
}

- (id)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuse {
    if ((self = [super initWithStyle:style reuseIdentifier:reuse])) {
        self.selectedBackgroundView = [[UIView alloc] init];
        self.selectedBackgroundView.backgroundColor = [VDTheme panel];
        _face = [[VDImageView alloc] init];
        [self.contentView addSubview:_face];
        _author = [self label:[UIFont systemFontOfSize:12] color:[VDTheme dimText]];
        _text = [self label:TextFont() color:[VDTheme text]];
        _text.numberOfLines = 0;
        _more = [self label:[UIFont boldSystemFontOfSize:13] color:[VDTheme accent]];
    }
    return self;
}

- (void)setComment:(VDComment *)c {
    _comment = c;
    [_face showAvatar:c.avatar];
    _author.text = [NSString stringWithFormat:@"%@ · %@", c.author, c.info];
    _text.text = c.text;
    _more.text = c.repliesText ?: VDL(@"Xem phản hồi", @"Show replies");
    _more.hidden = !c.replies;
    self.selectionStyle = c.replies ? UITableViewCellSelectionStyleGray : UITableViewCellSelectionStyleNone;
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.contentView.bounds.size.width, x = Left(_comment), h = TextHeight(_comment, w);
    _face.frame = CGRectMake(x - 42, 10, 32, 32);
    _author.frame = CGRectMake(x, 9, w - x - 12, 16);
    _text.frame = CGRectMake(x, 27, w - x - 12, h);
    _more.frame = CGRectMake(x, 27 + h + 4, w - x - 12, 20);
}
@end

@implementation VDCommentsPanel {
    NSMutableArray *_comments;
    NSString *_next;
    BOOL _loading;
    UILabel *_note;
}

- (id)initWithToken:(NSString *)token {
    if ((self = [super initWithTitle:VDL(@"Bình luận", @"Comments")])) {
        _comments = [NSMutableArray array];
        _note = [[UILabel alloc] initWithFrame:CGRectMake(0, 0, 320, 60)];
        _note.textAlignment = NSTextAlignmentCenter;
        _note.font = [UIFont systemFontOfSize:14];
        _note.numberOfLines = 0;
        _note.textColor = [VDTheme dimText];
        _note.backgroundColor = [UIColor clearColor];
        self.table.tableFooterView = _note;
        [self load:token];
    }
    return self;
}

- (void)load:(NSString *)token {
    _loading = YES;
    _note.text = VDL(@"Đang tải bình luận…", @"Loading comments…");
    __weak VDCommentsPanel *weak = self;
    [VDAPI comments:token completion:^(NSArray *comments, NSString *next, NSError *error) {
        VDCommentsPanel *me = weak;
        if (!me) return;
        me->_loading = NO;
        [me->_comments addObjectsFromArray:comments ?: @[]];
        me->_next = [comments count] ? next : nil;
        me->_note.text = error ? error.localizedDescription : [me->_comments count] ? nil : VDL(@"Chưa có bình luận.", @"No comments yet.");
        [me.table reloadData];
    }];
}

- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return [_comments count]; }
- (CGFloat)tableView:(UITableView *)t heightForRowAtIndexPath:(NSIndexPath *)p { return [VDCommentCell heightOf:_comments[p.row] width:t.bounds.size.width]; }

- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p {
    VDCommentCell *c = [t dequeueReusableCellWithIdentifier:@"comment"];
    if (!c) c = [[VDCommentCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"comment"];
    c.comment = _comments[p.row];
    return c;
}

- (void)tableView:(UITableView *)t willDisplayCell:(UITableViewCell *)c forRowAtIndexPath:(NSIndexPath *)p {
    [super tableView:t willDisplayCell:c forRowAtIndexPath:p];
    if (_next && !_loading && p.row + 4 >= (NSInteger)[_comments count]) [self load:_next];
}

// Chạm vào bình luận có phản hồi: chèn phản hồi ngay bên dưới.
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)p {
    [t deselectRowAtIndexPath:p animated:YES];
    VDComment *c = _comments[p.row];
    NSString *token = c.replies;
    if (!token) return;
    c.replies = nil;            // mỗi bình luận chỉ mở một lần
    [t reloadData];
    __weak VDCommentsPanel *weak = self;
    [VDAPI comments:token completion:^(NSArray *replies, NSString *next, NSError *error) {
        VDCommentsPanel *me = weak;
        NSUInteger at = me ? [me->_comments indexOfObjectIdenticalTo:c] : NSNotFound;
        if (at == NSNotFound) return;
        if (error) c.replies = token;
        else {
            [me->_comments insertObjects:replies atIndexes:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(at + 1, [replies count])]];
            if (next) { VDComment *last = [replies lastObject]; last.replies = next; last.repliesText = VDL(@"Thêm phản hồi", @"More replies"); }
        }
        [me.table reloadData];
    }];
}
@end
