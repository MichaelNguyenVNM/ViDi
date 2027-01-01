#import "VDPlayer.h"
#import "VDAPI.h"
#import "VDLocalServer.h"
#import "VDParser.h"
#import "VDPlaylist.h"
#import "VDSettings.h"
#import <AVFoundation/AVFoundation.h>

NSString * const VDPlayerDidChangeNotification = @"VDPlayerDidChange";

@implementation VDPlayer {
    VDLocalServer *_server;
    NSString *_playlist;
    NSInteger _load;            // bỏ kết quả của video đã bị thay
    __weak UIView *_host;
    BOOL _controls;
    NSInteger _sharp;           // chất lượng ngay trước khi thu nhỏ
    BOOL _advancing;            // đang chuyển sang video kế tiếp
    NSArray *_queue;            // danh sách mà video tự phát được chọn ra
    NSInteger _skips;           // số video không có luồng phát đã bỏ qua liên tiếp
    NSInteger _serial;
    BOOL _away;                 // app đang ở nền; applicationState đổi quá muộn lúc quay lại
    AVPlayer *_sound;           // chỉ có khi đang nghe ở nền
    NSTimeInterval _soundStart;
    BOOL _fetching;             // đang hỏi YouTube luồng của video mới
    NSTimeInterval _restAt;     // > 0: nạp xong nhưng đang tạm dừng, phải giữ đúng chỗ này
    // Giữ nét: app tự chọn mức, vì iOS 6 hạ theo cỡ khung hình dù mạng dư sức.
    NSArray *_levels;           // băng thông từng mức, nét nhất trước; nil nếu để iOS tự chọn
    NSInteger _level;
    double _speed;              // tốc độ mạng đo được gần nhất, bit/giây; giữ qua các video
    NSTimer *_meter;
    NSTimeInterval _lastTime, _upAfter;
    NSInteger _stuck, _calm, _jerky, _dropped, _lowered;
    NSInteger _waits;           // số lần đã tự chờ rồi thử lại khi YouTube hỏi robot
    BOOL _wasPlaying;           // lúc app sắp rời màn hình
    UIBackgroundTaskIdentifier _task;
    NSMutableArray *_played;    // các videoId đã phát gần đây, để không lặp vòng
}

+ (VDPlayer *)shared {
    static VDPlayer *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [[VDPlayer alloc] init]; });
    return s;
}

- (id)init {
    if ((self = [super init])) {
        _server = [[VDLocalServer alloc] init];
        _played = [NSMutableArray array];
        _task = UIBackgroundTaskInvalid;
        NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
        [nc addObserver:self selector:@selector(finished:) name:MPMoviePlayerPlaybackDidFinishNotification object:nil];
        [nc addObserver:self selector:@selector(playbackState:) name:MPMoviePlayerPlaybackStateDidChangeNotification object:nil];
        [nc addObserver:self selector:@selector(loadState:) name:MPMoviePlayerLoadStateDidChangeNotification object:nil];
        [nc addObserver:self selector:@selector(soundEnded:) name:AVPlayerItemDidPlayToEndTimeNotification object:nil];
        [nc addObserver:self selector:@selector(interrupted:) name:AVAudioSessionInterruptionNotification object:nil];
        [nc addObserver:self selector:@selector(leaving) name:UIApplicationWillResignActiveNotification object:nil];
        [nc addObserver:self selector:@selector(left) name:UIApplicationDidEnterBackgroundNotification object:nil];
        [nc addObserver:self selector:@selector(wake) name:UIApplicationWillEnterForegroundNotification object:nil];
    }
    return self;
}

- (void)changed { [[NSNotificationCenter defaultCenter] postNotificationName:VDPlayerDidChangeNotification object:self]; }

#pragma mark Phát nền

// Giữ app chạy trong lúc chưa có tiếng (đang chuyển luồng, đang tải video kế tiếp).
// Khi đã có tiếng thì chế độ nền "audio" tự giữ.
- (void)hold {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(letGo) object:nil];
    if (_task != UIBackgroundTaskInvalid || !_away) return;
    _task = [[UIApplication sharedApplication] beginBackgroundTaskWithExpirationHandler:^{ [self letGo]; }];
}

- (void)letGo {
    if (_task == UIBackgroundTaskInvalid) return;
    UIBackgroundTaskIdentifier task = _task;
    _task = UIBackgroundTaskInvalid;
    [[UIApplication sharedApplication] endBackgroundTask:task];
}

