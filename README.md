# Mac 工具箱 · Mac Toolbox

[English](README.en.md) · [下载安装](https://github.com/zhangzexin/mac-toolbox/releases/latest) · [参与开发](CONTRIBUTING.md) · [MIT License](LICENSE)

![Mac 工具箱：USB 自动投屏、快速录像、窗口置顶与布局记忆](docs/images/hero-zh.png)

一个原生 macOS 菜单栏工具，首个模块是 Android 手机 USB 自动投屏。支持简体中文和 English，可继续扩展更多工具。

## 界面预览

<table>
<tr><th>English · 浅色</th><th>简体中文 · 深色与录像状态</th></tr>
<tr><td><img src="docs/images/menu-en-light.png" alt="英文菜单，展示 USB 自动投屏、手机屏幕控制、窗口置顶和语言选择" width="340"></td><td><img src="docs/images/menu-zh-dark.png" alt="深色中文菜单，展示录像计时和绿色灰色开关" width="340"></td></tr>
</table>

图中菜单与开关由应用的原生控件生成，设备和录像状态为演示数据。

![一键录像的开始、计时和保存状态演示](docs/images/recording-demo.gif)

## 快速安装

1. 安装依赖（已有可用的 scrcpy 和 adb 可跳过）：

   ```sh
   brew install scrcpy
   brew install --cask android-platform-tools
   ```

2. 从 [Releases](https://github.com/zhangzexin/mac-toolbox/releases/latest) 下载 Apple Silicon 安装包，解压后把 **Mac Toolbox.app** 放到“应用程序”或 `~/Applications`。
3. 使用数据线连接手机，开启 USB 调试，在解锁的手机上允许本机调试，再打开顶部四格图标。

当前安装包为 **arm64**，部署目标 macOS 13+；其他架构可尝试源码构建。应用为 ad-hoc 签名，**没有 Apple Developer ID 签名或公证**。核对发布页 SHA-256 后，如首次打开被拦截，按 [Apple 官方说明](https://support.apple.com/en-us/102445) 到“系统设置 → 隐私与安全性”选择“仍要打开”。不要为安装而关闭整个系统的安全检查。

将安装包和同一发布版本的 `SHA256SUMS.txt` 下载到同一目录后，可执行：

```sh
shasum -a 256 -c SHA256SUMS.txt
```

点击顶部的四格图标，可以控制：

- **USB 自动投屏**：默认开启，记住设置。只处理通过 USB 连接且已允许调试的手机。
- **投屏窗口置顶**：绿色时在其他普通窗口上方，灰色恢复；记住选择，工具箱创建的新窗口可即时切换。
- **快速录像**：点“开始录像”，再点“停止录像”保存无声 MP4；录制时顶部图标变红、菜单显示时长。默认存入 `~/Movies/Mac 工具箱`，菜单可打开文件夹或显示上次录像。
- **投屏时关闭手机屏幕**：绿色开启时手机熄屏、电脑继续投屏；灰色关闭时手机亮屏。默认关闭，记住选择；切换立即作用于当前 USB 投屏，窗口保持打开。
- **立即投屏**：关闭自动投屏时也能手动启动。
- **重新检测连接**：修复连接或安装依赖后可重新检查。
- **登录时启动**：默认关闭，开启后由 macOS 登录项管理；需要系统批准时菜单会提供入口。
- **语言**：默认跟随系统，也可选择“简体中文”或“English”，自动记住选择。切换即时更新工具菜单和状态提示；后续打开的投屏窗口标题使用所选语言。

关闭自动投屏不会关闭已有窗口。手动关闭投屏后，同一连接不会反复弹窗；重新连接 USB 后才会再次自动启动。退出工具箱会先完成录像保存，再恢复由工具箱熄灭的手机屏幕；正在使用的投屏窗口保留。

## 开关外观

开关采用 iOS 风格：开启为绿色轨道、滑块靠右；关闭为灰色轨道、滑块靠左。仅保留设置名称，不附加状态文字。登录启动等待系统批准时，开关不会误显示为已经开启，可使用菜单中的系统设置入口完成批准。

## 记住窗口位置和大小

1.1.0 起，工具箱运行时会自动记住每台手机的普通投屏窗口布局，下次手动或 USB 自动打开时恢复，不需要另外设置。移动或缩放窗口后稍停片刻即可保存。

全屏、最小化和隐藏状态不会覆盖最后的普通窗口布局。外接屏仍连接时保留原来的屏幕坐标；外接屏移除后把窗口移回可见区域，并在必要时按比例缩小。

同一手机有多个投屏窗口时，以最前面的普通窗口为准。手动开启的无边框窗口和无窗口录制不参与布局记忆。

只读取已识别 scrcpy 进程的窗口坐标元数据，不读取屏幕图像，也不申请辅助功能或屏幕录制权限。布局按设备区分保存在本机设置，设备键使用 SHA-256。

## 环境与安装

- macOS 13 或更新；此次安装包为 Apple Silicon 原生版本。
- 本机已有的 `scrcpy` 和 `adb`，无需另装运行时。常见 Homebrew 路径和 `~/Library/Android/sdk/platform-tools/adb` 会自动识别。
- 手机需要一根可传数据的 USB 线，并在手机上允许 USB 调试。

安装包解压后，把 `Mac Toolbox.app` 拖到个人的「应用程序」目录并打开。应用只在菜单栏显示图标，不占 Dock。

## 从源码构建

需要 Swift 6+（Xcode 16+ 或对应 Command Line Tools）及 macOS SDK，无第三方 Swift 包依赖：

```sh
git clone https://github.com/zhangzexin/mac-toolbox.git
cd mac-toolbox
/bin/bash scripts/check.sh
/bin/bash scripts/check-controls.sh
/bin/bash scripts/build-app.sh
open "dist/Mac Toolbox.app"
```

`scripts/check.sh` 运行独立 Swift 行为检查程序，覆盖真实 ADB 输出格式、分帧、USB 筛选、授权、开关、重复启动、重连与命令参数。使用普通 Swift 检查程序是为了兼容未附带 XCTest 的命令行工具环境。

`scripts/swift.sh` 对本机 CLT 残留的旧 PackageDescription 私有接口作项目内隔离处理，不修改系统文件。正常工具链会直接使用系统接口；构建缓存全部位于 `.build/`。

构建器会明确保留 macOS 13 最低版本并写入实际 SDK 版本，避免 AppKit 使用与当前 scrcpy 不同的兼容窗口样式；打包时也会检查这一构建标记。

生成的 app 在 `dist/Mac Toolbox.app`，构建脚本会执行本地 ad-hoc 签名。这是个人本地应用，未向 Apple 公证。

## 增加其他工具

1. 在 `Sources/MacToolbox` 新增一个独立类，实现 `ToolModule`。
2. 模块负责自己的设置、菜单项和后台任务；状态变化时调用 `onChange?()`。
3. 在 `AppDelegate.init` 的默认模块数组中注册实例。
4. 重新运行构建脚本、退出旧版并替换安装包。

核心逻辑位于 `Sources/ToolboxCore`，不依赖界面。用户设置由 `local.zexin.MacToolbox` 的 UserDefaults 保存；不保存手机凭据、截图、操作记录或设备日志。

具体模块示例、退出等待和测试约定见 [CONTRIBUTING.md](CONTRIBUTING.md)。欢迎通过 Issue 和 Pull Request 增加工具、改善兼容性、翻译和修复问题。

## 排查连接

菜单显示「请在手机上允许 USB 调试」时，在手机上处理授权弹窗。完全没有检测到设备时，先检查数据线、接口和手机 USB 用途。无线 ADB 设备与模拟器不会自动触发。

启动失败时可以点「立即投屏」重试；应用不会自动反复打开窗口。已有手动启动的 scrcpy 会被识别并跳过。

`check-controls.sh` 在已登录的 macOS 图形会话中检查真实控制器动作、拖动、键盘、VoiceOver 和动画回滚；可传入输出目录渲染浅色/深色开关预览。测试使用独立偏好域，不更改应用现有设置。

## 手机屏幕控制

屏幕开关通过 USB 调用已安装 [scrcpy 的设备电源控制](https://github.com/Genymobile/scrcpy/blob/v5.0.1/doc/device.md)，不重开投屏，也不需要 Mac 辅助功能权限。只临时传输执行所需文件，不在手机安装 APK；熄屏期间复用，恢复亮屏或退出时清理。熄屏投屏期间自动保持唤醒，不改写手机的待机超时设置。已在本机 scrcpy 5.0.1、华为 CDY-AN00 / Android 10 上验证。

Android 协助代码及预编译 dex 位于 `AndroidHelper/ScreenPower.java`、`Resources/PhoneScreenPower.jar`。仅修改 Java 源码时需要本机 JDK 与 Android SDK build-tools，执行 `/bin/bash scripts/build-phone-screen-helper.sh` 重新生成；普通 Mac 应用构建与运行无需 Java。

## 录像与置顶（1.3.0）

录像使用独立 scrcpy 会话直接记录手机画面，不录 Mac 桌面，不需要 Mac 屏幕录制权限。禁用键鼠输入、剪贴板同步、播放及启动电源变更，仅保留活动信号避免录制时自动休眠；不改写手机待机设置。当前为无声 MP4，文件名含时间和随机后缀，不覆盖已有录像。停止、断连和正常退出会收尾；失败时保留可用文件并显示提示。

置顶通过工具箱在新投屏进程内加载的 AppKit bridge 实现，使用公开的 NSWindow.level，无需辅助功能权限，也不修改 Homebrew 安装。首次从旧版升级的已有窗口需兼容重开一次，之后可即时切换；其他来源未加载 bridge 的窗口会提示重新打开。置顶窗口同样记住位置和大小。桥接库只载入目标 scrcpy，启动 adb 等子进程前会移除自身注入环境。库按内容复制到独立缓存，避免后续更新工具箱时覆盖运行中窗口使用的代码。

额外检查命令：`/bin/bash scripts/check-features.sh`。它使用原生测试窗口和生成的黑色视频，覆盖更新时桥接文件隔离、即时置顶、首次桥接就绪竞态、快速反向切换、录制重入、正常保存、异常部分视频和退出收尾；生成黑色视频需要本机 ffmpeg。

## 兼容性与许可

实机验证组合为 Apple Silicon / macOS 27.2.1、scrcpy 5.0.1、ADB 35.0.2、华为 CDY-AN00 / Android 10。macOS 13 是部署目标，不代表每种系统、手机和 scrcpy 版本均已验证。手机屏幕控制使用 scrcpy server 的内部实现，升级依赖后如遇问题请附版本信息反馈。

应用没有统计或上传服务；偏好和录像留在本机。scrcpy 自身的设备控制、剪贴板行为以其官方文档为准。

本项目使用 [MIT License](LICENSE)；外部依赖各自的许可见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。本项目不隶属于 Apple、Google 或 Genymobile。
