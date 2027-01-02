// Chỉ có trong bản build VD_TEST=1. Mỗi 3 giây ghi trạng thái vào /tmp/vd.log;
// nếu có file /tmp/vd-shot thì chụp màn hình thành /tmp/vd-<nội dung file>.png rồi xoá file đó.
#ifdef VD_TEST
#import <UIKit/UIKit.h>
#import <MediaPlayer/MediaPlayer.h>
#import <AVFoundation/AVFoundation.h>
#import <CoreMedia/CoreMedia.h>
#include <dlfcn.h>
#import "VDPlayer.h"
#import "VDMiniPlayer.h"
#import "VDSettings.h"
#import "VDParser.h"
#import "VDListController.h"
#import "VDLibrary.h"
#import "VDPanel.h"
#import "VDShortsController.h"
#import "VDTheme.h"

static void Log(NSString *line) {
    FILE *f = fopen("/tmp/vd.log", "a");
    if (!f) return;
    fprintf(f, "%s\n", [line UTF8String]);
    fclose(f);
}

static void Crash(NSException *e) { Log([NSString stringWithFormat:@"EXCEPTION %@\n%@", e, [e callStackSymbols]]); }

static void Shot(NSString *name) {
    if ([UIApplication sharedApplication].applicationState != UIApplicationStateActive) { Log(@"khong chup: app dang o nen"); return; }
    CGImageRef (*grab)(void) = (CGImageRef (*)(void))dlsym(RTLD_DEFAULT, "UIGetScreenImage");
    CGImageRef img = grab ? grab() : NULL;
    if (!img) { Log(@"khong chup duoc"); return; }
    NSString *path = [NSString stringWithFormat:@"/tmp/vd-%@.png", name];
    BOOL ok = [UIImagePNGRepresentation([UIImage imageWithCGImage:img]) writeToFile:path atomically:YES];
    CGImageRelease(img);
    Log([NSString stringWithFormat:@"shot %@ %d", path, ok]);
}

// Cử chỉ giả để chạy thử phần xử lý kéo.
@interface VDFakePan : UIPanGestureRecognizer
@property (nonatomic) CGPoint move, speed;
@property (nonatomic) UIGestureRecognizerState fakeState;
@end
@implementation VDFakePan
- (CGPoint)translationInView:(UIView *)v { return self.move; }
- (void)setTranslation:(CGPoint)t inView:(UIView *)v {}
- (CGPoint)velocityInView:(UIView *)v { return self.speed; }
- (UIGestureRecognizerState)state { return self.fakeState; }
@end
static void FakeDrag(id target, CGPoint move, CGPoint speed) {
    VDFakePan *g = [[VDFakePan alloc] init];
    g.move = move;
    g.speed = speed;
    if ([target respondsToSelector:@selector(gestureRecognizerShouldBegin:)] && ![target gestureRecognizerShouldBegin:g]) { Log(@"   keo bi tu choi"); return; }
    for (NSNumber *st in @[@(UIGestureRecognizerStateBegan), @(UIGestureRecognizerStateChanged), @(UIGestureRecognizerStateEnded)]) {
        g.fakeState = [st integerValue];
        [target performSelector:@selector(drag:) withObject:g];
    }
}

@interface NSObject (VDTest)
- (void)skip:(NSInteger)seconds;
- (void)searchFor:(NSString *)q;
@end

