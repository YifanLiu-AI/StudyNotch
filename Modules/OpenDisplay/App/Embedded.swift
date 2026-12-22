// Adapted from aquitaine/OpenDisplay v0.11.10, GPL-3.0. The host owns the rail and termination.
import AppKit
import SwiftUI

@MainActor public final class DisplayHost: NSObject {
    public static let shared = DisplayHost()
    private var activeModel: AppModel?
    private var model: AppModel {
        if let activeModel { return activeModel }
        let created = AppModel()
        activeModel = created
        return created
    }
    private var settingsWindow: NSWindow?
    private var aboutWindow: NSWindow?
    public var dismiss: (() -> Void)?
    private override init() {
        super.init()
        let nc = NotificationCenter.default
        nc.addObserver(self, selector:#selector(showSettings), name:.openDisplayShowSettings, object:nil)
        nc.addObserver(self, selector:#selector(showAbout), name:.openDisplayShowAbout, object:nil)
        nc.addObserver(self, selector:#selector(dismissPopover), name:.openDisplayDismissMenu, object:nil)
    }
    @objc private func dismissPopover() { dismiss?() }
    public func panel() -> NSView {
        if !NSRunningApplication.runningApplications(withBundleIdentifier:"dev.opendisplay.app").isEmpty {
            return NSHostingView(rootView:Text("请先退出独立版 OpenDisplay，避免同时控制屏幕。").padding())
        }
        model.syncBrightnessFromHardware()
        return NSHostingView(rootView:MenuBarView().environmentObject(model).fixedSize(horizontal:false,vertical:true))
    }
    public func termination() -> NSApplication.TerminateReply {
        guard let model=activeModel, model.needsQuitReversion else { return .terminateNow }
        Task {
            await model.teardownForQuit()
            NSApp.reply(toApplicationShouldTerminate:true)
        }
        return .terminateLater
    }
    @objc private func showSettings() {
        dismissPopover()
        let window: NSWindow
        if let existing = settingsWindow {
            window = existing
        } else {
            let hosting = NSHostingController(rootView: SettingsView().environmentObject(model))
            let created = NSWindow(contentViewController: hosting)
            created.title = "OpenDisplay Settings"
            created.styleMask = [.titled, .closable, .miniaturizable]
            created.isReleasedWhenClosed = false
            created.setContentSize(NSSize(width: 720, height: 520))
            settingsWindow = created
            window = created
        }
        if let screen = NSScreen.screens.first(where: {
            NSMouseInRect(NSEvent.mouseLocation, $0.frame, false)
        }) ?? NSScreen.main {
            let visible = screen.visibleFrame
            let size = window.frame.size
            window.setFrameOrigin(NSPoint(x: visible.midX - size.width / 2,
                                          y: visible.midY - size.height / 2))
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    /// Opens (or re-focuses) the custom About window (`AboutView`) — same ownership story as
    /// Settings: an AppKit window the delegate places on the screen the user is looking at.
    @objc private func showAbout() {
        dismissPopover()
        let window: NSWindow
        if let existing = aboutWindow {
            window = existing
        } else {
            let hosting = NSHostingController(rootView: AboutView().environmentObject(model))
            let created = NSWindow(contentViewController: hosting)
            created.title = "About OpenDisplay"
            created.styleMask = [.titled, .closable]
            created.isReleasedWhenClosed = false
            aboutWindow = created
            window = created
        }
        if let screen = NSScreen.screens.first(where: {
            NSMouseInRect(NSEvent.mouseLocation, $0.frame, false)
        }) ?? NSScreen.main {
            let visible = screen.visibleFrame
            let size = window.frame.size
            window.setFrameOrigin(NSPoint(x: visible.midX - size.width / 2,
                                          y: visible.midY - size.height / 2))
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

}

extension Notification.Name {
    /// Posted by a menu action that re-lays-out the displays (e.g. Set as Main) so the app delegate
    /// closes the pop-out before the menu bar relocates and displaces it.
    static let openDisplayDismissMenu = Notification.Name("OpenDisplayDismissMenu")
    /// Posted by the menu's gear / "Displays & arrangement…" rows to ask the delegate to open the
    /// Settings window (AppKit-owned, so it lands on the screen the user clicked from).
    static let openDisplayShowSettings = Notification.Name("OpenDisplayShowSettings")
    /// Posted across processes by a second copy of the app as it bows out to the one already
    /// running (see `enforceSingleInstance`), asking that one to show its Settings window.
    static let openDisplayShowSettingsFromSibling = Notification.Name("dev.opendisplay.app.showSettings")
    /// Posted by the menu's "About OpenDisplay" item; the delegate owns the About window.
    static let openDisplayShowAbout = Notification.Name("OpenDisplayShowAbout")
}