- (void)leaving { _wasPlaying = _movie.playbackState == MPMoviePlaybackStatePlaying; }

- (void)left {
    _away = YES;
    if (_movie.airPlayVideoActive) return;
    if (![VDSettings background]) { [_movie pause]; return; }
    if (!_movie || !_wasPlaying) { if (_loading) [self hold]; return; }
    NSTimeInterval now = _movie.currentPlaybackTime;
    _sharp = MAX(_sharp, [self.quality integerValue]);
    [self playSoundFrom:now];
}

- (void)wake {
    _away = NO;
    [self letGo];
    if (_movie) { [_server restart]; return; }
    if (!_sound) return;
    if (_fetching) { [self stopSound]; return; }      // có luồng của video mới là phát bằng trình phát có hình
    BOOL playing = _sound.rate > 0 || _loading;
    NSTimeInterval now = CMTimeGetSeconds(_sound.currentTime), all = CMTimeGetSeconds(_sound.currentItem.duration);
    if (_loading) now = _soundStart;
    if (!(now >= 0) || (all > 0 && all - now < 2)) now = -1;
    [_server restart];
    [self serveVideo];
    _loading = YES;
    [self loadFrom:now play:playing];
    [self changed];
}

// Ở nền dùng AVPlayer với luồng chỉ có tiếng: không tải, không giải mã hình.
// MPMoviePlayerController của iOS 6 không chịu bắt đầu phát khi app đã ở nền.
- (BOOL)playSoundFrom:(NSTimeInterval)start {
    NSString *playlist = _playlist, *sound = [VDPlaylist audioOnly:playlist];
    if (!sound) { [_movie play]; return NO; }      // tiếng nằm chung với hình: cứ phát tiếp
    [self hold];
    if (_movie) [self dropMovie];
    _playlist = playlist;
    [_server serve:sound];
    [[AVAudioSession sharedInstance] setActive:YES error:NULL];
    _soundStart = start;
    _loading = YES;
    NSURL *url = [NSURL URLWithString:[NSString stringWithFormat:@"%@?n=%d", [[_server URL] absoluteString], (int)++_serial]];
    // Đang có trình phát tiếng thì chỉ thay bài. Bỏ nó đi là mất quyền phát ở nền, bài sau sẽ kẹt mãi.
    if (_sound) { [_sound replaceCurrentItemWithPlayerItem:[AVPlayerItem playerItemWithURL:url]]; return YES; }
    _sound = [AVPlayer playerWithURL:url];
    [_sound addObserver:self forKeyPath:@"currentItem.status" options:0 context:NULL];
    [[UIApplication sharedApplication] beginReceivingRemoteControlEvents];
    return YES;
}

- (void)stopSound {
    if (!_sound) return;
    AVPlayer *old = _sound;
    _sound = nil;
    [old removeObserver:self forKeyPath:@"currentItem.status"];
    [old pause];
    [[UIApplication sharedApplication] endReceivingRemoteControlEvents];
}

- (void)observeValueForKeyPath:(NSString *)path ofObject:(id)player change:(NSDictionary *)change context:(void *)context {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (player != self->_sound || !self->_loading || self->_fetching) return;
        AVPlayerItem *item = self->_sound.currentItem;
        if (item.status == AVPlayerItemStatusFailed) {
            [VDAPI forget:self->_video.videoId];
            [self fail:[NSString stringWithFormat:VDL(@"Không phát tiếp được tiếng ở nền.\n%@", @"Background audio could not continue.\n%@"), item.error.localizedDescription ?: @""]];
        } else if (item.status == AVPlayerItemStatusReadyToPlay) {
            self->_loading = NO;
            if (self->_soundStart > 0) [self->_sound seekToTime:CMTimeMakeWithSeconds(self->_soundStart, 600)];
            [self->_sound play];
            [self tellLockScreen];
            [self changed];
            [self performSelector:@selector(letGo) withObject:nil afterDelay:3];
        }
    });
}

- (void)soundEnded:(NSNotification *)n {
    if (!_sound || _loading || n.object != _sound.currentItem) return;
    if ([VDSettings autoplay]) [self playNext];
}

