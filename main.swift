import class SwiftUI.NSHostingView
import StudyCore
import DisplayMini
import ShotMini
import OatsMini
import Foundation

let beijingZone = TimeZone(identifier: "Asia/Shanghai")!
let df: DateFormatter = {
  let f = DateFormatter()
  f.locale = Locale(identifier: "en_US_POSIX")
  f.timeZone = beijingZone
  f.dateFormat = "yyyy-MM-dd HH:mm"
  f.isLenient = false
  return f
}()
let basePlan = ["11:00-13:00", "14:00-19:00", "20:00-22:00"]
struct Plan {
  let slots: [Int32]
  init?(_ lines: [String]) {
    var result = [Range<Int>]()
    func parse(_ part: Substring) -> Int? {
      let pair = part.split(separator: ":", omittingEmptySubsequences: false)
      guard pair.count == 2, pair[1].count == 2, part.allSatisfy({ $0.isNumber || $0 == ":" }),
        let h = Int(pair[0]), let m = Int(pair[1]), (0...24).contains(h), (0...59).contains(m),
        h < 24 || m == 0
      else { return nil }
      return h * 3600 + m * 60
    }
    for line in lines where !line.isEmpty {
      let pair = line.split(separator: "-", omittingEmptySubsequences: false)
      guard pair.count == 2, let start = parse(pair[0]), let end = parse(pair[1]), start < end,
        start >= (result.last?.upperBound ?? 0)
      else { return nil }
      result.append(start..<end)
    }
    guard !result.isEmpty else { return nil }
    slots = result.flatMap { [Int32($0.lowerBound), Int32($0.upperBound)] }
  }
  func budget(_ now: Date, _ exam: Date) -> (Double, Bool, Date?) {
    guard exam > now else { return (0, false, nil) }
    let day = studyCalendar.startOfDay(for: now)
    let end = exam.timeIntervalSinceReferenceDate
    var total = 0.0, resume = end
    let active = slots.withUnsafeBufferPointer { buffer in
      study_budget(now.timeIntervalSinceReferenceDate, end, day.timeIntervalSinceReferenceDate,
                   buffer.baseAddress!, buffer.count, &total, &resume)
    }
    return (total, active != 0, resume < end ? Date(timeIntervalSinceReferenceDate: resume) : nil)
  }
}
let studyCalendar: Calendar = {
  var calendar = Calendar(identifier: .gregorian)
  calendar.timeZone = beijingZone
  return calendar
}()
func current(_ now: Date, _ starts: [Date]) -> Int {
  current_exam(now.timeIntervalSinceReferenceDate,starts.map(\.timeIntervalSinceReferenceDate),starts.count)
}


struct Exam {
  let name: String
  let short: String
  let start: Date
  let room: String
  var fields: [String] { [name, short, df.string(from: start), room] }
  static func parse(_ rows: [[String]]) -> [Exam]? {
    guard rows.count == 4 else { return nil }
    var exams = [Exam]()
    for row in rows {
      guard row.count == 4, !row[0].isEmpty, (1...8).contains(row[1].count),
        let date = df.date(from: row[2]), df.string(from: date) == row[2],
        (2000...2100).contains(Int(row[2].prefix(4)) ?? 0)
      else { return nil }
      if let last = exams.last, date.timeIntervalSince(last.start) < 7200 { return nil }
      exams.append(Exam(name: row[0], short: row[1], start: date, room: row[3]))
    }
    return exams
  }
  static func sample(_ today: Date) -> [Exam] {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = beijingZone
    let midnight = calendar.startOfDay(for: today)
    let examples = [
      ("Ocean Science", "Ocean", 1, 10), ("Robotics", "Robots", 2, 14), ("Geometry", "Math", 5, 9),
      ("Quantum Physics", "Physics", 9, 16),
    ]
    return examples.enumerated().map { index, item in
      Exam(
        name: item.0, short: item.1,
        start: midnight.addingTimeInterval(Double(item.2 * 86400 + item.3 * 3600)),
        room: "Hall " + String(index + 1))
    }
  }
}

import Foundation


import Foundation


import Foundation


import Foundation


import Foundation

func testPlan() {
  func d(_ s: String) -> Date { df.date(from: "2030-07-" + s)! }
  let p = Plan(basePlan)!
  let exams = [d("27 19:00"), d("31 09:00")]
  assert(p.budget(d("22 18:30"), exams[0]).0 == 45 * 3600 + 1800)
  assert(p.budget(d("27 12:00"), exams[0]).0 == 6 * 3600)
  assert(p.budget(d("27 13:59"), exams[0]).1 == false)
  assert(p.budget(d("27 14:00"), exams[0]).1)
  assert(p.budget(d("27 18:00"), exams[0]).0 == 3600)
  assert(current(d("27 20:59"), exams) == 0 && current(d("27 21:00"), exams) == 1)
  assert(p.budget(d("27 21:00"), exams[1]).0 == 28 * 3600)
  assert(p.budget(d("31 08:59"), exams[1]).0 == 0)
  assert(Plan(["08:00-11:30", "11:00-12:00"]) == nil && Plan(["18:00-24:01"]) == nil)
  assert(Plan(["08:00-09:00"])!.budget(d("27 08:30"), d("27 08:45")).0 == 900)
  let all = exams + [df.date(from: "2030-08-06 15:00")!, df.date(from: "2030-08-11 09:00")!]
  assert(current(d("31 10:59"), all) == 1 && current(d("31 11:00"), all) == 2)
  assert(current(df.date(from: "2030-08-06 17:00")!, all) == 3)
  assert(p.budget(d("31 11:00"), all[2]).0 == 57 * 3600)
  assert(p.budget(df.date(from: "2030-08-06 17:00")!, all[3]).0 == 40 * 3600)
  for (time, hours, active) in [
    ("02:00", 9, false), ("10:00", 9, false), ("11:00", 9, true), ("13:00", 7, false),
    ("14:00", 7, true), ("19:00", 2, false), ("20:00", 2, true), ("22:00", 0, false),
  ] {
    let r = p.budget(d("23 " + time), d("24 00:00"))
    assert(r.0 == Double(hours * 3600) && r.1 == active)
  }
  assert(p.budget(d("23 13:30"), exams[0]).2 == d("23 14:00"))
  assert(p.budget(d("23 19:30"), exams[0]).2 == d("23 20:00"))
  assert(p.budget(d("23 22:00"), exams[0]).2 == d("24 11:00"))
  let day = d("23 00:00")
  let dEnd = d("24 00:00")
  var last = 9 * 3600
  for t in 0..<86400 {
    let got = p.budget(day.addingTimeInterval(Double(t)), dEnd)
    assert(Int(got.0) == last)
    if (39600..<46800).contains(t) || (50400..<68400).contains(t) || (72000..<79200).contains(t) {
      last -= 1
    }
  }
  print("86400 second checks passed")
  print("Four exam transitions and study plan tests passed")
}

