import AppKit

// Minimize one foreground window per departure. A window revealed underneath
// it is never a second target, even when application activation takes time.
final class FocusMinimize {
    private var handled=false
    func reset() {handled=false}
    struct Target {
        let element:AXUIElement
        let point:CGPoint?
    }
    func target(_ other:NSRunningApplication,protected:pid_t)->Target? {
        let pid=other.processIdentifier
        guard !handled,pid != protected,pid != getpid(),other.isActive,
              other.activationPolicy == .regular,other.bundleIdentifier != "com.apple.systempreferences",
              !SystemProcess.isSystem(pid),AXIsProcessTrusted() else {return nil}
        let el=AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(el,0.08)
        func value(_ element:AXUIElement,_ key:String)->CFTypeRef? {
            var v:CFTypeRef?
            guard AXUIElementCopyAttributeValue(element,key as CFString,&v) == .success else {return nil}
            return v
        }
        guard let candidate=value(el,kAXFocusedWindowAttribute),CFGetTypeID(candidate)==AXUIElementGetTypeID() else {return nil}
        let window=candidate as! AXUIElement
        AXUIElementSetMessagingTimeout(window,0.08)
        var settable:DarwinBoolean=false
        guard value(window,kAXSubroleAttribute) as? String == kAXStandardWindowSubrole,
              (value(window,kAXModalAttribute) as? Bool) != true,
              (value(window,"AXFullScreen") as? Bool) != true,
              (value(window,"AXSheets") as? [AXUIElement] ?? []).isEmpty,
              value(window,kAXMinimizedAttribute) as? Bool == false,
              AXUIElementIsAttributeSettable(window,kAXMinimizedAttribute as CFString,&settable) == .success,settable.boolValue,
              let rect=ChromeGuard.frame(of:window),FocusWatchdog.visibleWindow(pid:pid,rect:rect) != nil,
              NSWorkspace.shared.frontmostApplication?.processIdentifier==pid,
              let current=value(el,kAXFocusedWindowAttribute),CFEqual(candidate,current) else {return nil}
        var point:CGPoint?
        if let button=value(window,kAXMinimizeButtonAttribute),CFGetTypeID(button)==AXUIElementGetTypeID(),
           let buttonRect=ChromeGuard.frame(of:button as! AXUIElement),!buttonRect.isEmpty,rect.contains(buttonRect) {
            point=CGPoint(x:buttonRect.midX,y:buttonRect.midY)
        }
        return Target(element:window,point:point)
    }
    @discardableResult func attempt(_ other:NSRunningApplication,protected:pid_t,expected:Target?=nil)->Bool {
        guard let current=target(other,protected:protected) else {return false}
        if let expected {
            guard CFEqual(current.element,expected.element),current.point==expected.point else {return false}
        }
        handled=true
        let window=current.element
        return AXUIElementSetAttributeValue(window,kAXMinimizedAttribute as CFString,kCFBooleanTrue) == .success
    }
}

// Only exercise the local disposable test window, never a user's documents.
@MainActor func verifyFocusMinimize() {
    print("AX trusted:",AXIsProcessTrusted())
    if AXIsProcessTrusted(),CommandLine.arguments.contains("--mission-fixture"),
       NSWorkspace.shared.frontmostApplication?.bundleIdentifier=="local.test.FocusTrialB",
       let trial=NSRunningApplication.runningApplications(withBundleIdentifier:"local.test.FocusTrialA").first,
       let id=SpaceGuard.frontWindow(trial.processIdentifier) {
        let mission=MissionReturn(),gesture=ReturnBuddy()
        var fallback=false
        let started=mission.begin(id,gesture:gesture,valid:{!trial.isTerminated},fallback:{fallback=true})
        RunLoop.main.run(until:Date().addingTimeInterval(2.8))
        print("Mission started:",started,"selected:",trial.isActive,"fallback:",fallback,"finished:",!mission.running)
        mission.cancel();gesture.cancel()
        return
    }
    guard AXIsProcessTrusted(),CommandLine.arguments.contains("--fixture"),
          let other=NSWorkspace.shared.frontmostApplication,
          other.bundleIdentifier=="local.test.FocusTrialA",
          let id=SpaceGuard.frontWindow(other.processIdentifier),
          let info=(CGWindowListCopyWindowInfo(.optionIncludingWindow,id) as? [[String:Any]])?.first,
          let bounds=info[kCGWindowBounds as String] as? NSDictionary,let rect=CGRect(dictionaryRepresentation:bounds),
          NSScreen.screens.contains(where:{s in
              guard let n=s.deviceDescription[.init("NSScreenNumber")] as? UInt32 else {return false}
              return CGDisplayIsBuiltin(n)==0 && CGDisplayBounds(n).contains(rect)
          }) else {return}
    let m=FocusMinimize()
    let sent=m.attempt(other,protected:getpid())
    RunLoop.main.run(until:Date().addingTimeInterval(0.6))
    let windows=CGWindowListCopyWindowInfo(.optionIncludingWindow,id) as? [[String:Any]]
    print("Minimize accepted:",sent,"window left screen:",windows?.first?[kCGWindowIsOnscreen as String] as? Bool != true)
}