// Cuộc gọi tới làm tiếng dừng; gọi xong thì phát tiếp.
- (void)interrupted:(NSNotification *)n {
    if ([n.userInfo[AVAudioSessionInterruptionTypeKey] integerValue] == AVAudioSessionInterruptionTypeEnded &&
        [n.userInfo[AVAudioSessionInterruptionOptionKey] integerValue] == AVAudioSessionInterruptionOptionShouldResume) [_sound play];
}

// Nút trên màn hình khoá và tai nghe, khi đang nghe ở nền.
- (void)remote:(UIEventSubtype)button {
    if (!_sound) return;
    if (button == UIEventSubtypeRemoteControlNextTrack) { [self playNext]; return; }
    BOOL play = button == UIEventSubtypeRemoteControlPlay || (button == UIEventSubtypeRemoteControlTogglePlayPause && _sound.rate == 0);
    // Tạm dừng thì iOS đóng băng app ngay; xin thêm vài phút để bấm phát lại là có tiếng liền.
    if (play) { [_sound play]; [self performSelector:@selector(letGo) withObject:nil afterDelay:3]; }
    else if (button == UIEventSubtypeRemoteControlPause || button == UIEventSubtypeRemoteControlTogglePlayPause) { [self hold]; [_sound pause]; }
    [self tellLockScreen];
}

- (BOOL)audioOnly { return _sound != nil; }

- (void)tellLockScreen {
    NSMutableDictionary *info = [NSMutableDictionary dictionary];
    if (_video.title) info[MPMediaItemPropertyTitle] = _video.title;
    if (_video.channel) info[MPMediaItemPropertyArtist] = _video.channel;
    double all = _sound ? CMTimeGetSeconds(_sound.currentItem.duration) : _movie.duration;
    double now = _sound ? MAX(CMTimeGetSeconds(_sound.currentTime), 0) : _movie.currentPlaybackTime;
    if (all > 0) info[MPMediaItemPropertyPlaybackDuration] = @(all);
    if (now >= 0) info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = @(now);
    if (_sound) info[MPNowPlayingInfoPropertyPlaybackRate] = @(_sound.rate);
    [MPNowPlayingInfoCenter defaultCenter].nowPlayingInfo = _video ? info : nil;
}


- (void)dropMovie {
    [self stopSound];
    [_meter invalidate];
    _meter = nil;
    MPMoviePlayerController *old = _movie;
    _movie = nil;               // trước khi stop, để bỏ qua thông báo của chính nó
    if (old.fullscreen) [old setFullscreen:NO animated:NO];
    [old stop];
    [old.view removeFromSuperview];
    _playlist = nil;
}

- (void)close {
    _load++;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(retryAfterWait) object:nil];
    _fetching = NO;
    [self dropMovie];
    [_server stop];
    [self letGo];
    _video = nil;
    _related = nil;
    _message = nil;
    _loading = NO;
    [self tellLockScreen];
    [self changed];
}

- (void)open:(VDVideo *)video {
    if ([video.videoId isEqualToString:_video.videoId] && (_movie || _sound || _loading)) return;
    // Dùng bản sao, vì thông tin chi tiết ghi thêm ở dưới không được lẫn vào danh sách.
    VDVideo *v = [[VDVideo alloc] init];
    v.videoId = video.videoId;
    v.title = video.title;
    v.channel = video.channel;
    v.meta = video.meta;
    _video = v;
    _related = nil;
    [_played removeObject:v.videoId];
    [_played addObject:v.videoId];
    if ([_played count] > 50) [_played removeObjectAtIndex:0];
    [self retry];
}

- (BOOL)playNext {
    [self hold];
    if (!_related) {
        VDVideo *ended = _video;
        [VDAPI related:ended.videoId completion:^(NSArray *videos, NSString *next, NSError *error) {
            if (ended != self->_video || self->_loading || error) return;
            self.related = videos ?: @[];
            [self playNext];
        }];
        return YES;
    }
    for (VDVideo *v in _related) {
        if ([_played containsObject:v.videoId]) continue;
        NSArray *queue = _related;
        _advancing = YES;
        [self open:v];
        _queue = queue;
        return YES;
    }
    return NO;
}

