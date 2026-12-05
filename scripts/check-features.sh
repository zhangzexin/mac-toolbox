#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
cd "$repo_dir"
/bin/bash scripts/swift.sh build --product CoreChecks
binary_dir="$(/bin/bash scripts/swift.sh build --show-bin-path)"
feature_dir="$repo_dir/.build/feature-checks"
mkdir -p "$feature_dir"
xcrun clang -dynamiclib -fobjc-arc -mmacosx-version-min=13.0 Native/WindowBridge.m -framework AppKit -o "$feature_dir/WindowBridge.dylib"
/usr/bin/codesign --force --sign - "$feature_dir/WindowBridge.dylib"
xcrun swiftc -parse-as-library -target "$(uname -m)-apple-macos13.0" Tests/NativeFeatureChecks/PinFixture.swift -o "$feature_dir/PinFixture"
toolbox_ffmpeg="$(command -v ffmpeg)"
"$toolbox_ffmpeg" -v error -y -f lavfi -i color=c=black:s=64x128:r=10 -t 1 -c:v libx264 -pix_fmt yuv420p "$feature_dir/fixture.mp4"
xcrun swiftc -parse-as-library -target "$(uname -m)-apple-macos13.0" -I "$binary_dir/Modules" Sources/MacToolbox/Localization.swift Sources/MacToolbox/RecordingController.swift Sources/MacToolbox/WindowPinController.swift Sources/MacToolbox/WindowBridgeEnvironment.swift Sources/MacToolbox/ProcessSupport.swift "$binary_dir"/ToolboxCore.build/*.swift.o Tests/NativeFeatureChecks/main.swift -o "$feature_dir/FeatureChecks"
exec "$feature_dir/FeatureChecks" "$feature_dir"
