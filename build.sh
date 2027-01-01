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
make package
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
