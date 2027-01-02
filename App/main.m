#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import "VDTheme.h"
#import "VDListController.h"
#import "VDAccountController.h"
#import "VDWatchController.h"
#import "VDParser.h"
#import "VDMiniPlayer.h"
#import "VDSettings.h"
#import "VDPlayer.h"

// Nhận nút điều khiển từ màn hình khoá và tai nghe, dù màn hình nào đang mở.
@interface VDApplication : UIApplication
@end
@implementation VDApplication
- (void)sendEvent:(UIEvent *)event {
    if (event.type == UIEventTypeRemoteControl && [VDPlayer shared].audioOnly) [[VDPlayer shared] remote:event.subtype];
    else [super sendEvent:event];
}
@end

@interface VDAppDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@end

@implementation VDAppDelegate

- (UINavigationController *)wrap:(UIViewController *)root title:(NSString *)title icon:(NSString *)icon {
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:root];
    nav.tabBarItem = [[UITabBarItem alloc] initWithTitle:title image:[UIImage imageNamed:icon] tag:0];
    return nav;
}

- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)options {
    // Có tiếng cả khi gạt nút im lặng.
    [[AVAudioSession sharedInstance] setCategory:AVAudioSessionCategoryPlayback error:NULL];
    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    [self build];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(themeChanged) name:VDThemeDidChangeNotification object:nil];
    [self.window makeKeyAndVisible];
#ifdef VD_TEST
    extern void VDTestStart(void);
    VDTestStart();
#endif
    return YES;
}

- (void)applicationWillTerminate:(UIApplication *)app { [[VDPlayer shared] close]; }    // ghi chỗ đang xem

// Màu được gán lúc tạo giao diện, nên đổi sáng/tối thì dựng lại toàn bộ. Video đang phát không bị ngắt.
- (void)themeChanged {
    [self build];
    [(UITabBarController *)self.window.rootViewController setSelectedIndex:3];
    [[VDMiniPlayer shared] refresh];
}

- (void)build {
    [VDTheme apply];
    UITabBarController *tabs = [[UITabBarController alloc] init];
    tabs.viewControllers = @[
        [self wrap:[[VDHomeController alloc] init] title:VDL(@"Trang chủ", @"Home") icon:@"tab-home"],
        [self wrap:[[VDSearchController alloc] init] title:VDL(@"Tìm kiếm", @"Search") icon:@"tab-search"],
        [self wrap:[[VDLibraryController alloc] init] title:VDL(@"Thư viện", @"Library") icon:@"tab-subs"],
        [self wrap:[[VDAccountController alloc] init] title:VDL(@"Tài khoản", @"Account") icon:@"tab-account"]];
    self.window.backgroundColor = [VDTheme background];
    self.window.rootViewController = tabs;
}

// vidi://watch/ID mở video, vidi://channel/ID mở kênh, vidi://playlist/ID mở danh sách phát, vidi://tab/0..3 mở tab.
- (BOOL)application:(UIApplication *)app openURL:(NSURL *)url sourceApplication:(NSString *)source annotation:(id)annotation {
    UITabBarController *tabs = (UITabBarController *)self.window.rootViewController;
    NSString *arg = [url lastPathComponent];
    if ([url.host isEqualToString:@"watch"] && [arg length] == 11) {
        VDVideo *v = [[VDVideo alloc] init];
        v.videoId = arg;
        UINavigationController *nav = (UINavigationController *)tabs.selectedViewController;
        [nav popToRootViewControllerAnimated:NO];
        [nav pushViewController:[[VDWatchController alloc] initWithVideo:v] animated:NO];
        return YES;
    }
    BOOL channel = [url.host isEqualToString:@"channel"] && [arg hasPrefix:@"UC"];
    if (channel || ([url.host isEqualToString:@"playlist"] && [arg length] > 12)) {
        VDVideo *v = [[VDVideo alloc] init];
        v.kind = channel ? VDKindChannel : VDKindPlaylist;
        v.videoId = arg;
        UINavigationController *nav = (UINavigationController *)tabs.selectedViewController;
        [nav popToRootViewControllerAnimated:NO];
        [nav pushViewController:channel ? [[VDChannelController alloc] initWithChannel:v] : [[VDPlaylistController alloc] initWithPlaylist:v] animated:NO];
        return YES;
    }
    if ([url.host isEqualToString:@"tab"] && [arg integerValue] >= 0 && [arg integerValue] < (NSInteger)[tabs.viewControllers count]) {
        tabs.selectedIndex = [arg integerValue];
        return YES;
    }
    return NO;
}
@end

int main(int argc, char *argv[]) {
    @autoreleasepool { return UIApplicationMain(argc, argv, NSStringFromClass([VDApplication class]), NSStringFromClass([VDAppDelegate class])); }
}
