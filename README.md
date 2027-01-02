<p align="center"><img src="Resources/Icon-72@2x.png" width="96" alt="ViDi"></p>
<h1 align="center">ViDi</h1>
<p align="center">App xem YouTube cho iOS 6<br><em>A YouTube viewer for iOS 6</em><br>
iPhone · iPod touch · iPad (armv7)</p>
<p align="center"><a href="https://github.com/MichaelNguyenVNM/ViDi/releases/latest"><b>Tải về / Download</b></a></p>

ViDi giúp các máy đời cũ chạy iOS 6 xem lại được YouTube. App viết bằng Objective-C, giao diện tiếng Việt và tiếng Anh.
Tên app là tiếng Latin, nghĩa là "tôi đã thấy".

*ViDi brings YouTube back to old devices running iOS 6. It is written in Objective-C, with a Vietnamese and an English
interface. The name is Latin for "I saw".*

## Yêu cầu / Requirements

- **Chỉ hỗ trợ iOS 6.0 trở lên.** iOS 5 và cũ hơn không cài được.<br>
  ***iOS 6.0 or later only.** iOS 5 and earlier are not supported.*
- Máy đã jailbreak: iPhone, iPod touch hoặc iPad.<br>
  *A jailbroken iPhone, iPod touch or iPad.*
- iOS 11 trở lên không chạy được, vì app là bản 32-bit.<br>
  *iOS 11 and later cannot run it, because the app is 32-bit.*

