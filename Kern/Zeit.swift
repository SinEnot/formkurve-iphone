import Foundation

/// Ein Kalendertag ohne Uhrzeit. Rechnet unabhängig von Zeitzone und Sommerzeit.
struct Tag: Hashable, Comparable, Codable {
    let number: Int                   // Tage seit 1.1.1970

    private static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    init(number: Int) { self.number = number }

    init?(_ text: String) {
        let p = text.split(separator: "-", omittingEmptySubsequences: false).map { Int($0) }
        guard text.count == 10, p.count == 3, let y = p[0], let m = p[1], let d = p[2], (1...12).contains(m), (1...31).contains(d), y > 0 else { return nil }
        self.init(y, m, d)
        guard self.text == text else { return nil }
    }

    init(_ year: Int, _ month: Int, _ day: Int) {
        let date = Tag.calendar.date(from: DateComponents(year: year, month: month, day: day))!
        number = Int((date.timeIntervalSince1970 / 86400).rounded(.down))
    }

    /// Der Tag, der am eigenen Ort gerade gilt.
    init(_ date: Date, in zone: TimeZone = .current) {
        var local = Calendar(identifier: .gregorian)
        local.timeZone = zone
        let c = local.dateComponents([.year, .month, .day], from: date)
        self.init(c.year!, c.month!, c.day!)
    }

    static var today: Tag { Tag(Date()) }

    private var parts: DateComponents { Tag.calendar.dateComponents([.year, .month, .day], from: Date(timeIntervalSince1970: Double(number) * 86400)) }
    var year: Int { parts.year! }
    var month: Int { parts.month! }
    var day: Int { parts.day! }
    var weekday: Int { ((number + 3) % 7 + 7) % 7 }     // 0 = Montag
    var monday: Tag { self + -weekday }
    var firstOfMonth: Tag { let p = parts; return Tag(p.year!, p.month!, 1) }
    var text: String { let p = parts; return String(format: "%04d-%02d-%02d", p.year!, p.month!, p.day!) }
    /// Für Diagramme und Kalenderfelder: Mittag am eigenen Ort.
    var date: Date { let p = parts; return Calendar.current.date(from: DateComponents(year: p.year, month: p.month, day: p.day, hour: 12)) ?? Date() }

    static func + (a: Tag, days: Int) -> Tag { Tag(number: a.number + days) }
    static func - (a: Tag, b: Tag) -> Int { a.number - b.number }
    static func < (a: Tag, b: Tag) -> Bool { a.number < b.number }

    static let weekdays = ["Montag", "Dienstag", "Mittwoch", "Donnerstag", "Freitag", "Samstag", "Sonntag"]
    static let months = ["Jan", "Feb", "März", "Apr", "Mai", "Juni", "Juli", "Aug", "Sep", "Okt", "Nov", "Dez"]
    var weekdayName: String { Tag.weekdays[weekday] }
    var short: String { "\(day). \(Tag.months[month - 1])" }
    var long: String { "\(short) \(year)" }
    var relative: String {
        switch self - Tag.today {
        case 0: "Heute"
        case 1: "Morgen"
        case -1: "Gestern"
        default: "\(weekdayName), \(short)"
        }
    }
}

/// Zeitpunkt als Ortszeit-Text, wie ihn auch die Windows-Version speichert.
func localStamp(_ date: Date = Date(), in zone: TimeZone = .current) -> String {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = zone
    let p = c.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
    return String(format: "%04d-%02d-%02dT%02d:%02d:%02d", p.year!, p.month!, p.day!, p.hour!, p.minute!, p.second!)
}

/// Stoppuhr aus Zeitpunkten. Läuft deshalb auch richtig weiter, wenn das iPhone gesperrt ist.
struct Stopwatch: Codable, Equatable {
    var stored = 0.0
    var started: Date?

    var running: Bool { started != nil }
    func elapsed(_ now: Date = Date()) -> Double { stored + (started.map { max(0, now.timeIntervalSince($0)) } ?? 0) }
    mutating func start(_ now: Date = Date()) { if started == nil { started = now } }
    mutating func pause(_ now: Date = Date()) { stored = elapsed(now); started = nil }
}

struct Countdown: Codable, Equatable {
    var total = 0.0
    var left = 0.0
    var end: Date?

    var running: Bool { end != nil }
    func remaining(_ now: Date = Date()) -> Double { max(0, end.map { $0.timeIntervalSince(now) } ?? left) }

    init(seconds: Double, now: Date = Date()) { total = seconds; left = seconds; end = now.addingTimeInterval(seconds) }
    mutating func pause(_ now: Date = Date()) { left = remaining(now); end = nil }
    mutating func resume(_ now: Date = Date()) { if end == nil { end = now.addingTimeInterval(left) } }
    mutating func add(_ seconds: Double, now: Date = Date()) {
        let rest = max(0, remaining(now) + seconds)
        total = max(total, rest)
        left = rest
        if end != nil { end = now.addingTimeInterval(rest) }
    }
    mutating func reset(_ now: Date = Date()) { left = total; if end != nil { end = now.addingTimeInterval(total) } }
}

/// 75 -> 1:15, 3700 -> 1:01:40
func clock(_ seconds: Double) -> String {
    let s = max(0, Int(seconds.rounded()))
    return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
}
func clock(_ seconds: Int) -> String { clock(Double(seconds)) }

/// 1234.5 -> 1.234,5 und überflüssige Nullen weg.
func number(_ value: Double, _ digits: Int = 1) -> String {
    guard value.isFinite else { return "–" }
    var text = String(format: "%.\(digits)f", abs(value))
    if digits > 0 {
        while text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
    }
    let parts = text.split(separator: ".")
    var whole = ""
    for (n, c) in parts[0].reversed().enumerated() {
        if n > 0 && n % 3 == 0 { whole.append(".") }
        whole.append(c)
    }
    let result = String(whole.reversed()) + (parts.count > 1 ? "," + parts[1] : "")
    return value < 0 && result != "0" ? "-" + result : result
}

/// Liest „82,5“ und „82.5“. nil bei unlesbarer Eingabe.
func parseNumber(_ text: String) -> Double? {
    let t = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
    guard let v = Double(t), v.isFinite, v >= 0 else { return nil }
    return v
}

let poundInKg = 0.45359237
func fromKg(_ kg: Double, _ unit: String) -> Double { unit == "lb" ? kg / poundInKg : kg }
func toKg(_ value: Double, _ unit: String) -> Double { unit == "lb" ? value * poundInKg : value }
func weightText(_ kg: Double, _ unit: String, _ digits: Int = 2) -> String { "\(number(fromKg(kg, unit), digits)) \(unit)" }
func paceText(_ speed: Double) -> String { speed > 0 ? clock(3600 / speed) + " min/km" : "–" }
