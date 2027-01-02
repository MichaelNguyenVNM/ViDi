#import <UIKit/UIKit.h>
#import "VDAPI.h"
@class VDVideo;

@interface VDVideoCell : UITableViewCell
@property (nonatomic, strong) VDVideo *video;
+ (CGFloat)height;
@end

typedef void (^VDListSource)(NSString *next, VDListBlock done);

// Danh sách video dùng chung cho mọi tab.
@interface VDListController : UIViewController <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong, readonly) UITableView *table;
@property (nonatomic, copy) VDListSource source;
@property (nonatomic, copy) NSString *emptyText;
@property (nonatomic, assign) BOOL plain;    // danh sách hàng nhỏ thay vì lưới thẻ
@property (nonatomic, assign) BOOL sequential;   // phát lần lượt theo đúng danh sách này
@property (nonatomic, copy) BOOL (^canRemove)(VDVideo *item);  // nil: hàng nào cũng xoá được
@property (nonatomic, copy) void (^remove)(VDVideo *item);    // có thì vuốt hàng để xoá (chỉ với plain)
- (void)openAt:(NSInteger)index;
- (void)openItem:(VDVideo *)item;
- (void)reload;
- (void)clearWithMessage:(NSString *)message;
@end

@interface VDHomeController : VDListController
@end
@interface VDSearchController : VDListController <UISearchBarDelegate>
@end
// Kênh đăng ký, xem sau và lịch sử lưu trong máy.
@interface VDLibraryController : VDListController
@end
@interface VDChannelController : VDListController
- (id)initWithChannel:(VDVideo *)channel;     // chỉ cần videoId là mã kênh
@end
@interface VDPlaylistController : VDListController
- (id)initWithPlaylist:(VDVideo *)list;
@property (nonatomic, assign) BOOL mine;     // của tài khoản: mở bằng đăng nhập, vì có thể là riêng tư
@end
// Trang cần đăng nhập, ví dụ FEsubscriptions.
@interface VDPersonalController : VDListController
- (id)initWithTitle:(NSString *)title browseId:(NSString *)browseId;
@end
