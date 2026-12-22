import AppKit
import SwiftUI
import StudyCore

struct LockTarget {
    let pid:pid_t
    let appElement:AXUIElement
    let windowElement:AXUIElement
    let number:CGWindowID
}

@MainActor final class FocusSession:ObservableObject {
    static let shared=FocusSession()
    @Published var gentle = !UserDefaults.standard.bool(forKey:"focusStrict") {
        didSet {UserDefaults.standard.set(!gentle,forKey:"focusStrict")}
    }
    @Published var minutes=25
    @Published var showSites=false
    @Published private(set) var active:NSRunningApplication?
    @Published private(set) var notice="" {didSet {if !notice.isEmpty {FocusBuddy.shared.play(.error,priority:5)}}}
    private var spaces:SpaceGuard?
    private var timer:Timer?
    private var watcher:FocusWatchdog?
    private var chrome:ChromeGuard?
    private var tap:EventTap?
    private var until=Date.distantPast
    private var session=""
    private var screenToken:NSObjectProtocol?
    private var replyToken:NSObjectProtocol?
    private var acknowledged=Date.distantPast
    var siteActive:Bool {zen && Date().timeIntervalSince(acknowledged)<3}
    private func syncBrowser() {
        guard zen else {return}
        tap?.targetIsBrowser = !siteActive
        tap?.chromeGuard = siteActive ? nil : chrome
    }
    var onChange:(()->Void)?
    var locked:Bool {active != nil}
    var menuTitle:String {
        if locked {return "结束专注 · 解锁"}
        return (gentle ? (AXIsProcessTrusted() ? "自动最小化" : "需要辅助功能") : "锁定当前应用") + " · \(minutes) 分钟"
    }
    var target:NSRunningApplication? {
        if let active {return active}
        guard let app=NSWorkspace.shared.frontmostApplication,app.processIdentifier != getpid(),
              app.activationPolicy == .regular, !app.isTerminated,
              app.bundleIdentifier != "com.apple.systempreferences" else {return nil}
        return app
    }
    var remaining:Double { max(0,until.timeIntervalSinceNow) }
    private var zen:Bool {!gentle && active?.bundleIdentifier=="app.zen-browser.zen"}
    private func broadcast(_ value:String) {
        DistributedNotificationCenter.default().postNotificationName(.init("local.studycountdown.focus"),object:value,userInfo:nil,deliverImmediately:true)
    }
    func snooze() {spaces?.snooze()}
    func goBack() {spaces?.goBack()}
    func toggle() {
        if locked {stop();return}
        guard let app=target else {notice="请先选择应用";return}
        if gentle || !AXIsProcessTrusted() {
            guard app.isActive,let window=SpaceGuard.frontWindow(app.processIdentifier) else {
                notice="请先选中可见的应用窗口";return
            }
            session=UUID().uuidString
            notice=""
            begin(app,id:session,window:window)
            return
        }
        let pid=app.processIdentifier
        let el=AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(el,0.18)
        var v:CFTypeRef?
        guard AXUIElementCopyAttributeValue(el,kAXFocusedWindowAttribute as CFString,&v) == .success,
              let v,CFGetTypeID(v)==AXUIElementGetTypeID() else {notice="请先选中要锁定的窗口";return}
        let window=v as! AXUIElement
        guard let rect=ChromeGuard.frame(of:window),
              let number=FocusWatchdog.visibleWindow(pid:pid,rect:rect) else {
            notice="无法确认目标窗口可见，未锁定";return
        }
        let dest=LockTarget(pid:pid,appElement:el,windowElement:window,number:number)
        let id=UUID().uuidString
        let input=EventTap()
        input.lockedPID=pid
        input.targetIsBrowser=["app.zen-browser.zen","org.mozilla.firefox","com.apple.Safari","com.google.Chrome","company.thebrowser.Browser","com.microsoft.edgemac","com.brave.Browser"].contains(app.bundleIdentifier ?? "")
        if input.targetIsBrowser {
            chrome=ChromeGuard(target:dest)
            chrome?.start()
            input.chromeGuard=chrome
        }
        guard app.isActive,AXUIElementPerformAction(window,kAXRaiseAction as CFString) == .success else {
            chrome?.stop();chrome=nil;notice="窗口无法置前，未启动锁定";return
        }
        guard FocusWatchdog.onScreen(dest) else {
            chrome?.stop();chrome=nil;notice="目标已离开当前桌面，未锁定";return
        }
        input.start()
        guard input.enabled else {
            input.stop();chrome?.stop();chrome=nil;notice="无法拦截切换，请检查辅助功能权限";return
        }
        session=id
        notice=""
        tap=input
        watcher=FocusWatchdog(target:dest,input:input) { [weak self] reason in
            guard self?.session==id else {return}
            self?.stop()
            if !reason.isEmpty {self?.notice=reason}
        }
        watcher?.start()
        begin(app,id:id,window:number)
    }
    private func begin(_ app:NSRunningApplication,id:String,window:CGWindowID?=nil) {
        if app.processIdentifier != getpid(),let window {
            spaces=SpaceGuard(app,number:window,usingAX:watcher != nil,gentle:gentle)
            spaces?.start { [weak self] in self?.stop() }
        }
        active=app
        FocusBuddy.shared.play(.conduct,2.4,priority:4)
        until=Date().addingTimeInterval(Double(minutes)*60)
        screenToken=DistributedNotificationCenter.default().addObserver(forName:.init("com.apple.screenIsLocked"),object:nil,queue:.main) { [weak self] _ in
            MainActor.assumeIsolated {self?.stop()}
        }
        let t=Timer(timeInterval:0.2,repeats:true) { [weak self] _ in
            MainActor.assumeIsolated {self?.tick()}
        }
        timer=t
        RunLoop.main.add(t,forMode:.common)
        if zen {
            replyToken=DistributedNotificationCenter.default().addObserver(forName:.init("local.studycountdown.focus.ready"),object:id,queue:.main) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self,self.session==id else {return}
                    self.acknowledged=Date()
                    self.syncBrowser()
                }
            }
            broadcast(id)
        }
        onChange?()
    }
    // Run the normal teardown with an isolated, non-activating preview target.
    func testExit(){
        precondition(CommandLine.arguments.contains("--preview") && !locked)
        if !AXIsProcessTrusted() {
            begin(.current,id:"trial")
            precondition(locked && tap==nil && timer != nil && watcher==nil)
            stop()
            precondition(!locked && timer==nil)
            notice=""
        }
        let trial=NSPanel(contentRect:NSRect(x:0,y:0,width:340,height:292),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        trial.contentView=panel(preview:true)
        trial.backgroundColor = .clear
        trial.isOpaque=false
        trial.ignoresMouseEvents=true
        trial.alphaValue=0.02
        trial.animationBehavior = .none
        trial.center()
        trial.orderFrontRegardless()
        let el=AXUIElementCreateApplication(getpid())
        let testTarget=LockTarget(pid:getpid(),appElement:el,windowElement:el,number:CGWindowID(trial.windowNumber))
        func waitForVisibility(_ expected:Bool)->Bool {
            let deadline=Date().addingTimeInterval(1.3)
            while FocusWatchdog.onScreen(testTarget) != expected && Date()<deadline {
                RunLoop.main.run(until:Date().addingTimeInterval(0.04))
            }
            return FocusWatchdog.onScreen(testTarget)==expected
        }
        let showing=waitForVisibility(true)
        trial.orderOut(nil)
        let hidden=waitForVisibility(false)
        print("WindowServer visibility check",showing,hidden)
        precondition(showing && hidden)
        active=NSRunningApplication.current
        until=Date.distantPast
        tick()
        precondition(!locked && tap==nil && watcher==nil)
        active=NSRunningApplication.current
        until=Date().addingTimeInterval(60)
        tick()
        precondition(locked && remaining>0)
        stop()
        precondition(!locked && timer==nil && trial.contentView != nil)
        print("Focus isolated panel: manual release and expiry passed; AX trusted:",AXIsProcessTrusted())
    }
    private func tick() {
        let held=tap?.escapeSince.map { ProcessInfo.processInfo.systemUptime-$0 } ?? 0
        if focus_end(remaining,held,active?.isTerminated == false ? 1:0) != 0 || tap?.enabled == false {stop();return}
        syncBrowser()
        watcher?.verify()
        spaces?.check()
    }
    func heartbeat() { if zen && locked {broadcast(session)} }
    func stop() {
        guard locked else {return}
        spaces?.stop();spaces=nil
        tap?.stop();tap=nil
        watcher?.stop();watcher=nil
        chrome?.stop();chrome=nil
        timer?.invalidate();timer=nil
        if let screenToken {DistributedNotificationCenter.default().removeObserver(screenToken)}
        screenToken=nil
        if let replyToken {DistributedNotificationCenter.default().removeObserver(replyToken)}
        replyToken=nil
        acknowledged = .distantPast
        if zen { broadcast("off") }
        let completed=remaining<=0
        active=nil;session="";notice=""
        FocusBuddy.shared.play(completed ? .happy:.sweep,2,priority:4,gap:2)
        onChange?()
    }
    func panel(preview:Bool)->NSView {
        let panel=NSHostingView(rootView:FocusView(model:self,preview:preview))
        return panel
    }
}

