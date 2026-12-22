import AppKit

if CommandLine.arguments.contains("--test") { runChecks() }
let defaults = UserDefaults.standard
var exams: [Exam] = {
  if let rows = defaults.array(forKey: "exams") as? [[String]], let saved = Exam.parse(rows) {
    return saved
  }
  let example = Exam.sample(Date())
  defaults.set(example.map { $0.fields }, forKey: "exams")
  return example
}()
final class EdgePanel: NSPanel {
  override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
    frameRect
  }
}

final class Island: NSView {
  var gap: CGFloat = 156
  var subject = "Study", value = "00:00:00", tint = NSColor.systemTeal
  var accents = [
    NSColor(srgbRed: 0.33, green: 0.85, blue: 1, alpha: 1),
    NSColor(srgbRed: 1, green: 0.72, blue: 0.33, alpha: 1),
  ]
  var wing: CGFloat { (bounds.width - gap) / 2 }
  var tap: (() -> Void)?
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func mouseDown(with event: NSEvent) { tap?() }
  override func rightMouseDown(with event: NSEvent) {
    if let m = menu { NSMenu.popUpContextMenu(m, with: event, for: self) }
  }
  override func draw(_ dirtyRect: NSRect) {
    let w = bounds.width
    let h = bounds.height
    let mid = h / 2 + 0.5
    let path = NSBezierPath()
    path.move(to: .init(x: 0, y: h))
    path.curve(
      to: .init(x: 6, y: h - 6), controlPoint1: .init(x: 4, y: h),
      controlPoint2: .init(x: 6, y: h - 2))
    path.line(to: .init(x: 6, y: 15))
    path.curve(
      to: .init(x: 21, y: 0), controlPoint1: .init(x: 6, y: 5), controlPoint2: .init(x: 11, y: 0))
    path.line(to: .init(x: w - 21, y: 0))
    path.curve(
      to: .init(x: w - 6, y: 15), controlPoint1: .init(x: w - 11, y: 0),
      controlPoint2: .init(x: w - 6, y: 5))
    path.line(to: .init(x: w - 6, y: h - 6))
    path.curve(
      to: .init(x: w, y: h), controlPoint1: .init(x: w - 6, y: h - 2),
      controlPoint2: .init(x: w - 4, y: h))
    path.close()
    NSColor.black.setFill()
    path.fill()
    for i in 0...1 {
      let text = NSMutableAttributedString()
      func add(_ s: String, _ size: CGFloat, _ c: NSColor, _ weight: NSFont.Weight) {
        let font = NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
        text.append(NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: c]))
      }
      if i == 0 {
        add(subject, subject.count > 7 ? 11.5 : 13, tint, .semibold)
      } else if value.contains(":") {
        add(String(value.dropLast(3)), 14, .white, .semibold)
        add(String(value.suffix(3)), 14, NSColor(white: 0.68, alpha: 1), .medium)
      } else {
        add(value, 12, .white, .medium)
      }
      let center = (i == 0 ? wing / 2 + 4 : w - wing / 2 - 4)
      text.draw(
        at: .init(
          x: (center - text.size().width / 2).rounded(), y: (mid - text.size().height / 2).rounded()
        ))
    }
  }
}
let palette = [0x68DEFF, 0xFFC078, 0xB19BFF, 0x71E5B8].map { value in
  NSColor(
    srgbRed: CGFloat(value >> 16) / 255, green: CGFloat((value >> 8) & 255) / 255,
    blue: CGFloat(value & 255) / 255, alpha: 1)
}
final class Artwork: NSView {
  override func draw(_ dirtyRect: NSRect) {
    let shape = NSBezierPath(roundedRect: bounds, xRadius: 22, yRadius: 22)
    shape.addClip()
    NSColor(srgbRed: 0.065, green: 0.072, blue: 0.096, alpha: 0.98).setFill()
    bounds.fill()
    NSColor(white: 1, alpha: 0.11).setFill()
    NSRect(x: 18, y: 45, width: 484, height: 0.5).fill()
    for j in 0..<4 {
      let y = 202 - j * 46
      palette[j].withAlphaComponent(0.13).setFill()
      NSBezierPath(roundedRect: NSRect(x: 18, y: y, width: 26, height: 26), xRadius: 8, yRadius: 8)
        .fill()
    }
    NSColor(white: 1, alpha: 0.12).setStroke()
    let edge = NSBezierPath(
      roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 21.5, yRadius: 21.5)
    edge.lineWidth = 0.7
    edge.stroke()
  }
}

