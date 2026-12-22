import AppKit
import ApplicationServices

// Check both focus and on-screen presence. The front app can remain the
// same across Spaces even while its locked window is no longer visible.
struct FocusRecovery {
    enum Action { case ready, restore, wait, release }
    private var attempts=0
    private var retryAt=0.0
    mutating func action(visible:Bool,now:Double)->Action {
        if visible {attempts=0;retryAt=0;return .ready}
        guard now>=retryAt else {return .wait}
        guard attempts<2 else {return .release}
        attempts+=1
        retryAt=now+0.42
        return .restore
    }
}

final class FocusWatchdog {
    private let target: LockTarget
    private let minimizer=FocusMinimize()
    private let input:EventTap
    private var recovery=FocusRecovery()
    private let onUnlock: (String) -> Void
    private var observer: AXObserver?
    private var currentWindow: AXUIElement
    private var wsTokens: [NSObjectProtocol] = []

    private var snapWork: DispatchWorkItem?
    private var refcon: UnsafeMutableRawPointer { Unmanaged.passUnretained(self).toOpaque() }

    init(target: LockTarget,
         input:EventTap,
         onUnlock: @escaping (String) -> Void) {
        self.target = target
        self.input=input
        self.onUnlock = onUnlock
        self.currentWindow = target.windowElement
    }

    // MARK: Lifecycle

    func start() {
        let wc = NSWorkspace.shared.notificationCenter
        wsTokens.append(wc.addObserver(forName: NSWorkspace.didActivateApplicationNotification,
                                       object: nil, queue: .main) { [weak self] note in
            self?.handleActivate(note)
        })
        wsTokens.append(wc.addObserver(forName: NSWorkspace.didTerminateApplicationNotification,
                                       object: nil, queue: .main) { [weak self] note in
            self?.handleTerminate(note)
        })

        wsTokens.append(wc.addObserver(forName:NSWorkspace.activeSpaceDidChangeNotification,object:nil,queue:.main) { [weak self] _ in
            self?.input.enforcing=false
            self?.scheduleSnapBack(after:0.16)
        })
        for name in [NSWorkspace.willSleepNotification,NSWorkspace.screensDidSleepNotification,NSWorkspace.sessionDidResignActiveNotification] {
            wsTokens.append(wc.addObserver(forName:name,object:nil,queue:.main) { [weak self] _ in self?.onUnlock("") })
        }
        var obs: AXObserver?
        if AXObserverCreate(target.pid, axObserverCallback, &obs) == .success, let obs = obs {
            observer = obs
            AXObserverAddNotification(obs, target.appElement, kAXFocusedWindowChangedNotification as CFString, refcon)
            AXObserverAddNotification(obs, currentWindow, kAXUIElementDestroyedNotification as CFString, refcon)
            CFRunLoopAddSource(CFRunLoopGetCurrent(), AXObserverGetRunLoopSource(obs), .defaultMode)
        }
    }

    func stop() {
        let wc = NSWorkspace.shared.notificationCenter
        wsTokens.forEach { wc.removeObserver($0) }
        wsTokens.removeAll()
        snapWork?.cancel()
        if let obs = observer {
            CFRunLoopRemoveSource(CFRunLoopGetCurrent(), AXObserverGetRunLoopSource(obs), .defaultMode)
            AXObserverRemoveNotification(obs, target.appElement, kAXFocusedWindowChangedNotification as CFString)
            AXObserverRemoveNotification(obs, currentWindow, kAXUIElementDestroyedNotification as CFString)
        }
        observer = nil
    }

    // MARK: NSWorkspace

    private func handleActivate(_ note: Notification) {
        guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
        let pid = app.processIdentifier
        if pid != target.pid {input.enforcing=false}
        scheduleSnapBack()
    }

    private func handleTerminate(_ note: Notification) {
        guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
        if app.processIdentifier == target.pid {
            onUnlock("")
        }
    }

    // MARK: AX

    fileprivate func handleAX(notification: String) {
        if notification == (kAXUIElementDestroyedNotification as String) {
            handleWindowDestroyed()
        } else if notification == (kAXFocusedWindowChangedNotification as String) {
            input.enforcing=false
            scheduleSnapBack()
        }
    }

    private func handleWindowDestroyed() {
        input.enforcing=false
        DispatchQueue.main.async { [weak self] in self?.onUnlock("") }
    }

