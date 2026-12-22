# StudyNotch

**Mac 刘海上的备考倒计时** · A native macOS countdown for the study hours you still have before your next exam.

刘海下方的朱红翻页钟会自动切换。学习时显示剩余净复习时间，休息时显示距离开考的真实时间。悬停查看四科各自剩余的净复习时间，底部显示今天还可以学习多久。

## Demo

<p align="center">
  <img src="./demo.gif" width="464" alt="The vermilion flip clock expands into four net study times. At 13:00 the active timer pauses for lunch.">
</p>

演示使用虚拟课表和应用实际视图渲染。留意 **13:00** 这一秒，午休开始，卡片上的净复习时间暂停，收起卡片后翻页钟按距开考的真实时间继续倒数。后续科目要等到上一场结束且进入学习时段后才开始递减。

### A soft timeline · 背景里的复习时间轴

每门课背后的光晕对应一段复习时间，从现在到最后一场考试，按时间从左到右排列。第一段从当前时刻开始，之后每段从上一场考试结束开始。背景只提示相对位置，精确开考时间和倒计时直接显示在每一行。

## Build & run

需要 macOS 14 或更新版本，以及 Xcode Command Line Tools。无需第三方依赖。首次使用可运行 `xcode-select --install` 安装工具。

```sh
git clone https://github.com/YifanLiu-AI/StudyNotch.git
cd StudyNotch
sh build.sh
open StudyNotch.app
```

The build script compiles Swift and AppKit locally, signs the app ad hoc and runs the schedule checks. You can move the resulting app into Applications.

## 使用

1. 点击菜单栏沙漏，选择 **Edit Exams…**。首次启动会生成四门示例课。按时间先后填写课程、简写、开考时间和考场。时间格式为 `YYYY-MM-DD HH:mm`。
2. 选择 **Study Schedule…** 设置每天的学习时段。默认 11:00–13:00、14:00–19:00 和 20:00–22:00，共 9 小时。最多支持五段，按顺序填写且不能重叠。
3. 在刘海中央或翻页钟上停留 0.35 秒展开详情。移动到卡片内可以继续查看，离开 0.3 秒后收起。快速经过或拖动不会触发展开。
4. **Clock Style** 可选择古铜或朱红，每种都有翻页和透明无底两种样式。**Clock Size** 可调整大小，**Clock Position** 可选顶部居中、右上角、右下角。
5. **Show / Hide Floating Clock** 可隐藏或显示纯数字倒计时（默认开启）。鼠标靠近时自动淡出，移开时恢复，点击始终穿透。
6. 用 **Exam Details** 手动打开或关闭详情。

| 显示 | 计算方式 |
| --- | --- |
| 刘海下方的翻页钟 | 学习时仅计算计划内的学习时段，休息时包含所有剩余时间。切换时数字会跳变 |
| Net study time | 该科独享的预计复习时间，从现在和上一场结束两者中较晚的时刻算至该科开考，只计学习时段，不重复分配。休息期间暂停 |
| 柔光背景 | 颜色对应科目，位置对应复习时段。悬停科目可查看考场 |
| D-5 / D-Day | 按北京时间的自然日计算，午夜更新 |
| Study time left today | 今天剩余的学习时段，扣除与考试重叠的部分 |

颜色按距离开考的实际时间变化。蓝色表示超过 48 小时，橙色表示剩余 24 至 48 小时，红色表示不超过 24 小时。学习时长是按计划估算的可用时间，应用不会监测你是否在学习。

## Contrast

**Clock Contrast** 默认采用固定配色。选择 Auto 时，macOS 会要求屏幕录制权限。授权后，应用使用 ScreenCaptureKit 在悬浮窗显示期间采样其下方的小区域，排除自己的窗口，仅在内存中计算平均亮度。画面不保存也不上传。选择固定配色可停止采样。

## Scope & privacy

This version supports **four two-hour exams**, one repeating daily schedule and Beijing time (UTC+8). The next exam takes over when the current one ends. The app recomputes from the clock after sleep. Settings stay in local macOS preferences. No account, analytics or network connection is required to run the app.
