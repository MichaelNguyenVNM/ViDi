#import "VDPlayer.h"
#import "VDAPI.h"
#import "VDNet.h"
#import "VDLocalServer.h"
#import "VDParser.h"
#import "VDPlaylist.h"
#import "VDSettings.h"
#import "VDLibrary.h"
#import "VDEmbedView.h"
#import <AVFoundation/AVFoundation.h>

NSString * const VDPlayerDidChangeNotification = @"VDPlayerDidChange";
NSString * const VDPlayerMessageDidChangeNotification = @"VDPlayerMessageDidChange";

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
    NSInteger _blocks;          // số lần liền nhau bị YouTube hỏi robot
    NSTimeInterval _restUntil;  // nghỉ tới lúc này
    NSTimer *_restClock;
    NSString *_own;             // video mà người dùng đã chọn quay lại trình phát ViDi
    BOOL _auto, _over;          // video này do tự phát mở ra; trình phát YouTube đã báo hết video
    NSInteger _asks;            // số lần đã hỏi trình phát YouTube về phụ đề
    NSTimeInterval _takeAt;             // giây nhận lại từ trình phát YouTube
    BOOL _wasPlaying;           // lúc app sắp rời màn hình
    UIBackgroundTaskIdentifier _task;
    NSTimer *_beat;             // phụ đề, bỏ qua tài trợ, ghi chỗ đang xem
    NSInteger _beats;
    BOOL _live, _noted;         // _noted: đã ghi video này vào lịch sử
    NSArray *_cues;             // phụ đề đang hiện: @[bắt đầu, kết thúc, chữ]
    UILabel *_line;
    NSMutableArray *_parts;     // đoạn tài trợ chưa bỏ qua
    NSTimeInterval _from;       // lần nạp này bắt đầu từ giây nào; lúc chưa tới đó trình phát báo giây 0, đừng tưởng đang ở đoạn mở đầu
    NSTimeInterval _flashUntil;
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

#pragma mark Vị trí, phụ đề, đoạn tài trợ

- (NSTimeInterval)time {
    if (_embed) return _embed.time;
    NSTimeInterval t = _sound ? CMTimeGetSeconds(_sound.currentTime) : _movie.currentPlaybackTime;
    return t > 0 ? t : 0;
}

- (NSTimeInterval)length {
    if (_embed) return _embed.length;
    NSTimeInterval t = _live ? 0 : _sound ? CMTimeGetSeconds(_sound.currentItem.duration) : _movie.duration;
    return t > 0 && t < 1e6 ? t : 0;
}

- (void)seekTo:(NSTimeInterval)time {
    if (_loading || !(_movie || _sound || _embed)) return;
    time = MAX(0, self.length > 0 ? MIN(time, self.length - 1) : time);
    _restAt = 0;
    if (_embed) { [_embed seekTo:time]; return; }
    if (_sound) [_sound seekToTime:CMTimeMakeWithSeconds(time, 600)];
    else _movie.currentPlaybackTime = time;
    [self tellLockScreen];
}

// Ghi chỗ đang xem. Gọi trước mọi thứ làm mất trình phát.
- (void)note {
    if (!_loading && !_live && _video) [[VDLibrary shared] stoppedAt:self.time of:self.length video:_video.videoId];
}

- (void)beat {
    if (!_video || _loading || (_message && !_embed)) { _line.hidden = YES; return; }
    if (_embed && ![self beatEmbed]) return;
    NSTimeInterval now = self.time;
    for (NSArray *part in _parts) {
        double from = [part[0] doubleValue], to = [part[1] doubleValue];
        if (now < from || now > to - 1 || (!_embed && to <= _from)) continue;
        [_parts removeObjectIdenticalTo:part];     // tua ngược lại để xem thì không bị bỏ qua lần nữa
        [self seekTo:to];
        [self flash:VDL(@"Đã bỏ qua một đoạn", @"Skipped a segment")];
        break;
    }
    if (++_beats % 20 == 0) [self note];
    if (_beats % 60 == 0) [[VDLibrary shared] save];
    if ([NSDate timeIntervalSinceReferenceDate] < _flashUntil) return;
    NSString *text = nil;
    for (NSArray *cue in _cues) {
        if ([cue[0] doubleValue] > now) break;
        if ([cue[1] doubleValue] > now) text = cue[2];
    }
    [self write:text];
}

