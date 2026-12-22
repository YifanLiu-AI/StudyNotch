<h1 align="center">Study with Clawd</h1>
<p align="center">在 Mac 上和小克一起学习。你看书，它看书。你点开下一个视频，它就去找黄色按钮。</p>

<p align="center">
  <a href="https://github.com/YifanLiu-AI/StudyNotch/releases/download/v3.0.0/Study-with-Clawd-60s.mp4">▶ 观看一分钟有声演示</a> ·
  <a href="https://github.com/YifanLiu-AI/StudyNotch/releases/latest">下载 StudyNotch</a> ·
  <a href="#build">从源码构建</a>
</p>

<p align="center"><a href="https://github.com/YifanLiu-AI/StudyNotch/releases/download/v3.0.0/Study-with-Clawd-60s.mp4"><img src="Docs/Study-with-Clawd.gif" width="640" alt="小克从倒计时胶囊出发，在视频窗口顶端连跳六次，踩中黄色最小化按钮，回到复习页"></a></p>

**StudyNotch** is a native macOS countdown with a study companion. Clawd hops onto a distracting window, taps Minimize and brings your study session back into focus.

### 和小克一起专注

先点一下要复习的窗口，再从刘海右侧的锁形图标进入 Focus。选择「自动最小化」和时长，按下开关。

- **同一桌面**　小克从倒计时里钻下去，在分心窗口上方探头。六次小跳之后，它踩中黄色按钮，窗口收进程序坞，原来的内容仍然保留。
- **跨桌面**　切到其他全屏应用时，Focus 直接激活原来的学习应用，键盘焦点跟着回来。
- **平时**　小克和时间共用一个胶囊。看书、敲键盘、戴耳机、冒出灵感，都是它的日常动作。