func runChecks() {
  testSheet()
  checkFocusKeys()
  checkSpaceRecovery()
  testHover()
  let plan = Plan(basePlan)!
  let exam = df.date(from: "2030-05-11 11:00")!
  for (stamp, expected) in [
    ("12:59", "07:01:00"), ("13:00", "22:00:00"), ("14:00", "07:00:00"),
    ("19:00", "16:00:00"), ("20:00", "02:00:00"), ("22:00", "13:00:00"),
  ] {
    let now = df.date(from: "2030-05-10 " + stamp)!
    assert(floatingTime(plan.budget(now, exam), untilExam: exam.timeIntervalSince(now)) == expected)
  }
  print("Automatic study and break switching passed")
  let rows = Exam.sample(Date()).map { $0.fields }
  assert(Exam.parse(rows)?.count == 4)
  assert(Exam.parse(Array(rows.reversed())) == nil)
  assert(Exam.parse([]) == nil)
  testPlan()
  assert(RollingDigits.clock(90061) == "25:01:01")
  assert(RollingDigits.clock(60) == "00:01:00")
  assert(RollingDigits.clock(0) == "00:00:00")
  assert(RollingDigits.clock(59.9,.elapsed) == "00:59")
  assert(RollingDigits.clock(59.9,.compact) == "1:00")
  assert(RollingDigits.clock(3599.9,.elapsed) == "59:59")
  assert(RollingDigits.clock(3599.9,.compact) == "1:00:00")
  assert(RollingDigits.clock(3600,.elapsed) == "1:00:00")
  assert(RollingDigits.clock(0.1) == "00:00:01")
  assert(RollingDigits.clock(742413) == "206:13:33")
  assert(
    df.date(from: "2030-07-27 09:00")!.timeIntervalSince(df.date(from: "2030-07-26 09:00")!)
      == 86400)
  assert(
    df.date(from: "2030-07-31 09:00")!.timeIntervalSince(df.date(from: "2030-07-27 19:00")!) == 86
      * 3600)
  print("pass")
  exit(0)
}

func testHover() {
  let notch = CGRect(x: 562, y: 799, width: 156, height: 33)
  let clock = CGRect(x: 542, y: 754, width: 196, height: 50)
  assert(SpotlightClock.shouldHide(CGPoint(x: 640, y: 778), clock, false))
  assert(!NotchGeometry.trigger(CGPoint(x: 640, y: 778), notch))
  assert(!NotchGeometry.trigger(CGPoint(x: 640, y: 803), notch))
  assert(NotchGeometry.trigger(CGPoint(x: 640, y: 804), notch))
  assert(NotchGeometry.trigger(CGPoint(x: 640, y: 832), notch))
  assert(!NotchGeometry.trigger(CGPoint(x: 550, y: 820), notch))
  var motion = IslandSpring(target: 1)
  motion.advance(0.055, speed: 37)
  let midway = motion.value
  assert(midway > 0 && midway < 1)
  motion.target = 0
  assert(motion.value == midway)
  for _ in 0..<60 { motion.advance(1 / 60, speed: 24) }
  assert(motion.settled && motion.value == 0)
  motion.target = 1
  motion.advance(0, speed: 37, reduce: true)
  assert(motion.settled && motion.value == 1)
  var swipe = HoverIntent()
  assert(!swipe.update(at: 1, point: CGPoint(x: 640,y: 830), trigger: true, inside: false, dragging: false))
  assert(swipe.update(at: 1.08, point: CGPoint(x: 645,y: 790), trigger: false, inside: true, dragging: false))
  var h = HoverIntent()
  func move(
    _ t: Double, _ x: CGFloat, _ trigger: Bool, _ inside: Bool = false, _ drag: Bool = false
  ) -> Bool {
    h.update(at: t, point: CGPoint(x: x, y: 10), trigger: trigger, inside: inside, dragging: drag)
  }
  assert(!move(0, 0, true))
  assert(!move(0.2, 30, true))
  assert(!move(0.4, 60, true))
  assert(!move(0.5, 90, false))
  assert(!move(1, 1, true, false, true))
  assert(!move(1.5, 1, true, false, true))
  assert(!move(2, 1, true))
  assert(!move(2.1, 2, true))
  assert(move(2.4, 2, true))
  assert(move(2.55, 3, false))
  assert(move(2.7, 3, false, true))
  assert(move(3.5, 4, false, true))
  assert(move(3.9, 5, false))
  assert(move(4.1, 6, false))
  assert(!move(4.25, 8, false))
  print("Pointer pass, drag, dwell, card entry and delayed exit passed")
}

func testSheet() {
  let bounds = CGRect(x: 0, y: 0, width: 368, height: 292)
  var last: CGFloat = 0
  for n in 0...120 {
    let state = SheetReveal(1 - Double(n) / 120)
    let rect = state.rect(bounds)
    assert(abs(rect.midX - 184) < 0.001 && abs(rect.maxY - 292) < 0.001)
    assert(rect.height >= last)
    for (j, depth) in [33, 77, 123, 169, 215, 259].enumerated() where state.visibility(j) > 0 {
      assert(rect.height >= CGFloat(depth) && rect.minX < 10)
    }
    last = rect.height
    for j in 1..<6 { assert(state.visibility(j) <= state.visibility(j - 1)) }
  }
  assert(SheetReveal(0).visibility(5) == 1 && SheetReveal(1).visibility(0) == 0)
  print("Top anchor and sequential subject reveal passed")
}

import AppKit
import ScreenCaptureKit

// Keep the card on net hours. Only the floating clock switches during breaks.
func floatingTime(_ budget: (Double, Bool, Date?), untilExam: Double) -> String {
  let (available, studying, _) = budget
  return RollingDigits.clock(studying ? available : untilExam)
}

if CommandLine.arguments.contains("--test") { runChecks() }
let defaults = UserDefaults.standard
var exams: [Exam] = {
  if CommandLine.arguments.contains("--preview") {return Exam.sample(Date())}
  if let rows = defaults.array(forKey: "exams") as? [[String]], let saved = Exam.parse(rows) {
    return saved
  }
  let example = Exam.sample(Date())
  defaults.set(example.map { $0.fields }, forKey: "exams")
  return example
}()
final class EdgePanel: NSPanel {
  var acceptsKeyboard=true
  override var canBecomeKey: Bool { acceptsKeyboard }
  var escape: (() -> Void)?
  weak var clipKeys: Clips?
  override func sendEvent(_ event:NSEvent) {
    if event.type == .keyDown, let model=clipKeys {
      if (firstResponder as? NSTextView)?.hasMarkedText()==true {super.sendEvent(event);return}
      let flags=event.modifierFlags.intersection([.command,.control,.option,.shift])
      if flags.isEmpty && (event.keyCode==125 || event.keyCode==126) {
        model.navigate(event.keyCode==125 ? 1 : -1)
        return
      }
      if flags == [.command],let key=Int(event.charactersIgnoringModifiers ?? ""), (1...9).contains(key) {
        let rows=model.filtered
        if rows.indices.contains(key-1) {model.copy(rows[key-1])}
        return
      }
    }
    if event.type == .keyDown && event.keyCode == 53 { escape?(); return }
    super.sendEvent(event)
  }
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
    spring_step(&value,&velocity,target,dt,speed,reduce ? 1:0)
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
  private var state=Hover(enter:-1,exit:-1,x:0,y:0,expanded:0)
  var expanded:Bool {state.expanded != 0}
  mutating func update(at t:TimeInterval,point p:CGPoint,trigger:Bool,inside:Bool,dragging:Bool)->Bool {
    let flags:Int32 = (trigger ? 1:0) | (inside ? 2:0) | (dragging ? 4:0)
    return hover_step(&state,t,p.x,p.y,flags) != 0
  }
}