private struct FocusView:View {
    @ObservedObject var model:FocusSession
    let preview:Bool
    var body:some View {
        TimelineView(.periodic(from:.now,by:1)) { _ in
            let app=model.target
            let locked=model.locked
            let full=AXIsProcessTrusted()
            let duration=Double(model.minutes*60)
            let status=model.gentle ? (full ? "自动最小化":"需要辅助功能") : locked ? (model.siteActive ? "全站锁定":full ? "窗口锁定":"应用锁定") : "待机"
            VStack(spacing:14) {
                HStack(spacing:8) {
                    if let icon=app?.icon {Image(nsImage:icon).resizable().frame(width:30,height:30)}
                    Text(app?.localizedName ?? "Focus").font(.system(size:16,weight:.semibold)).lineLimit(1)
                    Spacer(minLength:0)
                    if model.gentle {ClawdCompanion().frame(width:36,height:36)}
                    else {SiteBadges(model:model).fixedSize()}
                }.padding(.horizontal,2)
                HStack(spacing:12) {
                    FocusReadout(seconds:locked ? model.remaining:duration,duration:duration,status:status,locked:locked)
                    FocusSwitch(locked:locked) {if !preview {model.toggle()}}
                        .disabled(!locked && app==nil)
                }
                HStack(spacing:5) {
                    ForEach([1,5,15,25,45,60],id:\.self) { n in
                        Button("\(n)m") {if !preview {model.minutes=n}}
                            .buttonStyle(PresetKey(chosen:model.minutes==n))
                            .accessibilityLabel("\(n) 分钟")
                            .accessibilityAddTraits(model.minutes==n ? .isSelected:[])
                    }
                }.disabled(locked)
                if locked && model.gentle {
                    HStack {
                        Button("现在回去"){if !preview {model.goBack()}}
                        Button("再等 1 分钟"){if !preview {model.snooze()}}
                        Button("结束专注"){if !preview {model.stop()}}
                    }.controlSize(.regular)
                } else {
                Picker("专注方式",selection:$model.gentle) {
                    Text("自动最小化").tag(true)
                    Text("严格锁定").tag(false)
                }.pickerStyle(.segmented).labelsHidden().disabled(locked)
                }
                if !model.notice.isEmpty {Text(model.notice).font(.caption).foregroundStyle(.secondary).lineLimit(1)}
            }.padding(.horizontal,6).frame(width:340,height:model.notice.isEmpty ? 268:296)

        }
    }
}

