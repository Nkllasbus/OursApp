import Foundation
import Observation
import SwiftUI
import UIKit
import EventKit
import UserNotifications
import FirebaseDatabase

/// Kalender-Daten: Ours-Kalender (eigener Bereich + Gruppen) und iPhone-Kalender (EventKit)
@MainActor
@Observable
final class CalStore {
    var calendars: [OursCalendar] = [] { didSet { invalidate() } }
    var events: [String: [String: CalEvent]] = [:] { didSet { invalidate() } }     // sid → id → Termin
    /// Zwischenspeicher: Einträge je Tag (wird bei jeder Änderung geleert, damit Scrollen flüssig bleibt)
    @ObservationIgnored private var cache: [String: [DayItem]] = [:]
    var version = 0
    private func invalidate() { cache = [:]; version &+= 1 }
    var loaded = false
    var hidden: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "cal.hidden") ?? []) {
        didSet { UserDefaults.standard.set(Array(hidden), forKey: "cal.hidden"); invalidate() }
    }
    var personalSid: String?

    // iPhone-Kalender
    var ekAccess = false
    var ekCalendars: [EKCalendar] = [] { didSet { invalidate() } }
    var ekShown: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "cal.ekShown") ?? []) {
        didSet { UserDefaults.standard.set(Array(ekShown), forKey: "cal.ekShown"); invalidate() }
    }
    var exportOn: Bool = UserDefaults.standard.bool(forKey: "cal.export") {
        didSet { UserDefaults.standard.set(exportOn, forKey: "cal.export"); scheduleSync() }
    }
    var ekVersion = 0 { didSet { invalidate() } }
    let ek = EKEventStore()

    private(set) var uid = ""
    private var myName = ""
    private var handles: [String: DatabaseHandle] = [:]
    private var db: DatabaseReference { DB.root }
    private var syncTask: Task<Void, Never>?

    // MARK: Laden

    func start(uid: String, name: String, groups: [OursGroup]) async {
        self.uid = uid; myName = name
        if personalSid == nil, let s = (await db.child("users/\(uid)/spaces/calendar").cached())?.value as? String { personalSid = s }
        updateCalendars(groups)
        loaded = true
        refreshEKStatus()
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: ek, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.ekVersion += 1; self?.loadEKCalendars() }
        }
    }

    func updateCalendars(_ groups: [OursGroup]) {
        var list: [OursCalendar] = []
        var seen = Set<String>()
        for g in groups {
            guard let s = g.space("calendar") else { continue }
            list.append(OursCalendar(sid: s.sid, name: g.name, color: g.color, groupID: g.id, group: g)); seen.insert(s.sid)
        }
        if let p = personalSid, !seen.contains(p) {
            list.insert(OursCalendar(sid: p, name: "Mein Kalender", color: Color(hex: 0xCF4B42), groupID: nil), at: 0)
        }
        calendars = list
        if let p = personFilter, !families.contains(where: { $0.person(p) != nil }) { personFilter = nil }
        if let st = holidayState {
            let y = Calendar.current.component(.year, from: Date())
            Task { for yy in [y, y + 1] { if await Holidays.loadSchool(st, yy) { invalidate() } } }
        }
        for c in list where handles[c.sid] == nil { observe(c.sid) }
        for sid in handles.keys where !list.contains(where: { $0.sid == sid }) {
            if let h = handles[sid] { db.child("spaces/\(sid)/events").removeObserver(withHandle: h) }
            handles[sid] = nil; events[sid] = nil
        }
    }

    private func observe(_ sid: String) {
        let ref = db.child("spaces/\(sid)/events")
        ref.keepSynced(true)
        handles[sid] = ref.observe(.value, with: { [weak self] snap in
            let v = snap.value
            Task { @MainActor in
                guard let self else { return }
                var m: [String: CalEvent] = [:]
                for (id, x) in DB.dict(v) { if let e = CalEvent.parse(id: id, sid: sid, x) { m[id] = e } }
                self.events[sid] = m
                self.scheduleSync()
            }
        }, withCancel: { _ in })
    }

    func createPersonal() async throws {
        let sid = DB.randomID()
        db.child("spaces/\(sid)/access/\(uid)").put("owner")   // offline: in der Warteschlange
        db.child("spaces/\(sid)/meta").put(["type": "calendar", "owner": uid, "createdAt": DB.nowMs])   // offline: in der Warteschlange
        db.child("spaces/\(sid)/profiles/\(uid)").merge(["name": myName])
        db.child("users/\(uid)/spaces/calendar").put(sid)   // offline: in der Warteschlange
        personalSid = sid
        updateCalendars([])
    }

    func calendar(_ sid: String) -> OursCalendar? { calendars.first { $0.sid == sid } }

    // MARK: Familie

    var families: [OursGroup] { calendars.compactMap(\.family) }
    /// nur Termine einer Person zeigen (Familienkalender)
    var personFilter: String? = UserDefaults.standard.string(forKey: "cal.person") {
        didSet { UserDefaults.standard.set(personFilter, forKey: "cal.person"); invalidate() }
    }
    var holidayState: String? { families.compactMap(\.state).first }
    var holidaysShown: Bool { !hidden.contains("holidays") }

    /// darf ich in diesem Kalender etwas anlegen? (Kinder unter 12 in der Familie nur ansehen)
    func canEdit(_ sid: String) -> Bool { calendar(sid)?.group.map { $0.mayEdit(uid) } ?? true }
    var editableCalendars: [OursCalendar] { calendars.filter { canEdit($0.sid) } }

    /// privater Termin der Eltern, den ein Kind nur als „Belegt“ sieht
    func isHidden(_ e: CalEvent) -> Bool {
        guard e.priv, e.by != uid, let g = calendar(e.sid)?.family else { return false }
        return g.role(of: uid) == .child
    }

    func involves(_ e: CalEvent, _ pid: String, in g: OursGroup) -> Bool {
        e.who.contains { g.same($0, pid) } || e.bring.map { g.same($0, pid) } == true || e.fetch.map { g.same($0, pid) } == true
    }

    /// Farbe eines Termins: Familie mit einer Person → Farbe der Person; sonst Kalender (eigener Kalender: Farbe des Termins)
    func color(_ e: CalEvent) -> Color {
        let c = calendar(e.sid)
        if let g = c?.family, e.who.count == 1, let p = g.person(e.who[0]) { return p.color }
        if c?.groupID == nil, let col = e.col { return Color(hexString: col) }
        return c?.color ?? Color(hex: 0xCF4B42)
    }

    // MARK: Abfragen

    var visibleEvents: [CalEvent] {
        let all = calendars.filter { !hidden.contains($0.sid) }.flatMap { events[$0.sid].map { Array($0.values) } ?? [] }
        guard let p = personFilter else { return all }
        return all.filter { e in
            if let g = calendar(e.sid)?.family { return involves(e, p, in: g) }
            return p == uid     // eigene und andere Kalender nur, wenn ich mich selbst ausgewählt habe
        }
    }

    func count(on di: String) -> Int { items(on: di).count }

    func items(on di: String) -> [DayItem] {
        _ = version
        if let c = cache[di] { return c }
        let r = computeItems(on: di)
        cache[di] = r
        return r
    }

    private func computeItems(on di: String) -> [DayItem] {
        var out: [DayItem] = []
        for e in visibleEvents where e.occurs(on: di) {
            let st = e.occurrenceStart(touching: di)
            let hid = isHidden(e)
            out.append(DayItem(id: "\(e.sid)/\(e.id)/\(di)", title: hid ? "Belegt" : e.title, start: e.startDate(on: st), end: e.endDate(on: di),
                               allDay: !e.timed, color: hid ? Color(.systemGray) : color(e), location: hid ? nil : e.loc, ours: e, ekID: nil,
                               calendarName: calendar(e.sid)?.name ?? "Kalender", reminderDone: e.isReminder ? e.doneOn.contains(di) : nil, hidden: hid))
        }
        if holidaysShown, let st = holidayState {
            let d0 = Calendar.current.startOfDay(for: Gym.date(di))
            for (i, h) in Holidays.on(di, st).enumerated() {
                out.append(DayItem(id: "hol/\(di)/\(i)", title: h.0, start: d0, end: Calendar.current.date(byAdding: .day, value: 1, to: d0)!, allDay: true,
                                   color: h.1 ? Color(hex: 0x3F9467) : Color(hex: 0x8E8E93), location: nil, ours: nil, ekID: nil,
                                   calendarName: h.1 ? "Feiertag · \(Holidays.name(st))" : "Schulferien · \(Holidays.name(st))", reminderDone: nil, holiday: true))
            }
        }
        out += personFilter == nil || personFilter == uid ? ekItems(on: di) : []
        return out.sorted { a, b in
            if a.allDay != b.allDay { return a.allDay }
            return a.start < b.start
        }
    }

    func hasItems(on di: String) -> [Color] {
        let cols = items(on: di).prefix(3).map(\.color)
        return Array(cols)
    }

    // MARK: Schreiben (Format der Webseite)

    func save(_ e: CalEvent, newSid: String, isNew: Bool) {
        var v = e.raw
        v["title"] = e.title
        v["loc"] = e.isReminder ? nil : (e.loc?.isEmpty == false ? e.loc : nil)
        v["date"] = e.date
        v["end"] = (!e.isReminder && (e.end ?? "") > e.date) ? e.end : nil
        v["allDay"] = e.allDay ? true : nil
        v["start"] = e.allDay ? nil : e.start
        v["endTime"] = e.allDay ? nil : e.endTime
        v["rep"] = e.rep?.firebase
        v["note"] = e.note?.isEmpty == false ? e.note : nil
        v["url"] = e.url?.isEmpty == false ? e.url : nil
        v["kind"] = e.isReminder ? "rem" : nil
        v["by"] = (v["by"] as? String) ?? uid
        v["at"] = (v["at"] as? Double).flatMap { $0 > 0 ? $0 : nil } ?? DB.nowMs
        if v["col"] == nil, let c = e.col { v["col"] = c }
        var al = DB.dict(v["al"])
        if let mine = e.alerts[uid], !mine.isEmpty { al[uid] = mine } else { al[uid] = nil }
        v["al"] = al.isEmpty ? nil : al
        if calendar(newSid)?.family != nil {
            v["who"] = e.who.isEmpty ? nil : Dictionary(uniqueKeysWithValues: e.who.map { ($0, true) })
            v["bring"] = e.bring; v["fetch"] = e.fetch; v["priv"] = e.priv ? true : nil
        } else { v["who"] = nil; v["bring"] = nil; v["fetch"] = nil; v["priv"] = nil }
        let clean = v.filter { !($0.value is NSNull) }
        if !isNew && newSid != e.sid { db.child("spaces/\(e.sid)/events/\(e.id)").drop() }
        db.child("spaces/\(newSid)/events/\(e.id)").put(clean)
        if var parsed = CalEvent.parse(id: e.id, sid: newSid, clean) {
            parsed.raw = clean
            if !isNew && newSid != e.sid { events[e.sid]?[e.id] = nil }
            events[newSid, default: [:]][e.id] = parsed
        }
        scheduleSync()
    }

    func delete(_ e: CalEvent, mode: String, on di: String) {
        let ref = db.child("spaces/\(e.sid)/events/\(e.id)")
        switch mode {
        case "one":
            ref.child("skip/\(di)").put(true)
            events[e.sid]?[e.id]?.skip.insert(di)
        case "future" where di > e.date:
            var r = e.rep ?? CalRepeat(f: "day")
            r.until = Gym.iso(Calendar.current.date(byAdding: .day, value: -1, to: Gym.date(di))!)
            ref.child("rep").put(r.firebase)
            events[e.sid]?[e.id]?.rep = r
        default:
            ref.drop()
            events[e.sid]?[e.id] = nil
        }
        scheduleSync()
    }

    func toggleDone(_ e: CalEvent, on di: String) {
        let on = !e.doneOn.contains(di)
        db.child("spaces/\(e.sid)/events/\(e.id)/doneOn/\(di)").put(on ? true : nil)
        if on { events[e.sid]?[e.id]?.doneOn.insert(di) } else { events[e.sid]?[e.id]?.doneOn.remove(di) }
    }

    static func newID() -> String { String(Int(Date().timeIntervalSince1970 * 1000), radix: 36) + DB.randomID(3).lowercased() }

    // MARK: iPhone-Kalender (EventKit)

    func refreshEKStatus() {
        let s = EKEventStore.authorizationStatus(for: .event)
        ekAccess = s == .fullAccess || s == .authorized
        if ekAccess { loadEKCalendars() }
    }

    func requestEK() async -> Bool {
        do {
            let ok = try await ek.requestFullAccessToEvents()
            ekAccess = ok
            if ok {
                loadEKCalendars()
                if ekShown.isEmpty { ekShown = Set(ekCalendars.filter { !$0.title.hasPrefix("Ours") }.map(\.calendarIdentifier)) }
            }
            return ok
        } catch { return false }
    }

    func loadEKCalendars() {
        guard ekAccess else { return }
        ekCalendars = ek.calendars(for: .event).filter { !$0.title.hasPrefix("Ours ·") }
            .sorted { ($0.source.title, $0.title) < ($1.source.title, $1.title) }
    }

    private func ekItems(on di: String) -> [DayItem] {
        _ = ekVersion
        guard ekAccess, !ekShown.isEmpty else { return [] }
        let cals = ekCalendars.filter { ekShown.contains($0.calendarIdentifier) }
        guard !cals.isEmpty else { return [] }
        let start = Calendar.current.startOfDay(for: Gym.date(di))
        let end = Calendar.current.date(byAdding: .day, value: 1, to: start)!
        let pred = ek.predicateForEvents(withStart: start, end: end, calendars: cals)
        return ek.events(matching: pred).map { ev in
            DayItem(id: "ek/\(ev.eventIdentifier ?? UUID().uuidString)/\(di)", title: ev.title ?? "Ereignis", start: ev.startDate, end: ev.endDate,
                    allDay: ev.isAllDay, color: Color(cgColor: ev.calendar.cgColor), location: ev.location, ours: nil,
                    ekID: ev.eventIdentifier, calendarName: ev.calendar.title, reminderDone: nil)
        }
    }

    // MARK: Ours-Termine ins iPhone schreiben + Hinweise

    func scheduleSync() {
        syncTask?.cancel()
        syncTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 800_000_000)
            if Task.isCancelled { return }
            if exportOn && ekAccess { exportToEK() } else { removeExport() }
            scheduleNotifications()
        }
    }

    private var ekMap: [String: String] {
        get { (UserDefaults.standard.dictionary(forKey: "cal.ekMap") as? [String: String]) ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "cal.ekMap") }
    }

    private func ekCalendar(for c: OursCalendar) -> EKCalendar? {
        var ids = (UserDefaults.standard.dictionary(forKey: "cal.ekCals") as? [String: String]) ?? [:]
        if let id = ids[c.sid], let cal = ek.calendar(withIdentifier: id) {
            cal.title = "Ours · \(c.name)"; cal.cgColor = UIColor(c.color).cgColor
            try? ek.saveCalendar(cal, commit: false)
            return cal
        }
        let cal = EKCalendar(for: .event, eventStore: ek)
        cal.title = "Ours · \(c.name)"
        cal.cgColor = UIColor(c.color).cgColor
        cal.source = ek.defaultCalendarForNewEvents?.source ?? ek.sources.first { $0.sourceType == .local } ?? ek.sources.first
        guard (try? ek.saveCalendar(cal, commit: false)) != nil else { return nil }
        ids[c.sid] = cal.calendarIdentifier
        UserDefaults.standard.set(ids, forKey: "cal.ekCals")
        return cal
    }

    private func exportToEK() {
        var map = ekMap, keep = Set<String>()
        for c in calendars {
            guard let cal = ekCalendar(for: c) else { continue }
            for e in (events[c.sid] ?? [:]).values where !e.isReminder {
                let key = "\(e.sid)/\(e.id)"
                keep.insert(key)
                let ev = map[key].flatMap { ek.event(withIdentifier: $0) } ?? EKEvent(eventStore: ek)
                ev.calendar = cal
                let hid = isHidden(e)
                ev.title = hid ? "Belegt" : e.title
                ev.location = hid ? nil : e.loc
                ev.notes = hid ? nil : e.note
                ev.url = e.url.flatMap { URL(string: $0.hasPrefix("http") ? $0 : "https://" + $0) }
                ev.isAllDay = !e.timed
                ev.startDate = e.startDate(on: e.date)
                ev.endDate = e.timed ? e.endDate(on: e.date) : Calendar.current.date(byAdding: .day, value: -1, to: e.endDate(on: e.date))!
                ev.recurrenceRules = e.rep.map { [rule($0)] }
                let mins: [Int] = e.alerts[uid] ?? []
                let base: Int = e.timed ? 0 : 9 * 3600
                var alarms: [EKAlarm] = []
                for m in mins {
                    let offset: Int = base - m * 60
                    alarms.append(EKAlarm(relativeOffset: TimeInterval(offset)))
                }
                ev.alarms = alarms
                try? ek.save(ev, span: .futureEvents, commit: false)
                if let id = ev.eventIdentifier { map[key] = id }
                // ausgelassene Tage einer Wiederholung entfernen
                for d in e.skip {
                    let s = Calendar.current.startOfDay(for: Gym.date(d))
                    let pred = ek.predicateForEvents(withStart: s, end: Calendar.current.date(byAdding: .day, value: 1, to: s)!, calendars: [cal])
                    for occ in ek.events(matching: pred) where occ.eventIdentifier == ev.eventIdentifier { try? ek.remove(occ, span: .thisEvent, commit: false) }
                }
            }
        }
        for (key, id) in map where !keep.contains(key) {
            if let ev = ek.event(withIdentifier: id) { try? ek.remove(ev, span: .futureEvents, commit: false) }
            map[key] = nil
        }
        try? ek.commit()
        ekMap = map
    }

    private func removeExport() {
        let ids = (UserDefaults.standard.dictionary(forKey: "cal.ekCals") as? [String: String]) ?? [:]
        guard ekAccess, !ids.isEmpty else { return }
        for id in ids.values { if let c = ek.calendar(withIdentifier: id) { try? ek.removeCalendar(c, commit: false) } }
        try? ek.commit()
        UserDefaults.standard.removeObject(forKey: "cal.ekCals")
        ekMap = [:]
    }

    private func rule(_ r: CalRepeat) -> EKRecurrenceRule {
        let f: EKRecurrenceFrequency = r.f == "day" ? .daily : r.f == "week" ? .weekly : r.f == "month" ? .monthly : .yearly
        let end = r.until.map { EKRecurrenceEnd(end: Calendar.current.date(byAdding: .day, value: 1, to: Gym.date($0))!) }
        let days: [EKRecurrenceDayOfWeek]? = r.f == "week" && !r.days.isEmpty
            ? r.days.compactMap { EKWeekday(rawValue: ($0 + 1) % 7 + 1).map { EKRecurrenceDayOfWeek($0) } } : nil
        return EKRecurrenceRule(recurrenceWith: f, interval: max(1, r.n), daysOfTheWeek: days, daysOfTheMonth: nil, monthsOfTheYear: nil,
                                weeksOfTheYear: nil, daysOfTheYear: nil, setPositions: nil, end: end)
    }

    /// Hinweise als iPhone-Mitteilungen für die nächsten 14 Tage (nicht doppelt, wenn die Termine im iPhone-Kalender stehen)
    private func scheduleNotifications() {
        let center = UNUserNotificationCenter.current()
        let old = UserDefaults.standard.stringArray(forKey: "cal.notifIDs") ?? []
        center.removePendingNotificationRequests(withIdentifiers: old)
        var ids: [String] = []
        defer { UserDefaults.standard.set(ids, forKey: "cal.notifIDs") }
        guard Notifier.calOn else { return }
        // Familie: wer bringt / wer holt ab – Erinnerung an diese Person
        var n = 0
        let today0 = Calendar.current.startOfDay(for: Date())
        for k in 0..<14 {
            let di = Gym.iso(Calendar.current.date(byAdding: .day, value: k, to: today0)!)
            for e in calendars.flatMap({ events[$0.sid].map { Array($0.values) } ?? [] }) where e.timed && e.occurs(on: di) {
                guard let g = calendar(e.sid)?.family else { continue }
                let names = e.who.compactMap { g.person($0)?.name }.joined(separator: " und ")
                let jobs: [(String?, Date, String)] = [
                    (e.bring, e.startDate(on: di).addingTimeInterval(-30 * 60), "Du bringst \(names.isEmpty ? "jemanden" : names) um \(CalText.hm(e.startDate(on: di))) Uhr"),
                    (e.fetch, e.endDate(on: di).addingTimeInterval(-15 * 60), "Du holst \(names.isEmpty ? "jemanden" : names) um \(CalText.hm(e.endDate(on: di))) Uhr ab"),
                ]
                for (i, j) in jobs.enumerated() {
                    guard let who = j.0, g.same(who, uid), j.1 > Date(), n < 60 else { continue }
                    let c = UNMutableNotificationContent()
                    c.title = e.title; c.body = j.2 + (e.loc.map { " · \($0)" } ?? ""); c.sound = .default
                    let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: j.1)
                    let nid = "calfam.\(e.id).\(di).\(i)"; ids.append(nid)
                    center.add(UNNotificationRequest(identifier: nid, content: c, trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
                    n += 1
                }
            }
        }
        if exportOn && ekAccess { return }
        let today = Calendar.current.startOfDay(for: Date())
        for k in 0..<14 {
            let di = Gym.iso(Calendar.current.date(byAdding: .day, value: k, to: today)!)
            for e in visibleEvents where e.occurs(on: di) && e.occurrenceStart(touching: di) == di {
                for (i, m) in (e.alerts[uid] ?? []).enumerated() {
                    let base = e.timed ? e.startDate(on: di) : Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: Gym.date(di))!
                    let at = base.addingTimeInterval(TimeInterval(-m * 60))
                    guard at > Date(), n < 60 else { continue }
                    let c = UNMutableNotificationContent()
                    c.title = e.title
                    c.body = e.timed ? "\(CalText.hm(base)) Uhr\(e.loc.map { " · \($0)" } ?? "")" : "Heute\(e.loc.map { " · \($0)" } ?? "")"
                    c.sound = .default
                    let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: at)
                    let nid = "cal.\(e.id).\(di).\(i)"; ids.append(nid)
                    center.add(UNNotificationRequest(identifier: nid, content: c,
                                                     trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
                    n += 1
                }
            }
        }
    }
}
