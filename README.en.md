# Mac Toolbox

[中文](README.md) · [Download](https://github.com/zhangzexin/mac-toolbox/releases/latest) · [Contributing](CONTRIBUTING.md) · [MIT](LICENSE)

![Mac Toolbox: USB auto mirroring, one-click recording and pinned mirror windows](docs/images/hero-en.png)

A native macOS menu bar toolbox for [scrcpy](https://github.com/Genymobile/scrcpy), built with Swift and AppKit. Available in **English and Simplified Chinese**.

## Features

- Automatically mirror authorized Android phones connected over USB.
- Switch physical phone display power without stopping mirroring.
- Pin/unpin mirror windows instantly and remember the preference.
- Start/stop silent MP4 recording, with a red menu bar indicator and elapsed time.
- Remember each phone's window position and size across displays.
- Optional launch at login through macOS login items.
- Follow the system language, or switch between English and 简体中文 in the menu.
- Add independent tools through `ToolModule`.

Green/right switches are ON; gray/left switches are OFF. There is no Dock icon.

## Interface preview

<table>
<tr><th>English · Light</th><th>简体中文 · Dark / Recording</th></tr>
<tr><td><img src="docs/images/menu-en-light.png" alt="English menu with USB auto mirroring, phone display power, window pinning and language selection" width="340"></td><td><img src="docs/images/menu-zh-dark.png" alt="Chinese dark menu with recording timer and green/gray switches" width="340"></td></tr>
</table>

Previews are rendered from the app's native controls using demo device and recording states.

![Recording action: start, elapsed time and saving](docs/images/recording-demo.gif)

Choose **Language → English / 简体中文 / Follow System**. The choice is saved, and menus, statuses and errors update immediately. New mirror window titles use the selected language. Switching languages keeps mirroring and recording running. Unsupported system languages fall back to English; Chinese language variants use Simplified Chinese.

## Install

Install the external dependencies if needed:

```sh
brew install scrcpy
brew install --cask android-platform-tools
```

Download the Apple Silicon ZIP from [Releases](https://github.com/zhangzexin/mac-toolbox/releases/latest), extract it and move **Mac Toolbox.app** to Applications or `~/Applications`.

The app is ad-hoc signed, **not Developer ID signed or notarized**. Verify the release SHA-256 and follow [Apple's instructions](https://support.apple.com/en-us/102445) if Gatekeeper blocks the first launch. Do not disable system-wide security checks. The current binary is arm64 with a macOS 13 deployment target; other architectures require a source build.

Connect a phone with a data-capable USB cable, enable USB debugging and authorize this Mac on the unlocked phone. If detection fails, select File Transfer as the USB mode and use the menu's reconnect action.

USB auto mirroring defaults to ON; screen-off and window pinning default to OFF. Recordings are **silent MP4** files in `~/Movies/Mac 工具箱`. Only the phone is recorded, not the Mac desktop. The app does not request macOS screen-recording or Accessibility permission.

Quitting saves an active recording, restores phone display power and leaves the mirror window running. Old/unbridged scrcpy windows must be reopened through the toolbox once for live pinning.

## Build and test

Requires Swift 6+ (Xcode 16+ or equivalent Command Line Tools) and the macOS SDK. There are no third-party Swift packages.

```sh
git clone https://github.com/zhangzexin/mac-toolbox.git
cd mac-toolbox
/bin/bash scripts/check.sh
/bin/bash scripts/build-app.sh
open "dist/Mac Toolbox.app"
```

Optional local checks require a logged-in graphical macOS session:

```sh
/bin/bash scripts/check-controls.sh
# Also requires ffmpeg; uses generated black video, no phone needed
/bin/bash scripts/check-features.sh
```

Ordinary builds and the app do not require Java. Rebuilding the dex after editing `AndroidHelper/ScreenPower.java` requires a JDK and Android SDK build-tools:

```sh
/bin/bash scripts/build-phone-screen-helper.sh
```

## Compatibility and development

Validated on Apple Silicon / macOS 27.2.1 with scrcpy 5.0.1, ADB 35.0.2 and a Huawei CDY-AN00 running Android 10. The deployment target is not a claim that every OS/device combination is tested. Physical display control uses internal APIs from the installed scrcpy server and may need updates for future versions.

See [CONTRIBUTING.md](CONTRIBUTING.md) for module examples, [architecture](docs/ARCHITECTURE.md) for lifecycle details, and [SECURITY.md](SECURITY.md) for reporting. There is no telemetry or upload service; recordings and settings remain local. External scrcpy behavior, including clipboard handling, follows its own documentation.

MIT licensed; external dependencies retain their own terms. See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). Not affiliated with Apple, Google or Genymobile.
