import AppKit
import ScreenCaptureKit

// Keep the card on net hours. Only the floating clock switches during breaks.
func floatingTime(_ budget: (Double, Bool, Date?), untilExam: Double) -> String {
  let (available, studying, _) = budget
  return clock(studying ? available : untilExam)
}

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

/// Interruptible critically damped spring, carrying velocity through reversals.
struct IslandSpring {
  var value = 0.0
  var velocity = 0.0
  var target = 0.0
  var settled: Bool { value == target && velocity == 0 }
  mutating func advance(_ dt: Double, speed: Double, reduce: Bool = false) {
    if settled { return }
    let d = value - target
    let v = velocity + speed * d
    let decay = exp(-speed * dt)
    value = target + (d + v * dt) * decay
    velocity = (velocity - speed * v * dt) * decay
    if reduce || (abs(value - target) < 0.001 && abs(velocity) < 0.04) {
      value = target
      velocity = 0
    }
  }
}
struct NotchGeometry {
  static func trigger(_ point: CGPoint, _ notch: CGRect) -> Bool {
    // Only the physical notch, never the resting clock or the adjacent menus.
    point.x >= notch.minX && point.x <= notch.maxX && point.y >= notch.minY + 5
      && point.y <= notch.maxY + 1
  }
  static func lift(_ height: CGFloat, _ progress: Double) -> CGFloat {
    height * min(1, max(0, progress))
  }
}

/// Keep the notch edge fixed while the sheet unfolds. Each subject is one unit.
struct SheetReveal {
  let progress: CGFloat
  init(_ remaining: Double) {
    progress = 1 - sqrt(max(0, min(1, remaining)))
  }
  func ease(_ raw: CGFloat) -> CGFloat {
    let x = min(1, max(0, raw))
    return x * x * (3 - 2 * x)
  }
  func visibility(_ index: Int) -> CGFloat {
    let delay: [CGFloat] = [0.24, 0.31, 0.41, 0.51, 0.61, 0.78]
    return ease((progress - delay[index]) / 0.20)
  }
  func rect(_ bounds: CGRect) -> CGRect {
    let width = 148 + (bounds.width - 148) * ease(progress / 0.26)
    let height = bounds.height * ease(progress / 0.85)
    return CGRect(x: bounds.midX - width / 2, y: bounds.maxY - height, width: width, height: height)
  }
}

struct HoverIntent {
  var entered: TimeInterval?
  var exited: TimeInterval?
  var anchor = CGPoint.zero
  var expanded = false
  mutating func update(
    at t: TimeInterval, point p: CGPoint, trigger: Bool, inside: Bool, dragging: Bool
  ) -> Bool {
    if expanded {
      if inside || trigger {
        exited = nil
      } else if let exit = exited {
        if t - exit >= 0.25 { self = HoverIntent() }
      } else {
        exited = t
      }
    } else if !trigger || dragging {
      entered = nil
    } else if entered == nil || hypot(p.x - anchor.x, p.y - anchor.y) > 7 {
      anchor = p
      entered = t
    } else if t - (entered ?? t) >= 0.15 {
      expanded = true
    }
    return expanded
  }
}

