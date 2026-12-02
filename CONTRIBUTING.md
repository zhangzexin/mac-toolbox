# 参与开发 · Contributing

欢迎增加工具模块、改善兼容性、翻译和修复问题。较大的行为变化建议先开 Issue 说明场景。

## 环境与检查

需要 macOS、Swift 6+ 与 Apple Command Line Tools 或 Xcode 16+。实机验证另需 scrcpy、ADB 和已授权的 USB 手机。

```sh
/bin/bash scripts/check.sh
/bin/bash scripts/check-controls.sh
/bin/bash scripts/check-features.sh
/bin/bash scripts/build-app.sh
```

原生控件/窗口检查需要已登录的图形会话；媒体检查需要 ffmpeg，只生成黑色视频，不要求连接手机。修改 Android helper 才需要 JDK 与 Android SDK build-tools。CI 运行核心检查和应用构建；GUI 与实机行为需本地验证。请说明已验证的平台，不把未验证组合写成已支持。

## 目录

| 位置 | 责任 |
| --- | --- |
| `Sources/MacToolbox` | AppKit 菜单、控制器、子进程与窗口适配 |
| `Sources/ToolboxCore` | 设备解析、策略、命令和布局模型 |
| `Native/WindowBridge.m` | 在投屏所属进程内修改窗口层级，监视录像父进程退出 |
| `AndroidHelper` | 通过已安装的 scrcpy server 控制屏幕电源/活动 |
| `Tests` | 核心、原生控件与媒体/窗口生命周期检查 |
| `scripts` | 构建、签名和检查入口 |

## 增加模块

实现 `ToolModule`，在 `AppDelegate.init` 的默认模块数组中注册，例如 `[AndroidMirrorModule(), HelloModule()]`：

```swift
import AppKit

@MainActor final class HelloModule: NSObject, ToolModule {
    let title = "Hello"
    let summary = "准备就绪"
    var onChange: (() -> Void)?
    func start() { }
    func stop() { }
    func refresh() { }

    func makeMenuItems() -> [NSMenuItem] {
        let item = NSMenuItem(title: "打个招呼", action: #selector(hello(_:)), keyEquivalent: "")
        item.target = self
        return [item]
    }

    @objc private func hello(_ sender: Any?) {
        let alert = NSAlert()
        alert.messageText = "Hello"
        alert.runModal()
    }
}
```

状态变化时调用 `onChange?()`。需要异步保存时，实现 `prepareToQuit()` 和 `hasPendingAction`，完成后再允许退出。`isRecording` 默认关闭，有录像任务的模块可以参与顶部提示。

## 约定

- 保持原生菜单和绿色/灰色开关，不添加重复的“已开启/已关闭”标签。
- 不在主线程等待长时间进程；回调处理退出、断连、重复点击和过期结果。
- 改变手机状态时保留恢复意图；不重启共享 ADB 服务，不结束非本模块创建的进程。
- 异常录像保留可恢复部分并提示，不静默宣称完整保存。
- 不提交私人录像、截图、日志、偏好文件、序列号、Token 或个人路径；使用假设备与生成的媒体。
- Fork 与原版并存时，统一修改 bundle ID、桥接通知及缓存命名空间。
- 新代码沿用 MIT；引入外部代码需说明来源和许可。

## Pull requests

Use a focused branch. Describe the user-visible change, why it is needed and how it was tested, including device/tool versions where relevant. Do not commit build outputs, credentials, recordings, logs or personal development notes.
