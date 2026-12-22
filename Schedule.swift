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
func remaining(_ interval: TimeInterval) -> String {
  guard interval > 0 else { return "Started" }
  let t = Int(ceil(interval))
  return String(format: "%02d:%02d:%02d", t / 3600, (t / 60) % 60, t % 60)
}
let basePlan = ["11:00-13:00", "14:00-19:00", "20:00-22:00"]
struct Plan {
  let slots: [Range<Int>]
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
    slots = result
  }
  func budget(_ now: Date, _ exam: Date) -> (Double, Bool, Date?) {
    guard exam > now else { return (0, false, nil) }
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = beijingZone
    var day = cal.startOfDay(for: now)
    var sum = 0.0
    var active = false
    var resume: Date?
    while day < exam {
      for slot in slots {
        let a = day.addingTimeInterval(Double(slot.lowerBound))
        let b = min(exam, day.addingTimeInterval(Double(slot.upperBound)))
        if a <= now && now < b { active = true }
        if resume == nil && a > now && a < b { resume = a }
        sum += max(0, b.timeIntervalSince(max(a, now)))
      }
      day = day.addingTimeInterval(86400)
    }
    return (sum, active, resume)
  }
}
func current(_ now: Date, _ starts: [Date]) -> Int {
  starts.firstIndex(where: { now < $0.addingTimeInterval(7200) }) ?? (starts.count - 1)
}
func clock(_ t: Double) -> String { t > 0 ? remaining(t) : "00:00:00" }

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
