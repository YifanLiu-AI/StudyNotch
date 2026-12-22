import AppKit

/// The prevention layer. A session-level, head-inserting CGEventTap that swallows
/// blocked shortcuts and stray clicks while locked. The callback does ZERO heavy
/// work (no AppleScript, no AX) — only table lookups and a cached region test.
final class EventTap {
    private var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?

    // Snapshot state — written and read only on the main thread (the tap source
    // lives on the main run loop, so the callback also runs on main).
    var enforcing = true
    var lockedPID: pid_t = 0
    var targetIsBrowser = false
    weak var chromeGuard: ChromeGuard?
    private let regions = AllowedRegions()
    private(set) var escapeSince:TimeInterval?
    var enabled:Bool { tap.map { CGEvent.tapIsEnabled(tap:$0) } ?? false }

    // MARK: Lifecycle

    /// Must be called on the main thread — the tap attaches to the main run loop.
    func start() {
        guard tap == nil else { return }
        let mask: CGEventMask =
            (CGEventMask(1) << CGEventType.keyDown.rawValue) |
            (CGEventMask(1) << CGEventType.keyUp.rawValue) |
            (CGEventMask(1) << CGEventType.leftMouseDown.rawValue) |
            (CGEventMask(1) << CGEventType.rightMouseDown.rawValue) |
            (CGEventMask(1) << CGEventType.otherMouseDown.rawValue)

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: eventTapCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return }

        let src = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetCurrent(), src, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        self.tap = tap
        self.runLoopSource = src
    }

    func stop() {
        if let tap = tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let src = runLoopSource { CFRunLoopRemoveSource(CFRunLoopGetCurrent(), src, .commonModes) }
        if let tap = tap { CFMachPortInvalidate(tap) }
        tap = nil
        runLoopSource = nil
        escapeSince = nil
    }

    // MARK: Callback body

    fileprivate func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        // The OS disables the tap after a slow callback or heavy user input.
        // Fail open. The session timer releases the rest of the lock.
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            return Unmanaged.passUnretained(event)
        }

        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
        if keyCode == 53 {
            if type == .keyDown && escapeSince == nil { escapeSince=ProcessInfo.processInfo.systemUptime }
            if type == .keyUp { escapeSince=nil }
            return Unmanaged.passUnretained(event)
        }
        guard enforcing else {return Unmanaged.passUnretained(event)}
        switch type {
        case .keyDown:
            // Never filter plain typing, Shift / Option composition or IME selection.
            guard event.flags.contains(.maskCommand) || event.flags.contains(.maskControl) else {
                return Unmanaged.passUnretained(event)
            }
            let mods = normalize(event.flags)
            let sc = Shortcut(keyCode: keyCode, mods: mods)
            if BlockedShortcuts.always.contains(sc) { return nil }
            if targetIsBrowser, BlockedShortcuts.browserOnly.contains(sc) { return nil }
            return Unmanaged.passUnretained(event)
        case .leftMouseDown, .rightMouseDown, .otherMouseDown:
            return regions.allows(point: event.location, lockedPID: lockedPID,
                                  lockedWindowRect: chromeGuard?.windowRect,
                                  contentRect: chromeGuard?.contentRect)
                ? Unmanaged.passUnretained(event)
                : nil
        default:
            return Unmanaged.passUnretained(event)
        }
    }

    private func normalize(_ flags: CGEventFlags) -> Mods {
        var m = Mods()
        if flags.contains(.maskCommand)   { m.insert(.cmd) }
        if flags.contains(.maskShift)     { m.insert(.shift) }
        if flags.contains(.maskControl)   { m.insert(.ctrl) }
        if flags.contains(.maskAlternate) { m.insert(.opt) }
        return m
    }


}

private let eventTapCallback: CGEventTapCallBack = { _, type, event, userInfo in
    guard let userInfo = userInfo else { return Unmanaged.passUnretained(event) }
    let tap = Unmanaged<EventTap>.fromOpaque(userInfo).takeUnretainedValue()
    return tap.handle(type: type, event: event)
}

// Local events only. Tests never install a global tap or send events to the user.
func checkFocusKeys() {
    let tap=EventTap()
    func passes(_ code:CGKeyCode,_ flags:CGEventFlags,down:Bool=true)->Bool {
        let e=CGEvent(keyboardEventSource:nil,virtualKey:code,keyDown:down)!
        e.flags=flags
        return tap.handle(type:down ? .keyDown:.keyUp,event:e) != nil
    }
    precondition(!passes(48,.maskCommand) && !passes(124,.maskControl))
    precondition(passes(12,[.maskCommand,.maskControl]) && passes(1,.maskCommand))
    precondition(passes(17,.maskCommand))
    tap.targetIsBrowser=true
    precondition(!passes(17,.maskCommand) && !passes(37,.maskCommand))
    for code in CGKeyCode(0)...127 {
        for flags:CGEventFlags in [[],.maskShift,.maskAlternate,[.maskShift,.maskAlternate]] {
            precondition(passes(code,flags) && passes(code,flags,down:false))
        }
    }
    for key:CGKeyCode in [0,1,6,7,8,9,49] {precondition(passes(key,.maskCommand))}
    precondition(passes(49,.maskControl))
    precondition(passes(53,[]) && tap.escapeSince != nil)
    precondition(passes(53,[],down:false) && tap.escapeSince == nil)
    tap.enforcing=false
    precondition(passes(48,.maskCommand) && passes(37,.maskCommand))
    var recovery=FocusRecovery()
    precondition(recovery.action(visible:false,now:0) == .restore)
    precondition(recovery.action(visible:false,now:0.1) == .wait)
    precondition(recovery.action(visible:true,now:0.2) == .ready)
    precondition(recovery.action(visible:false,now:0.3) == .restore)
    precondition(recovery.action(visible:false,now:0.8) == .restore)
    precondition(recovery.action(visible:false,now:1.4) == .release)
    print("Focus shortcut and emergency exit checks passed")
}
