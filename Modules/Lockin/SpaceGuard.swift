import AppKit
import SwiftUI

// Activation can finish before the Space animation. Only reset the retry
// budget when both the original window and its process have returned.
struct SpaceRecovery {
    enum Step { case wait, activate, handoff, shield, end }
    private var absentSince:Double?
    private var started:Double?
    private var retryAt=0.0
    private var attempts=0
    private var yielded=false
    private(set) var cover=false
    var pending:Bool {started != nil}

    mutating func step(front:Bool,visible:Bool,usingAX:Bool,now:Double,exists:Bool=true)->Step {
        // A minimized or off-Space window still exists. Allow transient
        // WindowServer gaps before treating a missing ID as a closed window.
        if exists {absentSince=nil}
        else {
            if absentSince==nil {absentSince=now}
            return now-(absentSince ?? now)>=1.2 ? .end : .wait
        }
        if front && visible {self=Self();return .wait}
        if started==nil {started=now}
        let away=now-(started ?? now)
        cover=away>=0.65
        guard now>=retryAt else {return .wait}
        if attempts>=4 {retryAt = .infinity;return .shield}
        // AX handles the first two attempts itself. Avoid competing with it.
        let grace=usingAX ? 0.95 : (visible ? 0 : 0.32)
        guard away>=grace else {return .wait}
        if front && !yielded {
            yielded=true
            // Activating an already-active app does not change its Space.
            retryAt=now+0.16
            return .handoff
        }
        yielded=false
        attempts+=1
        retryAt=now+0.65
        return .activate
    }
}