    static func visibleWindow(pid:pid_t,rect:CGRect)->CGWindowID? {
        let all=CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements],kCGNullWindowID) as? [[String:Any]] ?? []
        for item in all {
            guard (item[kCGWindowOwnerPID as String] as? Int)==Int(pid),
                  (item[kCGWindowLayer as String] as? Int)==0,
                  let bounds=item[kCGWindowBounds as String] as? NSDictionary,
                  let frame=CGRect(dictionaryRepresentation:bounds),
                  abs(frame.minX-rect.minX)<3, abs(frame.minY-rect.minY)<3,
                  abs(frame.width-rect.width)<3, abs(frame.height-rect.height)<3 else {continue}
            return item[kCGWindowNumber as String] as? CGWindowID
        }
        return nil
    }

    static func onScreen(_ target:LockTarget)->Bool {
        let list=CGWindowListCopyWindowInfo(.optionIncludingWindow,target.number) as? [[String:Any]]
        guard let window=list?.first,(window[kCGWindowOwnerPID as String] as? Int)==Int(target.pid) else {return false}
        return window[kCGWindowIsOnscreen as String] as? Bool == true
    }

    private var nextCheck=0.0
    func verify(force:Bool=false) {
        let now=ProcessInfo.processInfo.systemUptime
        guard force || (snapWork==nil && now>=nextCheck) else {return}
        nextCheck=now+0.5
        guard let front=NSWorkspace.shared.frontmostApplication else {input.enforcing=false;return}
        let same=front.processIdentifier==target.pid
        if !same && (front.processIdentifier==getpid() || (front.bundleIdentifier != "com.apple.finder" && SystemProcess.isSystem(front.processIdentifier))) {
            input.enforcing=false
            return
        }
        let focused=same ? focusedWindow(of:target.appElement) : nil
        if let focused,!CFEqual(focused,currentWindow) {
            let dialogs=["AXSheet","AXDialog","AXSystemDialog","AXSystemDialogSubrole"]
            if boolAttr(focused,kAXModalAttribute as String) || dialogs.contains(stringAttr(focused,kAXSubroleAttribute as String) ?? "") ||
               dialogs.contains(stringAttr(focused,kAXRoleAttribute as String) ?? "") {
                input.enforcing=false
                return
            }
        }
        let visible=focused.map { CFEqual($0,currentWindow) } == true && Self.onScreen(target)
        if visible {minimizer.reset()}
        input.enforcing=visible
        switch recovery.action(visible:visible,now:now) {
        case .ready: return
        case .release: input.enforcing=false // SpaceGuard stays up until return or manual unlock.
        case .wait: nextCheck=now+0.1
        case .restore:
            guard let app=NSRunningApplication(processIdentifier:target.pid),!app.isTerminated else {onUnlock("");return}
            if !same && Self.onScreen(target) {minimizer.attempt(front,protected:target.pid)}
            // Make the correct window main before activating an app with multiple Spaces.
            if app.isHidden {app.unhide()}
            if boolAttr(currentWindow,kAXMinimizedAttribute as String) {
                AXUIElementSetAttributeValue(currentWindow,kAXMinimizedAttribute as CFString,kCFBooleanFalse)
            }
            AXUIElementSetAttributeValue(currentWindow,kAXMainAttribute as CFString,kCFBooleanTrue)
            app.activate()
            AXUIElementSetAttributeValue(target.appElement,kAXFrontmostAttribute as CFString,kCFBooleanTrue)
            if AXUIElementPerformAction(currentWindow,kAXRaiseAction as CFString) == .invalidUIElement {
                onUnlock("")
                return
            }
            nextCheck=now+0.10
        }
    }

    private func scheduleSnapBack(after delay:Double=0.065) {
        guard snapWork==nil else {return}
        let work=DispatchWorkItem { [weak self] in
            self?.snapWork=nil
            self?.verify(force:true)
        }
        snapWork=work
        DispatchQueue.main.asyncAfter(deadline:.now()+delay,execute:work)
    }

    // MARK: AX helpers

    private func focusedWindow(of app: AXUIElement) -> AXUIElement? {
        var value: AnyObject?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute as CFString, &value) == .success,
              let v = value, CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
        return (v as! AXUIElement)
    }

    private func stringAttr(_ el: AXUIElement, _ attr: String) -> String? {
        var value: AnyObject?
        guard AXUIElementCopyAttributeValue(el, attr as CFString, &value) == .success else { return nil }
        return value as? String
    }

    private func boolAttr(_ el: AXUIElement, _ attr: String) -> Bool {
        var value: AnyObject?
        guard AXUIElementCopyAttributeValue(el, attr as CFString, &value) == .success else { return false }
        return (value as? Bool) ?? false
    }
}

private let axObserverCallback: AXObserverCallback = { _, _, notification, refcon in
    guard let refcon = refcon else { return }
    let wd = Unmanaged<FocusWatchdog>.fromOpaque(refcon).takeUnretainedValue()
    wd.handleAX(notification: notification as String)
}
