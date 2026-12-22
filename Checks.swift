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
  assert(remaining(90061) == "25:01:01")
  assert(remaining(60) == "00:01:00")
  assert(remaining(0) == "Started")
  assert(remaining(0.1) == "00:00:01")
  assert(remaining(742413) == "206:13:33")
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
  let bounds = CGRect(x: 0, y: 0, width: 368, height: 268)
  var last: CGFloat = 0
  for n in 0...120 {
    let state = SheetReveal(1 - Double(n) / 120)
    let rect = state.rect(bounds)
    assert(abs(rect.midX - 184) < 0.001 && abs(rect.maxY - 268) < 0.001)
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