// Thưa dần: 30, 60 rồi 120 giây, sau đó để người xem tự bấm. Hỏi dồn dập chỉ làm YouTube chặn lâu hơn.
- (void)waitThenRetry:(NSString *)why {
    if (_waits >= 3) {
        [self fail:[why stringByAppendingString:VDL(@"\n\nĐã thử lại 3 lần chưa được. Hãy đợi lâu hơn rồi bấm Thử lại, hoặc xem bằng trang YouTube.", @"\n\nThree retries did not help. Wait longer and tap Try again, or watch on the YouTube site.")]];
        return;
    }
    int seconds = 30 << _waits;
    _waits++;
    [self fail:[why stringByAppendingFormat:VDL(@"\n\nThường chỉ bị chặn tạm thời.\nViDi tự thử lại sau %d giây (lần %d/3).", @"\n\nThis is usually temporary.\nViDi will try again in %d seconds (%d/3)."), seconds, (int)_waits]];
    [self performSelector:@selector(retryAfterWait) withObject:nil afterDelay:seconds];
}

- (void)retryAfterWait {
    NSInteger waits = _waits;
    [self retry];
    _waits = waits;
}

- (void)retry {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(retryAfterWait) object:nil];
    _waits = 0;
    VDVideo *video = _video;
    if (!video) return;
    NSInteger load = ++_load;
    if (!_advancing) [self dropMovie];   // tự phát tiếp thì giữ trình phát, để không bị thoát toàn màn hình
    BOOL automatic = _advancing;
    _advancing = NO;
    _message = nil;
    _loading = YES;
    _fetching = YES;
    [self changed];
    [VDAPI stream:video.videoId completion:^(VDStream *stream, NSError *error) {
        if (load != self->_load) return;
        self->_fetching = NO;
        if (error) {
            // Tự phát gặp video không có luồng phát thì sang video sau, nhưng không dò mãi.
            if (automatic && error.code == VDErrorNoStream && self->_skips < 5) {
                self->_skips++;
                self->_related = self->_queue;
                if ([self playNext]) return;
            }
            self->_skips = 0;
            if (error.code == VDErrorRobot) [self waitThenRetry:error.localizedDescription];
            else [self fail:error.localizedDescription];
            return;
        }
        self->_skips = 0;
        video.title = stream.title ?: video.title;
        video.channel = stream.author ?: video.channel;
        NSNumberFormatter *f = [[NSNumberFormatter alloc] init];
        f.numberStyle = NSNumberFormatterDecimalStyle;
        NSMutableArray *info = [NSMutableArray array];
        if (stream.views > 0) [info addObject:[NSString stringWithFormat:VDL(@"%@ lượt xem", @"%@ views"), [f stringFromNumber:@(stream.views)]]];
        if ([stream.details length]) [info addObject:stream.details];
        video.meta = [info componentsJoinedByString:@"\n"];
        [self play:stream];
    }];
}

#pragma mark Giữ độ phân giải

- (BOOL)serveVideo {
    NSString *one = _levels ? [VDPlaylist only:[_levels[_level] integerValue] in:_playlist] : nil;
    return [_server serve:one ?: _playlist];
}

// Mức nét nhất mà tốc độ này kham được.
- (NSInteger)levelFor:(double)speed margin:(double)margin {
    NSInteger i = 0, last = (NSInteger)[_levels count] - 1;
    while (i < last && [_levels[i] doubleValue] * margin > speed) i++;
    return MAX(i, 0);
}

- (void)moveTo:(NSInteger)level {
    NSTimeInterval now = _movie.currentPlaybackTime;
    if (!(now > 0)) now = -1;
    _level = level;
    [self serveVideo];
    _loading = YES;
    [self loadFrom:now play:YES];
    [self changed];
}

// Mỗi lần phải hạ thì chờ lâu hơn mới thử nâng lại (1, 2, 4... phút), để hình không nhảy lên xuống mãi.
- (BOOL)lower {
    if (!_levels || _level + 1 >= (NSInteger)[_levels count]) return NO;
    NSInteger fits = _speed > 0 ? [self levelFor:_speed margin:1.2] : 0;
    _upAfter = [NSDate timeIntervalSinceReferenceDate] + (60 << MIN(_lowered, 5));
    _lowered++;
    [self moveTo:MAX(_level + 1, fits)];
    return YES;
}

- (void)startMeter {
    [_meter invalidate];
    _meter = nil;
    _stuck = _calm = _jerky = _dropped = 0;
    _lastTime = -1;
    if (_levels) _meter = [NSTimer scheduledTimerWithTimeInterval:3 target:self selector:@selector(measure) userInfo:nil repeats:YES];
}

