import Foundation
import SwiftUI

/// Wiederholung wie auf der Webseite: {f: day|week|month|year, n, days (0 = Montag), until, custom}
struct CalRepeat: Hashable {
    var f: String
    var n: Int = 1
    var days: [Int] = []
    var until: String?
    var custom = false

    static func parse(_ raw: Any?) -> CalRepeat? {
        if let s = raw as? String { return s == "none" || s.isEmpty ? nil : CalRepeat(f: s) }
        let v = DB.dict(raw)
        guard let f = v["f"] as? String else { return nil }
        return CalRepeat(f: f, n: max(1, Int(DB.num(v["n"]))), days: Gym.intList(v["days"]), until: v["until"] as? String,
                         custom: (v["custom"] as? Bool) ?? false)
    }

    var firebase: [String: Any] {
        var r: [String: Any] = ["f": f, "n": n]
        if f == "week" && !days.isEmpty { r["days"] = days.sorted() }
        if let until { r["until"] = until }
        if custom { r["custom"] = true }
        return r
    }

    /// Text wie im iPhone-Kalender
    var text: String {
        let units = ["day": "Tage", "week": "Wochen", "month": "Monate", "year": "Jahre"]
        var t = n == 1 ? (["day": "Jeden Tag", "week": "Jede Woche", "month": "Jeden Monat", "year": "Jedes Jahr"][f] ?? "") : "Alle \(n) \(units[f] ?? "")"
        if f == "week" && !days.isEmpty && !(days.count == 1 && n == 1 && !custom) {
            t += " am " + days.sorted().map { Gym.dayShort[$0] }.joined(separator: ", ")
        }
        return t
    }
}

/// Termin (spaces/<kalender>/events/<id>)
struct CalEvent: Identifiable, Hashable {
    var id: String
    var sid: String
    var title: String
    var loc: String?
    var date: String
    var end: String?          // letzter Tag bei mehrtägigen Terminen
    var allDay: Bool
    var start: String?        // "HH:MM"
    var endTime: String?
    var rep: CalRepeat?
    var col: String?
    var note: String?
    var url: String?
    var skip: Set<String>
    var by: String?
    var at: Double
    var isReminder: Bool
    var doneOn: Set<String>
    var alerts: [String: [Int]]
    var raw: [String: Any]
    // Familie
    var who: [String] = []        // für wen (uid oder Kinderprofil)
    var bring: String? = nil      // wer bringt hin
    var fetch: String? = nil      // wer holt ab
    var priv = false              // privat: Kinder sehen nur „Belegt“

    static func == (a: CalEvent, b: CalEvent) -> Bool { a.id == b.id && a.sid == b.sid && a.at == b.at && a.title == b.title && a.date == b.date && a.start == b.start && a.endTime == b.endTime && a.allDay == b.allDay && a.rep == b.rep && a.skip == b.skip && a.doneOn == b.doneOn && a.loc == b.loc && a.note == b.note && a.alerts == b.alerts && a.end == b.end && a.url == b.url && a.who == b.who && a.bring == b.bring && a.fetch == b.fetch && a.priv == b.priv }
    func hash(into h: inout Hasher) { h.combine(id); h.combine(sid) }

    static func parse(id: String, sid: String, _ raw: Any?) -> CalEvent? {
        let v = DB.dict(raw)
        guard let date = v["date"] as? String, let title = v["title"] as? String else { return nil }
        var al: [String: [Int]] = [:]
        for (u, x) in DB.dict(v["al"]) { al[u] = Gym.intList(x) }
        return CalEvent(id: id, sid: sid, title: title, loc: v["loc"] as? String, date: date, end: v["end"] as? String,
                        allDay: (v["allDay"] as? Bool) ?? false, start: v["start"] as? String, endTime: v["endTime"] as? String,
                        rep: CalRepeat.parse(v["rep"]), col: v["col"] as? String, note: v["note"] as? String, url: v["url"] as? String,
                        skip: Set(DB.dict(v["skip"]).keys), by: v["by"] as? String, at: DB.num(v["at"]),
                        isReminder: (v["kind"] as? String) == "rem", doneOn: Set(DB.dict(v["doneOn"]).filter { ($0.value as? Bool) == true }.keys),
                        alerts: al, raw: v, who: DB.dict(v["who"]).keys.sorted(), bring: v["bring"] as? String, fetch: v["fetch"] as? String,
                        priv: (v["priv"] as? Bool) ?? false)
    }

    // MARK: Findet der Termin an diesem Tag statt? (wie evOn() auf der Webseite)

    private var span: Int { if let e = end, e > date { return Gym.dayNumber(e) - Gym.dayNumber(date) }; return 0 }

