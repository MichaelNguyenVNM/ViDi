#import "VDAuth.h"
#import "VDSettings.h"
#import "VDNet.h"
#import "VDParser.h"
#import <Security/Security.h>

NSString * const VDAuthDidChangeNotification = @"VDAuthDidChange";

static NSString * const kTVAgent  = @"Mozilla/5.0 (ChromiumStylePlatform) Cobalt/Version";
static NSString * const kScope    = @"http://gdata.youtube.com https://www.googleapis.com/auth/youtube-paid-content";
static NSString * const kCodeURL  = @"https://oauth2.googleapis.com/device/code";
static NSString * const kTokenURL = @"https://oauth2.googleapis.com/token";

@implementation VDAuth {
    NSMutableDictionary *_store;   // client_id, client_secret, refresh_token, access_token, expires
    NSInteger _attempt;            // tăng lên để vô hiệu các callback cũ
    NSMutableArray *_waiting;      // callback đang chờ một lần làm mới token duy nhất
}

+ (VDAuth *)shared {
    static VDAuth *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [[VDAuth alloc] init]; });
    return s;
}

- (id)init {
    if ((self = [super init])) {
        _store = [[self loadKeychain] mutableCopy];
        _persisted = _store != nil;
    }
    return self;
}

- (BOOL)signedIn { return _store[@"refresh_token"] != nil; }

#pragma mark Keychain

- (NSMutableDictionary *)query {
    return [@{(__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
              (__bridge id)kSecAttrService: @"com.vidi.app",
              (__bridge id)kSecAttrAccount: @"google-tv"} mutableCopy];
}

- (NSDictionary *)loadKeychain {
    NSMutableDictionary *q = [self query];
    q[(__bridge id)kSecReturnData] = @YES;
    CFTypeRef out = NULL;
    if (SecItemCopyMatching((__bridge CFDictionaryRef)q, &out) != errSecSuccess || !out) return nil;
    id plist = [NSPropertyListSerialization propertyListWithData:(__bridge_transfer NSData *)out options:0 format:NULL error:NULL];
    return [plist isKindOfClass:[NSDictionary class]] ? plist : nil;
}

- (void)save {
    SecItemDelete((__bridge CFDictionaryRef)[self query]);
    _persisted = NO;
    if (!_store) return;
    NSMutableDictionary *q = [self query];
    q[(__bridge id)kSecValueData] = [NSPropertyListSerialization dataWithPropertyList:_store format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
    q[(__bridge id)kSecAttrAccessible] = (__bridge id)kSecAttrAccessibleWhenUnlockedThisDeviceOnly;
    OSStatus st = SecItemAdd((__bridge CFDictionaryRef)q, NULL);
    _persisted = st == errSecSuccess;
    if (!_persisted) NSLog(@"ViDi: Keychain không lưu được, mã %d", (int)st);
}

#pragma mark Lấy mã

- (NSString *)deviceId {
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    NSString *v = [d stringForKey:@"deviceId"];
    if (!v) {
        v = [[[[NSUUID UUID] UUIDString] stringByReplacingOccurrencesOfString:@"-" withString:@""] lowercaseString];
        [d setObject:v forKey:@"deviceId"];
    }
    return v;
}

- (void)cancel { _attempt++; }

- (void)beginWithCode:(void (^)(NSString *, NSString *))onCode finished:(void (^)(NSError *))finished {
    NSInteger attempt = ++_attempt;
    // Đọc thông tin client ngay từ trang YouTube TV, nên không phải nhúng sẵn vào app.
    [VDNet get:@"https://www.youtube.com/tv" userAgent:kTVAgent completion:^(NSData *data, NSInteger status, NSError *error) {
        if (attempt != self->_attempt) return;
        NSString *html = data ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : nil;
        NSString *path = [VDParser baseScriptPathFromTVPage:html];
        if (!path) { finished(error ?: VDError(1, VDL(@"Không đọc được trang YouTube TV.", @"Could not read the YouTube TV page."))); return; }
        NSString *url = [path hasPrefix:@"http"] ? path : [@"https://www.youtube.com" stringByAppendingString:path];
        [VDNet get:url userAgent:kTVAgent completion:^(NSData *js, NSInteger status, NSError *error) {
            if (attempt != self->_attempt) return;
            if (!js) { finished(error ?: VDError(1, VDL(@"Không tải được thông tin đăng nhập.", @"Could not load sign-in details."))); return; }
            dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
                NSString *script = [[NSString alloc] initWithData:js encoding:NSUTF8StringEncoding];
                NSArray *clients = [VDParser tvClientsFromScript:script];
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (attempt != self->_attempt) return;
                    [self requestCodeWith:clients index:0 attempt:attempt onCode:onCode finished:finished];
                });
            });
        }];
    }];
}