- (void)measure {
    if (!_movie || _away) return;
    MPMovieAccessLogEvent *e = [_movie.accessLog.events lastObject];
    if (e.observedBitrate > 0) _speed = e.observedBitrate;
#ifdef VD_TEST
    NSString *fake = [NSString stringWithContentsOfFile:@"/tmp/vd-speed" encoding:NSUTF8StringEncoding error:NULL];
    if (fake) _speed = [fake doubleValue];
#endif
    NSTimeInterval now = _movie.currentPlaybackTime;
    BOOL paused = !_loading && _movie.playbackState != MPMoviePlaybackStatePlaying && !(_movie.loadState & MPMovieLoadStateStalled);
    if (paused) { _stuck = _calm = 0; return; }
    // Đứng yên 6 giây, hoặc mở mãi 15 giây chưa chạy: mạng không theo kịp mức này.
    BOOL moving = now > _lastTime + 0.5 || now < _lastTime - 0.5;
    _lastTime = now >= 0 ? now : -1;
#ifdef VD_TEST
    if ([[NSFileManager defaultManager] fileExistsAtPath:@"/tmp/vd-stuck"]) moving = NO;
#endif
    _stuck = moving && !_loading ? 0 : _stuck + 1;
    if (_stuck >= (_loading ? 5 : 2)) { [self lower]; return; }
    // Rớt hơn 20 khung hình mỗi 3 giây, ba lần liền: chip không theo kịp.
    NSInteger dropped = e.numberOfDroppedVideoFrames;
    _jerky = dropped - _dropped > 20 ? _jerky + 1 : 0;
    _dropped = dropped;
    if (_jerky >= 3) { if ([self lower]) _upAfter = INFINITY; return; }
    // Mạng dư 50% so với mức nét hơn trong khoảng 9 giây liền thì nâng.
    NSInteger better = [self levelFor:_speed margin:1.5];
    BOOL room = better < _level && !_loading && [NSDate timeIntervalSinceReferenceDate] > _upAfter && _movie.duration - now > 20;
    _calm = room ? _calm + 1 : 0;
    if (_calm >= 3) [self moveTo:better];
}

- (void)play:(VDStream *)stream {
    _playlist = stream.playlist;
    _levels = [VDSettings keepSharp] ? [VDPlaylist levels:_playlist] : nil;
    if ([_levels count] < 2) _levels = nil;
    _level = _speed > 0 ? [self levelFor:_speed margin:1.2] : 0;
    _upAfter = _lowered = 0;
    if (![self serveVideo]) { [self fail:VDL(@"Không mở được máy chủ phát cục bộ.", @"Could not start the local playback server.")]; return; }
    if (_away && [VDSettings background] && [VDPlaylist audioOnly:_playlist]) [self playSoundFrom:-1];
    else [self loadFrom:-1 play:YES];     // -1: từ đầu
    [self changed];
}

- (void)showIn:(UIView *)host controls:(BOOL)controls {
    if (!controls) _sharp = [self.quality integerValue];
    BOOL grew = controls && !_controls;
    _host = host;
    _controls = controls;
    [self attach];
    if (grew) [self sharpen];
}

// iOS hạ chất lượng khi khung nhỏ và tải trước bản thấp đó, nên mở lớn lại vẫn mờ.
// Nạp lại đúng chỗ đang xem; playlist luôn bắt đầu từ bản nét nhất.
- (void)sharpen {
    NSTimeInterval now = _movie.currentPlaybackTime;
    if (!_movie || _levels || _loading || [self.quality integerValue] >= _sharp || !(_movie.duration > 0) || !(now >= 0) ||
        _movie.playbackState != MPMoviePlaybackStatePlaying || _movie.duration - now < 10) return;
    _loading = YES;
    [self loadFrom:now play:YES];
    [self changed];
}

