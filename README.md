# StudyNotch

**Mac 刘海上的备考倒计时** · A native macOS countdown for the study hours you still have before your next exam.

刘海显示下一场考试前还能安排的学习时间。悬停展开四科考试倒计时，底部显示今天还可以学习多久。

## Demo

<p align="center">
  <img src="./demo.gif" width="594" alt="StudyNotch expands to show four exams. At 13:00 the study budget pauses for lunch while the exam clocks keep ticking.">
</p>

演示使用虚拟课表和应用实际视图渲染。留意 **13:00** 这一秒，午休开始，顶部和底部的可学习时间暂停，四场考试的倒计时继续。

### How to read the waterfall · 如何看瀑布图

横条共用一条从现在到最后一场考试的时间轴。第一段从现在开始，之后每段从上一场结束开始，到这一场开考截止。**条长表示日历间隔，条内数字表示这段时间能安排的学习小时数**，只计入设定的学习时段。整小时向下取整，短于一小时用分钟显示。空间不足时省略数字。

例如周日 21:00 考完，周四 09:00 开考，相隔 84 小时。若周日还可学 1 小时，周一到周三每天学 9 小时，周四开考前没有学习时段，横条就标 **28h**。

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
3. 鼠标移到刘海中央展开详情。悬停科目查看考场。没有刘海时点击顶部浮窗，或通过 **Exam Details** 查看。
4. **Show / Hide Floating Clock** 可开启右上角的独立大号倒计时（默认关闭）。鼠标靠近时自动淡出，移开时恢复，点击始终穿透。
5. 用 **Switch Placement** 切换到刘海下方。**Show / Hide Countdown** 可暂时隐藏倒计时。

| 显示 | 计算方式 |
| --- | --- |
| 刘海 | 当前时刻至最近一场开考前，落在学习时段内的总时长 |
| Until exam | 距离开考的真实时间，按累计小时、分钟、秒显示 |
| 彩色阶梯 | 从上一场考完到下一场开考的复习窗口。悬停科目可查看日期和考场 |
| D-5 / D-Day | 按北京时间的自然日计算，午夜更新 |
| Study time left today | 今天剩余的学习时段，扣除与考试重叠的部分 |

蓝色表示超过 48 小时，橙色表示剩余 24 至 48 小时，红色表示不超过 24 小时。学习时长是按计划估算的可用时间，应用不会监测你是否在学习。

## Scope & privacy

This version supports **four two-hour exams**, one repeating daily schedule and Beijing time (UTC+8). The next exam takes over when the current one ends. The app recomputes from the clock after sleep. Settings stay in local macOS preferences. No account, analytics or network connection is required to run the app.