- (void)requestCodeWith:(NSArray *)clients index:(NSUInteger)i attempt:(NSInteger)attempt
                 onCode:(void (^)(NSString *, NSString *))onCode finished:(void (^)(NSError *))finished {
    if (i >= [clients count]) { finished(VDError(2, VDL(@"YouTube không cấp mã đăng nhập. Hãy thử lại sau.", @"YouTube did not issue a sign-in code. Please try again later."))); return; }
    NSArray *client = clients[i];
    NSDictionary *body = @{@"client_id": client[0], @"scope": kScope, @"device_id": [self deviceId], @"device_model": @"ytlr::"};
    [VDNet postJSON:body to:kCodeURL headers:@{@"User-Agent": kTVAgent} completion:^(id json, NSInteger status, NSError *error) {
        if (attempt != self->_attempt) return;
        NSString *device = [VDParser valueIn:json path:@"device_code"], *code = [VDParser valueIn:json path:@"user_code"];
        if (!device || !code) {
            // Trang có nhiều client, chỉ một cái thuộc loại "TV". Lỗi mạng thì dừng luôn.
            if (error && status != 401) { finished(error); return; }
            [self requestCodeWith:clients index:i + 1 attempt:attempt onCode:onCode finished:finished];
            return;
        }
        NSTimeInterval life = [[VDParser valueIn:json path:@"expires_in"] doubleValue] ?: 1800;
        NSTimeInterval gap = [[VDParser valueIn:json path:@"interval"] doubleValue] ?: 5;
        onCode(code, [VDParser valueIn:json path:@"verification_url"] ?: @"https://www.google.com/device");
        [self poll:device client:client gap:gap until:[NSDate dateWithTimeIntervalSinceNow:life] attempt:attempt finished:finished];
    }];
}

- (void)poll:(NSString *)device client:(NSArray *)client gap:(NSTimeInterval)gap until:(NSDate *)deadline
     attempt:(NSInteger)attempt finished:(void (^)(NSError *))finished {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(gap * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (attempt != self->_attempt) return;
        if ([deadline timeIntervalSinceNow] < 0) { finished(VDError(3, VDL(@"Mã đã hết hạn. Hãy lấy mã mới.", @"The code has expired. Get a new one."))); return; }
        NSDictionary *body = @{@"client_id": client[0], @"client_secret": client[1], @"code": device,
                               @"grant_type": @"http://oauth.net/grant_type/device/1.0"};
        [VDNet postJSON:body to:kTokenURL headers:@{@"User-Agent": kTVAgent} completion:^(id json, NSInteger status, NSError *error) {
            if (attempt != self->_attempt) return;
            NSString *access = [VDParser valueIn:json path:@"access_token"], *refresh = [VDParser valueIn:json path:@"refresh_token"];
            if (access && refresh) {
                self->_store = [@{@"client_id": client[0], @"client_secret": client[1], @"refresh_token": refresh} mutableCopy];
                [self keepAccess:json];
                self->_attempt++;
                [[NSNotificationCenter defaultCenter] postNotificationName:VDAuthDidChangeNotification object:self];
                finished(nil);
                return;
            }
            NSString *why = [VDParser valueIn:json path:@"error"];
            if ([why isEqual:@"access_denied"]) { finished(VDError(4, VDL(@"Bạn đã từ chối đăng nhập.", @"You declined the sign-in."))); return; }
            if ([why isEqual:@"expired_token"]) { finished(VDError(3, VDL(@"Mã đã hết hạn. Hãy lấy mã mới.", @"The code has expired. Get a new one."))); return; }
            if (why && ![why isEqual:@"authorization_pending"] && ![why isEqual:@"slow_down"]) {
                finished(VDError(5, [VDParser valueIn:json path:@"error_description"] ?: why));
                return;
            }
            // Đang chờ, hoặc rớt mạng tạm thời: hỏi lại.
            [self poll:device client:client gap:([why isEqual:@"slow_down"] ? gap + 5 : gap) until:deadline attempt:attempt finished:finished];
        }];
    });
}