// Trả về NO khi trình phát YouTube chưa chạy video (đang tải, tạm dừng, quảng cáo, đã hết).
- (BOOL)beatEmbed {
    if (_embed.ended && !_over) {
        _over = YES;
        [[VDLibrary shared] stoppedAt:self.length of:self.length video:_video.videoId];
        if ([VDSettings autoplay]) [self playNext];
    } else if (_embed.failed && _auto) {
        _auto = NO;
        [self passOver];
    }
    if (!_embed.running) return NO;
    _over = _auto = NO;
    _skips = 0;
    if ([_video.title length]) [self began];       // mở bằng liên kết thì tên video tới sau
    if (!_captions && _asks < 40 && ++_asks % 8 == 0 && (_captions = [_embed captions])) {
        [self pickCaption];
        if (_caption < 0) [_embed showCaption:nil];        // nạp phụ đề xong YouTube có thể tự bật
        [self changed];
    }
    return YES;
}

// Tự phát gặp video không xem được thì sang video sau, nhưng không dò mãi.
- (BOOL)passOver {
    if (_skips >= 5) return NO;
    _skips++;
    if (_queue) _related = _queue;
    return [self playNext];
}

- (void)flash:(NSString *)text {
    if (_embed) { [_embed say:text]; return; }
    _flashUntil = [NSDate timeIntervalSinceReferenceDate] + 2;
    [self write:text];
}

- (void)write:(NSString *)text {
    UIView *screen = _movie.view;
    // Toàn màn hình thì iOS chuyển hình sang cửa sổ riêng; dòng chữ phải đi theo.
    if (_movie.fullscreen) screen = [[[[UIApplication sharedApplication] keyWindow] subviews] lastObject];
    if (![text length] || !screen || _sound || (!_controls && !_movie.fullscreen)) { _line.hidden = YES; return; }
    if (!_line) {
        _line = [[UILabel alloc] init];
        _line.backgroundColor = [UIColor colorWithWhite:0 alpha:0.7];
        _line.textColor = [UIColor whiteColor];
        _line.textAlignment = NSTextAlignmentCenter;
        _line.numberOfLines = 0;
        _line.userInteractionEnabled = NO;
    }
    CGSize s = screen.bounds.size;
    _line.font = [UIFont boldSystemFontOfSize:MAX(13, MIN(26, s.width / 34))];
    CGSize t = [text sizeWithFont:_line.font constrainedToSize:CGSizeMake(s.width - 40, s.height / 2)];
    _line.text = text;
    _line.frame = CGRectIntegral(CGRectMake((s.width - t.width) / 2 - 6, s.height - t.height - 50, t.width + 12, t.height + 4));
    _line.hidden = NO;
    if (_line.superview != screen || [screen.subviews lastObject] != _line) [screen addSubview:_line];
}

- (void)showCaption:(NSInteger)index {
    _caption = index >= 0 && index < (NSInteger)[_captions count] ? index : -1;
    _cues = nil;
    if (_caption < 0) { [VDSettings setCaptionLang:@""]; [_embed showCaption:nil]; return; }
    NSDictionary *track = _captions[_caption];
    [VDSettings setCaptionLang:track[@"code"]];
    if (_embed) { [_embed showCaption:track]; return; }
    NSInteger load = _load;
    [VDAPI captions:track completion:^(NSArray *cues) {
        if (load != self->_load || self->_caption != index) return;
        self->_cues = cues;
        if (![cues count]) { self->_caption = -1; [self flash:VDL(@"Không tải được phụ đề", @"Could not load captions")]; }
    }];
}

// Lần trước bật tiếng nào thì video sau tự bật tiếng đó, ưu tiên bản người viết hơn bản tự động.
- (void)pickCaption {
    NSString *want = [VDSettings captionLang];
    NSInteger best = -1;
    for (NSInteger i = 0; i < (NSInteger)[_captions count] && [want length]; i++) {
        if (![_captions[i][@"code"] isEqual:want]) continue;
        if (best < 0 || [_captions[best][@"auto"] boolValue]) best = i;
    }
    if (best >= 0) [self showCaption:best];
}

