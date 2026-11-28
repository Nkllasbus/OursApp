import SwiftUI
import UserNotifications
import FirebaseDatabase

/// Mitteilungen auf dem iPhone (lokal geplant, ohne Server):
/// Training laut Plan, Essen eintragen, Kalender-Hinweise (CalStore), Pausentimer (GymStore)
@MainActor
enum Notifier {
    static let d = UserDefaults.standard
    static func flag(_ k: String, _ def: Bool) -> Bool { d.object(forKey: k) as? Bool ?? def }

    static var gymOn: Bool { flag("notify.gym", true) }
    static var gymMin: Int { d.object(forKey: "notify.gymMin") as? Int ?? 60 }
    static var foodOn: Bool { flag("notify.food", false) }
    static var calOn: Bool { flag("notify.cal", true) }
    static var restOn: Bool { flag("notify.rest", true) }
    static var budgetOn: Bool { flag("notify.budget", true) }
    static func foodTime(_ slot: String) -> (Int, Int) {
        let def = ["breakfast": "08:30", "lunch": "13:00", "dinner": "19:30"][slot] ?? "12:00"
        let s = d.string(forKey: "notify.food.\(slot)") ?? def
        let p = s.split(separator: ":").compactMap { Int($0) }
        return p.count == 2 ? (p[0], p[1]) : (12, 0)
    }
    static func foodSlotOn(_ slot: String) -> Bool { flag("notify.food.\(slot).on", slot != "breakfast") }

    static func requestAuth() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    static func status() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    private static func replace(_ key: String, _ reqs: [UNNotificationRequest]) {
        let c = UNUserNotificationCenter.current()
        c.removePendingNotificationRequests(withIdentifiers: d.stringArray(forKey: key) ?? [])
        for r in reqs { c.add(r) }
        d.set(reqs.map(\.identifier), forKey: key)
    }

    private static func request(_ id: String, _ title: String, _ body: String, at: Date, thread: String) -> UNNotificationRequest {
        let c = UNMutableNotificationContent()
        c.title = title; c.body = body; c.sound = .default; c.threadIdentifier = thread
        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: at)
        return UNNotificationRequest(identifier: id, content: c, trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false))
    }

    /// alles neu planen (beim Start, beim Zurückkehren in die App und nach Änderungen)
    static func refreshAll(uid: String) async {
        if !calOn {
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: d.stringArray(forKey: "cal.notifIDs") ?? [])
            d.set([String](), forKey: "cal.notifIDs")
        }
        await refreshGym(uid: uid)
        await refreshFood(uid: uid)
    }

    // MARK: Training

    static func refreshGym(uid: String) async {
        guard gymOn else { replace("notify.gymIDs", []); return }
        let db = DB.root
        guard let sid = (try? await db.child("users/\(uid)/spaces/gym").getData())?.value as? String, !sid.isEmpty,
              let snap = try? await db.child("spaces/\(sid)").getData() else { return }
        let v = DB.dict(snap.value)
        let plan = DB.dict(v["workouts"]).compactMap { PlanEntry.parse($0.key, $0.value) }
        let names = DB.dict(v["templates"]).compactMap { k, x in WorkoutTemplate.parse(k, x).map { (k, $0) } }
        let tpls = Dictionary(uniqueKeysWithValues: names)
        let done = Set(DB.dict(v["sessions"]).compactMap { k, x -> String? in
            guard let s = TrainingSession.parse(k, x), s.by == uid else { return nil }
            return "\(s.date)|\(s.plan ?? s.tpl)"
        })
        scheduleGym(plan: plan, templates: tpls, done: done)
    }

    static func scheduleGym(plan: [PlanEntry], templates: [String: WorkoutTemplate], done: Set<String>) {
        guard gymOn else { replace("notify.gymIDs", []); return }
        var reqs: [UNNotificationRequest] = []
        let today = Calendar.current.startOfDay(for: Date())
        for k in 0..<14 {
            let day = Calendar.current.date(byAdding: .day, value: k, to: today)!
            let di = Gym.iso(day)
            for e in plan where e.occurs(on: di) {
                guard let t = templates[e.tpl], !done.contains("\(di)|\(e.id)"), !done.contains("\(di)|\(e.tpl)") else { continue }
                let start: Date
                if let tm = e.time, let h = Int(tm.prefix(2)), let m = Int(tm.suffix(2)) {
                    start = Calendar.current.date(bySettingHour: h, minute: m, second: 0, of: day)!
                } else {
                    start = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: day)!
                }
                let mins = e.alerts.isEmpty ? [e.time == nil ? 0 : gymMin] : e.alerts
                for (i, m) in mins.enumerated() {
                    let at = start.addingTimeInterval(TimeInterval(-m * 60))
                    guard at > Date(), reqs.count < 40 else { continue }
                    let when = e.time.map { m == 0 ? "Jetzt" : "Um \($0) Uhr" } ?? "Heute"
                    reqs.append(request("gym.\(e.id).\(di).\(i)", "\(t.title) 💪", "\(when) steht dein Training an · \(e.dur) Min.", at: at, thread: "gym"))
                }
            }
        }
        replace("notify.gymIDs", reqs)
    }

    // MARK: Essen

    static func refreshFood(uid: String) async {
        guard foodOn else { replace("notify.foodIDs", []); return }
        let from = Gym.iso(Date()), to = Gym.iso(Calendar.current.date(byAdding: .day, value: 7, to: Date())!)
        let snap = try? await DB.root.child("users/\(uid)/meals").queryOrderedByKey().queryStarting(atValue: from).queryEnding(atValue: to).getData()
        var filled: Set<String> = []
        for (di, slots) in DB.dict(snap?.value) { for (sl, items) in DB.dict(slots) where !DB.dict(items).isEmpty { filled.insert("\(di)|\(sl)") } }
        scheduleFood(filled: filled)
    }

    static func scheduleFood(filled: Set<String>) {
        guard foodOn else { replace("notify.foodIDs", []); return }
        var reqs: [UNNotificationRequest] = []
        let today = Calendar.current.startOfDay(for: Date())
        let texts = ["breakfast": ("Frühstück eintragen", "Was gab’s heute Morgen? Tippe, um es einzutragen."),
                     "lunch": ("Mittagessen eintragen", "Trag dein Mittagessen ein – so bleibt dein Tagesziel im Blick."),
                     "dinner": ("Abendessen eintragen", "Noch kurz das Abendessen eintragen, dann ist der Tag komplett.")]
        for k in 0..<7 {
            let day = Calendar.current.date(byAdding: .day, value: k, to: today)!
            let di = Gym.iso(day)
            for sl in ["breakfast", "lunch", "dinner"] where foodSlotOn(sl) && !filled.contains("\(di)|\(sl)") {
                let (h, m) = foodTime(sl)
                let at = Calendar.current.date(bySettingHour: h, minute: m, second: 0, of: day)!
                guard at > Date(), let t = texts[sl] else { continue }
                reqs.append(request("food.\(sl).\(di)", t.0 + " 🍽️", t.1, at: at, thread: "food"))
            }
        }
        replace("notify.foodIDs", reqs)
    }

    static func test() {
        let c = UNMutableNotificationContent()
        c.title = "Ours"; c.body = "So sehen deine Mitteilungen aus. 👋"; c.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "test", content: c,
                                                                     trigger: UNTimeIntervalNotificationTrigger(timeInterval: 3, repeats: false)))
    }
}

/// Mitteilungen auch zeigen, während die App offen ist
final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationDelegate()
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        notification.request.identifier == "gym.rest" ? [.banner, .sound] : [.banner, .list, .sound]
    }
}