private struct SiteBadges:View {
    @ObservedObject var model:FocusSession
    private static let chatIcon = NSWorkspace.shared.urlForApplication(withBundleIdentifier:"com.openai.chat").map { NSWorkspace.shared.icon(forFile:$0.path) }
    private let items=[("globe","当前站点及其子域名"),("rosette","ChatGPT · chatgpt.com"),("N","Notion · notion.com / notion.so"),("folder.fill","全部本地文件")]
    var body:some View {
        Button { model.showSites.toggle() } label:{
            HStack(spacing:9) {
                HStack(spacing:-7) {
                    ForEach(items.indices,id: \.self) { i in
                        Group {
                            if i==1,let icon=Self.chatIcon {Image(nsImage:icon).resizable().frame(width:22,height:22)}
                            else if i==2 { Text("N").font(.system(size:16,weight:.bold,design:.serif)) }
                            else {Image(systemName:items[i].0).font(.system(size:13,weight:.semibold))}
                        }.frame(width:29,height:29).background(ToolPalette.recess,in:Circle())
                         .overlay(Circle().stroke(Color(nsColor:.windowBackgroundColor),lineWidth:1.5))
                         .accessibilityLabel(items[i].1)
                    }
                }
                Image(systemName:"chevron.right").font(.caption2).foregroundStyle(.secondary)
            }.contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel("Zen 白名单").popover(isPresented:$model.showSites,arrowEdge:.bottom) {
            VStack(alignment:.leading,spacing:10) {
                ForEach(items.indices,id: \.self) { i in Text(items[i].1).font(.callout) }
            }.padding(16)
        }
    }
}
