// Chạy trên Linux bằng GNUstep: core_tests <thư mục chứa phản hồi mẫu>
#import "../Core/VDParser.h"
#import "../Core/VDPlaylist.h"
#import "../Core/VDLocalServer.h"
#include <stdio.h>

static int failures;
static void Check(BOOL ok, NSString *what) {
    printf("%s  %s\n", ok ? "PASS" : "FAIL", [what UTF8String]);
    if (!ok) failures++;
}
static id Load(NSString *dir, NSString *name) {
    NSData *d = [NSData dataWithContentsOfFile:[dir stringByAppendingPathComponent:name]];
    return d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:NULL] : nil;
}
static NSString *Read(NSString *dir, NSString *name) {
    return [NSString stringWithContentsOfFile:[dir stringByAppendingPathComponent:name] encoding:NSUTF8StringEncoding error:NULL];
}
static NSUInteger Count(NSString *s, NSString *what) { return [[s componentsSeparatedByString:what] count] - 1; }

int main(int argc, char **argv) {
    @autoreleasepool {
        NSString *dir = [NSString stringWithUTF8String:argv[1]];
        for (NSString *f in [NSArray arrayWithObjects:@"MWEB_search.json", @"MWEB_search2.json", @"MWEB_next.json", @"TV_search.json", @"TV_next.json", nil]) {
            NSArray *v = [VDParser videosFrom:Load(dir, f)];
            NSUInteger complete = 0;
            for (VDVideo *x in v) if ([x.title length] && [x.channel length] && [x.meta length]) complete++;
            VDVideo *first = [v count] ? [v objectAtIndex:0] : nil;
            printf("      %s: %lu video, %lu du thong tin | %s | %s | %s | %s\n", [f UTF8String], (unsigned long)[v count], (unsigned long)complete,
                   [first.title UTF8String], [first.channel UTF8String], [first.meta UTF8String], [first.duration UTF8String]);
            Check([v count] >= 8 && complete * 10 >= [v count] * 8, [f stringByAppendingString:@" doc duoc danh sach"]);
        }
        NSUInteger faces = 0;
        NSArray *found = [VDParser videosFrom:Load(dir, @"MWEB_search.json")];
        for (VDVideo *x in found) if ([x.avatar hasPrefix:@"https://"]) faces++;
        Check(faces > 0 && faces * 10 >= [found count] * 8, @"co anh kenh (MWEB)");
        Check([VDParser continuationFrom:Load(dir, @"MWEB_search.json")] != nil, @"token trang 2 (MWEB)");
        Check([VDParser continuationFrom:Load(dir, @"MWEB_search2.json")] != nil, @"token trang 3 (MWEB)");
        Check([VDParser continuationFrom:Load(dir, @"TV_next.json")] != nil, @"token (TV)");
        Check([VDParser continuationFrom:Load(dir, @"TV_search.json")] == nil, @"bo qua token cua hang ngang");
        Check([[VDParser videosFrom:[NSNull null]] count] == 0 && [VDParser continuationFrom:@"x"] == nil, @"du lieu la khong lam hong parser");

        NSString *path = [VDParser baseScriptPathFromTVPage:Read(dir, @"tv.html")];
        Check([path hasPrefix:@"/s/"], @"tim thay base-js cua trang TV");
        NSArray *clients = [VDParser tvClientsFromScript:Read(dir, @"tv.js")];
        Check([clients count] >= 1 && [[[clients objectAtIndex:0] objectAtIndex:0] hasSuffix:@"apps.googleusercontent.com"], @"tim thay client dang nhap TV");

        NSString *m = [VDPlaylist rewrite:Read(dir, @"dQw4w9WgXcQ.m3u8") maxHeight:480 maxFastHeight:0];
        Check(m && [m rangeOfString:@"vp09"].location == NSNotFound && [m rangeOfString:@"SUBTITLES"].location == NSNotFound, @"chi con H.264");
        Check([m rangeOfString:@"x720"].location == NSNotFound && [m rangeOfString:@"x480"].location != NSNotFound, @"gioi han 480p");
        NSArray *levels = [VDPlaylist levels:m];
        NSString *one = [VDPlaylist only:[[levels objectAtIndex:0] integerValue] in:m];
        NSMutableArray *sizes = [NSMutableArray array];
        for (NSNumber *b in levels) [sizes addObject:[VDPlaylist resolutionForBandwidth:[b doubleValue] in:m]];
        Check([[sizes componentsJoinedByString:@" "] isEqual:@"854x480 640x360 426x240 256x144"], @"cac muc, net nhat truoc");
        Check(Count(one, @"#EXT-X-STREAM-INF") == 1 && Count(one, @"854x480") == 1 && Count(one, @"TYPE=AUDIO") >= 1 && Count(one, @"http") == Count(m, @"TYPE=AUDIO") + 1, @"ghim mot muc");
        Check([VDPlaylist only:5 in:m] == nil && [[VDPlaylist levels:nil] count] == 0, @"khong co muc do thi tra nil");
        NSString *sound = [VDPlaylist audioOnly:m];
        Check(Count(sound, @"#EXT-X-STREAM-INF") == 1 && Count(sound, @"itag/234/") == 1 && [sound rangeOfString:@"avc1"].location == NSNotFound, @"ban chi tieng");
        Check([VDPlaylist audioOnly:@"#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=9,CODECS=\"avc1.1,mp4a\"\nhttp://a/1\n"] == nil, @"tieng chung voi hinh thi khong tach");
        NSString *dub = [VDPlaylist rewrite:Read(dir, @"0e3GPea1Tyg.m3u8") maxHeight:360 maxFastHeight:0];
        Check(Count(dub, @"TYPE=AUDIO") == 2, @"moi nhom con mot ban audio");
        Check([dub rangeOfString:@"original"].location != NSNotFound || [dub rangeOfString:@"lang%3Den-US"].location != NSNotFound, @"giu audio goc");
        NSString *fast = @"#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=9,CODECS=\"avc1.1,mp4a\",RESOLUTION=1280x720,FRAME-RATE=60\nhttp://a/60\n"
                          "#EXT-X-STREAM-INF:BANDWIDTH=5,CODECS=\"avc1.1,mp4a\",RESOLUTION=640x360,FRAME-RATE=30\nhttp://a/30\n";
        NSString *r = [VDPlaylist rewrite:fast maxHeight:720 maxFastHeight:0];
        Check([r rangeOfString:@"a/60"].location == NSNotFound && [r rangeOfString:@"a/30"].location != NSNotFound, @"uu tien 30 fps");
        NSString *sharp = [VDPlaylist rewrite:fast maxHeight:1080 maxFastHeight:720];
        Check([sharp rangeOfString:@"a/60"].location < [sharp rangeOfString:@"a/30"].location, @"cho phep 60 fps, ban net nhat dung dau");
        Check([m rangeOfString:@"854x480"].location < [m rangeOfString:@"640x360"].location, @"xep tu net den mo");
        Check([[VDPlaylist rewrite:fast maxHeight:100 maxFastHeight:0] rangeOfString:@"a/30"].location != NSNotFound, @"luon con ban thap nhat");
        Check([[VDPlaylist resolutionForBandwidth:862512 in:m] isEqual:@"854x480"] && [[VDPlaylist resolutionForBandwidth:300694 in:m] isEqual:@"426x240"], @"bang thong -> do phan giai");
        Check([VDPlaylist resolutionForBandwidth:0 in:m] == nil && [VDPlaylist resolutionForBandwidth:5 in:nil] == nil, @"chua biet do phan giai thi tra nil");
        Check([VDPlaylist rewrite:@"#EXTM3U\n" maxHeight:480 maxFastHeight:0] == nil, @"playlist rong tra ve nil");

        VDLocalServer *s = [[VDLocalServer alloc] init];
        Check([s serve:m], @"mo may chu cuc bo");
        NSData *want = [m dataUsingEncoding:NSUTF8StringEncoding];
        Check([[NSData dataWithContentsOfURL:[s URL]] isEqual:want], @"tra dung playlist");
        NSURL *before = [s URL];
        Check([s restart] && [[s URL] isEqual:before] && [[NSData dataWithContentsOfURL:[s URL]] isEqual:want], @"mo lai dung cong cu");
        if (argc > 2) {
            printf("URL %s\n", [[[s URL] absoluteString] UTF8String]);
            fflush(stdout);
            [NSThread sleepForTimeInterval:atoi(argv[2])];
        }
        [s stop];
    }
    printf("%d loi\n", failures);
    return failures != 0;
}