#pragma mark Token

- (void)keepAccess:(id)json {
    _store[@"access_token"] = [VDParser valueIn:json path:@"access_token"];
    _store[@"expires"] = [NSDate dateWithTimeIntervalSinceNow:[[VDParser valueIn:json path:@"expires_in"] doubleValue] - 120];
    [self save];
}

- (void)expireAccessToken { [_store removeObjectForKey:@"access_token"]; }

- (void)accessToken:(void (^)(NSString *, NSError *))completion {
    if (!self.signedIn) { completion(nil, VDError(401, VDL(@"Bạn chưa đăng nhập.", @"You are not signed in."))); return; }
    if (_store[@"access_token"] && [_store[@"expires"] timeIntervalSinceNow] > 0) { completion(_store[@"access_token"], nil); return; }
    if (_waiting) { [_waiting addObject:[completion copy]]; return; }
    _waiting = [NSMutableArray arrayWithObject:[completion copy]];
    NSMutableDictionary *store = _store;
    NSDictionary *body = @{@"client_id": store[@"client_id"], @"client_secret": store[@"client_secret"],
                           @"refresh_token": store[@"refresh_token"], @"grant_type": @"refresh_token"};
    [VDNet postJSON:body to:kTokenURL headers:@{@"User-Agent": kTVAgent} completion:^(id json, NSInteger status, NSError *error) {
        NSArray *waiting = self->_waiting;
        self->_waiting = nil;
        NSString *token = nil;
        if (store != self->_store) {
            error = VDError(401, VDL(@"Bạn chưa đăng nhập.", @"You are not signed in."));   // đã đăng xuất trong lúc chờ
        } else if ((token = [VDParser valueIn:json path:@"access_token"])) {
            [self keepAccess:json];
            error = nil;
        } else if ([[VDParser valueIn:json path:@"error"] isEqual:@"invalid_grant"]) {
            [self clear];
            error = VDError(401, VDL(@"Phiên đăng nhập đã hết hạn. Hãy đăng nhập lại.", @"Your session has expired. Please sign in again."));
        } else if (!error) {
            error = VDError(status, VDL(@"Không làm mới được phiên đăng nhập.", @"Could not refresh your session."));
        }
        for (void (^block)(NSString *, NSError *) in waiting) block(token, error);
    }];
}

- (void)clear {
    _attempt++;
    _store = nil;
    [self save];
    [[NSNotificationCenter defaultCenter] postNotificationName:VDAuthDidChangeNotification object:self];
}

- (void)signOut {
    NSString *refresh = _store[@"refresh_token"];
    if (refresh)
        [VDNet postJSON:@{@"token": refresh} to:@"https://oauth2.googleapis.com/revoke" headers:nil
             completion:^(id json, NSInteger status, NSError *error) {}];
    [self clear];
}
@end