// Read only window IDs, owner and geometry. No screen pixels or window titles.
@MainActor final class SpaceGuard {
    private let app:NSRunningApplication
    private let original:CGWindowID
    private let guardScreens:()->[NSScreen]
    private var tokens=[NSObjectProtocol]()
    private var panels=[NSPanel]()
    private var recovery=SpaceRecovery()
    private let gentle:Bool
    private var departure=GentleDeparture()
    private let buddy=FocusBuddy.shared
    private let minimizer=FocusMinimize()
    private let gesture=ReturnBuddy()
    private let mission=MissionReturn()
    private var originalWindow:AXUIElement?
    // Bind once while the original window is focused. Never resolve a new
    // foreground window as the destination of a pending return.
    private func captureOriginal() {
        guard AXIsProcessTrusted(),app.isActive else {return}
        let application=AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(application,0.08)
        var focused:CFTypeRef?
        guard AXUIElementCopyAttributeValue(application,kAXFocusedWindowAttribute as CFString,&focused) == .success,
              let focused,CFGetTypeID(focused)==AXUIElementGetTypeID() else {return}
        let window=focused as! AXUIElement
        AXUIElementSetMessagingTimeout(window,0.08)
        guard let bounds=ChromeGuard.frame(of:window),
              FocusWatchdog.visibleWindow(pid:app.processIdentifier,rect:bounds)==original else {return}
        originalWindow=window
    }
    private func raiseOriginal() {
        guard finish != nil,!app.isTerminated,!app.isHidden,
              visibility() != nil,!inputBusy else {return}
        guard let window=originalWindow else {returnToApp();return}
        var pid:pid_t=0
        guard AXUIElementGetPid(window,&pid) == .success,pid==app.processIdentifier else {return}
        _=AXUIElementPerformAction(window,kAXRaiseAction as CFString)
        returnToApp()
    }
    private var missingSince:Double?
    var reminding:Bool {gentle && buddy.pose == .peek}
    private var lastProbe=0.0
    private var finish:(()->Void)?
    private let usingAX:Bool
    var covering:Bool {!panels.isEmpty}
    init(_ app:NSRunningApplication,number:CGWindowID,usingAX:Bool,gentle:Bool=false,guardScreens:@escaping ()->[NSScreen]={NSScreen.screens}) {
        self.gentle=gentle
        self.guardScreens=guardScreens
        self.app=app
        self.usingAX=usingAX
        original=number
    }
    static func frontWindow(_ pid:pid_t)->CGWindowID? {
        let windows=CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements],kCGNullWindowID) as? [[String:Any]] ?? []
        for w in windows {
            guard w[kCGWindowOwnerPID as String] as? Int == Int(pid),
                  w[kCGWindowLayer as String] as? Int == 0,
                  let bounds=w[kCGWindowBounds as String] as? NSDictionary,
                  let rect=CGRect(dictionaryRepresentation:bounds),
                  rect.width>100,rect.height>80 else {continue}
            return w[kCGWindowNumber as String] as? CGWindowID
        }
        return nil
    }
    private func visibility()->Bool? {
        let id=original
        let windows=CGWindowListCopyWindowInfo(.optionIncludingWindow,id) as? [[String:Any]]
        guard let w=windows?.first,w[kCGWindowOwnerPID as String] as? Int == Int(app.processIdentifier)
        else {return nil}
        return w[kCGWindowIsOnscreen as String] as? Bool == true
    }
    func start(_ stop:@escaping ()->Void) {
        finish=stop
        if gentle {captureOriginal();buddy.change(.asleep)}
        let ws=NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.activeSpaceDidChangeNotification,NSWorkspace.didActivateApplicationNotification,NSWorkspace.willSleepNotification,NSWorkspace.screensDidSleepNotification,NSWorkspace.sessionDidResignActiveNotification] {
            tokens.append(ws.addObserver(forName:name,object:nil,queue:.main) { [weak self] notification in
                MainActor.assumeIsolated {
                    guard let self,self.finish != nil else {return}
                    if self.mission.running && (name == NSWorkspace.activeSpaceDidChangeNotification || name == NSWorkspace.didActivateApplicationNotification) {return}
                    if name == NSWorkspace.activeSpaceDidChangeNotification || name == NSWorkspace.didActivateApplicationNotification {
                        self.lastProbe=0
                        // A new departure can precede the delayed check. Acknowledge
                        // the return immediately, but only for the original window.
                        if name == NSWorkspace.didActivateApplicationNotification,
                           let activated=notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                           activated.processIdentifier==self.app.processIdentifier,
                           (self.recovery.pending || self.departure.pending), self.visibility()==true {
                            self.recovery=SpaceRecovery()
                            self.uncover(returned:true)
                        }
                        DispatchQueue.main.asyncAfter(deadline:.now()+0.06) { [weak self] in self?.check() }
                    } else {self.finish?()}
                }
            })
        }
    }
    func stop() {
        mission.cancel()
        gesture.cancel()
        finish=nil
        tokens.forEach {NSWorkspace.shared.notificationCenter.removeObserver($0)}
        tokens.removeAll()
        uncover()
    }
    func check() {
        guard finish != nil,!app.isTerminated,!mission.running else {return}
        let now=ProcessInfo.processInfo.systemUptime
        let front=NSWorkspace.shared.frontmostApplication
        if let front,front.processIdentifier != app.processIdentifier,
           front.processIdentifier != getpid(),front.bundleIdentifier != "com.apple.finder",
           (front.activationPolicy != .regular || front.bundleIdentifier == "com.apple.systempreferences" || SystemProcess.isSystem(front.processIdentifier)) {
            recovery=SpaceRecovery()
            uncover()
            return
        }
        let same=front?.processIdentifier==app.processIdentifier && app.isActive
        if same && !departure.pending && !recovery.pending && now-lastProbe<0.35 {return}
        lastProbe=now
        let state=visibility()
        if gentle {
            if state==nil {
                if missingSince==nil {missingSince=now}
                if now-(missingSince ?? now)>1.2 {finish?()}
                return
            }
            missingSince=nil
            if same && state==true {uncover(returned:true);return}
            checkGentle(now:now)
            return
        }
        let step=recovery.step(front:same,visible:state==true,usingAX:usingAX,now:now,exists:state != nil)
        if recovery.cover {cover()} else if covering {uncover()}
        switch step {
        case .end: finish?()
        case .wait: break
        case .activate: returnToApp()
        case .handoff: NSApp.activate()
        case .shield:
            // Stop fighting the window manager. Keep a reachable exit and
            // prevent typing into an unrelated window behind the shield.
            if !NSApp.isActive && !panels.contains(where:{$0.isKeyWindow}) {NSApp.activate()}
            if !panels.contains(where:{$0.isKeyWindow}) {panels.first?.makeKey()}
        }
    }
    private var inputBusy:Bool {
        return FocusInput.recent(within:1.5) || NSEvent.pressedMouseButtons != 0 || !NSEvent.modifierFlags.intersection([.command,.control,.option]).isEmpty
    }
    private func overview(manual:Bool=false)->Bool {
        guard visibility() != nil else {return false}
        return mission.begin(original,gesture:gesture,openIfNeeded:manual,valid:{ [weak self] in
            guard let self else {return false}
            return self.finish != nil && !self.app.isTerminated && self.visibility() != nil
        },fallback:{ [weak self] in if manual && self?.inputBusy == false {self?.returnToApp()} })
    }
    private func checkGentle(now:Double) {
        switch departure.step(now,busy:inputBusy) {
        case .quiet,.manual: return
        case .prompt: buddy.peek();return
        case .restore: break
        }
        buddy.peek()
        guard !inputBusy,visibility() != nil,!overview() else {return}
        // An off-Space destination cannot be reached by minimizing the current window.
        guard visibility()==true,originalWindow != nil,
              let other=NSWorkspace.shared.frontmostApplication,
              let target=minimizer.target(other,protected:app.processIdentifier) else {
            raiseOriginal()
            return
        }
        let commit:()->Void = { [weak self] in
            guard let self,self.finish != nil,!self.app.isTerminated,!self.app.isActive,
                  self.visibility()==true,other.isActive,!self.inputBusy else {return}
            if self.minimizer.attempt(other,protected:self.app.processIdentifier,expected:target) {
                self.raiseOriginal()
            }
        }
        if let point=target.point,let bounds=ChromeGuard.frame(of:target.element),
           !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
           NSScreen.screens.contains(where:{$0.visibleFrame.contains(ReturnBuddy.cocoa(point))}) {
            gesture.minimize(at:ReturnBuddy.cocoa(point),edge:ReturnBuddy.cocoa(bounds.origin).y,press:commit)
        } else {commit()}
    }
    func snooze() {
        guard gentle,finish != nil else {return}
        mission.cancel()
        gesture.cancel()
        departure.snooze(ProcessInfo.processInfo.systemUptime)
        buddy.change(.asleep)
    }
    func goBack() {
        guard gentle,finish != nil else {return}
        guard !mission.running else {return}
        departure.manual()
        buddy.peek()
        if !overview(manual:true) {returnToApp()}
    }
    private func retry() {
        recovery=SpaceRecovery()
        lastProbe=0
        returnToApp()
    }
    private func returnToApp() {
        guard finish != nil,!app.isTerminated else {return}
        if app.isHidden {app.unhide()}
        if NSApp.isActive {
            if #available(macOS 14,*) {NSApp.yieldActivation(to:app)}
        }
        app.activate()
    }
    private func uncover(returned:Bool=false) {
        if gesture.approaching {gesture.cancel()}
        if returned {minimizer.reset()}
        if gentle {
            departure=GentleDeparture()
            if finish==nil {buddy.change(.idle)}
            else if reminding {buddy.change(returned ? .cheer:.asleep)}
            return
        }
        panels.forEach {$0.orderOut(nil)}
        panels.removeAll()
    }
    func cover() {
        let frames=guardScreens().map(\.visibleFrame)
        guard panels.map(\.frame) != frames else {return}
        uncover()
        for frame in frames {
            let panel=ShieldPanel(contentRect:frame,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
            panel.releaseFocus={ [weak self] in self?.finish?() }
            panel.level=NSWindow.Level(rawValue:NSWindow.Level.statusBar.rawValue-1)
            panel.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary,.stationary,.ignoresCycle]
            panel.animationBehavior = .none
            panel.isReleasedWhenClosed=false
            panel.hidesOnDeactivate=false
            panel.hasShadow=false
            panel.backgroundColor = .windowBackgroundColor
            let view=ShieldView(name:app.localizedName ?? "专注应用",icon:app.icon,restore:{[weak self] in self?.retry()},unlock:{[weak self] in self?.finish?()})
            panel.contentView=NSHostingView(rootView:view)
            panel.setFrame(frame,display:false)
            panels.append(panel)
            panel.orderFrontRegardless()
        }
    }
}
private final class ShieldPanel:NSPanel {
    override var canBecomeKey:Bool {true}
    override func keyDown(with event:NSEvent) { if event.keyCode==53 {releaseFocus?()} }
    var releaseFocus:(()->Void)?
}
private struct ShieldView:View {
    let name:String
    let icon:NSImage?
    let restore:()->Void
    let unlock:()->Void
    var body:some View {
        VStack(spacing:18) {
            if let icon {Image(nsImage:icon).resizable().frame(width:58,height:58)}
            Text("正在专注 · "+name).font(.title2.weight(.medium))
            HStack(spacing:12) {
                Button("结束专注",action:unlock).keyboardShortcut(.cancelAction)
                Button("返回 "+name,action:restore).buttonStyle(.borderedProminent)
            }.controlSize(.large)
        }.frame(maxWidth:.infinity,maxHeight:.infinity)
    }
}

