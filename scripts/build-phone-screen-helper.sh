#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
toolbox_java_home="$(/usr/libexec/java_home)"
toolbox_android_sdk="${ANDROID_SDK_ROOT:-${ANDROID_HOME:-$HOME/Library/Android/sdk}}"
toolbox_d8="$(/usr/bin/find "$toolbox_android_sdk/build-tools" -name d8 -type f | /usr/bin/sort -r | /usr/bin/head -1)"
test -x "$toolbox_d8"
mkdir -p "$repo_dir/.build/phone-screen/classes"
"$toolbox_java_home/bin/javac" --release 8 -d "$repo_dir/.build/phone-screen/classes" "$repo_dir/AndroidHelper/ScreenPower.java"
"$toolbox_d8" --min-api 21 --output "$repo_dir/.build/phone-screen/helper.jar" "$repo_dir/.build/phone-screen/classes/local/zexin/toolbox/ScreenPower.class"
cp "$repo_dir/.build/phone-screen/helper.jar" "$repo_dir/Resources/PhoneScreenPower.jar"