    private func starts(on di: String, _ r: CalRepeat) -> Bool {
        let n = max(1, r.n)
        switch r.f {
        case "day": return (Gym.dayNumber(di) - Gym.dayNumber(date)) % n == 0
        case "week":
            let days = r.days.isEmpty ? [Gym.weekday(date)] : r.days
            let wk: (String) -> Int = { d in Int(floor(Double(Gym.dayNumber(d) - Gym.weekday(d)) / 7)) }
            return days.contains(Gym.weekday(di)) && (wk(di) - wk(date)) % n == 0
        case "month":
            let a = Gym.date(date), d = Gym.date(di), cal = Calendar(identifier: .gregorian)
            let m = (cal.component(.year, from: d) - cal.component(.year, from: a)) * 12 + cal.component(.month, from: d) - cal.component(.month, from: a)
            return m % n == 0 && cal.component(.day, from: d) == cal.component(.day, from: a)
        case "year":
            let a = Gym.date(date), d = Gym.date(di), cal = Calendar(identifier: .gregorian)
            return (cal.component(.year, from: d) - cal.component(.year, from: a)) % n == 0 && cal.component(.month, from: d) == cal.component(.month, from: a)
                && cal.component(.day, from: d) == cal.component(.day, from: a)
        default: return false
        }
    }

    func occurs(on di: String) -> Bool {
        if di < date { return false }
        if let u = rep?.until, di > u { return false }
        if skip.contains(di) { return false }
        guard let r = rep else { return Gym.dayNumber(di) - Gym.dayNumber(date) <= span }
        let base = Gym.date(di)
        for k in 0...span {
            let st = Gym.iso(Calendar(identifier: .gregorian).date(byAdding: .day, value: -k, to: base)!)
            if st < date { break }
            if !skip.contains(st) && starts(on: st, r) { return true }
        }
        return false
    }

    /// Beginn einer Wiederholung, die diesen Tag berührt (für mehrtägige Termine)
    func occurrenceStart(touching di: String) -> String {
        guard rep != nil || span > 0 else { return date }
        let base = Gym.date(di)
        for k in 0...span {
            let st = Gym.iso(Calendar(identifier: .gregorian).date(byAdding: .day, value: -k, to: base)!)
            if st < date { break }
            if rep == nil { if st == date { return st } } else if !skip.contains(st) && starts(on: st, rep!) { return st }
        }
        return di
    }

    static func minutes(_ t: String?) -> Int? {
        guard let t else { return nil }
        let p = t.split(separator: ":").compactMap { Int($0) }
        return p.count == 2 ? p[0] * 60 + p[1] : nil
    }

    var startMin: Int? { Self.minutes(start) }
    var endMin: Int? { Self.minutes(endTime) }
    var timed: Bool { !allDay && startMin != nil }

    func startDate(on di: String) -> Date {
        let d = Gym.date(di)
        guard let m = startMin, !allDay else { return Calendar.current.startOfDay(for: d) }
        return Calendar.current.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: d) ?? d
    }

    func endDate(on di: String) -> Date {
        let st = occurrenceStart(touching: di)
        let lastDay = Gym.iso(Calendar.current.date(byAdding: .day, value: span, to: Gym.date(st))!)
        if allDay || startMin == nil { return Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: Gym.date(lastDay)))! }
        let e = endMin ?? ((startMin ?? 0) + 60)
        let d = Gym.date(lastDay)
        if e >= 24 * 60 { return Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: d))! }
        return Calendar.current.date(bySettingHour: e / 60, minute: e % 60, second: 0, of: d) ?? d
    }
}

/// Ein Kalender in der Seitenleiste „Kalender“ (Ours-Kalender eines Bereichs oder ein iPhone-Kalender)
struct OursCalendar: Identifiable, Hashable {
    var id: String { sid }
    let sid: String
    let name: String
    let color: Color
    let groupID: String?
    var group: OursGroup? = nil
    var family: OursGroup? { group?.isFamily == true ? group : nil }
}

/// Eintrag in einer Tagesansicht (Ours-Termin oder iPhone-Termin)
struct DayItem: Identifiable, Hashable {
    let id: String
    let title: String
    let start: Date
    let end: Date
    let allDay: Bool
    let color: Color
    let location: String?
    let ours: CalEvent?
    let ekID: String?
    let calendarName: String
    let reminderDone: Bool?
    var holiday = false
    var hidden = false            // privater Termin der Eltern (Kind sieht „Belegt“)
}

enum CalText {
    static let alertsTimed: [(Int?, String)] = [(nil, "Ohne"), (0, "Zum Zeitpunkt des Ereignisses"), (5, "5 Minuten vorher"), (10, "10 Minuten vorher"),
        (15, "15 Minuten vorher"), (30, "30 Minuten vorher"), (60, "1 Stunde vorher"), (120, "2 Stunden vorher"), (1440, "1 Tag vorher"),
        (2880, "2 Tage vorher"), (10080, "1 Woche vorher")]
    static let alertsDay: [(Int?, String)] = [(nil, "Ohne"), (0, "Am Tag des Ereignisses (9:00)"), (1440, "1 Tag vorher (9:00)"),
        (2880, "2 Tage vorher (9:00)"), (10080, "1 Woche vorher (9:00)")]
    static func alertText(_ m: Int?, allDay: Bool) -> String {
        (allDay ? alertsDay : alertsTimed).first { $0.0 == m }?.1 ?? (m.map { "\($0) Minuten vorher" } ?? "Ohne")
    }
    static func hm(_ d: Date) -> String { d.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits)) }
}