func checkSpaceRecovery() {
    var gentle=GentleDeparture()
    precondition(gentle.step(0,busy:false) == .quiet)
    precondition(gentle.step(0.5,busy:false) == .restore)
    gentle=GentleDeparture()
    precondition(gentle.step(3.5,busy:true) == .prompt)
    precondition(gentle.step(4,busy:true) == .prompt)
    precondition(gentle.step(5,busy:false) == .restore)
    precondition(gentle.step(10,busy:false) == .manual)
    gentle.snooze(11)
    precondition(gentle.step(70,busy:false) == .quiet)
    precondition(gentle.step(71,busy:false) == .quiet)
    precondition(gentle.step(72,busy:false) == .restore)
    var recovery=SpaceRecovery()
    // First the app activates, then its full-screen window leaves the Space.
    for cycle in 0..<100 {
        let t=Double(cycle)*4
        precondition(recovery.step(front:false,visible:true,usingAX:false,now:t) == .activate)
        precondition(recovery.step(front:true,visible:false,usingAX:false,now:t+0.3) == .wait)
        precondition(recovery.step(front:true,visible:false,usingAX:false,now:t+0.7) == .handoff)
        precondition(recovery.cover)
        precondition(recovery.step(front:false,visible:false,usingAX:false,now:t+0.9) == .activate)
        precondition(recovery.step(front:true,visible:true,usingAX:false,now:t+1.2) == .wait)
        precondition(!recovery.cover && !recovery.pending)
    }
    for ax in [false,true] {
        recovery=SpaceRecovery()
        var restores=0
        for n in 0..<100 {
            let result=recovery.step(front:false,visible:false,usingAX:ax,now:Double(n)/10)
            if result == .activate { restores+=1 }
            if n>50 {precondition(recovery.cover && (result == .shield || result == .wait))}
        }
        precondition(restores==4)
        precondition(recovery.step(front:false,visible:false,usingAX:ax,now:11,exists:false) == .wait)
        precondition(recovery.step(front:false,visible:false,usingAX:ax,now:12.3,exists:false) == .end)
    }
    recovery=SpaceRecovery()
    var handoffs=0
    var returns=0
    for i in 0..<120 {
        switch recovery.step(front:true,visible:false,usingAX:false,now:Double(i)/10) {
        case .handoff: handoffs+=1
        case .activate: returns+=1
        default: break
        }
    }
    precondition(handoffs==4 && returns==4 && recovery.cover)
    print("Focus Space transitions x100, bounded recovery and target closure passed")
}