let palette = [0x68DEFF, 0xFFC078, 0xB19BFF, 0x71E5B8].map { value in
  NSColor(
    srgbRed: CGFloat(value >> 16) / 255, green: CGFloat((value >> 8) & 255) / 255,
    blue: CGFloat(value & 255) / 255, alpha: 1)
}
final class Artwork: NSView {
  // Map revision windows to a soft background, leaving text and layout untouched.
  var reveal = SheetReveal(0) {
    didSet { if oldValue.progress != reveal.progress { needsDisplay = true } }
  }
  private var bands = [CGRect]()
  func update(_ now: Date, _ starts: [Date]) {
    let span = max(1, starts.last!.timeIntervalSince(now))
    func x(_ time: Date) -> CGFloat {
      12 + (bounds.width - 24) * max(0, min(1, time.timeIntervalSince(now) / span))
    }
    let next = starts.indices.map { j -> CGRect in
      let a = j == 0 ? now : starts[j - 1].addingTimeInterval(7200)
      let b = starts[j]
      return CGRect(
        x: x(a).rounded(), y: CGFloat(215 - j * 46) - 17, width: max(0, (x(b) - x(a)).rounded()),
        height: 34)
    }
    if bands != next {
      bands = next
      needsDisplay = true
    }
  }
  private func paintBand(_ rect: CGRect, _ tint: NSColor) {
    guard rect.width > 0 else { return }
    let ctx = NSGraphicsContext.current!.cgContext
    ctx.saveGState()
    ctx.translateBy(x: rect.midX, y: rect.midY)
    ctx.scaleBy(x: rect.width * 0.66 + 39, y: rect.height * 1.17)
    let colors = [0.068, 0.041, 0.016, 0.0].map { tint.withAlphaComponent($0).cgColor }
    let gradient = CGGradient(
      colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray,
      locations: [0, 0.38, 0.7, 1])!
    ctx.drawRadialGradient(
      gradient, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 1, options: [])
    ctx.restoreGState()
  }
  override func draw(_ dirtyRect: NSRect) {
    let shape = NSBezierPath(roundedRect: bounds, xRadius: 22, yRadius: 22)
    shape.addClip()
    NSColor(srgbRed: 0.065, green: 0.072, blue: 0.096, alpha: 0.92).setFill()
    bounds.fill()
    for (j, band) in bands.enumerated() { paintBand(band, palette[j]) }
    NSColor(white: 1, alpha: 0.11 * reveal.visibility(5)).setFill()
    NSRect(x: 18, y: 45, width: 332, height: 0.5).fill()
    for j in 0..<4 {
      let y = 202 - j * 46 + Int(round(8 * (1 - reveal.visibility(j + 1))))
      palette[j].withAlphaComponent(0.13 * reveal.visibility(j + 1)).setFill()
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

/// A custom fixed-width face. Outlines use a 30 by 46 grid with clipped corners.
final class SpotlightClock: NSView {
  var style = (defaults.object(forKey: "dialStyleV3") as? Int ?? 1) {
    didSet { needsDisplay = true }
  }
  var lightBackground = false { didSet { if oldValue != lightBackground { needsDisplay = true } } }
  var previous = ""
  var start = 0.0
  var animation: Timer?
  var digits = "00:00:00" {
    didSet {
      guard digits != oldValue else { return }
      previous = oldValue
      needsDisplay = true
      animation?.invalidate()
      start = 0
      guard style < 2, window?.isVisible == true, oldValue.count == digits.count,
        !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
      else { return }
      start = ProcessInfo.processInfo.systemUptime
      let timer = Timer(timeInterval: 1 / 60, repeats: true) { [weak self] timer in
        guard let self = self else {
          timer.invalidate()
          return
        }
        self.needsDisplay = true
        if ProcessInfo.processInfo.systemUptime - self.start >= 0.28 {
          timer.invalidate()
          self.start = 0
        }
      }
      animation = timer
      RunLoop.main.add(timer, forMode: .common)
    }
  }
  static func light(_ brightness: Double, wasLight: Bool) -> Bool {
    brightness > (wasLight ? 0.46 : 0.58)
  }
  static func rgb(_ value: Int) -> NSColor {
    NSColor(
      srgbRed: CGFloat(value >> 16) / 255, green: CGFloat((value >> 8) & 255) / 255,
      blue: CGFloat(value & 255) / 255, alpha: 1)
  }
  func glyph(_ char: Character) -> NSBezierPath {
    let path = NSBezierPath()
    path.windingRule = .evenOdd
    func polygon(_ points: [Int]) {
      for n in stride(from: 0, to: points.count, by: 2) {
        let point = NSPoint(x: points[n], y: 46 - points[n + 1])
        if n == 0 { path.move(to: point) } else { path.line(to: point) }
      }
      path.close()
    }
    func outer() { polygon([4, 0, 26, 0, 30, 4, 30, 42, 26, 46, 4, 46, 0, 42, 0, 4]) }
    func hole(_ y: Int, _ bottom: Int) {
      polygon([
        8, y, 22, y, 23, y + 1, 23, bottom - 1, 22, bottom, 8, bottom, 7, bottom - 1, 7, y + 1,
      ])
    }
    switch char {
    case "0":
      outer()
      hole(6, 40)
    case "1":
      polygon([5, 7, 14, 0, 20, 0, 20, 40, 28, 40, 28, 46, 3, 46, 3, 40, 13, 40, 13, 9, 5, 14])
    case "2":
      polygon([
        0, 4, 4, 0, 26, 0, 30, 4, 30, 22, 26, 26, 7, 26, 7, 40, 30, 40, 30, 46, 0, 46, 0, 24, 4, 20,
        23, 20, 23, 6, 7, 6, 7, 12, 0, 12,
      ])
    case "3":
      polygon([
        0, 4, 4, 0, 26, 0, 30, 4, 30, 19, 26, 23, 30, 27, 30, 42, 26, 46, 4, 46, 0, 42, 0, 34, 7,
        34, 7, 40, 23, 40, 23, 26, 9, 26, 9, 20, 23, 20, 23, 6, 7, 6, 7, 12, 0, 12,
      ])
    case "4":
      polygon([
        0, 0, 7, 0, 7, 26, 20, 26, 20, 0, 27, 0, 27, 26, 30, 26, 30, 32, 27, 32, 27, 46, 20, 46, 20,
        32, 0, 32,
      ])
    case "5":
      polygon([
        0, 0, 30, 0, 30, 6, 7, 6, 7, 20, 26, 20, 30, 24, 30, 42, 26, 46, 4, 46, 0, 42, 0, 34, 7, 34,
        7, 40, 23, 40, 23, 26, 0, 26,
      ])
    case "6":
      polygon([
        4, 0, 26, 0, 30, 4, 30, 11, 23, 11, 23, 6, 7, 6, 7, 20, 26, 20, 30, 24, 30, 42, 26, 46, 4,
        46, 0, 42, 0, 4,
      ])
      hole(26, 40)
    case "7": polygon([0, 0, 30, 0, 30, 6, 15, 46, 7, 46, 23, 6, 7, 6, 7, 12, 0, 12])
    case "8":
      outer()
      hole(6, 20)
      hole(26, 40)
    case "9":
      polygon([
        4, 0, 26, 0, 30, 4, 30, 42, 26, 46, 4, 46, 0, 42, 0, 35, 7, 35, 7, 40, 23, 40, 23, 26, 4,
        26, 0, 22, 0, 4,
      ])
      hole(6, 20)
    default: break
    }
    return path
  }
  var retreat: CGFloat = 0 { didSet { if oldValue != retreat { needsDisplay = true } } }
  var blackout: CGFloat = 0 { didSet { if oldValue != blackout { needsDisplay = true } } }
  override func draw(_ dirtyRect: NSRect) {
    NSColor.clear.setFill()
    bounds.fill(using: .copy)
    guard retreat < 1 else { return }
    let ctx = NSGraphicsContext.current!.cgContext
    ctx.saveGState()
    ctx.clip(to: bounds)
    ctx.translateBy(x: 0, y: NotchGeometry.lift(bounds.height, retreat))
    drawFace()
    ctx.restoreGState()
  }
  func ink(_ color: NSColor) -> NSColor {
    color.blended(withFraction: min(1, max(0, blackout)), of: .black) ?? color
  }
  private func drawFace() {
    let red = style == 1 || style == 3
    let light = lightBackground
    let metal = ink(Self.rgb(light ? (red ? 0xA72921 : 0x774021) : (red ? 0xFF6855 : 0xEDB982)))
    let paper = ink(Self.rgb(light ? (red ? 0xFCE9E2 : 0xF6ECD9) : (red ? 0x231B1C : 0x231F1C)))
    let chars = Array(digits)
    let old = Array(previous)
    let count = chars.count - 2
    let scale = min(1, (bounds.width - 12) / CGFloat(count * 42 + 24))
    let ctx = NSGraphicsContext.current!.cgContext
    ctx.saveGState()
    ctx.translateBy(x: bounds.midX - CGFloat(count * 42 + 24) * scale / 2, y: bounds.midY)
    ctx.scaleBy(x: scale, y: scale)
    let phase = start == 0 ? 1 : min(1, (ProcessInfo.processInfo.systemUptime - start) / 0.28)
    var x: CGFloat = 0
    for (index, char) in chars.enumerated() {
      if char == ":" {
        metal.setFill()
        for y in [-10, 6] {
          NSBezierPath(
            roundedRect: NSRect(x: x + 4, y: CGFloat(y), width: 4, height: 4), xRadius: 0.8,
            yRadius: 0.8
          ).fill()
        }
        x += 12
        continue
      }
      ctx.saveGState()
      ctx.translateBy(x: x + 6, y: 0)
      let rect = NSRect(x: -4.5, y: -31, width: 39, height: 62)
      if style < 2 {
        let tile = NSBezierPath(roundedRect: rect, xRadius: 4, yRadius: 4)
        ctx.saveGState()
        ctx.setShadow(
          offset: CGSize(width: 0, height: -1), blur: 3,
          color: NSColor.black.withAlphaComponent(0.35).cgColor)
        paper.setFill()
        tile.fill()
        ctx.restoreGState()
        NSColor.white.withAlphaComponent(light ? 0.25 : 0.08).setStroke()
        tile.lineWidth = 0.6
        tile.stroke()
      }
      func half(_ digit: Character, _ upper: Bool, _ factor: CGFloat = 1) {
        if factor < 0.02 { return }
        ctx.saveGState()
        ctx.scaleBy(x: 1, y: factor)
        let halfRect = NSRect(x: -4.5, y: upper ? 0 : -31, width: 39, height: 31)
        ctx.clip(to: halfRect)
        if style < 2 {
          let tile = NSBezierPath(roundedRect: rect, xRadius: 4, yRadius: 4)
          paper.setFill()
          tile.fill()
          NSColor.white.withAlphaComponent(upper ? 0.052 : 0.008).setFill()
          tile.fill()
        }
        ctx.translateBy(x: 0, y: -23)
        let path = glyph(digit)
        if style >= 2 {
          NSColor(white: light ? 1 : 0, alpha: 0.65).setStroke()
          path.lineWidth = 1.4
          path.stroke()
        }
        metal.setFill()
        path.fill()
        if factor < 1 {
          NSColor.black.withAlphaComponent(0.38 * (1 - factor)).setFill()
          NSRect(x: -4, y: -8, width: 38, height: 62).fill()
        }
        ctx.restoreGState()
      }
      if phase < 1 && old.count == chars.count && old[index] != char && style < 2 {
        half(char, true)
        half(old[index], false)
        let f = CGFloat(cos(phase * Double.pi))
        if f > 0 { half(old[index], true, f) } else { half(char, false, -f) }
      } else {
        half(char, true)
        half(char, false)
      }
      if style < 2 {
        NSColor.black.withAlphaComponent(light ? 0.42 : 0.85).setFill()
        NSRect(x: -4.5, y: -0.6, width: 39, height: 1.2).fill()
      }
      ctx.restoreGState()
      x += 42
    }
    ctx.restoreGState()
  }
  static func shouldHide(_ pt: NSPoint, _ frame: NSRect, _ hidden: Bool) -> Bool {
    let margin: CGFloat = hidden ? 30 : 15
    return frame.insetBy(dx: -margin, dy: -margin).contains(pt)
  }
}

final class Countdown: NSObject, NSApplicationDelegate {
  var win: NSPanel!
  var item: NSStatusItem!
  var timer: Timer?
  let spotlight = SpotlightClock(frame: NSRect(x: 0, y: 0, width: 196, height: 50))
  var overlay: NSPanel!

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
    let host = NSView(frame: spotlight.bounds)
    host.wantsLayer = true
    host.layer?.masksToBounds = true
    spotlight.wantsLayer = true
    host.addSubview(spotlight)
    overlay.contentView = host
  }
  var sampler: Timer?
  var reading = false
  var captureFilter: SCContentFilter?
  var captureID: CGDirectDisplayID?
  @MainActor @objc func enableAdaptation() {
    if !CGPreflightScreenCaptureAccess() { _ = CGRequestScreenCaptureAccess() }
    defaults.set(true, forKey: "automaticInk")
    sampleBackdrop()
  }
  @MainActor func sampleBackdrop() {
    guard defaults.bool(forKey: "automaticInk"), CGPreflightScreenCaptureAccess(),
      !reading, overlay.isVisible, !evading, clockMotion.settled,
      let display = overlay.screen,
      let id = display.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")]
        as? CGDirectDisplayID
    else { return }
    reading = true
    let frame = overlay.frame
    let origin = CGPoint(x: frame.minX - display.frame.minX, y: display.frame.maxY - frame.maxY)
    Task { @MainActor in
      defer { reading = false }
      do {
        if captureFilter == nil || id != captureID {
          let content = try await SCShareableContent.excludingDesktopWindows(
            false, onScreenWindowsOnly: true)
          guard let screen = content.displays.first(where: { $0.displayID == id }),
            let own = content.applications.first(where: {
              $0.processID == ProcessInfo.processInfo.processIdentifier
            })
          else { return }
          captureFilter = SCContentFilter(
            display: screen, excludingApplications: [own], exceptingWindows: [])
          captureID = id
        }
        guard let filter = captureFilter else { return }
        let config = SCStreamConfiguration()
        config.sourceRect = CGRect(origin: origin, size: frame.size)
        config.width = 32
        config.height = 10
        config.showsCursor = false
        let image = try await SCScreenshotManager.captureImage(
          contentFilter: filter, configuration: config)
        guard
          let context = CGContext(
            data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        guard let bytes = context.data?.assumingMemoryBound(to: UInt8.self) else { return }
        let brightness =
          (Double(bytes[0]) * 0.2126 + Double(bytes[1]) * 0.7152 + Double(bytes[2]) * 0.0722) / 255
        if defaults.bool(forKey: "automaticInk") {
          if !defaults.bool(forKey: "contrastSampleVerified") {
            defaults.set(true, forKey: "contrastSampleVerified")
          }
          spotlight.lightBackground = SpotlightClock.light(
            brightness, wasLight: spotlight.lightBackground)
        }
      } catch { captureFilter = nil }
    }
  }
  @objc func chooseDisplay(_ sender: NSMenuItem) {
    if sender.tag < 4 {
      spotlight.style = sender.tag
      defaults.set(sender.tag, forKey: "dialStyleV3")
    } else {
      defaults.set(false, forKey: "automaticInk")
      spotlight.lightBackground = sender.tag == 5
      defaults.set(spotlight.lightBackground, forKey: "paleDial")
    }
  }
  @objc func chooseSize(_ sender: NSMenuItem) {
    defaults.set(sender.tag, forKey: "dialSize")
    sender.menu?.items.forEach { $0.state = $0.tag == sender.tag ? .on : .off }
    home()
  }
  @objc func chooseCorner(_ sender: NSMenuItem) {
    defaults.set(sender.tag, forKey: "dialPosition")
    sender.menu?.items.forEach { $0.state = $0.tag == sender.tag ? .on : .off }
    home()
  }
  func addStyles(_ menu: NSMenu) {
    for (key, title, choices, action) in [
      ("dialSize", "Clock Size", ["Small", "Medium", "Large"], #selector(chooseSize(_:))),
      (
        "dialPosition", "Clock Position", ["Top Center", "Top Right", "Bottom Right"],
        #selector(chooseCorner(_:))
      ),
    ] {
      let sub = NSMenu(title: title)
      menu.addItem(withTitle: title, action: nil, keyEquivalent: "").submenu = sub
      for (k, name) in choices.enumerated() {
        let opt = sub.addItem(withTitle: name, action: action, keyEquivalent: "")
        opt.target = self
        opt.tag = k
        opt.state = defaults.integer(forKey: key) == k ? .on : .off
      }
    }
    for (index, titles) in [
      ["Antique Bronze", "Vermilion", "Bronze · No tiles", "Vermilion · No tiles"],
      ["For dark backgrounds", "For light backgrounds"],
    ].enumerated() {
      let name = index == 0 ? "Clock Style" : "Clock Contrast"
      let sub = NSMenu(title: name)
      menu.addItem(withTitle: name, action: nil, keyEquivalent: "").submenu = sub
      if index == 1 {
        sub.addItem(
          withTitle: "Auto · Screen Access…", action: #selector(enableAdaptation), keyEquivalent: ""
        ).target = self
      }
      for (k, title) in titles.enumerated() {
        let opt = sub.addItem(
          withTitle: title, action: #selector(chooseDisplay(_:)), keyEquivalent: "")
        opt.target = self
        opt.tag = index * 4 + k
      }
    }
  }
  @objc func toggleClock() {
    defaults.set(!defaults.bool(forKey: "hideClock"), forKey: "hideClock")
    syncClock()
  }
  var notch = NSRect.zero
  var hover = HoverIntent()
  var follow: Timer?
  var pinned = false

  var clockMotion = IslandSpring(value: 1, target: 1)
  var dimMotion = IslandSpring()
  var cardMotion = IslandSpring(value: 1, target: 1)
  var lastFrame = 0.0
  var animationTimer: Timer?
  func syncClock() {
    if !defaults.bool(forKey: "hideClock") {
      if !overlay.isVisible {
        clockMotion = IslandSpring(value: 1, target: 1)
        spotlight.retreat = 1
        evading = true
      }
      overlay.orderFrontRegardless()
    } else {
      overlay.orderOut(nil)
    }
    observePointer()
  }
  func observePointer() {
    updatePointer(
      NSEvent.mouseLocation, at: ProcessInfo.processInfo.systemUptime,
      dragging: NSEvent.pressedMouseButtons != 0)
  }
  func updatePointer(_ p: CGPoint, at t: Double, dragging: Bool) {
    let trigger = NotchGeometry.trigger(p, notch)
    let opened = hover.update(
      at: t, point: p, trigger: trigger, inside: win.frame.insetBy(dx: -10, dy: -12).contains(p),
      dragging: dragging)
    let show = pinned || opened
    let retract = show || trigger || SpotlightClock.shouldHide(p, overlay.frame, evading)
    guard
      retract != evading || cardMotion.target != (show ? 0 : 1)
        || clockMotion.target != (retract ? 1 : 0)
    else { return }
    evading = retract
    clockMotion.target = retract ? 1 : 0
    dimMotion.target = clockMotion.target
    cardMotion.target = show ? 0 : 1
    if show && !win.isVisible {
      win.alphaValue = 0
      win.ignoresMouseEvents = true
      win.orderFrontRegardless()
    }
    if animationTimer == nil {
      lastFrame = ProcessInfo.processInfo.systemUptime
      let timer = Timer(timeInterval: 1 / 60, repeats: true) { [weak self] timer in
        guard let self = self else {
          timer.invalidate()
          return
        }
        self.stepMotion()
      }
      animationTimer = timer
      RunLoop.main.add(timer, forMode: .common)
    }
    stepMotion()
  }
  func stepMotion() {
    let now = ProcessInfo.processInfo.systemUptime
    let dt = min(0.1, now - lastFrame)
    lastFrame = now
    advanceMotion(dt, reduced: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
  }
  func advanceMotion(_ dt: Double, reduced: Bool) {
    dimMotion.advance(dt, speed: evading ? 50 : 38, reduce: reduced)
    if reduced || (evading && dimMotion.value > 0.58) || (!evading && cardMotion.value > 0.985) {
      clockMotion.advance(dt, speed: evading ? 26 : 19, reduce: reduced)
    }
    if reduced || cardMotion.target == 1 || clockMotion.value > 0.96 {
      cardMotion.advance(dt, speed: cardMotion.target == 0 ? 19 : 24, reduce: reduced)
    }
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    let clock = clockMotion.value
    let card = min(1, cardMotion.value / 0.985)
    let centered = defaults.integer(forKey: "dialPosition") == 0
    spotlight.retreat = centered ? clock : 0
    spotlight.blackout = centered ? dimMotion.value : 0
    overlay.alphaValue = centered ? (clock >= 1 ? 0 : 1) : 1 - clock
    revealCard(SheetReveal(card))
    win.alphaValue = card >= 1 ? 0 : 1
    win.ignoresMouseEvents = card > 0.15 || cardMotion.target == 1
    CATransaction.commit()
    if cardMotion.target == 1 && card == 1 && win.isVisible { win.orderOut(nil) }
    if clockMotion.settled && dimMotion.settled && cardMotion.settled {
      animationTimer?.invalidate()
      animationTimer = nil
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
    (win.contentView!.subviews.first as? NSVisualEffectView ?? win.contentView!).addSubview(l)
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
    defaults.register(defaults: ["hideClock": false, "dialSize": 1])
    let menu = NSMenu()
    for (title, act) in [

      ("Show / Hide Floating Clock", #selector(toggleClock)),
      ("Study Schedule…", #selector(editPlan)), ("Edit Exams…", #selector(edit)),
      ("Exam Details", #selector(details)), ("Quit Countdown", #selector(quit)),
    ] {
      let m = menu.addItem(withTitle: title, action: act, keyEquivalent: "")
      m.target = self
    }
    addStyles(menu)
    item.menu = menu
    if CommandLine.arguments.contains("--check-auto") {
      defaults.set(false, forKey: "contrastSampleVerified")
    }
    installClock()
    spotlight.lightBackground = defaults.bool(forKey: "paleDial")
    if defaults.bool(forKey: "automaticInk") && !CGPreflightScreenCaptureAccess() {
      spotlight.lightBackground =
        NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) != .darkAqua
    }
    if CommandLine.arguments.contains("--request-auto") {
      defaults.set(false, forKey: "contrastSampleVerified")
      DispatchQueue.main.async { [weak self] in self?.enableAdaptation() }
    }
    sampler = Timer.scheduledTimer(withTimeInterval: 0.65, repeats: true) { [weak self] _ in
      Task { @MainActor in self?.sampleBackdrop() }
    }
    follow = Timer.scheduledTimer(withTimeInterval: 1.0 / 40, repeats: true) { [weak self] _ in
      self?.observePointer()
    }
    follow?.tolerance = 0.004
    win = EdgePanel(
      contentRect: NSRect(x: 0, y: 0, width: 368, height: 268),
      styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    win.isOpaque = false
    win.backgroundColor = .clear
    win.isMovableByWindowBackground = false
    win.hidesOnDeactivate = false
    win.level = .statusBar
    win.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    win.hasShadow = false
    win.isReleasedWhenClosed = false
    let bg = NSVisualEffectView(frame: win.contentView!.bounds)
    bg.appearance = NSAppearance(named: .darkAqua)
    bg.material = .hudWindow
    bg.state = .active
    bg.blendingMode = .withinWindow
    bg.wantsLayer = true
    bg.layer?.cornerRadius = 21
    bg.layer?.masksToBounds = true
    let container = NSView(frame: bg.bounds)
    container.wantsLayer = true
    container.layer?.masksToBounds = true
    container.addSubview(bg)
    win.contentView = container
    makeCard(bg)
    home()
    refresh()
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
    captureFilter = nil
    let gap =
      (screen.auxiliaryTopRightArea?.minX ?? screen.frame.midX)
      - (screen.auxiliaryTopLeftArea?.maxX ?? screen.frame.midX)
    let h = max(screen.safeAreaInsets.top, NSStatusBar.system.thickness)
    let width = gap > 0 ? gap : 130
    notch = NSRect(
      x: screen.frame.midX - width / 2, y: screen.frame.maxY - h - 5, width: width, height: h + 5)
    let clockSize = [
      NSSize(width: 156, height: 42), NSSize(width: 196, height: 50),
      NSSize(width: 252, height: 66),
    ][defaults.integer(forKey: "dialSize")]
    let position = defaults.integer(forKey: "dialPosition")
    let left =
      position == 0
      ? notch.midX - clockSize.width / 2 : screen.visibleFrame.maxX - clockSize.width - 14
    let base = position == 2 ? screen.visibleFrame.minY + 14 : notch.minY - clockSize.height + 5
    overlay.setFrame(
      NSRect(origin: NSPoint(x: left.rounded(), y: base.rounded()), size: clockSize), display: true)
    spotlight.frame = NSRect(origin: .zero, size: clockSize)
    spotlight.needsDisplay = true
    win.setFrameTopLeftPoint(NSPoint(x: notch.midX - 184, y: notch.minY + 5))
    hover = HoverIntent()
    observePointer()
  }
  @objc func details() {
    pinned = !(pinned || hover.expanded)
    hover = HoverIntent()
    observePointer()
  }
  @objc func quit() { NSApp.terminate(nil) }
  var plan = Plan(defaults.stringArray(forKey: "libraryPlan") ?? basePlan) ?? Plan(basePlan)!
  let art = Artwork(frame: NSRect(x: 0, y: 0, width: 368, height: 268))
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

  private var groups = [[(NSView, CGFloat)]]()
  private let curtain = CAShapeLayer()
  private func registerGroup(_ views: [NSView]) {
    groups.append(views.map { ($0, $0.frame.minY) })
  }
  func revealCard(_ reveal: SheetReveal) {
    guard let host = win.contentView else { return }
    let rect = reveal.rect(host.bounds)
    let radius = min(21, rect.height / 2)
    art.reveal = reveal
    curtain.frame = host.bounds
    curtain.path = CGPath(
      roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
    host.layer?.mask = reveal.progress >= 1 ? nil : curtain
    for (index, group) in groups.enumerated() {
      let amount = reveal.visibility(index)
      for (view, y) in group {
        view.alphaValue = amount
        view.setFrameOrigin(NSPoint(x: view.frame.minX, y: y + round(8 * (1 - amount))))
      }
    }
  }
  func makeCard(_ bg: NSView) {
    bg.addSubview(art)
    let footer = label("Study time left today", 18, 9, 212, 12, .medium)
    footer.textColor = NSColor(white: 0.76, alpha: 1)
    today = label("", 236, 10, 113, 14, .semibold)
    today.alignment = .right
    today.font = .monospacedDigitSystemFont(ofSize: 14, weight: .semibold)
    today.textColor = .white
    let heading = label("Net study time", 18, 235, 220, 12, .semibold)
    heading.textColor = NSColor(white: 0.64, alpha: 1)
    registerGroup([heading])
    for j in exams.indices {
      let y = 202 - j * 46
      let symbol = ["water.waves", "gearshape.fill", "triangle", "atom"][j]
      let icon = NSImageView(frame: NSRect(x: 22, y: y + 4, width: 18, height: 18))
      icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
      icon.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 13, weight: .medium)
      icon.contentTintColor = palette[j]
      bg.addSubview(icon)
      let row = [
        label(exams[j].name, 54, y + 7, 186, 12.5, .medium),
        label("", 241, y + 7, 108, 14, .semibold),
        label("", 54, y - 11, 186, 11, .regular),
        label("", 241, y - 11, 108, 11, .medium),
      ]
      row[3].alignment = .right
      row[1].alignment = .right
      row[1].font = .monospacedDigitSystemFont(ofSize: 14, weight: .semibold)
      for field in row {
        field.toolTip =
          dateFormat.string(from: exams[j].start) + "  "
          + String(df.string(from: exams[j].start).suffix(5)) + "  ·  Room " + exams[j].room
      }
      rows.append(row)
      registerGroup([icon] + row)
    }
    registerGroup([footer, today])
  }
  @objc func refresh() {
    render(Date())
  }
  func render(_ now: Date) {
    let starts = exams.map { $0.start }
    art.update(now, starts)
    today.stringValue = clock(studyToday(now, starts))
    let i = current(now, starts)
    let net = starts.indices.map { j in
      let begin = j == 0 ? now : max(now, starts[j - 1].addingTimeInterval(7200))
      return plan.budget(begin, starts[j])
    }
    spotlight.digits = floatingTime(net[i], untilExam: starts[i].timeIntervalSince(now))
    for j in exams.indices {
      rows[j][0].stringValue = exams[j].name
      let left = starts[j].timeIntervalSince(now)
      rows[j][1].stringValue = left > 0 ? clock(net[j].0) : (left > -7200 ? "In exam" : "Done")
      let d = calendar.dateComponents(
        [.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: starts[j])
      ).day!
      rows[j][2].stringValue =
        dateFormat.string(from: starts[j]) + " · " + String(df.string(from: starts[j]).suffix(5))
      rows[j][3].stringValue = left <= 0 ? "" : (d == 0 ? "D-Day" : "D-" + String(d))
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
    hover = HoverIntent()
    pinned = false
    observePointer()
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
    hover = HoverIntent()
    pinned = false
    observePointer()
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
