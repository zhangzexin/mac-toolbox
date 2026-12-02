#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
swift_bin="$(xcrun --find swift)"
manifest_dir="$(dirname "$swift_bin")/../lib/swift/pm/ManifestAPI"
interfaces="$manifest_dir/PackageDescription.swiftmodule"

# Some CLT installations retain an old private interface beside a newer public
# interface and dylib. Stage the matching public interfaces locally; never patch
# the system toolchain. Normal installations use SwiftPM without this shim.
if [ -f "$interfaces/arm64-apple-macos.private.swiftinterface" ] &&
   /usr/bin/grep -q 'public enum SwiftVersion' "$interfaces/arm64-apple-macos.private.swiftinterface" &&
   /usr/bin/grep -q 'public enum SwiftLanguageMode' "$interfaces/arm64-apple-macos.swiftinterface"; then
    local_libs="$repo_dir/.build/swiftpm-libs"
    mkdir -p "$local_libs/ManifestAPI/PackageDescription.swiftmodule"
    cp "$manifest_dir/libPackageDescription.dylib" "$local_libs/ManifestAPI/"
    for interface in "$interfaces"/*.swiftinterface; do
        case "$interface" in *.private.swiftinterface) continue ;; esac
        cp "$interface" "$local_libs/ManifestAPI/PackageDescription.swiftmodule/"
    done
    export SWIFTPM_CUSTOM_LIBS_DIR="$local_libs"
fi

cd "$repo_dir"
subcommand="${1:-build}"
if [ "$#" -gt 0 ]; then shift; fi
# Native SwiftPM on this CLT otherwise stamps the minimum macOS version as the
# linked SDK version. AppKit then chooses legacy window decorations, which do
# not match the current SDK used by Homebrew scrcpy. Keep minOS 13, stamp the
# actual SDK explicitly with the modern linker option.
toolbox_sdk_version="$(xcrun --show-sdk-version)"
exec "$swift_bin" "$subcommand" --build-system native \
    -Xlinker -platform_version -Xlinker macos -Xlinker 13.0 -Xlinker "$toolbox_sdk_version" "$@"
