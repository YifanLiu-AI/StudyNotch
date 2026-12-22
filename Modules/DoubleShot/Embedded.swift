import SwiftUI
import AppKit
typealias ViewState<T> = SwiftUI.State<T>
enum StatusItemController {
    static let durations: [(minutes: Int, title: String)] = [
        (15, "15 minutes"), (30, "30 minutes"), (60, "1 hour"), (120, "2 hours"),
        (180, "3 hours"), (300, "5 hours"), (480, "8 hours"), (0, "Until I turn it off"),
    ]
}
@MainActor public final class ShotHost {
    public static let shared = ShotHost()
    private let engine = AwakeEngine()
    private lazy var settings = SettingsWindowController(engine:engine)
    private var intro: WelcomeWindowController?
    public var awake: Bool { engine.isAwake }
    public func start() { engine.start() }
    public func shutdown() { engine.shutdown() }
    public func panel() -> NSView {
        engine.previewTimer()
        return NSHostingView(rootView:PanelView(engine:engine, openSettings:{ self.settings.show($0) }))
    }
    public func welcome() {
        intro = WelcomeWindowController(engine:engine) { _ in self.intro = nil }
        intro?.show()
    }
    public func receive(_ url:URL) {
        switch url.host {
        case "on":
            let minutes = URLComponents(url:url,resolvingAgainstBaseURL:false)?.queryItems?.first{$0.name=="minutes"}?.value.flatMap(Int.init)
            engine.turnOn(minutes:minutes ?? engine.prefs.defaultMinutes)
        case "off": engine.turnOff()
        case "toggle": engine.toggle()
        case "settings": settings.show(.general)
        case "welcome": welcome()
        default: break
        }
    }
}