@interface VDTestProbe : NSObject
@end
@implementation VDTestProbe
- (id)init {
    if ((self = [super init])) [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(state:) name:MPMoviePlayerPlaybackStateDidChangeNotification object:nil];
    return self;
}
- (void)state:(NSNotification *)n {
    MPMoviePlayerController *m = n.object;
    Log([NSString stringWithFormat:@"~ %.1fs state=%d t=%.1f %@", fmod([NSDate timeIntervalSinceReferenceDate], 1000), (int)m.playbackState, m.currentPlaybackTime, m == [VDPlayer shared].movie ? @"moi" : @"cu"]);
}
- (void)tick {
    UITabBarController *tabs = (UITabBarController *)[[UIApplication sharedApplication].windows[0] rootViewController];
    UIViewController *top = [(UINavigationController *)tabs.selectedViewController topViewController];
    NSMutableString *s = [NSMutableString stringWithFormat:@"%@ [%@]", NSStringFromClass([top class]), top.title];
    if ([top respondsToSelector:@selector(table)]) [s appendFormat:@" rows=%d", (int)[[(id)top performSelector:@selector(table)] numberOfRowsInSection:0]];
    VDPlayer *player = [VDPlayer shared];
    VDMiniPlayer *mini = [VDMiniPlayer shared];
    if (player.video) {
        MPMoviePlayerController *p = player.movie;
        MPMovieAccessLogEvent *a = [p.accessLog.events lastObject];
        extern int VDStreamCalls;
        [s appendFormat:@" hoi=%d", VDStreamCalls];
        UILabel *line = [player valueForKey:@"_line"];
        [s appendFormat:@" dai=%.0f tiep=%.0f pd=%d/%d cau=%d chu=[%@] doan=%d ds=%d", player.length, player.resumed, (int)player.caption, (int)[player.captions count],
            (int)[[player valueForKey:@"_cues"] count], line.hidden || !line.superview ? @"" : line.text, (int)[[player valueForKey:@"_parts"] count], (int)[player.list count]];
        [s appendFormat:@" muc=%@/%d mang=%.1fMbps", [player valueForKey:@"_level"], (int)[[player valueForKey:@"_levels"] count], [[player valueForKey:@"_speed"] doubleValue] / 1e6];
        [s appendFormat:@" nen=%d chitieng=%d byte=%lld full=%d", (int)[UIApplication sharedApplication].applicationState, player.audioOnly, a.numberOfBytesTransferred, player.movie.fullscreen];
        [s appendFormat:@" %@ nhan=%@ state=%d load=%d t=%.1f dropped=%d stalls=%d loi=%@", player.video.videoId, player.quality, (int)p.playbackState,
            (int)p.loadState, p.currentPlaybackTime, (int)a.numberOfDroppedVideoFrames, (int)a.numberOfStalls, player.message];
        AVPlayer *sound = [player valueForKey:@"_sound"];
        if (sound) [s appendFormat:@" TIENG t=%.1f rate=%.0f byte=%lld", CMTimeGetSeconds(sound.currentTime), sound.rate,
            [[sound.currentItem.accessLog.events lastObject] numberOfBytesTransferred]];
        if (sound) {
            [s appendFormat:@" status=%d/%d loading=%d err=%@", (int)sound.status, (int)sound.currentItem.status, player.loading, sound.currentItem.error ?: sound.error];
            for (AVPlayerItemErrorLogEvent *e in sound.currentItem.errorLog.events) [s appendFormat:@"\n   err %d %@ %@", (int)e.errorStatusCode, e.errorDomain, e.errorComment];
        }
        for (MPMovieErrorLogEvent *e in p.errorLog.events) [s appendFormat:@"\n   err %d %@ %@", (int)e.errorStatusCode, e.errorDomain, e.errorComment];
    }
    if ([top isKindOfClass:NSClassFromString(@"VDSearchController")]) {
        UITableView *t = [top valueForKey:@"_hints"];
        [s appendFormat:@" chu=%@ goiy=%d an=%d le=%.0f", [[top valueForKey:@"_bar"] text], (int)[t numberOfRowsInSection:0], t.hidden, t.contentInset.bottom];
    }
    UIView *embed = (UIView *)player.embed;
    if (embed) [s appendFormat:@" NHUNG ten=%d net=%@ nho=%d luu=%.0f/%.0f phude=%d/%d cham=%d %@ %@", [player.video.title length] > 0, [(id)embed valueForKey:@"quality"], [[(id)embed valueForKey:@"small"] boolValue], player.time, player.length, (int)player.caption, (int)[player.captions count], [[embed hitTest:CGPointMake(embed.bounds.size.width / 2, 90) withEvent:nil] isDescendantOfView:[embed valueForKey:@"_web"]], NSStringFromCGRect(embed.frame), [[embed valueForKey:@"_web"] stringByEvaluatingJavaScriptFromString:
        @"(function(){var v=document.getElementsByTagName('video')[0],e=document.querySelector('.ytp-error-content'),m=document.getElementById('movie_player');return location.pathname+' '+document.readyState+' yt='+(m&&m.getPlayerState?m.getPlayerState():'?')+' '+(v?'t='+v.currentTime.toFixed(1)+' '+v.videoWidth+'x'+v.videoHeight+' dung='+v.paused+(e?' loi='+e.innerText:''):'chua co video '+(document.body?document.body.innerText.substr(0,80):''))})()"]];
    if (mini.superview) [s appendFormat:@" MINI=%@ hinh=%@", NSStringFromCGRect(mini.frame), NSStringFromCGRect(player.movie.view.frame)];
    if ([top isKindOfClass:NSClassFromString(@"VDCodeController")])
        [s appendFormat:@" ma=%d ky tu, %@", (int)[[[top valueForKey:@"_code"] text] length], [[top valueForKey:@"_state"] text]];
    Log(s);
    if ([top respondsToSelector:@selector(table)]) Log([NSString stringWithFormat:@"   next=%d message=%@", [top valueForKey:@"_next"] != nil, [[top valueForKey:@"_message"] text]]);
    id auth = [NSClassFromString(@"VDAuth") performSelector:@selector(shared)];
    Log([NSString stringWithFormat:@"   signedIn=%@ persisted=%@", [auth valueForKey:@"signedIn"], [auth valueForKey:@"persisted"]]);
    if ([[NSFileManager defaultManager] fileExistsAtPath:@"/tmp/vd-history"]) {
        [[NSFileManager defaultManager] removeItemAtPath:@"/tmp/vd-history" error:NULL];
        tabs.selectedIndex = 3;
        UITableViewController *account = [(UINavigationController *)tabs.selectedViewController viewControllers][0];
        [account view];
        [account viewWillAppear:NO];
        [account tableView:account.tableView didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]];
    }
    if ([[NSFileManager defaultManager] fileExistsAtPath:@"/tmp/vd-login"]) {
        [[NSFileManager defaultManager] removeItemAtPath:@"/tmp/vd-login" error:NULL];
        tabs.selectedIndex = 3;
        [(UINavigationController *)tabs.selectedViewController pushViewController:[[NSClassFromString(@"VDCodeController") alloc] init] animated:NO];
    }
    // Lệnh thử: pop, down, short, side, seek, full, type CHỮ, hint N, light, auto, mini, size, expand, corner, toggle, shut, row N
    NSString *cmd = [[NSString stringWithContentsOfFile:@"/tmp/vd-cmd" encoding:NSUTF8StringEncoding error:NULL]
                     stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (cmd) {
        [[NSFileManager defaultManager] removeItemAtPath:@"/tmp/vd-cmd" error:NULL];
        Log([@">> " stringByAppendingString:cmd]);
        if ([cmd isEqualToString:@"pop"]) [top.navigationController popViewControllerAnimated:YES];
        else if ([cmd isEqualToString:@"down"]) FakeDrag(top, CGPointMake(5, 200), CGPointMake(0, 300));
        else if ([cmd isEqualToString:@"short"]) FakeDrag(top, CGPointMake(0, 30), CGPointMake(0, 50));
        else if ([cmd isEqualToString:@"side"]) FakeDrag(top, CGPointMake(200, 20), CGPointMake(500, 50));
        else if ([cmd isEqualToString:@"seek"]) player.movie.currentPlaybackTime = player.movie.duration - 5;
        else if ([cmd isEqualToString:@"full"]) [player.movie setFullscreen:YES animated:NO];
        else if ([cmd hasPrefix:@"type "]) {
            UISearchBar *bar = [top valueForKey:@"_bar"];
            [bar becomeFirstResponder];
            bar.text = [cmd substringFromIndex:5];
            [(id<UISearchBarDelegate>)top searchBar:bar textDidChange:bar.text];
        }
        else if ([cmd hasPrefix:@"hint "]) {
            UITableView *t = [top valueForKey:@"_hints"];
            [t.delegate tableView:t didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:[[cmd substringFromIndex:5] integerValue] inSection:0]];
        }
        else if ([cmd hasPrefix:@"light "]) [VDSettings setLight:[[cmd substringFromIndex:6] boolValue]];
        else if ([cmd hasPrefix:@"auto "]) [VDSettings setAutoplay:[[cmd substringFromIndex:5] boolValue]];
        else if ([cmd hasPrefix:@"mini "]) [VDSettings setMini:[[cmd substringFromIndex:5] boolValue]];
        else if ([cmd hasPrefix:@"size "]) { [VDSettings setMiniSize:[[cmd substringFromIndex:5] integerValue]]; [mini refresh]; }
        else if ([cmd isEqualToString:@"corner"]) FakeDrag(mini, CGPointMake(-300, -200), CGPointMake(-900, -900));
        else if ([cmd hasPrefix:@"row "]) {
            NSInteger i = [[cmd substringFromIndex:4] integerValue];
            if ([top isKindOfClass:NSClassFromString(@"VDWatchController")])
                [(id<UITableViewDelegate>)top tableView:[(id)top performSelector:@selector(table)] didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:i inSection:0]];
            else [(VDListController *)top openAt:i];
        }
        else if ([cmd hasPrefix:@"related "]) {      // đặt sẵn danh sách phát tiếp: related ID ID ...
            NSMutableArray *list = [NSMutableArray array];
            for (NSString *videoId in [[cmd substringFromIndex:8] componentsSeparatedByString:@" "]) {
                VDVideo *v = [[VDVideo alloc] init];
                v.videoId = v.title = videoId;
                [list addObject:v];
            }
            player.related = list;
        }
        else if ([cmd hasPrefix:@"turn "]) {     // 1 dọc, 3 ngang
            NSInvocation *i = [NSInvocation invocationWithMethodSignature:[NSMethodSignature signatureWithObjCTypes:"v@:i"]];
            int way = [[cmd substringFromIndex:5] intValue];
            i.selector = NSSelectorFromString(@"setOrientation:");
            [i setArgument:&way atIndex:2];
            [i invokeWithTarget:[UIDevice currentDevice]];
        }
        else if ([cmd hasPrefix:@"remote "]) [player remote:[[cmd substringFromIndex:7] integerValue]];   // 103 bật/tắt, 104 bài kế
        else if ([cmd isEqualToString:@"soundend"]) {
            AVPlayer *sound = [player valueForKey:@"_sound"];
            [sound seekToTime:CMTimeSubtract(sound.currentItem.duration, CMTimeMakeWithSeconds(4, 600))];
        }
        else if ([cmd isEqualToString:@"lower"]) { [player performSelector:@selector(lower)]; [player setValue:@0 forKey:@"_upAfter"]; }
        else if ([cmd hasPrefix:@"lang "]) [VDSettings setLanguage:[[cmd substringFromIndex:5] integerValue]];
        else if ([cmd hasPrefix:@"bg "]) [VDSettings setBackground:[[cmd substringFromIndex:3] boolValue]];
        else if ([cmd hasPrefix:@"chip "]) {
            VDChips *chips = [top valueForKey:@"_chips"];
            NSInteger i = [[cmd substringFromIndex:5] integerValue];
            chips.selected = i;
            chips.pick(i);
        }
        // Trang xem: do openComments | openChapters | openCaptions | toggleLater | toggleFollow | openChannel | restart; panel N chọn hàng N
        else if ([cmd hasPrefix:@"line "]) {     // kéo thanh tua dưới trình phát YouTube tới giây N
            UISlider *l = [(id)player.embed valueForKey:@"_line"];
            [l sendActionsForControlEvents:UIControlEventTouchDown];
            l.value = [[cmd substringFromIndex:5] floatValue];
            [l sendActionsForControlEvents:UIControlEventValueChanged];
            [l sendActionsForControlEvents:UIControlEventTouchUpInside];
        }
        else if ([cmd hasPrefix:@"bar "]) [[(id)player.embed valueForKey:[cmd substringFromIndex:4]] sendActionsForControlEvents:UIControlEventTouchUpInside];     // _play _back _ahead _size
        else if ([cmd hasPrefix:@"js "]) Log([@"JS " stringByAppendingString:[[(id)player.embed valueForKey:@"_web"] stringByEvaluatingJavaScriptFromString:[cmd substringFromIndex:3]] ?: @""]);
        else if ([cmd hasPrefix:@"do "]) [top performSelector:NSSelectorFromString([cmd substringFromIndex:3]) withObject:nil afterDelay:0];
        else if ([cmd hasPrefix:@"panel "]) {
            VDPanel *panel = [top valueForKey:@"_panel"];
            [panel tableView:panel.table didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:[[cmd substringFromIndex:6] integerValue] inSection:0]];
        }
        else if ([cmd hasPrefix:@"skip "]) [(id)top skip:[[cmd substringFromIndex:5] integerValue]];
        else if ([cmd hasPrefix:@"at "]) [player seekTo:[[cmd substringFromIndex:3] doubleValue]];
        else if ([cmd hasPrefix:@"step "]) [(VDShortsController *)top step:[[cmd substringFromIndex:5] integerValue]];
        else if ([cmd hasPrefix:@"ads "]) [VDSettings setSkipAds:[[cmd substringFromIndex:4] integerValue]];
        else if ([cmd hasPrefix:@"dis "]) [VDSettings setDislikes:[[cmd substringFromIndex:4] boolValue]];
        else if ([cmd hasPrefix:@"raw "]) {
            NSString *what = [cmd substringFromIndex:4];
            [VDAPI personal:what next:nil completion:^(NSArray *v, NSString *next, NSError *e) { Log([NSString stringWithFormat:@"RAW %@ video=%d next=%d loi=%@", what, (int)[v count], next != nil, e.localizedDescription]); }];
        }
        else if ([cmd hasPrefix:@"find "]) [(id)top searchFor:[cmd substringFromIndex:5]];
        else if ([cmd isEqualToString:@"views"]) {
            for (UIWindow *w in [UIApplication sharedApplication].windows) Log([NSString stringWithFormat:@"%@ key=%d\n%@", w, w.isKeyWindow, [[w performSelector:@selector(recursiveDescription)] substringToIndex:MIN((NSUInteger)2500, [[w performSelector:@selector(recursiveDescription)] length])]]);
        }
        else if ([cmd hasPrefix:@"scroll "]) {
            UITableView *table = [top respondsToSelector:@selector(table)] ? [(VDListController *)top table] : [(UITableViewController *)top tableView];
            [table setContentOffset:CGPointMake(0, [[cmd substringFromIndex:7] floatValue]) animated:YES];
        }
        else [mini performSelector:NSSelectorFromString(cmd) withObject:nil afterDelay:0];
    }
    NSString *name = [NSString stringWithContentsOfFile:@"/tmp/vd-shot" encoding:NSUTF8StringEncoding error:NULL];
    if (name) {
        [[NSFileManager defaultManager] removeItemAtPath:@"/tmp/vd-shot" error:NULL];
        Shot([name stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]]);
    }
}
@end

void VDTestStart(void) {
    NSSetUncaughtExceptionHandler(Crash);
    Log([NSString stringWithFormat:@"START iOS %@", [UIDevice currentDevice].systemVersion]);
    [NSTimer scheduledTimerWithTimeInterval:3 target:[[VDTestProbe alloc] init] selector:@selector(tick) userInfo:nil repeats:YES];
}
#endif
