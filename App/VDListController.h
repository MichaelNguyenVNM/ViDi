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
- (void)openAt:(NSInteger)index;
- (void)reload;
- (void)clearWithMessage:(NSString *)message;
@end

@interface VDHomeController : VDListController
@end
@interface VDSearchController : VDListController <UISearchBarDelegate>
@end
// Trang cần đăng nhập, ví dụ FEsubscriptions.
@interface VDPersonalController : VDListController
- (id)initWithTitle:(NSString *)title browseId:(NSString *)browseId;
@end