/// The horizontal scale represents elapsed time. Labels count only study blocks.
final class Waterfall: NSView {
  var segments: [(CGFloat, CGFloat, String)] = []
  var ticks: [(CGFloat, String)] = []
  func update(_ now: Date, _ starts: [Date], _ plan: Plan) {
    let span = max(1, starts.last!.timeIntervalSince(now))
    func x(_ date: Date) -> CGFloat {
      max(0, min(bounds.width, bounds.width * date.timeIntervalSince(now) / span))
    }
    segments.removeAll()
    ticks = [(0, "Now")]
    for j in starts.indices {
      let begin = j == 0 ? now : max(now, starts[j - 1].addingTimeInterval(7200))
      let end = starts[j]
      let hours = plan.budget(begin, end).0 / 3600
      let text = hours >= 1 ? String(Int(hours)) + "h" : String(Int(hours * 60)) + "m"
      segments.append((x(begin), x(end), text))
      if end > now {
        let stamp = String(df.string(from: end).dropFirst(5).prefix(5)).replacingOccurrences(
          of: "-", with: "/")
        ticks.append((x(end), stamp))
      }
    }
    needsDisplay = true
  }
  override func draw(_ dirtyRect: NSRect) {
    var previous: CGFloat = -50
    for (x, title) in ticks {
      NSColor(white: 1, alpha: 0.11).setFill()
      NSRect(x: x.rounded(), y: 0, width: 0.6, height: 179).fill()
      let label = NSAttributedString(
        string: title,
        attributes: [
          .font: NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .medium),
          .foregroundColor: NSColor(white: 0.65, alpha: 1),
        ])
      let start = max(0, min(x - label.size().width / 2, bounds.width - label.size().width))
      if start >= previous + 4 {
        label.draw(at: NSPoint(x: start, y: 188))
        previous = start + label.size().width
      }
    }
    for (j, (x1, x2, title)) in segments.enumerated() where x2 > x1 {
      let y = 155 - j * 46
      let w = max(2, x2 - x1)
      let box = NSRect(x: min(x1, bounds.width - w), y: CGFloat(y), width: w, height: 20)
      palette[j].setFill()
      NSBezierPath(roundedRect: box, xRadius: min(6, w / 2), yRadius: 6).fill()
      let text = NSAttributedString(
        string: title,
        attributes: [
          .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .semibold),
          .foregroundColor: NSColor(white: 0.09, alpha: 1),
        ])
      if w >= text.size().width + 4 {
        text.draw(
          at: NSPoint(
            x: (box.midX - text.size().width / 2).rounded(), y: box.midY - text.size().height / 2))
      }
    }
  }
}
final class SpotlightClock: NSView {
  var title = "", digits = ""
  var tint: NSColor = .white
  override func draw(_ dirtyRect: NSRect) {
    let shape = NSBezierPath(
      roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 19, yRadius: 19)
    NSColor(srgbRed: 0.055, green: 0.065, blue: 0.09, alpha: 0.95).setFill()
    shape.fill()
    tint.withAlphaComponent(0.36).setStroke()
    shape.stroke()
    let text = NSAttributedString(
      string: title,
      attributes: [.font: NSFont.systemFont(ofSize: 12, weight: .semibold), .foregroundColor: tint])
    text.draw(at: NSPoint(x: (bounds.width - text.size().width) / 2, y: 54))
    let size: CGFloat = digits.count > 9 ? 29 : 35
    let value = NSAttributedString(
      string: digits,
      attributes: [
        .font: NSFont.monospacedDigitSystemFont(ofSize: size, weight: .medium),
        .foregroundColor: NSColor.white,
      ])
    value.draw(at: NSPoint(x: (bounds.width - value.size().width) / 2, y: 9))
  }
  static func shouldHide(_ pt: NSPoint, _ frame: NSRect, _ hidden: Bool) -> Bool {
    let margin: CGFloat = hidden ? 50 : 28
    return frame.insetBy(dx: -margin, dy: -margin).contains(pt)
  }
}

