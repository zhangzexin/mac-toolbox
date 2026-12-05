#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
cd "$repo_dir"
/bin/bash scripts/swift.sh build --product CoreChecks
binary_dir="$(/bin/bash scripts/swift.sh build --show-bin-path)"
xcrun swiftc -parse-as-library -target "$(uname -m)-apple-macos13.0" \
    -I "$binary_dir/Modules" \
    Sources/MacToolbox/ToolModule.swift Sources/MacToolbox/IOSStyleSwitch.swift \
    Sources/MacToolbox/Localization.swift Sources/MacToolbox/AppDelegate.swift \
    Sources/MacToolbox/AndroidMirrorModule.swift Sources/MacToolbox/ProcessSupport.swift \
    Sources/MacToolbox/PhoneScreenController.swift \
    Sources/MacToolbox/RecordingController.swift Sources/MacToolbox/WindowPinController.swift Sources/MacToolbox/WindowBridgeEnvironment.swift \
    Sources/MacToolbox/WindowPlacementObserver.swift \
    "$binary_dir"/ToolboxCore.build/*.swift.o Tests/NativeControlChecks/main.swift \
    -o "$repo_dir/.build/NativeControlChecks"
exec "$repo_dir/.build/NativeControlChecks" "$@"
