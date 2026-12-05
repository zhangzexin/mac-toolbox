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
    var title: String { L10n.text("Hello") }
    var summary: String { L10n.text("Ready") }
    var onChange: (() -> Void)?
    func start() { }
    func stop() { }
    func refresh() { }

    func makeMenuItems() -> [NSMenuItem] {
        let item = NSMenuItem(title: L10n.text("Say Hello"), action: #selector(hello(_:)), keyEquivalent: "")
        item.target = self
        return [item]
    }

    @objc private func hello(_ sender: Any?) {
        let alert = NSAlert()
        alert.messageText = L10n.text("Hello")
        alert.runModal()
    }
}
```

状态变化时调用 `onChange?()`。需要异步保存时，实现 `prepareToQuit()` 和 `hasPendingAction`，完成后再允许退出。`isRecording` 默认关闭，有录像任务的模块可以参与顶部提示。

## 翻译与展示图 · Localization and previews

界面文本使用 `L10n.text("English development key")`，带参数使用 `L10n.format("Connected · %@", deviceName)`。在 `Resources/en.lproj/Localizable.strings` 与 `Resources/zh-Hans.lproj/Localizable.strings` 同时增加键值；上面的模块示例还需添加 `Hello`、`Ready` 和 `Say Hello`。用计算属性生成标题，保存错误键并在显示时翻译，确保用户切换语言后即时更新。保持格式占位符数量和类型一致；核心检查会验证两个语言表的键与占位符。

The app follows the first supported system language, with English fallback. `app.language` stores the per-app override. Language changes rebuild menus and status text without starting, stopping or refreshing modules. Existing mirror windows keep the title selected at their launch.

展示图使用应用本身的菜单、原生开关与演示状态，不读取桌面、真实手机或录像。先运行构建与检查，再在 macOS 上生成新图；动画编码需要 ffmpeg：

```sh
/bin/bash scripts/render-previews.sh /absolute/path/to/session/outputs/previews
```

目视检查英文长度、深浅色、开关和录像状态后，将输出的两张 `hero-*.png`、两张 `menu-*.png` 和 `recording-demo.gif` 复制到 `docs/images`。`frames/` 是临时动画帧，不提交。不要把渲染预览描述成真实手机数据或实机操作录像。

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