> **Lưu ý:** mình chỉ có 2 thiết bị chạy iOS 6 là **iPad 4 (iOS 6.1.3)** và **iPhone 5 (iOS 6.1.4)**, nên app mới chỉ
> được test trên hai máy này. Máy khác hoặc iOS 7 đến iOS 10 có thể chạy được nhưng chưa được kiểm tra. Nếu bạn thử
> trên máy khác, hãy báo kết quả ở mục [Issues](https://github.com/MichaelNguyenVNM/ViDi/issues).
>
> ***Note:** I only own two iOS 6 devices, an **iPad 4 (iOS 6.1.3)** and an **iPhone 5 (iOS 6.1.4)**, so the app has only
> been tested on these two. Other devices, or iOS 7 to iOS 10, may work but are untested. If you try it on another device,
> please share the result in [Issues](https://github.com/MichaelNguyenVNM/ViDi/issues).*

## Hình ảnh / Screenshots

**iPad**

<p>
<img src="docs/images/ipad-search.jpg" width="49%" alt="iPad: tìm kiếm / search">
<img src="docs/images/ipad-watch.jpg" width="49%" alt="iPad: xem video / watching">
<img src="docs/images/ipad-mini-player.jpg" width="49%" alt="iPad: trình phát thu nhỏ / mini player">
<img src="docs/images/ipad-settings.jpg" width="49%" alt="iPad: cài đặt / settings">
</p>

**iPhone**

<p>
<img src="docs/images/iphone-search.jpg" width="24%" alt="iPhone: tìm kiếm / search">
<img src="docs/images/iphone-suggestions.jpg" width="24%" alt="iPhone: gợi ý / suggestions">
<img src="docs/images/iphone-mini-player.jpg" width="24%" alt="iPhone: trình phát thu nhỏ / mini player">
<img src="docs/images/iphone-light.jpg" width="24%" alt="iPhone: nền sáng / light theme">
</p>

## Tính năng / Features

- Tìm kiếm có gợi ý khi gõ, dán liên kết, xem video và video liên quan. Không cần đăng nhập.<br>
  *Search with suggestions as you type, paste a link, watch videos and browse related ones. No sign-in needed.*
- Trình phát thu nhỏ: bấm lùi hoặc kéo video xuống thì video chạy tiếp ở góc màn hình. Chạm để mở lại, kéo để đổi góc, bấm ✕ để tắt.<br>
  *Mini player: go back or drag the video down and it keeps playing in a corner. Tap to reopen, drag to another corner, tap ✕ to close.*
- Phát tiếng ở nền khi về Home hoặc khoá máy. Lúc đó app chỉ tải tiếng, không tải hình.<br>
  *Background audio when you press Home or lock the device. Only the sound is downloaded, not the picture.*
- Tự phát video tiếp theo. Danh sách phát và "Xem sau" chạy lần lượt theo thứ tự.<br>
  *Autoplays the next video. Playlists and Watch later play in order.*
- Xem tiếp từ chỗ đang dở; chạm hai lần bên trái hoặc phải để tua 10 giây.<br>
  *Resumes where you stopped; double-tap the left or right side to jump 10 seconds.*
- Khi YouTube chặn hoặc không cấp luồng cho ViDi (như nhiều video thiếu nhi), app tự chuyển sang trình phát chính thức của YouTube, có sẵn thanh tua, nút ±10 giây và toàn màn hình; khi được thì tự quay về bản nét hơn.<br>
  *When YouTube blocks ViDi or gives it no stream (as with many kids' videos), the app switches to YouTube's own embedded player, with a seek bar, ±10-second buttons and full screen, and returns to the sharper stream when it can.*
- Phụ đề, chương, bình luận và phản hồi, xem ngay dưới video đang chạy.<br>
  *Captions, chapters, comments and replies, shown below the playing video.*
- Trang kênh (video, Shorts, trực tiếp, danh sách phát) và trình xem Shorts vuốt lên xuống.<br>
  *Channel pages (videos, Shorts, live, playlists) and a swipe-up Shorts player.*
- Lọc tìm kiếm theo thời gian, độ dài, lượt xem, kênh, danh sách phát, Shorts, trực tiếp.<br>
  *Search filters by date, length, views, channels, playlists, Shorts and live.*
- Thư viện gồm video mới, kênh đăng ký, xem sau và lịch sử. Không đăng nhập thì lưu trong máy; đăng nhập thì gộp thêm dữ liệu của tài khoản YouTube và có cả danh sách phát.<br>
  *A library with new videos, subscriptions, Watch later and history. Without an account it is stored on the device; when you sign in, your YouTube account's data is added, along with your playlists.*
- Tuỳ chọn, mặc định tắt: bỏ qua đoạn tài trợ (SponsorBlock) và hiện lượt không thích (Return YouTube Dislike).<br>
  *Optional, off by default: skip sponsor segments (SponsorBlock) and show dislike counts (Return YouTube Dislike).*
- Chọn chất lượng tối đa từ 240p đến 1080p. App giữ bản nét nhất mà mạng kham được: tự hạ khi bị khựng, tự nâng khi mạng khoẻ lại.<br>
  *Maximum quality from 240p to 1080p. The app holds the sharpest stream your network can carry: it steps down when playback stalls and back up when the network recovers.*
- Giao diện sáng và tối, dạng lưới trên iPad.<br>
  *Light and dark themes, with a card grid on iPad.*
- Tiếng Việt và tiếng Anh: tự theo ngôn ngữ của máy, hoặc chọn ở Tài khoản → Ngôn ngữ.<br>
  *Vietnamese and English: follows the device language, or choose it under Account → Language.*
- Đăng nhập bằng mã như trên TV (nhập mã ở `google.com/device`) để xem đề xuất, kênh đăng ký, danh sách phát, xem sau và lịch sử. App chỉ đọc, không sửa gì trong tài khoản.<br>
  *TV-style code sign-in (enter the code at `google.com/device`) for recommendations, subscriptions, playlists, Watch later and history. The app only reads your account and never changes it.*

## Tải và cài đặt / Download and install

Cần máy đã jailbreak, iOS 6.0 trở lên. Tải file ở trang **[Releases](https://github.com/MichaelNguyenVNM/ViDi/releases/latest)**.

*You need a jailbroken device on iOS 6.0 or later. Get the files from **[Releases](https://github.com/MichaelNguyenVNM/ViDi/releases/latest)**.*

| File | Cách cài / How to install |
|---|---|
| `ViDi.ipa` | Cài AppSync Unified trước, rồi cài bằng công cụ cài IPA bạn hay dùng.<br>*Install AppSync Unified first, then use your usual IPA installer.* |
| `ViDi.deb` | Chép vào máy, mở bằng iFile hoặc Filza rồi chọn cài. Hoặc qua SSH:<br>*Copy it to the device and install it with iFile or Filza. Or over SSH:*<br>`dpkg -i ViDi.deb && su mobile -c uicache` |

Ngày giờ trên máy phải đúng, nếu không mọi kết nối HTTPS đều lỗi.

*The device's date and time must be correct, or every HTTPS connection fails.*

## Tự build ra IPA / Build the IPA yourself

Đã thử trên Ubuntu chạy trong WSL 2 của Windows 11.

*Tested on Ubuntu under WSL 2 on Windows 11.*

**1.** Cài công cụ và [Theos](https://theos.dev/docs/installation-linux).<br>
*Install the tools and [Theos](https://theos.dev/docs/installation-linux).*

```bash
sudo apt update && sudo apt install -y build-essential curl fakeroot git perl python3 rsync unzip zip
bash -c "$(curl -fsSL https://raw.githubusercontent.com/theos/theos/master/bin/install-theos)"
export THEOS=~/theos
```

**2.** Kiểm tra có SDK iOS 9.3 tại `$THEOS/sdks/iPhoneOS9.3.sdk`. Nếu chưa có, lấy từ [theos/sdks](https://github.com/theos/sdks).<br>
*Check that the iOS 9.3 SDK is at `$THEOS/sdks/iPhoneOS9.3.sdk`. If it is missing, get it from [theos/sdks](https://github.com/theos/sdks).*

**3.** Build. Kết quả nằm trong `dist/`: **`ViDi.ipa`** và `ViDi.deb`.<br>
*Build. The results are in `dist/`: **`ViDi.ipa`** and `ViDi.deb`.*

```bash
git clone https://github.com/MichaelNguyenVNM/ViDi.git
cd ViDi
bash build.sh
```

`tools/make_assets.py` vẽ lại icon. `tests/core_tests.m` là test cho phần `Core/`, chạy bằng GNUstep; test cần các phản hồi mẫu của YouTube, không kèm trong repo.

*`tools/make_assets.py` redraws the icons. `tests/core_tests.m` covers `Core/` and runs on GNUstep; it needs saved YouTube responses that are not included in this repository.*

## Thử trên máy qua SSH / Test on a device over SSH

Bản thử ghi trạng thái vào `/tmp/vd.log`. Đặt thêm `KEY=<khoá SSH>` nếu không dùng `~/.ssh/id_rsa`.

*The test build writes its state to `/tmp/vd.log`. Also set `KEY=<SSH key>` if yours is not `~/.ssh/id_rsa`.*

```bash
VD_TEST=1 bash build.sh
export DEVICE=<IP>
bash tools/device.sh install dist-test/ViDi-test.deb
bash tools/device.sh run 'uiopen viditest://watch/aqz-KE-bpKQ; sleep 12; cat /tmp/vd.log'
```

## Cách hoạt động / How it works

- **Phát video:** gọi `youtubei/v1/player` để lấy HLS. `VDPlaylist` chỉ giữ H.264 và tiếng gốc, `VDLocalServer` đưa playlist đó cho trình phát qua `127.0.0.1`. Video tải thẳng từ Google.<br>
  ***Playback:** calls `youtubei/v1/player` for an HLS stream. `VDPlaylist` keeps only H.264 and the original audio, and `VDLocalServer` hands that playlist to the system player on `127.0.0.1`. Video comes straight from Google.*
- **Khi không có luồng:** mở `youtube.com/embed` trong `UIWebView` (`VDEmbedView`). Trang của YouTube được giữ nguyên, kể cả quảng cáo; thanh điều khiển của ViDi nằm bên dưới. Khi thu nhỏ, ba nút nằm trong hình và xuống dưới hình lúc có quảng cáo.<br>
  ***When there is no stream:** opens `youtube.com/embed` in a `UIWebView` (`VDEmbedView`). YouTube's page is left as it is, ads included; ViDi's control bar sits below the picture. In the mini player three buttons sit on the picture and move below it during ads.*
- **Tìm kiếm, video liên quan:** ẩn danh, không kèm tài khoản.<br>
  ***Search and related videos:** anonymous, never tied to your account.*
- **Tiện ích cộng đồng:** khi bật, app gửi 4 ký tự đầu của mã băm video tới SponsorBlock, và mã video tới Return YouTube Dislike.<br>
  ***Community add-ons:** when on, the app sends the first 4 characters of the video's hash to SponsorBlock, and the video ID to Return YouTube Dislike.*
- **Đăng nhập:** OAuth bằng mã thiết bị. Token nằm trong Keychain và chỉ gửi tới Google.<br>
  ***Sign-in:** OAuth device code. The token stays in the Keychain and is only sent to Google.*

## Giới hạn / Limits

- Xem video luôn ẩn danh, kể cả khi đã đăng nhập. Video giới hạn tuổi, riêng tư và dành cho hội viên không phát được. Video xem ở đây không vào lịch sử tài khoản.<br>
  *Playback is always anonymous, even when you are signed in. Age-restricted, private and members-only videos do not play. What you watch here does not reach your account history.*
- YouTube có lúc báo "Đăng nhập để xác nhận bạn không phải là robot". App không lách kiểm tra này. Khi bị chặn, app nghỉ vài phút rồi tự thử lại; có khi phải đợi lâu hơn. Đăng nhập trong ViDi không gỡ được, vì video luôn phát ẩn danh.<br>
  *YouTube sometimes asks you to "sign in to confirm you're not a bot". The app does not work around this check. When blocked, it rests for a few minutes and tries again; sometimes you have to wait longer. Signing in to ViDi does not lift it, because playback is always anonymous.*
- Khi bị chặn hoặc YouTube không cấp luồng (thường gặp ở video cho trẻ em), ViDi tự chuyển sang trình phát nhúng chính thức của YouTube ngay trong app; khi lấy được luồng thì tự quay về trình phát ViDi để nét hơn. Trình phát này thường chỉ có 360p, có thể có quảng cáo, và không có phát nền. Tự phát tiếp, nhớ chỗ đang xem, phụ đề, chương, bỏ qua tài trợ và thu nhỏ vẫn dùng được. Chủ kênh có thể tắt phát nhúng. Shorts chưa có phần này.<br>
  *When playback is blocked or YouTube gives no stream (common with videos made for kids), ViDi switches to YouTube's official embedded player inside the app; it switches back to the sharper ViDi player once a stream is available. It is usually 360p, may show ads, and has no background audio. Autoplay, resume, captions, chapters, sponsor skipping and the mini player still work. Channel owners can turn embedding off. Shorts do not have this yet.*
- Không có 1440p trở lên, vì YouTube chỉ phát các mức đó bằng VP9/AV1. Video 60 khung hình/giây dừng ở 720p.<br>
  *Nothing above 1080p, because YouTube serves those only as VP9/AV1. 60 fps videos stop at 720p.*
- Không có chỉnh tốc độ phát: iOS 6 không tua nhanh được loại luồng mà YouTube cấp cho app.<br>
  *No playback speed control: iOS 6 cannot speed up the kind of stream YouTube gives this app.*
- Đây là API không chính thức, nên app có thể ngừng chạy khi YouTube thay đổi.<br>
  *This uses an unofficial API, so the app may stop working when YouTube changes.*
- Chứng chỉ gốc mà iOS 6 dùng để tin máy chủ Google hết hạn ngày 28/01/2028.<br>
  *The root certificate iOS 6 uses to trust Google's servers expires on 28 January 2028.*

## Giấy phép / License

[MIT](LICENSE): bạn được dùng, sửa và chia sẻ lại thoải mái, miễn là giữ nguyên dòng bản quyền và nội dung giấy phép. Hình phim trong ảnh minh hoạ thuộc Blender Studio, theo giấy phép riêng của họ.

*[MIT](LICENSE): use, change and share it freely, as long as you keep the copyright notice and the license text. Film images in the screenshots belong to Blender Studio under their own license.*

## Ghi công / Credits

Tác giả: Long. Ý tưởng lấy HLS và lọc playlist học từ [TubeReplacer](https://github.com/Preloading/TubeReplacer); mã nguồn ở đây được viết mới. Ảnh minh hoạ dùng phim mở của [Blender Studio](https://studio.blender.org) (CC BY).

*Author: Long. The idea of using HLS and filtering the playlist comes from [TubeReplacer](https://github.com/Preloading/TubeReplacer); the code here is newly written. Screenshots show open movies by [Blender Studio](https://studio.blender.org) (CC BY).*

ViDi là dự án cá nhân, không liên kết với YouTube hay Google. YouTube là nhãn hiệu của Google LLC.

*ViDi is a personal project, not affiliated with YouTube or Google. YouTube is a trademark of Google LLC.*
