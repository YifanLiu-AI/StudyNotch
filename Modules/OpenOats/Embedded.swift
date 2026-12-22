import OatsCapture
import AppKit
import SwiftUI
import OatsCore
import UserNotifications
typealias ViewState<T> = SwiftUI.State<T>

@MainActor public final class OatsHost {
    public static let shared = OatsHost()
    private let delegate = AppDelegate()
    private var windows: [String:NSWindow] = [:]
    private var model: AppModel { .shared }
    public var recording: Bool { model.recorder != nil && !model.paused }
    public func start() {
        AppActions.openLibrary = { self.library() }
        AppActions.openSettings = { self.settings() }
        delegate.applicationWillFinishLaunching(Notification(name: NSApplication.willFinishLaunchingNotification))
        delegate.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
    }
    public func requestNotifications() {
        UNUserNotificationCenter.current().requestAuthorization(options:[.alert,.sound]) { _,_ in }
    }
    public func shutdown() {
        delegate.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification))
    }
    public func receive(_ url:URL) {
        if url.host == "start" && !model.onboarded { welcome(); return }
        delegate.application(NSApp, open:[url])
    }
    public func panel() -> NSView {
        NSHostingView(rootView: MenuView(model:model).font(Theme.ui))
    }
    private let notes = TyporaLibrary()
    public func library(meeting:String? = nil) { notes.open(meeting) }
    public func meetingMenu() -> NSMenu { notes.menu() }
    public func settings() {
        show("录音设置",540,480,SettingsView(model:.shared).font(Theme.ui))
    }
    public func welcome() {
        show("OpenOats · 授权",520,520,OnboardingView(model:.shared).font(Theme.ui))
    }
    private func show<V:View>(_ title:String,_ w:CGFloat,_ h:CGFloat,_ view:V) {
        Dock.show()
        if windows[title] == nil {
            let host = NSHostingController(rootView:view)
            let window = NSWindow(contentViewController:host)
            window.title = title
            window.isReleasedWhenClosed = false
            window.setContentSize(NSSize(width:w,height:h))
            window.center()
            windows[title] = window
        }
        windows[title]?.makeKeyAndOrderFront(nil)
    }
    public func checkTone() throws {
        guard ProcessInfo.processInfo.environment["OATS_FAKE_CAPTURE"] == "1",
              let root = ProcessInfo.processInfo.environment["OATS_MEETINGS_DIR"] else { fatalError() }
        let store = MeetingStore(root:URL(fileURLWithPath:root))
        let recorder = try Recorder.start(store:store,source:ToneSource(),language:nil,onEvent:{_ in})
        Thread.sleep(forTimeInterval:0.45)
        precondition(recorder.waveform.contains(where:{$0>0}))
        for _ in 0..<2 {
            recorder.pause()
            let before=recorder.elapsed
            Thread.sleep(forTimeInterval:0.4)
            precondition(recorder.elapsed==before && recorder.levels.isEmpty)
            try recorder.resume()
            Thread.sleep(forTimeInterval:0.35)
        }
        let seconds=recorder.elapsed
        try recorder.stop()
        let status = try recorder.folder.readStatus()
        precondition(status.state == .processing)
        for url in [recorder.folder.micTrackURL,recorder.folder.systemTrackURL] {
            let length=Double(try Data(contentsOf:url).count)/32000
            precondition(abs(length-seconds)<0.05)
            print("Track seconds",length,"transport",seconds)
        }
        print("Synthetic pause/resume OK")
    }
}
