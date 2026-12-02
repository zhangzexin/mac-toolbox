# Third-party components

The project's own Swift/Objective-C code and Android helper are MIT licensed. `Resources/PhoneScreenPower.jar` contains only the project's dex helper, built from `AndroidHelper/ScreenPower.java`.

## scrcpy

- Project: <https://github.com/Genymobile/scrcpy>
- License: Apache License 2.0.
- License text: <https://github.com/Genymobile/scrcpy/blob/v5.0.1/LICENSE>

scrcpy and its server are **not bundled** in the repository or app download. Users install scrcpy separately. The app starts that executable and temporarily copies its installed server to the connected device to call its display-power APIs. No upstream server classes are included in our helper jar.

## Android SDK Platform-Tools

- Project: <https://developer.android.com/tools/releases/platform-tools>
- Terms: <https://developer.android.com/studio/terms>

ADB is an external dependency, not bundled. Android SDK tools used to rebuild the helper are development dependencies, not included in the app.

## macOS

Apple SDK frameworks and runtime SF Symbols remain subject to Apple's applicable SDK/platform terms. The MIT license does not relicense external components or trademarks.