- (void)loadParts {
    _parts = nil;
    if (![VDSettings skipAds] || _live) return;
    NSInteger load = _load;
    [VDAPI sponsorParts:_video.videoId completion:^(NSArray *parts) {
        if (load == self->_load) self->_parts = [parts mutableCopy];
    }];
}

// Vị trí bắt đầu cho loadFrom: -1 là từ đầu.
- (NSTimeInterval)startTime {
    NSTimeInterval take = _takeAt;
    _takeAt = 0;
    if (take > 1 && !_live) return take;
    _resumed = _live ? 0 : [[VDLibrary shared] resumeTime:_video.videoId];
    return _resumed > 0 ? _resumed : -1;
}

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
    [self note];
    [[VDLibrary shared] save];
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
    if (!_sound) { [self changed]; [self offerEmbed]; return; }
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
    _from = start;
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
            [self began];
            [self tellLockScreen];
            [self changed];
            [self performSelector:@selector(letGo) withObject:nil afterDelay:3];
        }
    });
}

- (void)soundEnded:(NSNotification *)n {
    if (!_sound || _loading || n.object != _sound.currentItem) return;
    [self note];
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
    [self note];
    [[VDLibrary shared] save];
    _load++;
    [_beat invalidate];
    _beat = nil;
    [self forgetExtras];
    _list = nil;
    [self stopRestClock];
    [self dropEmbed];
    _fetching = NO;
    [self dropMovie];
    [_server stop];
    [self letGo];
    _video = nil;
    _related = nil;
    _message = nil;
    _noStream = NO;
    _loading = NO;
    [self tellLockScreen];
    [self changed];
}

- (void)forgetExtras {
    _captions = _cues = nil;
    _parts = nil;
    _caption = -1;
    _resumed = 0;
    _live = _noted = NO;
    _line.hidden = YES;
}

static NSInteger IndexOf(NSArray *list, NSString *videoId) {
    for (NSUInteger i = 0; i < [list count]; i++) if ([[list[i] videoId] isEqualToString:videoId]) return i;
    return NSNotFound;
}

- (void)open:(VDVideo *)video {
    if ([video.videoId isEqualToString:_video.videoId] && (_movie || _sound || _loading || _embed)) return;
    [self note];
    _own = nil;
    [self forgetExtras];
    if (IndexOf(_list, video.videoId) == NSNotFound) _list = nil;      // rẽ sang video ngoài danh sách
    // Dùng bản sao, vì thông tin chi tiết ghi thêm ở dưới không được lẫn vào danh sách.
    VDVideo *v = [[VDVideo alloc] init];
    v.videoId = video.videoId;
    v.title = video.title;
    v.channel = video.channel;
    v.meta = video.meta;
    v.kind = video.kind;
    v.channelId = video.channelId;
    v.duration = video.duration;
    v.avatar = video.avatar;
    _video = v;
    _related = nil;
    [_played removeObject:v.videoId];
    [_played addObject:v.videoId];
    if ([_played count] > 50) [_played removeObjectAtIndex:0];
    [self stopRestClock];
    [self dropEmbed];
    _takeAt = 0;
    [self start];
}

- (BOOL)step:(NSInteger)by {
    NSInteger i = IndexOf(_list, _video.videoId);
    if (i == NSNotFound || i + by < 0 || i + by >= (NSInteger)[_list count]) return NO;
    [self open:_list[i + by]];
    return YES;
}

