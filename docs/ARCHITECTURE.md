# Architecture

## Host and modules

`AppDelegate` owns the status item and `ToolModule` objects. Modules create menu items and call `onChange` for updates. Shutdown calls `prepareToQuit`, then waits for `hasPendingAction` to clear so file writes finish while existing mirror windows remain open.

`IOSStyleSwitch` is a native `NSControl` with drag, keyboard and accessibility support; `SwitchMenuView` adds the setting label.

## USB and layouts

`ADBWatcher` decodes `adb track-devices -l` byte frames. `MirrorPolicy` handles each authorized USB phone once per connection, skips wireless/emulators and avoids reopening manually closed mirrors. `ExistingMirror` resolves running clients; recorder-owned PIDs are excluded from projection occupancy.

`WindowPlacementObserver` reads metadata, not screen images. Normal and floating windows save layouts; fullscreen, hidden and minimized states do not overwrite ordinary placements. Device keys use SHA-256.

## Phone power

`PhoneScreenController` serializes bounded ADB jobs and coalesces changes. A small project-owned dex helper invokes `Device.setDisplayPower` and `Device.keepActive` in the user's installed scrcpy server. Uncertain failures retain recovery intent. Temporary helper/server files are reused while needed and removed on restoration or normal shutdown. No upstream server classes are bundled in our helper.

## Recording

`RecordingController` starts a separate windowless scrcpy client. Keys, mouse, clipboard sync, playback and startup power changes are disabled; the activity channel prevents idle sleep without rewriting settings. Output is drained in memory to detect readiness, then discarded.

SIGINT asks for a clean MP4 trailer; deadlines escalate only for that child. AVFoundation validates the result. Abnormal exits still produce a warning when a playable partial MP4 is retained. A native parent-exit monitor stops an orphaned recorder gracefully.

## Pin bridge

New mirror clients load `WindowBridge.dylib` through their own environment. It adjusts its own titled windows with public `NSWindow.level`. The toolbox does not use private WindowServer APIs to alter another app's windows.

Local notifications are scoped by PID and correlated with random tokens. A Ready generation handles initial-listener races; removed sessions cannot write stale results. The library removes its injection variables before scrcpy starts children such as ADB. Immutable content-addressed copies protect running clients across updates. Exiting the menu app does not unpin existing windows.

## Verification

Core checks exercise protocol framing, device eligibility, launch/reconnect policy, literal arguments, recovery and layout fitting. Native checks use actual controls, a dedicated fixture window and generated black video. Physical-device validation is a separate integration step, not claimed by headless CI.