final class Artwork: NSView {
  var reveal = SheetReveal(0) {didSet { needsDisplay=true }}
  override func draw(_ rect:NSRect) {
    NSColor.separatorColor.withAlphaComponent(0.28 * reveal.visibility(5)).setFill()
    NSRect(x:18,y:46,width:332,height:0.5).fill()
    NSRect(x:18,y:246,width:332,height:0.5).fill()

  }
}

/// A custom fixed-width face. Outlines use a 30 by 46 grid with clipped corners.
final class SpotlightClock: NSView {
  private let digitsField=DigitField(companion:true)
  private var dial:NSView {digitsField.view}

  func installDigits() {
    addSubview(dial)
    positionDigits()
    syncDigits(animated:false)
  }
  private func positionDigits() {
    guard dial.superview != nil else {return}
    dial.frame=bounds.insetBy(dx:6,dy:0)
    dial.isHidden=style != 6 || retreat>=1
  }
  private func syncDigits(animated:Bool) {
    guard style==6 else {return}
    let size=(bounds.height*(bounds.height < 46 ? 0.48:0.52)).rounded()
    digitsField.update(digits,size:size,animated:animated && retreat==0)
  }
  override func setFrameSize(_ newSize:NSSize) {
    super.setFrameSize(newSize)
    positionDigits()
    syncDigits(animated:false)
  }
  var style = (defaults.object(forKey: "dialStyleV3") as? Int ?? 6) {
    didSet { positionDigits(); syncDigits(animated:false); needsDisplay = true }
  }
  var lightBackground = false { didSet { if oldValue != lightBackground { needsDisplay = true } } }
  var previous = ""
  var start = 0.0
  var animation: Timer?
  var digits = "00:00:00" {
    didSet {
      guard digits != oldValue else { return }
      if digits.hasSuffix(":59"),oldValue.hasSuffix(":00"),window?.isVisible==true,retreat==0 {
        FocusBuddy.shared.minuteChanged(digits)
      }
      previous = oldValue
      syncDigits(animated:true)
      if style==6 {return}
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
        if ProcessInfo.processInfo.systemUptime - self.start >= RollingDigits.duration {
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
  var retreat: CGFloat = 0 { didSet { if oldValue != retreat { positionDigits(); needsDisplay = true } } }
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
    if style==6 {return}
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
    let phase = start == 0 ? 1 : min(1, (ProcessInfo.processInfo.systemUptime - start) / RollingDigits.duration)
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

@MainActor final class Countdown: NSObject, NSApplicationDelegate {
  private let orbs = [Orb(0,"Finals","calendar"),Orb(1,"保持唤醒","cup.and.saucer"),Orb(2,"会议录音","waveform"),Orb(3,"剪贴板","doc.on.clipboard"),Orb(4,"Displays","display"),Orb(5,"Focus","lock")]
  private let surface=NSGlassEffectView()
  private let toolsGlass=NSGlassEffectView()
  private let clockGlass=NSGlassEffectView()
  private let rail=OrbRail()
  private var candidate:Int32 = -1
  private var since=0.0
  private var blocked:Int32 = -1
  private var hoverPreview=false
  private let plate=NSView()
  private let panelRadius:CGFloat=23
  private var clips:Clips?
  private var suppressUntilExit=false
  private var clickObserver:Any?
  private var examPage: NSView!
  private var mini: NSView?
  private let scroll = NSScrollView()
  private var page = 0
  private var ready = false
  private var pending = [URL]()
  private var preview: Bool { CommandLine.arguments.contains("--preview") }
  private func setupPages(_ container:NSView, _ bg:NSView) {
    examPage = bg
    plate.wantsLayer=true
    plate.layer?.cornerRadius=panelRadius
    plate.layer?.cornerCurve = .continuous
    plate.layer?.masksToBounds=true
    plate.isHidden=true
    container.addSubview(plate)
    toolsGlass.cornerRadius=23
    toolsGlass.style = .regular

    container.addSubview(toolsGlass)
    container.addSubview(rail)
    rail.onReady={ [weak self] ready in
      guard let self else{return}
      self.rail.isHidden = !ready
      for button in self.orbs {button.htmlReady=ready}
      self.repaint()
    }
    for ball in orbs {
      ball.chosen=ball.tag==page
      ball.target=self;ball.action=#selector(switchOrb(_:));container.addSubview(ball)
    }
    scroll.drawsBackground=false;scroll.hasVerticalScroller=true;scroll.scrollerStyle = .overlay
    plate.addSubview(scroll)
    (win as? EdgePanel)?.escape = { [weak self] in self?.collapse() }
    clickObserver=NSEvent.addGlobalMonitorForEvents(matching:[.leftMouseDown,.rightMouseDown]) { [weak self] _ in
      MainActor.assumeIsolated {
        guard let self, !self.preview, self.win.isVisible, !self.win.frame.contains(NSEvent.mouseLocation), self.clips?.previewPanel?.frame.contains(NSEvent.mouseLocation) != true else { return }
        self.collapse()
      }
    }
  }
  private func repaint() {
    rail.paint(page,candidate,orbs[1].active,orbs[2].active)
  }
  private func followTools(_ p:CGPoint, _ t:Double, _ dragging:Bool) {
    let hit:Int32 = !dragging && win.isVisible && cardMotion.target==0 && !win.ignoresMouseEvents
        ? orb_hit(p.x-win.frame.minX,win.frame.maxY-p.y,Int32(page)) : -1
    if hit != blocked {blocked = -1}
    let old=candidate
    let next=orb_dwell(&candidate,&since,hit,Int32(page),t)
    if old != candidate { repaint() }
    if next >= 0 && next != blocked {
      selectPage(Int(next),hovering:true)
    }
  }
  @objc private func switchOrb(_ sender:Orb) {
    blocked=Int32(sender.tag)
    let next=Int(panel_page(Int32(page),Int32(sender.tag)))
    if next != page {selectPage(next)}
  }
  private func collapse() {
    clips?.cancelPreview()
    pinned=false;hover=HoverIntent();suppressUntilExit=true
    // orderOut returns the nonactivating panel’s keyboard focus to the original window.
    if win.isKeyWindow { win.orderOut(nil) }
    if page==3 { win.makeFirstResponder(nil) }
    observePointer()
  }
  private func selectPage(_ index:Int,hovering:Bool=false) {
    clips?.cancelPreview()
    hoverPreview=hovering
    if page==3 && index != 3 {win.makeFirstResponder(nil)}
    if index==5 && win.isKeyWindow {
      win.orderOut(nil)
      win.orderFrontRegardless()
    }
    (win as? EdgePanel)?.acceptsKeyboard=index != 5
    page=index
    for ball in orbs { ball.chosen=ball.tag==index }
    repaint()
    examPage.isHidden=index != 0
    plate.isHidden=index==0
    if mini?.superview === plate {mini?.removeFromSuperview()}
    scroll.documentView=nil;mini=nil;clips=nil
    scroll.isHidden=index==3
    updatePlate()
    if index==1 { mini=ShotHost.shared.panel() }
    if index==2 { mini=OatsHost.shared.panel() }
    if index==5 { mini=FocusSession.shared.panel(preview:preview) }
    if index==4 {
      let host=DisplayHost.shared
      host.dismiss={ [weak self] in if self?.page==4 { self?.collapse() } }
      mini=host.panel()
    }
    if index==3 {
      let model=Clips(demo:preview)
      model.selected={ [weak self] in self?.collapse() }
      clips=model;mini=clipPanel(model)
    }
    (win as? EdgePanel)?.clipKeys=clips
    layoutPage(reset:true)
    if win.isVisible && cardMotion.target==0 {
      if !hovering && index != 5 {win.makeKey()}
      if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
        let fade=CABasicAnimation(keyPath:"opacity")
        fade.fromValue=0.35;fade.toValue=1;fade.duration=0.19
        fade.timingFunction=CAMediaTimingFunction(name:.easeOut)
        (index==0 ? examPage! : mini)?.layer?.add(fade,forKey:"switch")
      }
    }
    if index==0 { refresh() }
    if !hovering && index==3 && win.isVisible {
      DispatchQueue.main.async { [weak self] in
        guard let self, self.page == 3, let mini=self.mini else { return }
        self.win.makeKey()
        self.win.selectNextKeyView(mini)
      }
    }
  }
  private func updatePlate() {
    let dark=win.effectiveAppearance.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua
    let tint=dark ? NSColor(white:0.15,alpha:0.81) : NSColor(white:0.985,alpha:0.44)
    win.effectiveAppearance.performAsCurrentDrawingAppearance {
      plate.layer?.backgroundColor = page == 0 ? nil : tint.cgColor
    }
  }
  private var sheetHeight=IslandSpring(value:292,target:292)
  private func layoutPage(reset:Bool=false) {
    updatePlate()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    defer {CATransaction.commit()}
    let height=page==4 ? CGFloat(36+136*max(1,NSScreen.screens.count)) : (mini.map { max(160,ceil($0.fittingSize.height)) } ?? 292)
    let room=max(180, notch.minY - (win.screen?.visibleFrame.minY ?? 0) - 66)
    let body=page==0 ? 292 : min(room,height+14)
    let railHeight=CGFloat(orbs.count*48+12)
    // Reserve a stable viewport while the display provider enumerates screens.
    // Only the document changes size when rows expand.
    let cardHeight:CGFloat=page==0 ? body : body+10
    let animate=win.isVisible && cardMotion.target==0 && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    if !animate {
      sheetHeight=IslandSpring(value:cardHeight,target:cardHeight)
    } else if sheetHeight.target != cardHeight {
      sheetHeight.target=cardHeight
      let remaining=cardHeight-sheetHeight.value
      // Keep the current speed on retarget, bounded to avoid overshoot.
      sheetHeight.velocity=remaining==0 ? 0 : remaining*min(24,max(0,sheetHeight.velocity/remaining))
      ensureMotionTimer()
    }
    // Reserve the larger size once. Animate only the glass and clipping path.
    let viewport=sheetHeight.settled ? cardHeight : max(cardHeight,ceil(sheetHeight.value),win.frame.height)
    let h=max(railHeight-7,viewport)
    let frame=NSRect(x:notch.midX-184,y:notch.minY+5-h,width:424,height:h)
    if win.frame != frame {win.setFrame(frame,display:false)}

    toolsGlass.frame=NSRect(x:376,y:h-railHeight+7,width:46,height:railHeight-14)
    rail.frame=NSRect(x:372,y:h-railHeight,width:54,height:railHeight)
    for (i,ball) in orbs.enumerated(){ball.setFrameOrigin(NSPoint(x:377,y:h-52-CGFloat(i*48)))}
    examPage.frame=NSRect(x:0,y:h-292,width:368,height:292)
    plate.frame=NSRect(x:0,y:h-viewport,width:368,height:viewport)
    if page==3,let mini {
      if reset {plate.addSubview(mini)}
      mini.frame=NSRect(x:14,y:viewport-cardHeight+16,width:340,height:cardHeight-26)
    } else if let mini {
      scroll.hasVerticalScroller=height>cardHeight-24
      scroll.frame=NSRect(x:14,y:viewport-cardHeight+12,width:340,height:cardHeight-24)
      mini.frame=NSRect(x:0,y:0,width:340,height:height)
      if reset {scroll.documentView=mini;mini.scroll(.zero)}
    }
    revealCard(SheetReveal(min(1,cardMotion.value/0.985)))
  }
  @objc func showClips(){openPage(3)}
  func toggleClips(){ if page==3 && win.isVisible {collapse()} else {openPage(3);win.makeKey()} }
  private func openPage(_ index:Int) {
    pinned = true
    selectPage(index)
    observePointer()
  }
  @objc func showShot() { openPage(1) }
  @objc func showOats() { openPage(2) }
  private var focusItem:NSMenuItem?
  @objc func toggleFocus() {
    guard !preview else { return }
    let model=FocusSession.shared
    if model.locked {model.stop();return}
    model.toggle()
    if !model.locked {openPage(5)}
  }
  private func syncFocus(){
    let locked=FocusSession.shared.locked
    focusItem?.title=FocusSession.shared.menuTitle
    orbs[5].active=locked
    if locked && page==5 && pinned {collapse()}
    refresh()
  }
  @objc func showOpenDisplay() { openPage(4) }
  func applicationShouldTerminate(_ sender:NSApplication) -> NSApplication.TerminateReply {
    DisplayHost.shared.termination()
  }
  @objc func showLibrary() { OatsHost.shared.library() }
  @objc func authorizeOats() { OatsHost.shared.welcome() }
  @objc func allowAlerts() { OatsHost.shared.requestNotifications() }
  func applicationShouldHandleReopen(_ sender:NSApplication, hasVisibleWindows flag:Bool) -> Bool {
    openPage(0)
    return false
  }
  func application(_ application:NSApplication, open urls:[URL]) {
    if !ready { pending += urls; return }
    for url in urls {
      if url.scheme == "openoats" { OatsHost.shared.receive(url) }
      if url.scheme == "doubleshot" {
        if url.host == "panel" { showShot() } else { ShotHost.shared.receive(url) }
      }
    }
  }
  func applicationWillTerminate(_ n:Notification) {
    if ready && !preview {
      music.stop()
      FocusSession.shared.stop()
      OatsHost.shared.shutdown(); ShotHost.shared.shutdown()

    }
  }
  // Drive the real panel in preview mode without moving the system pointer.
  private var tourBackdrop:NSPanel?
  private func startTour() {
    guard preview, let screen=overlay.screen else {return}
    let dark=NSApp.effectiveAppearance.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua
    let rect=NSRect(x:notch.midX-340,y:notch.minY-475,width:680,height:480)
    let backdrop=NSPanel(contentRect:rect,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
    backdrop.ignoresMouseEvents=true
    backdrop.hasShadow=false
    backdrop.level=NSWindow.Level(rawValue:overlay.level.rawValue-1)
    let gradient=CAGradientLayer()
    gradient.frame=backdrop.contentView!.bounds
    gradient.startPoint=CGPoint(x:0,y:1)
    gradient.endPoint=CGPoint(x:1,y:0)
    gradient.colors=(dark ? [0x172434,0x354660,0x383143] : [0xc2d9ed,0xe6e9ef,0xf0dcd3]).map {
      NSColor(srgbRed:CGFloat($0>>16)/255,green:CGFloat(($0>>8)&255)/255,blue:CGFloat($0&255)/255,alpha:1).cgColor
    }
    backdrop.contentView!.wantsLayer=true
    backdrop.contentView!.layer=gradient
    backdrop.orderFrontRegardless()
    win.ignoresMouseEvents=true
    tourBackdrop=backdrop
    print("Tour",screen.frame,rect)
    fflush(stdout)
    FocusBuddy.shared.play(.read,2.7,priority:6)
    for (delay,index) in [(2.7,0),(5.5,1),(8.2,2),(10.9,3),(13.8,4),(16.4,5),(19.5,0)] {
      DispatchQueue.main.asyncAfter(deadline:.now()+delay) { [weak self] in
        guard let self else {return}
        if !self.pinned {self.pinned=true;self.observePointer()}
        else { self.selectPage(index,hovering:true) }
        if index==5 {FocusBuddy.shared.play(.music,3,priority:7)}
      }
    }
    DispatchQueue.main.asyncAfter(deadline:.now()+21.2) { [weak self] in
      self?.collapse()
      FocusBuddy.shared.play(.happy,3,priority:7)
    }
    DispatchQueue.main.asyncAfter(deadline:.now()+26) {NSApp.terminate(nil)}
  }
  private func startModules() {
    if !preview {
      ClipMonitor.shared.start { [weak self] in self?.toggleClips() }
      ShotHost.shared.start()
      OatsHost.shared.start()
      music.changed={ [weak self] in self?.updateAlbum() }
      music.start()
    }
    ready = true
    application(NSApp,open:pending)
    pending = []
    if preview && CommandLine.arguments.contains("--tour") {startTour()}
    if preview && CommandLine.arguments.contains("--hover-test") {
      openPage(0)
      DispatchQueue.main.asyncAfter(deadline:.now()+1.4) {
        precondition(!self.win.hasShadow && self.orbs.allSatisfy{$0.toolTip==nil} && self.orbs.count==6)
        self.win.ignoresMouseEvents=false
        @MainActor func point(_ i:Int)->CGPoint {
          CGPoint(x:self.win.frame.minX+399,y:self.win.frame.maxY-CGFloat(30+48*i))
        }
        for (n,i) in [1,2,3,4,5,0].enumerated() {
          let t=Double(n+1)
          let before=self.surface.frame.height,anchor=point(i)
          self.followTools(point(i),t,true)
          self.followTools(point(i),t+0.01,false)
          self.followTools(point(i),t+0.09,false)
          precondition(self.page != i)
          self.followTools(point(i),t+0.4,false)
          precondition(self.page == i)
          if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            precondition(abs(self.surface.frame.height-before)<1)
            let goal=self.sheetHeight.target
            for _ in 0..<36 {
              let distance=abs(self.surface.frame.height-goal)
              self.advanceMotion(1/60,reduced:false)
              precondition(abs(self.surface.frame.height-goal)<=distance+0.01)
              precondition(point(i)==anchor)
            }
            precondition(self.sheetHeight.settled && abs(self.surface.frame.height-goal)<1)
            print("Sheet",i,before,"->",goal)
          }
          if i==5 { precondition(!self.win.canBecomeKey && !self.win.isKeyWindow) }
        }
        FocusSession.shared.testExit()
        print("Hover transitions and drag guards passed, HTML ready:", self.orbs[0].htmlReady)
        fflush(stdout)
        NSApp.terminate(nil)
      }
    }
    if preview && CommandLine.arguments.contains("--focus") { openPage(5) }
    if preview && CommandLine.arguments.contains("--display") { showOpenDisplay() }
    if CommandLine.arguments.contains("--shot") { showShot() }
    if CommandLine.arguments.contains("--oats") { showOats() }
    if CommandLine.arguments.contains("--clips") { showClips() }
    if preview && CommandLine.arguments.contains("--test-popover") {
      showClips()
      Task { @MainActor in
        guard let model=self.clips else {exit(2)}
        try? await Task.sleep(nanoseconds:650_000_000)
        precondition(model.selection==1)
        model.navigate(1)
        model.hoverRow(model.rows[0])
        precondition(model.selection==2)
        model.navigate(-1)
        try? await Task.sleep(nanoseconds:500_000_000)
        precondition(model.previewPanel==nil)
        try? await Task.sleep(nanoseconds:1_400_000_000)
        precondition(model.previewPanel?.isVisible==true)
        model.navigate(1)
        model.navigate(1)
        try? await Task.sleep(nanoseconds:450_000_000)
        precondition(model.previewID==3 && model.previewPanel?.isVisible==true)
        if let panel=model.previewPanel,let screen=self.win.screen {
          precondition(!panel.frame.intersects(self.win.frame) && screen.visibleFrame.contains(panel.frame))
        }
        model.query="Mechanical"
        try? await Task.sleep(nanoseconds:200_000_000)
        precondition(model.previewPanel==nil && model.selection==4)
        self.selectPage(0)
        precondition(model.previewPanel==nil)
        print("Preview delay, fast switching, cancellation and dismissal passed")
        fflush(stdout)
        NSApp.terminate(nil)
      }
    }
  }

  var win: NSPanel!
  var item: NSStatusItem!
  var timer: Timer?
  let spotlight = SpotlightClock(frame: NSRect(x: 0, y: 0, width: 196, height: 50))
  var overlay: NSPanel!

  private let music=IslandMusic()
  private let wings=MusicWings()
  private func updateAlbum(){
    wings.show(music,notch:notch)
  }
  private let clockContent=NSView()
  private let buddyView=NSHostingView(rootView:ClawdCompanion())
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
    host.addSubview(clockContent)
    clockContent.addSubview(clockGlass)
    clockContent.addSubview(spotlight)
    buddyView.sizingOptions=[]
    clockContent.addSubview(buddyView)
    spotlight.installDigits()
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
    guard spotlight.style != 6, defaults.bool(forKey: "automaticInk"), CGPreflightScreenCaptureAccess(),
      !reading, overlay.isVisible, !evading, clockMotion.settled,
      let display = overlay.screen,
      let id = display.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")]
        as? CGDirectDisplayID
    else { return }
    reading = true
    let frame = overlay.convertToScreen(spotlight.frame)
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
    if sender.tag < 4 || sender.tag == 6 {
      spotlight.style = sender.tag
      home()
      sender.menu?.items.forEach { $0.state = $0.tag == sender.tag ? .on : .off }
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
      ("dialSize", "时钟大小", ["小", "中", "大"], #selector(chooseSize(_:))),
      (
        "dialPosition", "时钟位置", ["顶部居中", "右上角", "右下角"],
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
      let name = index == 0 ? "表盘样式" : "表盘对比度"
      let sub = NSMenu(title: name)
      menu.addItem(withTitle: name, action: nil, keyEquivalent: "").submenu = sub
      if index==0 {
        let simple=sub.addItem(withTitle:"系统圆体",action:#selector(chooseDisplay(_:)),keyEquivalent:"")
        simple.tag=6;simple.target=self;simple.state=spotlight.style==6 ? .on:.off
        sub.addItem(.separator())
      }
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
        if index==0 {opt.state=spotlight.style==k ? .on:.off}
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
    if tourBackdrop != nil {
      updatePointer(CGPoint(x:notch.minX-500,y:notch.minY-500),at:ProcessInfo.processInfo.systemUptime,dragging:false)
      return
    }
    updatePointer(
      NSEvent.mouseLocation, at: ProcessInfo.processInfo.systemUptime,
      dragging: NSEvent.pressedMouseButtons != 0)
  }
  func updatePointer(_ p: CGPoint, at t: Double, dragging: Bool) {
    if suppressUntilExit && !NotchGeometry.trigger(p,notch) && cardMotion.target==1 { suppressUntilExit=false }
    let trigger = !suppressUntilExit && NotchGeometry.trigger(p, notch)
    let opened = hover.update(
      at: t, point: p, trigger: trigger, inside: win.frame.insetBy(dx: -10, dy: -12).contains(p) || clips?.previewPanel?.frame.insetBy(dx:-10,dy:-10).contains(p)==true,
      dragging: dragging)
    if page==3 && win.firstResponder is NSTextView {hoverPreview=false}
    clips?.alignPreview()
    if !CommandLine.arguments.contains("--test-popover") && !CommandLine.arguments.contains("--hover-test") {followTools(p,t,dragging)}
    let show = pinned || opened || (page == 3 && !hoverPreview && win.isKeyWindow && cardMotion.target == 0 && !suppressUntilExit)
    if overlay.isVisible || (page==5 && win.isVisible) {
      let origin=overlay.frame.origin
      let center=CGPoint(x:origin.x+buddyView.frame.midX,y:origin.y+buddyView.frame.midY)
      FocusBuddy.shared.tick(t,mouse:p,center:center,reduced:NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    }
    let retract = show || trigger || SpotlightClock.shouldHide(p, overlay.frame, evading)
    guard
      (show && !win.isVisible) || retract != evading || cardMotion.target != (show ? 0 : 1)
        || clockMotion.target != (retract ? 1 : 0)
    else { return }
    if evading && !retract {FocusBuddy.shared.returnedToClock(page:cardMotion.target==0 || win.isVisible ? page:nil)}
    evading = retract
    clockMotion.target = retract ? 1 : 0
    dimMotion.target = clockMotion.target
    cardMotion.target = show ? 0 : 1
    if show && !win.isVisible {
      refresh()
      win.alphaValue = 0
      win.ignoresMouseEvents = true
      win.orderFrontRegardless()
    }
    ensureMotionTimer()
    stepMotion()
  }
  private func ensureMotionTimer() {
    if animationTimer == nil {
      lastFrame = ProcessInfo.processInfo.systemUptime
      let timer = Timer(timeInterval: 1 / 60, repeats: true) { [weak self] timer in
        guard let self = self else {
          timer.invalidate()
          return
        }
        MainActor.assumeIsolated { self.stepMotion() }
      }
      animationTimer = timer
      RunLoop.main.add(timer, forMode: .common)
    }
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
    clockContent.setFrameOrigin(NSPoint(x:0,y:centered && spotlight.style==6 ? NotchGeometry.lift(overlay.frame.height,clock):0))
    clockGlass.alphaValue = 1-clock
    buddyView.alphaValue = 1-clock
    overlay.alphaValue = centered ? (clock >= 1 ? 0 : 1) : 1 - clock
    if clock >= 1 && clockMotion.target == 1 {
      if overlay.isVisible { overlay.orderOut(nil) }
    } else if !overlay.isVisible && !defaults.bool(forKey: "hideClock") {
      overlay.orderFrontRegardless()
    }
    if !sheetHeight.settled {
      sheetHeight.advance(dt,speed:24,reduce:reduced)
      if abs(sheetHeight.value-sheetHeight.target)<0.25 || reduced {
        sheetHeight=IslandSpring(value:sheetHeight.target,target:sheetHeight.target)
        layoutPage()
      }
    }
    revealCard(SheetReveal(card))
    win.alphaValue = card >= 1 ? 0 : 1
    win.ignoresMouseEvents = tourBackdrop != nil || card > 0.03 || cardMotion.target == 1
    CATransaction.commit()
    if cardMotion.target == 1 && card == 1 && win.isVisible { win.orderOut(nil); if page != 0 { selectPage(0) } }
    if clockMotion.settled && dimMotion.settled && cardMotion.settled && sheetHeight.settled {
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
    examPage.addSubview(l)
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
    if preview && (CommandLine.arguments.contains("--focus-dark") || CommandLine.arguments.contains("--preview-dark")) {NSApp.appearance=NSAppearance(named:.darkAqua)}
    item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    item.button?.image = NSImage(
      systemSymbolName: "hourglass", accessibilityDescription: "Exam Countdown")
    defaults.register(defaults: ["hideClock": false, "dialSize": 1])
    let menu = NSMenu()
    for (title, act) in [

      ("显示或隐藏悬浮时钟", #selector(toggleClock)), ("显示器 · OpenDisplay…", #selector(showOpenDisplay)),
      (FocusSession.shared.menuTitle, #selector(toggleFocus)), ("学习时段…", #selector(editPlan)), ("编辑考试…", #selector(edit)),
      ("考试详情 / 收起", #selector(details)), ("保持唤醒", #selector(showShot)),
      ("会议录音", #selector(showOats)), ("剪贴板", #selector(showClips)), ("在 Typora 打开会议目录", #selector(showLibrary)),
      ("录音权限…", #selector(authorizeOats)), ("开启会议通知…", #selector(allowAlerts)), ("退出StudyNotch", #selector(quit)),
    ] {
      let m = menu.addItem(withTitle: title, action: act, keyEquivalent: "")
      m.target = self
      if act == #selector(toggleFocus) {
        focusItem=m
        FocusSession.shared.onChange={ [weak self] in self?.syncFocus() }
      }
      if act == #selector(showLibrary), !preview {
        menu.addItem(withTitle:"会议纪要与录音",action:nil,keyEquivalent:"").submenu=OatsHost.shared.meetingMenu()
      }
    }
    addStyles(menu)
    item.menu = menu
    let main = NSMenu()
    let primary = NSMenuItem()
    main.addItem(primary)
    let appMenu = NSMenu(title:"StudyNotch")
    appMenu.addItem(withTitle:"关闭窗口",action:#selector(NSWindow.performClose(_:)),keyEquivalent:"w")
    primary.submenu = appMenu
    let edit = NSMenu(title:"Edit")
    for (name,key,action) in [("Cut","x","cut:"),("Copy","c","copy:"),("Paste","v","paste:"),("Select All","a","selectAll:")] {
      edit.addItem(withTitle:name,action:Selector(action),keyEquivalent:key)
    }
    let editItem = NSMenuItem(); main.addItem(editItem); editItem.submenu = edit
    NSApp.mainMenu = main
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
      MainActor.assumeIsolated { self?.observePointer() }
    }
    follow?.tolerance = 0.004
    win = EdgePanel(
      contentRect: NSRect(x: 0, y: 0, width: 368, height: 292),
      styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    win.isOpaque = false
    win.backgroundColor = .clear
    win.isMovableByWindowBackground = false
    win.hidesOnDeactivate = false
    win.level = .statusBar
    win.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    // The glass already defines both silhouettes. A window shadow joins them.
    win.hasShadow = false
    win.isReleasedWhenClosed = false
    let bg=NSView(frame:win.contentView!.bounds)
    bg.wantsLayer=true
    let container = NSView(frame:bg.bounds)
    surface.cornerRadius=panelRadius
    surface.style = .regular

    container.addSubview(surface)
    examPage=bg
    container.wantsLayer = true
    container.layer?.masksToBounds = false
    container.addSubview(bg)
    win.contentView = container
    makeCard(bg)
    setupPages(container,bg)
    pinned = CommandLine.arguments.contains("--details")
    home()
    refresh()
    syncClock()
    startModules()
    NotificationCenter.default.addObserver(
      self, selector: #selector(home), name: NSApplication.didChangeScreenParametersNotification,
      object: nil)
    let tick = Timer(
      fire: Date(timeIntervalSince1970: floor(Date().timeIntervalSince1970) + 1.01), interval: 1,
      repeats: true
    ) { [weak self] _ in MainActor.assumeIsolated { self?.refresh() } }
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
    updateAlbum()
    let clockSize = [
      NSSize(width: 156, height: 42), NSSize(width: 196, height: 50),
      NSSize(width: 252, height: 66),
    ][defaults.integer(forKey: "dialSize")]
    let position = defaults.integer(forKey: "dialPosition")
    let integrated=spotlight.style==6
    let extra=integrated ? round(clockSize.height*0.32):clockSize.height
    let widthWithPet=clockSize.width+extra
    let left=position==0 ? notch.midX-(integrated ? widthWithPet:clockSize.width)/2 : screen.visibleFrame.maxX-widthWithPet-14
    let base=position==2 ? screen.visibleFrame.minY+14 : notch.minY-clockSize.height+5
    overlay.setFrame(NSRect(x:left.rounded(),y:base.rounded(),width:widthWithPet,height:clockSize.height),display:true)
    clockContent.frame=NSRect(x:0,y:integrated && position==0 ? NotchGeometry.lift(clockSize.height,clockMotion.value):0,width:widthWithPet,height:clockSize.height)
    spotlight.frame=integrated ? clockContent.bounds:NSRect(origin:NSPoint(x:position==0 ? 0:extra,y:0),size:clockSize)
    buddyView.isHidden=integrated
    buddyView.frame=NSRect(x:integrated ? 12:(position==0 ? clockSize.width:0),y:0,width:clockSize.height,height:clockSize.height)
    clockGlass.frame=spotlight.frame.insetBy(dx:6,dy:3)
    clockGlass.cornerRadius=clockGlass.frame.height/2
    clockGlass.isHidden=spotlight.style != 6
    spotlight.needsDisplay = true
    layoutPage()
    hover = HoverIntent()
    observePointer()
  }
  @objc func details() {
    if page != 0 { selectPage(0) }
    pinned = !(pinned || hover.expanded)
    hover = HoverIntent()
    observePointer()
  }
  @objc func quit() { NSApp.terminate(nil) }
  var plan = Plan(defaults.stringArray(forKey: "libraryPlan") ?? basePlan) ?? Plan(basePlan)!
  let art = Artwork(frame: NSRect(x: 0, y: 0, width: 368, height: 292))
  var rows = [[NSTextField]]()
  var examTimers = [DigitField]()
  let today = DigitField(frame:NSRect(x:236,y:9,width:112,height:22))
  let calendar: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = beijingZone
    return c
  }()
  let dateFormat: DateFormatter = {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.timeZone = beijingZone
    f.dateFormat = "MMM d|EEE"
    return f
  }()
  func urgency(_ seconds: Double) -> NSColor {
    if seconds <= 86400 { return NSColor(srgbRed: 1, green: 0.39, blue: 0.39, alpha: 1) }
    return .labelColor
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
    guard win.contentView != nil else { return }
    toolsGlass.alphaValue=reveal.ease((reveal.progress-0.2)/0.34)
    rail.alphaValue = toolsGlass.alphaValue
    for ball in orbs {
      let amount=toolsGlass.alphaValue
      ball.alphaValue=amount
      ball.setFrameOrigin(NSPoint(x:377+round(10*(1-amount)),y:ball.frame.minY))
    }
    let content = page==0 ? examPage! : plate
    let height=sheetHeight.value
    let rect = reveal.rect(CGRect(x:0,y:content.bounds.maxY-height,width:content.bounds.width,height:height))
    let radius = min(panelRadius, rect.height / 2)
    art.reveal = reveal
    if content.layer?.mask !== curtain {
      examPage.layer?.mask=nil
      plate.layer?.mask=nil
    }
    curtain.path = CGPath(
      roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
    curtain.frame=content.bounds
    content.layer?.mask = reveal.progress >= 1 && sheetHeight.settled ? nil : curtain
    surface.frame=rect.offsetBy(dx:0,dy:content.frame.minY)
    surface.cornerRadius=radius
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
    let footer = label("Remaining today", 18, 8, 212, 12, .medium)
    footer.textColor = .secondaryLabelColor
    bg.addSubview(today.view)
    let heading=label("Final exams",18,256,186,15,.semibold)
    let column=label("Net study time",194,254,156,11.5,.medium)
    column.alignment = .right
    column.textColor = .secondaryLabelColor
    registerGroup([heading,column])
    for j in exams.indices {
      let y=196-j*50
      let row=[
        label("",80,y+19,180,13,.medium),
        label("",18,y+19,60,12,.semibold),
        label("",18,y+1,60,11.5,.regular),
        label("",80,y+1,180,11.5,.regular)
      ]
      row[2].font = .monospacedDigitSystemFont(ofSize:11.5,weight:.regular)
      let timer=DigitField(frame:NSRect(x:260,y:y+11,width:88,height:22))
      bg.addSubview(timer.view)
      examTimers.append(timer)
      rows.append(row)
      registerGroup([timer.view]+row)
    }
    registerGroup([footer, today.view])
  }
  @objc func refresh() {
    render(Date())
    if mini != nil { layoutPage() }
    clips?.refresh()
    if ready {
      let rec = OatsHost.shared.recording
      orbs[1].active=ShotHost.shared.awake; orbs[2].active=rec
      repaint()
      let focus=FocusSession.shared
      if focusItem?.title != focus.menuTitle {focusItem?.title=focus.menuTitle}
      focus.heartbeat()
      let symbol = focus.locked ? "lock.fill" : rec ? "record.circle.fill" : (ShotHost.shared.awake ? "cup.and.saucer.fill" : "hourglass")
      if item.button?.image?.accessibilityDescription != symbol {
        item.button?.image = NSImage(systemSymbolName:symbol, accessibilityDescription:symbol)
        item.button?.contentTintColor = rec ? .systemRed : nil
      }
    }
  }
  func render(_ now: Date) {
    let starts = exams.map { $0.start }

    today.update(RollingDigits.clock(studyToday(now, starts)))
    let i = current(now, starts)
    let net = starts.indices.map { j in
      let begin = j == 0 ? now : max(now, starts[j - 1].addingTimeInterval(7200))
      return plan.budget(begin, starts[j])
    }
    if ready {FocusBuddy.shared.observe(recording:OatsHost.shared.recording,awake:ShotHost.shared.awake,study:net[i].1,screens:NSScreen.screens.count)}
    spotlight.digits = floatingTime(net[i], untilExam: starts[i].timeIntervalSince(now))
    for j in exams.indices {
      rows[j][0].stringValue = exams[j].name
      let left = starts[j].timeIntervalSince(now)
      examTimers[j].update(left > 0 ? RollingDigits.clock(net[j].0) : (left > -7200 ? "In progress" : "Finished"),
                           color:left <= -7200 ? .tertiaryLabelColor : urgency(left), animated:left > 0)
      let date=dateFormat.string(from:starts[j]).split(separator:"|")
      rows[j][1].stringValue=String(date.first ?? "")
      rows[j][2].stringValue=String(df.string(from:starts[j]).suffix(5))
      let weekday=String(date.last ?? "")
      rows[j][3].stringValue=weekday+"  ·  Room "+exams[j].room
      for (k,cell) in rows[j].enumerated() {
        if left <= -7200 {cell.textColor = .tertiaryLabelColor}
        else {cell.textColor = k>=2 ? .secondaryLabelColor : .labelColor}
      }
    }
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
        FocusBuddy.shared.play(.build,2.6,priority:3)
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
if CommandLine.arguments.contains("--clip-test") {
  MainActor.assumeIsolated {
    let test=Clips(demo:true)
    test.query="mechanical"
    precondition(test.filtered.count==1 && test.filtered.first?.id==4)
    guard let dir=ProcessInfo.processInfo.environment["CLIP_TEST_DIR"] else {exit(2)}
    let path=dir+"/clip-test-"+UUID().uuidString+".sqlite"
    let sample=Format(type:"public.utf8-plain-text",data:Data("复习".utf8))
    let data=try! PropertyListEncoder().encode([sample])
    for title in ["复习","复习"] {
      precondition(data.withUnsafeBytes { clip_save(path,title,$0.baseAddress,$0.count,1000) }==1)
    }
    let live=Clips(demo:false,path:path)
    precondition(live.rows.count==1 && live.formats(1).first?.data==sample.data)
    precondition(ClipInfo.read(path,1)?.copies==2)
    precondition(PreviewContent.load(path,1,"").text=="复习")
    live.pin(live.rows[0])
    precondition(live.selection==1)
    precondition(live.rows[0].pinned)
    func storeSample(_ format:Format) {
      let payload=try! PropertyListEncoder().encode([format])
      precondition(payload.withUnsafeBytes {clip_save_from(path,"sample",$0.baseAddress,$0.count,1000,"local.test")==1})
    }
    let long=String(repeating:"复",count:1500)+"尾"
    storeSample(Format(type:"public.utf8-plain-text",data:Data(long.utf8)))
    precondition(PreviewContent.load(path,2,"summary").text==long)
    let bitmap=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:800,pixelsHigh:400,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    storeSample(Format(type:"public.png",data:bitmap.representation(using:.png,properties:[:])!))
    let reordered=Clips(demo:false,path:path)
    precondition(reordered.selection==3)
    reordered.pin(reordered.rows.first(where:{$0.id==2})!)
    precondition(reordered.selection==3 && reordered.rows.last?.id==3)
    let photo=PreviewContent.load(path,3,"")
    precondition(photo.image?.width==800 && photo.info?.app=="local.test")
    let size=NSHostingView(rootView:PreviewItemView(content:photo)).fittingSize
    precondition(size.width>350 && size.height>180 && size.height<550)
    print("Search, dedup, pin, metadata, long text and full image preview passed",size)
  }
  exit(0)
}
if CommandLine.arguments.contains("--tone-test") {
    try MainActor.assumeIsolated { try OatsHost.shared.checkTone() }
    exit(0)
}
let app = NSApplication.shared
if CommandLine.arguments.contains("--preview") && CommandLine.arguments.contains("--focus-check") {
    MainActor.assumeIsolated { verifyFocusMinimize() }
    exit(0)
}
if !CommandLine.arguments.contains("--preview"), let id = Bundle.main.bundleIdentifier,
    NSRunningApplication.runningApplications(withBundleIdentifier:id).contains(where:{$0 != .current}) { exit(0) }
let delegate = MainActor.assumeIsolated { Countdown() }
app.setActivationPolicy(.accessory)
app.delegate = delegate
app.run()
