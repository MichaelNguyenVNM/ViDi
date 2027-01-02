#!/bin/bash
# Build trong Linux/WSL có Theos. Ra dist/ViDi.deb và dist/ViDi.ipa
set -e
export THEOS="${THEOS:-/opt/theos}"
src="$(cd "$(dirname "$0")" && pwd)"
# Chép sang ổ Linux: dpkg-deb không chấp nhận quyền 777 của /mnt/c.
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cp -r "$src"/{App,Core,Resources,Makefile,control,entitlements.plist} "$work"
find "$work" -type d -exec chmod 755 {} + ; find "$work" -type f -exec chmod 644 {} +
cd "$work"
# Bản thử mang tên và mã riêng, để cài cạnh bản chính mà không đụng vào nó.
if [ "$VD_TEST" = 1 ]; then
  sed -i 's/ViDi/ViDiTest/g; s/com\.vidi\.app/com.vidi.test/g; s/<string>vidi</<string>viditest</' Makefile control entitlements.plist Resources/Info.plist
fi
make package
# VD_TEST=2: bản thử giữ nguyên mã của bản chính, để thử bằng đăng nhập có sẵn trên máy.
if [ "$VD_TEST" = 2 ]; then mkdir -p "$src/dist-test"; tar -C .theos/_/Applications -czf "$src/dist-test/ViDi-same.tgz" ViDi.app; exit; fi
if [ "$VD_TEST" = 1 ]; then mkdir -p "$src/dist-test"; cp packages/*.deb "$src/dist-test/ViDi-test.deb"; exit; fi
mkdir -p "$src/dist" Payload
cp packages/*.deb "$src/dist/ViDi.deb"
cp -r .theos/_/Applications/ViDi.app Payload/
rm -f "$src/dist/ViDi.ipa"
python3 - "$src/dist/ViDi.ipa" <<'PY'
import os, sys, zipfile
with zipfile.ZipFile(sys.argv[1], "w", zipfile.ZIP_DEFLATED) as z:
    for d, _, files in os.walk("Payload"):
        for f in files:
            z.write(os.path.join(d, f))   # giữ quyền thực thi
PY
ls -l "$src/dist"