final class Countdown: NSObject, NSApplicationDelegate {
  var bar: NSPanel!
  let island = Island(frame: NSRect(x: 0, y: 0, width: 292, height: 29))
  var win: NSPanel!
  var item: NSStatusItem!
  var timer: Timer?
  let spotlight = SpotlightClock(frame: NSRect(x: 0, y: 0, width: 208, height: 82))
  var overlay: NSPanel!
  let waterfall = Waterfall(frame: NSRect(x: 132, y: 50, width: 255, height: 210))
  var evading = false
  func installClock() {
    overlay = EdgePanel(
      contentRect: spotlight.bounds, styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered, defer: false)
    overlay.isOpaque = false
    overlay.backgroundColor = .clear
    overlay.hidesOnDeactivate = false
    overlay.ignoresMouseEvents = true
    overlay.level = .floating
    overlay.collectionBehavior = [
      .canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle,
    ]
    overlay.hasShadow = false
    overlay.contentView = spotlight
  }
  @objc func toggleClock() {
    defaults.set(!defaults.bool(forKey: "hideClock"), forKey: "hideClock")
    syncClock()
  }
  func syncClock() {
    if bar.isVisible && !defaults.bool(forKey: "hideClock") {
      evading = SpotlightClock.shouldHide(NSEvent.mouseLocation, overlay.frame, false)
      overlay.alphaValue = evading ? 0 : 1
      overlay.orderFrontRegardless()
    } else {
      overlay.orderOut(nil)
    }
  }
  func avoidPointer() {
    guard overlay.isVisible else { return }
    let hide = SpotlightClock.shouldHide(NSEvent.mouseLocation, overlay.frame, evading)
    if hide != evading {
      evading = hide
      NSAnimationContext.runAnimationGroup { ctx in
        ctx.duration = hide ? 0.07 : 0.2
        overlay.animator().alphaValue = hide ? 0 : 1
      }
    }
  }
  var follow: Timer?
  var hoverStart: TimeInterval?
  var peek = false
  var away = false
  var docked = true