[一分钟演示](https://github.com/YifanLiu-AI/StudyNotch/releases/download/v3.0.0/Study-with-Clawd-60s.mp4) · [25 秒窗口实录短版](https://github.com/YifanLiu-AI/StudyNotch/releases/download/v3.0.0/Study-with-Clawd.mp4)

完整影片从小克和倒计时开始。**00:19** 分心窗口出现，**00:30** 小克踩下黄色按钮，**00:36** 跟你跨桌面，**00:49** 展示 24 个动作。窗口演示由发布版 Focus 源码驱动两个原生示例窗口，实际执行系统最小化与应用激活。面板和倒计时使用示例数据。动作从应用源码导出，镜头、配乐和音效由后期加入。

### 倒计时和工具


在屏幕顶端中央停留，四门考试依次展开。把指针移到右侧图标上就能切换工具。侧栏保持原位，面板下边缘随内容伸缩。移开指针后，小克和倒计时重新出现。

[六个面板导览](https://github.com/YifanLiu-AI/StudyNotch/releases/download/v3.0.0/StudyNotch-Demo.mp4) 由应用的预览模式在 Mac 上实录。切页按脚本定时触发，课表、剪贴板和保活计时为示例。视频展示界面，未启动录音或执行窗口锁定。

## 六个面板

| 面板 | 用法 |
| --- | --- |
| Final exams | 在菜单栏沙漏中编辑考试和学习时段。学习时显示剩余净复习时间，休息时显示距离考试的实际时间。 |
| Keep awake | 选择时长或拖动杯身。合盖运行需单独设置，请注意散热。 |
| Recording | 用磁带面板或 ⌃⌥⌘R 控制录音。文件夹按钮打开 Markdown 纪要，支持 Typora。 |
| Clipboard | ⇧⌘C 搜索历史，悬停预览，⌘1–9 复制，右键置顶。 |
| Displays | 分屏调整亮度和缩放。≈ 表示最接近的可用模式。实际选项由硬件和系统决定。 |
| Focus | 先选中工作窗口，再开启专注。自动模式可最小化分心窗口并激活原应用，跨桌面时直接切回。切回会改变键盘焦点。 |

### 第一次使用

1. 从 [Releases](https://github.com/YifanLiu-AI/StudyNotch/releases/latest) 下载 Apple Silicon 版 ZIP，解压后把 StudyNotch.app 移入应用程序。预编译版在 macOS 27.2.1 验证，最低系统版本为 27.2。使用本地临时签名，未经 Apple 公证。系统可能阻止直接打开，也可以自行构建。
2. 点菜单栏沙漏 → 编辑考试。按日期先后填写四门课程、简称、开考时间和考场。时间按北京时间计算，每场按两小时计。示例数据基于首次启动日生成。
3. 打开「学习时段」设置每天的时间段。默认 11:00–13:00、14:00–19:00 和 20:00–22:00。净复习时间只累计这些区间，扣除已安排的其他考试。
4. 使用 Focus 时，按需要给 StudyNotch 辅助功能权限。该权限允许控制其他应用的窗口和输入。重新构建后可能需要重新授权。

### 数据与可选服务

- **剪贴板** 默认在本机记录启动后的新内容，保存在 `~/Library/Application Support/StudyCountdown/Clips.sqlite`。可在剪贴板面板暂停。复制机密信息前请先暂停记录。
- **录音** 使用麦克风和系统音频权限。请先取得参与者同意。沿用 OpenOats 的本地配置和 `~/Library/Application Support/OpenOats/Meetings` 目录。转写与摘要需分别配置服务，音频或文本可能发送给所选提供商。未附 API 密钥、离线模型或个人会议。T3 委派需要另装对应 CLI。
- **Zen 网站限制** 为可选功能。阅读 [安装脚本](ZenFocus/prepare.sh) 后运行 `sh ZenFocus/prepare.sh`，在 Zen 的 `about:debugging` 加载临时扩展 [manifest.json](ZenFocus/manifest.json)。重启浏览器需重新加载。扩展用标签网址判断站点，通过本机通信助手接收专注状态。同站子域、本地文件、ChatGPT 和 Notion 放行。扩展断开时放行，无法防止页面预先发出请求。
- **音乐与显示器** 部分功能依赖系统私有接口或硬件能力，系统升级后可能失效。

<a id="build"></a>
## 从源码构建

使用 Apple Silicon Mac、含 macOS 27.2 SDK 的 Xcode 工具链和 Rust。验证环境为 Swift 6.4.4、Rust 1.94.1。Swift/AppKit 和 SwiftUI 负责界面与系统集成，Rust 负责时间计算、交互状态、桌宠调度和剪贴板存储。

```sh
git clone https://github.com/YifanLiu-AI/StudyNotch.git
cd StudyNotch
sh build.sh
open StudyNotch.app
```

构建脚本运行 Rust 单元测试和应用自检，生成的中间文件位于 `.build/`。退出已运行的实例后，可用以下命令重放演示或运行悬停切换检查。

```sh
open StudyNotch.app --args --preview --tour --preview-dark
open -W StudyNotch.app --args --preview --hover-test
```

## 许可与来源

StudyNotch 整体按 [GPL-3.0-only](LICENSE) 发布。以下组件经过裁剪、移植或集成，各自保留原有许可和署名。

| 来源 | 用途 | 许可 |
| --- | --- | --- |
| [OpenDisplay](https://github.com/aquitaine/OpenDisplay) | 显示器控制 | [GPLv3](Modules/OpenDisplay/LICENSE) |
| [Double Shot](https://github.com/noahelhadedy/double-shot) | 保持唤醒 | [MIT](DoubleShot-LICENSE.txt) |
| [OpenOats](https://github.com/yazinsai/OpenOats) | 录音与会议纪要 | [MIT](OpenOats-LICENSE.txt) |
| [Maccy](https://github.com/p0deje/Maccy) | 剪贴板处理与交互 | [MIT](Maccy-LICENSE.txt) |
| [Lockin](https://github.com/TequilaTejas/lockin) | 窗口监控与输入控制 | [MIT](Lockin-LICENSE.txt) |
| [Clawd Buddy](https://github.com/bestxiangest/clawd-buddy) · [Clawd on Desk](https://github.com/rullerzhou-afk/clawd-on-desk) | 桌宠行为与造型参考 | [MIT](ClawdBuddy-LICENSE.txt) |
| MediaRemoteAdapter | 媒体信息 | [BSD-3-Clause](Modules/Music/LICENSE) |
| tldts | 站点域名解析 | [许可](ZenFocus/tldts-LICENSE.txt) |