- (void)loadFrom:(NSTimeInterval)start play:(BOOL)play {
    // Đổi địa chỉ trên một trình phát đang chạy từng làm mediaserverd của iOS 6 treo, kéo theo cả app.
    // Vì vậy luôn tạo trình phát mới; chỉ dùng lại khi đang toàn màn hình, để không bị thoát ra.
    if (!_movie.fullscreen) {
        NSString *playlist = _playlist;
        [self dropMovie];
        _playlist = playlist;
        _movie = [[MPMoviePlayerController alloc] init];
        _movie.movieSourceType = MPMovieSourceTypeStreaming;
        _movie.scalingMode = MPMovieScalingModeAspectFit;
        _movie.allowsAirPlay = YES;
        _movie.shouldAutoplay = play;
        _movie.view.backgroundColor = [UIColor blackColor];
        _movie.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [self attach];
    }
    // Địa chỉ phải khác lần trước, nếu không trình phát coi như chưa đổi gì.
    _movie.initialPlaybackTime = start;
    _movie.contentURL = [NSURL URLWithString:[NSString stringWithFormat:@"%@?n=%d", [[_server URL] absoluteString], (int)++_serial]];
    [_movie prepareToPlay];
    _restAt = play ? 0 : start;
    if (play) [_movie play];
    [self startMeter];
}

- (void)attach {
    UIView *host = _host;
    if (!_movie || !host) return;
    MPMovieControlStyle style = _controls ? MPMovieControlStyleEmbedded : MPMovieControlStyleNone;
    if (!_movie.fullscreen && _movie.controlStyle != style) _movie.controlStyle = style;
    if (_movie.view.superview == host) return;
    _movie.view.frame = host.bounds;
    [host insertSubview:_movie.view atIndex:0];
}

- (void)fail:(NSString *)message {
    [self dropMovie];
    [self letGo];
    _loading = NO;
    _message = [message copy];
    [self changed];
}

// iOS 6 bỏ qua initialPlaybackTime nếu nạp xong mà chưa phát, nên đưa về chỗ cũ khi người xem bấm phát.
- (void)playbackState:(NSNotification *)n {
    if (!_movie || n.object != _movie || _restAt <= 0 || _movie.playbackState != MPMoviePlaybackStatePlaying) return;
    NSTimeInterval at = _restAt;
    _restAt = 0;
    if (_movie.currentPlaybackTime < at - 10 || !(_movie.currentPlaybackTime >= 0)) _movie.currentPlaybackTime = at;
}

- (void)loadState:(NSNotification *)n {
    if (!_movie || n.object != _movie || !(_movie.loadState & MPMovieLoadStatePlayable) || !_loading) return;
    _loading = NO;
    if (_restAt > 0) _movie.currentPlaybackTime = _restAt;
    [self letGo];
    [self tellLockScreen];
    [self changed];
}

- (void)finished:(NSNotification *)n {
    if (!_movie || n.object != _movie) return;
    NSInteger reason = [n.userInfo[MPMoviePlayerPlaybackDidFinishReasonUserInfoKey] integerValue];
    if (reason == MPMovieFinishReasonPlaybackEnded && !_loading && [VDSettings autoplay]) [self playNext];
    if (reason != MPMovieFinishReasonPlaybackError) return;
    if (!_lowered && !_away && [self lower]) return;      // có thể chỉ mức này hỏng; thử mức thấp hơn một lần
    [VDAPI forget:_video.videoId];
    NSError *error = n.userInfo[@"error"];
    NSString *detail = [[_movie.errorLog.events lastObject] errorComment] ?: error.localizedDescription;
    NSLog(@"ViDi: lỗi phát %@ | %@", error, detail);
    if (_movie.fullscreen) [_movie setFullscreen:NO animated:NO];
    [self fail:[NSString stringWithFormat:VDL(@"Không phát được video.\n%@\nThử giảm chất lượng ở tab Tài khoản.", @"Could not play this video.\n%@\nTry a lower quality on the Account tab."), detail ?: @""]];
}

// Trình phát tự đổi chất lượng theo mạng. Nhật ký truy cập cho biết bản đang tải; naturalSize
// thì không dùng được vì trên iOS 6 nó báo 480p ngay cả khi đang phát bản 240p.
- (NSString *)quality {
    double bandwidth = [[_movie.accessLog.events lastObject] indicatedBitrate];
    NSArray *wh = [[VDPlaylist resolutionForBandwidth:bandwidth in:_playlist] componentsSeparatedByString:@"x"];
    return [wh count] == 2 ? [NSString stringWithFormat:@"%dp", (int)MIN([wh[0] integerValue], [wh[1] integerValue])] : nil;
}
@end
