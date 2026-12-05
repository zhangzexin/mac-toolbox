#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
cd "$repo_dir"
/bin/bash scripts/swift.sh build -c release --product MacToolbox \
    -Xswiftc -gnone \
    -Xswiftc -file-prefix-map -Xswiftc "$repo_dir=." \
    -Xswiftc -debug-prefix-map -Xswiftc "$repo_dir=."
binary_dir="$(/bin/bash scripts/swift.sh build -c release --show-bin-path)"
toolbox_sdk_version="$(xcrun --show-sdk-version)"
linked_sdk_version="$(xcrun vtool -show-build "$binary_dir/MacToolbox" | /usr/bin/awk '$1 == "sdk" { print $2; exit }')"
if [ "$linked_sdk_version" != "$toolbox_sdk_version" ]; then
    printf 'Unexpected linked SDK: %s (expected %s)\n' "$linked_sdk_version" "$toolbox_sdk_version" >&2
    exit 1
fi
bundle="$repo_dir/dist/Mac Toolbox.app"
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources"
/usr/bin/install -m 755 "$binary_dir/MacToolbox" "$bundle/Contents/MacOS/MacToolbox"
cp Resources/Info.plist "$bundle/Contents/Info.plist"
cp Resources/PhoneScreenPower.jar "$bundle/Contents/Resources/PhoneScreenPower.jar"
cp -R Resources/en.lproj Resources/zh-Hans.lproj "$bundle/Contents/Resources/"
cp LICENSE "$bundle/Contents/Resources/LICENSE.txt"
cp THIRD_PARTY_NOTICES.md "$bundle/Contents/Resources/THIRD_PARTY_NOTICES.md"
xcrun clang -dynamiclib -fobjc-arc -mmacosx-version-min=13.0 Native/WindowBridge.m -framework AppKit \
    -Wl,-install_name,@rpath/WindowBridge.dylib -o "$bundle/Contents/Resources/WindowBridge.dylib"
/usr/bin/codesign --force --sign - --identifier local.zexin.MacToolbox.WindowBridge "$bundle/Contents/Resources/WindowBridge.dylib"
printf 'APPL????' > "$bundle/Contents/PkgInfo"
xcrun swiftc scripts/make-icon.swift -o .build/make-icon -framework AppKit
.build/make-icon "$repo_dir/.build/MacToolbox.iconset"
/usr/bin/iconutil -c icns "$repo_dir/.build/MacToolbox.iconset" -o "$bundle/Contents/Resources/AppIcon.icns"
/usr/bin/codesign --force --sign - --identifier local.zexin.MacToolbox "$bundle"
/usr/bin/plutil -lint "$bundle/Contents/Info.plist"
/usr/bin/codesign --verify --deep --strict "$bundle"
printf '%s\n' "$bundle"