  @objc func placement() {
    defaults.set(!defaults.bool(forKey: "below"), forKey: "below")
    home()
  }
  func avoidMenu() {
    guard bar.isVisible, docked else { return }
    let pt = NSEvent.mouseLocation
    let overCenter =
      abs(pt.x - bar.frame.midX) < island.gap / 2 && pt.y >= bar.frame.minY - 2
      && pt.y <= bar.frame.maxY
    if overCenter && !win.isVisible {
      let now = ProcessInfo.processInfo.systemUptime
      if let start = hoverStart {
        if now - start > 0.32 {
          peek = true
          win.orderFrontRegardless()
        }
      } else {
        hoverStart = now
      }
    } else {
      hoverStart = nil
    }
    if peek && !overCenter && !win.frame.insetBy(dx: -8, dy: -10).contains(pt) {
      peek = false
      win.orderOut(nil)
    }
    let shouldFade =
      bar.frame.insetBy(dx: -24, dy: -3).contains(pt)
      && abs(pt.x - bar.frame.midX) > island.gap / 2 - 2
    if away != shouldFade {
      away = shouldFade
      NSAnimationContext.runAnimationGroup { ctx in
        ctx.duration = away ? 0.09 : 0.18
        bar.animator().alphaValue = away ? 0 : 1
      }
    }
  }
  func label(_ s: String, _ x: Int, _ y: Int, _ w: Int, _ sz: CGFloat, _ weight: NSFont.Weight)
    -> NSTextField
  {
    let l = NSTextField(labelWithString: s)
    l.frame = NSRect(x: x, y: y, width: w, height: 22)
    l.lineBreakMode = .byTruncatingTail
    l.font = NSFont.systemFont(ofSize: sz, weight: weight)
    l.textColor = .labelColor
    win.contentView!.addSubview(l)
    return l
  }
  func button(_ s: String, _ action: Selector, _ x: Int, _ y: Int, _ w: Int) {
    let b = NSButton(title: s, target: self, action: action)
    b.isBordered = false
    b.font = .systemFont(ofSize: 12, weight: .medium)
    b.contentTintColor = .secondaryLabelColor
    b.frame = NSRect(x: x, y: y, width: w, height: 25)
    win.contentView!.addSubview(b)
  }
  func applicationDidFinishLaunching(_ n: Notification) {
    item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    item.button?.image = NSImage(
      systemSymbolName: "hourglass", accessibilityDescription: "Exam Countdown")
    defaults.register(defaults: ["hideClock": true])
    let menu = NSMenu()
    for (title, act) in [
      ("Show / Hide Countdown", #selector(toggle)), ("Switch Placement", #selector(placement)),
      ("Show / Hide Floating Clock", #selector(toggleClock)),
      ("Study Schedule…", #selector(editPlan)), ("Edit Exams…", #selector(edit)),
      ("Exam Details", #selector(details)), ("Quit Countdown", #selector(quit)),
    ] {
      let m = menu.addItem(withTitle: title, action: act, keyEquivalent: "")
      m.target = self
    }
    item.menu = menu
    bar = EdgePanel(
      contentRect: island.bounds, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
      defer: false)
    bar.isOpaque = false
    bar.backgroundColor = .clear
    bar.hidesOnDeactivate = false
    bar.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
    bar.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    bar.hasShadow = false
    bar.isReleasedWhenClosed = false
    bar.contentView = island
    island.menu = menu.copy() as? NSMenu
    island.tap = { [weak self] in self?.details() }
    bar.title = "Exams"
    installClock()
    follow = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
      self?.avoidPointer()
      self?.avoidMenu()
    }
    follow?.tolerance = 0.008
    win = NSPanel(
      contentRect: NSRect(x: 0, y: 0, width: 520, height: 268),
      styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    win.isOpaque = false
    win.backgroundColor = .clear
    win.isMovableByWindowBackground = true
    win.hidesOnDeactivate = false
    win.level = .statusBar
    win.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    win.hasShadow = true
    win.isReleasedWhenClosed = false
    let bg = NSVisualEffectView(frame: win.contentView!.bounds)
    bg.appearance = NSAppearance(named: .darkAqua)
    bg.material = .hudWindow
    bg.state = .active
    bg.blendingMode = .behindWindow
    bg.wantsLayer = true
    bg.layer?.cornerRadius = 21
    bg.layer?.masksToBounds = true
    win.contentView = bg
    makeCard(bg)
    home()
    refresh()
    bar.orderFrontRegardless()
    syncClock()
    NotificationCenter.default.addObserver(
      self, selector: #selector(home), name: NSApplication.didChangeScreenParametersNotification,
      object: nil)
    let tick = Timer(
      fire: Date(timeIntervalSince1970: floor(Date().timeIntervalSince1970) + 1.01), interval: 1,
      repeats: true
    ) { [weak self] _ in self?.refresh() }
    timer = tick
    RunLoop.main.add(tick, forMode: .common)
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(refresh), name: NSWorkspace.didWakeNotification, object: nil)
  }
  @objc func home() {
    guard let screen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.main
    else { return }
    overlay.setFrameTopLeftPoint(
      NSPoint(x: screen.visibleFrame.maxX - 226, y: screen.visibleFrame.maxY - 22))
    docked = screen.safeAreaInsets.top > 0 && !defaults.bool(forKey: "below")
    let x = screen.frame.midX
    let y = screen.frame.maxY - max(screen.safeAreaInsets.top, NSStatusBar.system.thickness)
    let gap = (screen.auxiliaryTopRightArea?.minX ?? x) - (screen.auxiliaryTopLeftArea?.maxX ?? x)
    island.gap = docked ? max(156, gap) : 0
    let size = NSSize(width: 184 + island.gap, height: docked ? screen.safeAreaInsets.top + 1 : 28)
    let top = docked ? screen.frame.maxY : y
    bar.setFrame(
      NSRect(x: x - size.width / 2, y: top - size.height, width: size.width, height: size.height),
      display: true)
    island.frame = NSRect(origin: .zero, size: size)
    bar.ignoresMouseEvents = docked
    away = false
    bar.alphaValue = 1
    avoidMenu()
    win.setFrameTopLeftPoint(NSPoint(x: x - 260, y: top - size.height - 5))
  }
  @objc func details() {
    peek = false
    if win.isVisible {
      win.orderOut(nil)
    } else {
      home()
      bar.orderFrontRegardless()
      syncClock()
      win.orderFrontRegardless()
    }
  }
  @objc func toggle() {
    if bar.isVisible {
      bar.orderOut(nil)
      syncClock()
      win.orderOut(nil)
    } else {
      home()
      bar.orderFrontRegardless()
      syncClock()
    }
  }
  @objc func quit() { NSApp.terminate(nil) }
  var plan = Plan(defaults.stringArray(forKey: "libraryPlan") ?? basePlan) ?? Plan(basePlan)!
  let art = Artwork(frame: NSRect(x: 0, y: 0, width: 520, height: 268))
  var rows = [[NSTextField]]()
  var today: NSTextField!
  let calendar: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = beijingZone
    return c
  }()
  let dateFormat: DateFormatter = {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.timeZone = beijingZone
    f.dateFormat = "MMM d · EEE"
    return f
  }()
  func urgency(_ seconds: Double) -> NSColor {
    if seconds <= 86400 { return NSColor(srgbRed: 1, green: 0.39, blue: 0.39, alpha: 1) }
    if seconds <= 172800 { return palette[1] }
    return palette[0]
  }
  func studyToday(_ now: Date, _ starts: [Date]) -> Double {
    let midnight = calendar.startOfDay(for: now).addingTimeInterval(86400)
    var available = plan.budget(now, midnight).0
    for start in starts {
      let end = min(midnight, start.addingTimeInterval(7200))
      if start < midnight && end > now { available -= plan.budget(max(start, now), end).0 }
    }
    return max(0, available)
  }

  func makeCard(_ bg: NSView) {
    bg.addSubview(art)
    let footer = label("Study time left today", 18, 9, 212, 12, .medium)
    footer.textColor = NSColor(white: 0.76, alpha: 1)
    today = label("", 388, 10, 113, 14, .semibold)
    today.alignment = .right
    today.font = .monospacedDigitSystemFont(ofSize: 14, weight: .semibold)
    today.textColor = .white
    bg.addSubview(waterfall)
    let key = label("Study hours", 18, 235, 108, 12, .semibold)
    key.textColor = NSColor(white: 0.7, alpha: 1)
    let heading = label("Until exam", 402, 235, 99, 12, .semibold)
    heading.alignment = .right
    heading.textColor = NSColor(white: 0.64, alpha: 1)
    for j in exams.indices {
      let y = 202 - j * 46
      let symbol = ["water.waves", "gearshape.fill", "triangle", "atom"][j]
      let icon = NSImageView(frame: NSRect(x: 22, y: y + 4, width: 18, height: 18))
      icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
      icon.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 13, weight: .medium)
      icon.contentTintColor = palette[j]
      bg.addSubview(icon)
      let row = [
        label(exams[j].short, 54, y - 1, 76, 12.5, .medium),
        label("", 393, y + 7, 108, 14, .semibold),
        label("", 393, y - 11, 108, 11, .medium),
      ]
      row[2].alignment = .right
      row[1].alignment = .right
      row[1].font = .monospacedDigitSystemFont(ofSize: 14, weight: .semibold)
      for field in row {
        field.toolTip =
          dateFormat.string(from: exams[j].start) + "  "
          + String(df.string(from: exams[j].start).suffix(5)) + "  ·  Room " + exams[j].room
      }
      rows.append(row)
    }
  }
  @objc func refresh() {
    render(Date())
  }
  func render(_ now: Date) {
    let starts = exams.map { $0.start }
    waterfall.update(now, starts, plan)
    today.stringValue = clock(studyToday(now, starts))
    let i = current(now, starts)
    let real = starts[i].timeIntervalSince(now)
    let (budget, _, _) = plan.budget(now, starts[i])
    let done = real <= -7200
    let progress = real <= 0 && !done
    let color: NSColor = done ? .systemGreen : urgency(real)
    island.tint = color
    island.subject = done ? "Exams" : exams[i].short
    island.value = done ? "Done" : (progress ? "In exam" : clock(budget))
    spotlight.title = done ? "Exams" : island.subject + "   ·   Until exam"
    spotlight.digits = real > 0 ? clock(real) : island.value
    spotlight.tint = color
    spotlight.needsDisplay = true
    island.needsDisplay = true
    for j in exams.indices {
      rows[j][0].stringValue = exams[j].short
      let left = starts[j].timeIntervalSince(now)
      rows[j][1].stringValue = left > 0 ? clock(left) : (left > -7200 ? "In exam" : "Done")
      let d = calendar.dateComponents(
        [.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: starts[j])
      ).day!
      rows[j][2].stringValue = left <= 0 ? "" : (d == 0 ? "D-Day" : "D-" + String(d))
      for (k, cell) in rows[j].enumerated() {
        let hint =
          exams[j].name + " · " + dateFormat.string(from: exams[j].start) + "  "
          + String(df.string(from: exams[j].start).suffix(5)) + "  ·  Room " + exams[j].room
        if cell.toolTip != hint { cell.toolTip = hint }
        if left <= -7200 {
          cell.textColor = NSColor(white: 0.45, alpha: 1)
        } else if k == 1 {
          cell.textColor = urgency(left)
        } else if k == 0 {
          cell.textColor = NSColor(white: j == i ? 1 : 0.88, alpha: 1)
        } else {
          cell.textColor = NSColor(white: 0.62, alpha: 1)
        }
      }
    }
    item?.button?.toolTip =
      exams[i].name + " · " + dateFormat.string(from: exams[i].start) + " "
      + String(df.string(from: exams[i].start).suffix(5)) + " · " + exams[i].room
  }
  @objc func editPlan() {
    peek = false
    NSApp.activate(ignoringOtherApps: true)
    let a = NSAlert()
    a.messageText = "Daily study schedule"
    a.informativeText =
      "Beijing time. Only these blocks count toward study time. Leave unused rows blank."
    let box = NSView(frame: NSRect(x: 0, y: 0, width: 306, height: 182))
    let entries = defaults.stringArray(forKey: "libraryPlan") ?? basePlan
    var fields = [NSTextField]()
    for i in 0..<5 {
      let y = 150 - i * 36
      let l = NSTextField(labelWithString: "Block " + String(i + 1))
      l.frame = NSRect(x: 0, y: y + 1, width: 80, height: 22)
      box.addSubview(l)
      let f = NSTextField(string: i < entries.count ? entries[i] : "")
      f.placeholderString = "HH:mm-HH:mm"
      f.frame = NSRect(x: 84, y: y, width: 210, height: 26)
      fields.append(f)
      box.addSubview(f)
    }
    a.accessoryView = box
    a.addButton(withTitle: "Save")
    a.addButton(withTitle: "Cancel")
    a.addButton(withTitle: "Restore Defaults")
    a.window.initialFirstResponder = fields[0]
    a.window.level = .popUpMenu
    while true {
      let response = a.runModal()
      if response == .alertThirdButtonReturn {
        for i in fields.indices { fields[i].stringValue = i < basePlan.count ? basePlan[i] : "" }
        continue
      }
      guard response == .alertFirstButtonReturn else { return }
      let entries = fields.map {
        $0.stringValue.replacingOccurrences(of: " ", with: "").replacingOccurrences(
          of: "：", with: ":"
        ).replacingOccurrences(of: "–", with: "-")
      }.filter { !$0.isEmpty }
      if let valid = Plan(entries) {
        plan = valid
        defaults.set(entries, forKey: "libraryPlan")
        refresh()
        return
      }
      a.informativeText =
        "Enter at least one block in chronological order, e.g. 08:00-12:00. Blocks cannot overlap."
    }
  }

  @objc func edit() {
    peek = false
    NSApp.activate(ignoringOtherApps: true)
    let alert = NSAlert()
    alert.messageText = "Edit Exams"
    alert.informativeText =
      "Enter four exams in order. Each lasts two hours. All times are Beijing time (UTC+8)."
    let box = NSView(frame: NSRect(x: 0, y: 0, width: 564, height: 174))
    let widths = [170, 92, 166, 108]
    let titles = ["Course", "Short title", "YYYY-MM-DD HH:mm", "Room"]
    var fields = [[NSTextField]]()
    for i in exams.indices {
      var row = [NSTextField]()
      var x = 0
      for j in widths.indices {
        if i == 0 {
          let label = NSTextField(labelWithString: titles[j])
          label.font = .systemFont(ofSize: 12, weight: .medium)
          label.frame = NSRect(x: x, y: 148, width: widths[j], height: 22)
          box.addSubview(label)
        }
        let field = NSTextField(string: exams[i].fields[j])
        field.frame = NSRect(x: x, y: 112 - i * 36, width: widths[j], height: 26)
        box.addSubview(field)
        row.append(field)
        x += widths[j] + 8
      }
      fields.append(row)
    }
    alert.accessoryView = box
    alert.addButton(withTitle: "Save")
    alert.addButton(withTitle: "Cancel")
    alert.window.initialFirstResponder = fields[0][0]
    alert.window.level = .popUpMenu
    while alert.runModal() == .alertFirstButtonReturn {
      let rows = fields.map {
        $0.map { $0.stringValue.trimmingCharacters(in: .whitespacesAndNewlines) }
      }
      if let newExams = Exam.parse(rows) {
        defaults.set(rows, forKey: "exams")
        exams = newExams
        refresh()
        return
      }
      alert.informativeText =
        "Check dates (YYYY-MM-DD HH:mm), names and short titles (1–8 characters). Starts must be at least two hours apart."
    }
  }
}
let app = NSApplication.shared
let delegate = Countdown()
app.setActivationPolicy(.accessory)
app.delegate = delegate
app.run()