- (BOOL)playNext {
    [self hold];
    if (_list) {
        NSInteger i = IndexOf(_list, _video.videoId);
        if (i == NSNotFound || i + 1 >= (NSInteger)[_list count]) return NO;
        _advancing = YES;
        return [self step:1];
    }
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
#pragma mark Nghỉ khi YouTube hỏi robot

// Một lần bị từ chối là nghỉ chung cho mọi video: 2, 4 rồi 8 phút. Trong lúc nghỉ, mở video khác không hỏi YouTube nữa.
// Hết giờ thì tự thử lại video đang mở, sau ba lần liền không được thì để người dùng tự bấm.
- (void)rest {
    int minutes = 2 << MIN(_blocks, 2);
    _blocks++;
    _restUntil = [NSDate timeIntervalSinceReferenceDate] + minutes * 60;
#ifdef VD_TEST
    if (access("/tmp/vd-rest", F_OK) == 0) _restUntil = [NSDate timeIntervalSinceReferenceDate] + minutes * 10;
#endif
    [self showRest];
}

- (NSString *)restText {
    int left = (int)ceil(_restUntil - [NSDate timeIntervalSinceReferenceDate]);
    NSString *why = VDL(@"YouTube đang tạm chặn phát video trên mạng này để kiểm tra robot.\nĐăng nhập trong ViDi không gỡ được.",
                        @"YouTube is temporarily blocking playback on this network to check for bots.\nSigning in to ViDi does not lift this.");
    if (left <= 0) return [why stringByAppendingString:VDL(@"\n\nHãy bấm Thử lại, hoặc xem trên trang YouTube.", @"\n\nTap Try again, or watch on the YouTube site.")];
    NSString *clock = [NSString stringWithFormat:@"%d:%02d", left / 60, left % 60];
    return [why stringByAppendingFormat:_blocks > 3 ? VDL(@"\n\nNên đợi thêm %@ rồi bấm Thử lại.", @"\n\nBest to wait another %@, then tap Try again.")
                                                    : VDL(@"\n\nTự thử lại sau %@.", @"\n\nTrying again in %@."), clock];
}

- (void)showRest {
    _noStream = YES;
    [self fail:[self restText]];
    [_restClock invalidate];
    _restClock = [NSTimer scheduledTimerWithTimeInterval:1 target:self selector:@selector(restTick) userInfo:nil repeats:YES];
}

- (void)restTick {
    BOOL over = _restUntil <= [NSDate timeIntervalSinceReferenceDate];
    if (over) [self stopRestClock];
    if (over && _blocks <= 3 && !_away) {
        if (_embed) [self probe]; else [self retry];
        return;
    }
    if (_embed) return;
    // Chỉ đổi dòng chữ: dựng lại cả trang mỗi giây thì các nút khó bấm.
    _message = [self restText];
    [[NSNotificationCenter defaultCenter] postNotificationName:VDPlayerMessageDidChangeNotification object:self];
}

#pragma mark Trình phát YouTube phát thay

- (void)openEmbed {
    if (_embed || !_message || !_noStream || !_video) return;
    [self forgetExtras];
    _over = NO;
    _asks = 0;
    _resumed = [[VDLibrary shared] resumeTime:_video.videoId];
    _embed = [[VDEmbedView alloc] initWithVideoId:_video.videoId from:_resumed];
    [self loadParts];
    [self startBeat];
    [self attach];
    [self changed];
}

// Người dùng đã chọn "Dùng trình phát ViDi" thì để nguyên thông báo và hai nút.
- (void)offerEmbed {
    if (_embeds && !_away && _host.window && ![_own isEqualToString:_video.videoId]) [self openEmbed];
}

- (void)dropEmbed {
    if (!_embed) return;
    VDEmbedView *old = _embed;
    _embed = nil;
    [old close];
    [self forgetExtras];
}

- (void)useOwn {
    _own = _video.videoId;
    [self retry];
}

// Hỏi lại trong lúc trình phát YouTube đang chạy, không đụng tới nó. Bị chặn nữa thì nghỉ tiếp như thường.
- (void)probe {
    NSInteger load = _load;
    [VDAPI stream:_video.videoId completion:^(VDStream *stream, NSError *error) {
        if (load != self->_load || !self->_embed) return;
        if (error.code == VDErrorRobot && [error.domain isEqualToString:VDErrorDomain]) { [self rest]; return; }
        if (error) return;
        [self->_restClock invalidate];
        self->_restClock = [NSTimer scheduledTimerWithTimeInterval:1 target:self selector:@selector(takeBack) userInfo:nil repeats:YES];
    }];
}

// Luồng đã nhớ sẵn; đợi lúc video đang chạy thật rồi mới chuyển.
- (void)takeBack {
    if (!_embed) { [self stopRestClock]; return; }
    NSTimeInterval t = _away ? -1 : [_embed playingTime];
    if (t < 0) return;
    _takeAt = t;
    [self retry];
}

- (void)stopRestClock {
    [_restClock invalidate];
    _restClock = nil;
}

// Mở video: đang nghỉ thì không hỏi YouTube, trừ khi luồng của video này còn nhớ được.
- (void)start {
    if (_restUntil > [NSDate timeIntervalSinceReferenceDate] && ![VDAPI hasStream:_video.videoId]) {
        _load++;            // bỏ câu trả lời của video trước nếu đang chờ
        _auto = _advancing;
        if (!_auto) _skips = 0;
        _advancing = _fetching = NO;
        [self showRest];
        return;
    }
    [self retry];
}

- (void)retry {
    [self stopRestClock];
    if (_embed) [self note];
    [self dropEmbed];
    VDVideo *video = _video;
    if (!video) return;
    NSInteger load = ++_load;
    if (!_advancing) [self dropMovie];   // tự phát tiếp thì giữ trình phát, để không bị thoát toàn màn hình
    BOOL automatic = _auto = _advancing;
    _advancing = NO;
    _message = nil;
    _noStream = NO;
    _loading = YES;
    _fetching = YES;
    [self changed];
    [VDAPI stream:video.videoId completion:^(VDStream *stream, NSError *error) {
        if (load != self->_load) return;
        self->_fetching = NO;
        if (error) {
            // Có chỗ cho trình phát YouTube thì để nó thử; không thì sang video sau.
            if (automatic && error.code == VDErrorNoStream && (!self->_embeds || self->_away) && [self passOver]) return;
            if (!automatic) self->_skips = 0;
            if (error.code == VDErrorRobot) [self rest];
            else {
                self->_noStream = [error.domain isEqualToString:VDErrorDomain];
                [self fail:error.localizedDescription];
            }
            return;
        }
        self->_skips = 0;
        self->_blocks = 0;
        self->_restUntil = 0;
        video.title = stream.title ?: video.title;
        video.channel = stream.author ?: video.channel;
        video.channelId = stream.channelId ?: video.channelId;
        self->_live = stream.live;
        self->_captions = stream.captions;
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
    NSTimeInterval start = [self startTime];
    if (_away && [VDSettings background] && [VDPlaylist audioOnly:_playlist]) [self playSoundFrom:start];
    else [self loadFrom:start play:YES];
    [self pickCaption];
    [self loadParts];
    [self startBeat];
    [self changed];
}

- (void)startBeat {
    if (!_beat) _beat = [NSTimer scheduledTimerWithTimeInterval:0.25 target:self selector:@selector(beat) userInfo:nil repeats:YES];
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
    _from = start;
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
    if (!host) return;
    if (_embed && _embed.superview != host) {
        _embed.frame = host.bounds;
        _embed.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [host addSubview:_embed];
    }
    if (!_movie) return;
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
    [self offerEmbed];
}

// iOS 6 bỏ qua initialPlaybackTime nếu nạp xong mà chưa phát, nên đưa về chỗ cũ khi người xem bấm phát.
- (void)playbackState:(NSNotification *)n {
    if (!_movie || n.object != _movie || _restAt <= 0 || _movie.playbackState != MPMoviePlaybackStatePlaying) return;
    NSTimeInterval at = _restAt;
    _restAt = 0;
    if (_movie.currentPlaybackTime < at - 10 || !(_movie.currentPlaybackTime >= 0)) _movie.currentPlaybackTime = at;
}

// Video thật sự chạy được mới tính là đã xem.
- (void)began {
    if (_noted) return;
    _noted = YES;
    [[VDLibrary shared] watched:_video];
}

- (void)loadState:(NSNotification *)n {
    if (!_movie || n.object != _movie || !(_movie.loadState & MPMovieLoadStatePlayable) || !_loading) return;
    _loading = NO;
    if (_restAt > 0) _movie.currentPlaybackTime = _restAt;
    [self began];
    [self letGo];
    [self tellLockScreen];
    [self changed];
}

- (void)finished:(NSNotification *)n {
    if (!_movie || n.object != _movie) return;
    NSInteger reason = [n.userInfo[MPMoviePlayerPlaybackDidFinishReasonUserInfoKey] integerValue];
    if (reason == MPMovieFinishReasonPlaybackEnded && !_loading) {
        [[VDLibrary shared] stoppedAt:self.length of:self.length video:_video.videoId];
        if ([VDSettings autoplay]) [self playNext];
    }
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
