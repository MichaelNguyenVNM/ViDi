#import <Foundation/Foundation.h>

extern NSString * const VDAuthDidChangeNotification;

// Đăng nhập kiểu TV (OAuth 2.0 device flow): app hiện mã, người dùng nhập mã trên
// thiết bị khác. App không bao giờ thấy mật khẩu.
@interface VDAuth : NSObject
+ (VDAuth *)shared;
@property (nonatomic, readonly) BOOL signedIn;
@property (nonatomic, readonly) BOOL persisted;   // NO nếu Keychain từ chối lưu

- (void)beginWithCode:(void (^)(NSString *code, NSString *url))onCode
             finished:(void (^)(NSError *error))finished;
- (void)cancel;
- (void)signOut;
- (void)accessToken:(void (^)(NSString *token, NSError *error))completion;
- (void)expireAccessToken;
@end
