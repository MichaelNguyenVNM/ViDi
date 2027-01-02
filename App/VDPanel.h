#import <UIKit/UIKit.h>

// Bảng phủ lên danh sách liên quan, để xem bình luận hay chọn chương mà video vẫn chạy ở trên.
@interface VDPanel : UIView <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong, readonly) UITableView *table;
- (id)initWithTitle:(NSString *)title;
- (void)close;
@end

@interface VDPickPanel : VDPanel
- (id)initWithTitle:(NSString *)title rows:(NSArray *)rows selected:(NSInteger)selected pick:(void (^)(NSInteger index))pick;
@end

@interface VDCommentsPanel : VDPanel
- (id)initWithToken:(NSString *)token;
@end
