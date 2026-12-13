import SwiftUI
import BackgroundTasks
import UserNotifications
import FirebaseAuth

/// Im Hintergrund (wenn iOS es erlaubt): Bank abrufen und neue Umsätze als Mitteilung melden.
/// iOS entscheidet selbst, wann die App kurz aufwachen darf – angefragt wird um 7, 14, 18 und 0 Uhr.
/// Zuverlässig zu festen Zeiten ist nur der Helfer in Cloudflare (Mitteilungen über die Webapp).
enum BackgroundSync {
    static let taskID = "de.nkllasbus.ours.refresh"
    private static let slots = [0, 7, 14, 18]

    /// letzter Bank-Zeitpunkt (7/14/18/0 Uhr), der schon vorbei ist
    static func lastSlot(_ now: Date = Date()) -> Date {
        let cal = Calendar.current
        return (0...1).flatMap { d in slots.compactMap { h in cal.date(bySettingHour: h, minute: 0, second: 0, of: cal.date(byAdding: .day, value: -d, to: now)!) } }
            .filter { $0 <= now }.max() ?? now
    }

    /// nächste Abrufzeit anmelden: für Mails alle ~15 Minuten (iOS entscheidet selbst, wann wirklich), die Bank nur zu den festen Zeiten
    static func schedule() {
        let cal = Calendar.current, now = Date()
        let slot = (0..<3).flatMap { day in slots.compactMap { h in
            cal.date(bySettingHour: h, minute: 2, second: 0, of: cal.date(byAdding: .day, value: day, to: now)!)
        } }.filter { $0 > now.addingTimeInterval(60) }.min() ?? now.addingTimeInterval(4 * 3600)
        let mail = Gmail.accounts.isEmpty ? slot : now.addingTimeInterval(15 * 60)
        let next = min(slot, mail)
        let req = BGAppRefreshTaskRequest(identifier: taskID)
        req.earliestBeginDate = next
        try? BGTaskScheduler.shared.submit(req)
    }

    /// im Hintergrund ausführen
    @MainActor static func run() async {
        schedule()
        guard let uid = Auth.auth().currentUser?.uid else { return }
        await checkMail()
        // Bank nur einmal je Zeitfenster abrufen (Banken erlauben ohne dich höchstens 4 Abrufe am Tag)
        let d = UserDefaults.standard
        guard d.double(forKey: "bg.bankAt") < lastSlot().timeIntervalSince1970 else { return }
        d.set(Date().timeIntervalSince1970, forKey: "bg.bankAt")
        let store = BudgetStore()
        await store.start(uid: uid)
        for _ in 0..<40 where !store.loaded { try? await Task.sleep(nanoseconds: 250_000_000) }
        guard !store.eb.isEmpty else { return }
        await store.sync(manual: false)
        notify(store)
    }

    /// jede neue Abrechnung als Mitteilung (nur wenn der Helfer nicht schon über die Webapp meldet)
    @MainActor static func notify(_ store: BudgetStore) {
        guard Notifier.flag("notify.tx", true) else { return }
        let si = store.salaryInfo(), spend = store.periodSpend(si)
        for (i, t) in store.lastNew.prefix(12).enumerated() {
            let c = UNMutableNotificationContent()
            c.title = "\(t.1 < 0 ? "💳" : "💰") \(Money.text(t.1)) · \(t.0.isEmpty ? "Umsatz" : t.0)"
            if t.1 < 0, let tx = store.allTx.first(where: { $0.amount == t.1 && $0.date == t.2 }) {
                let cat = store.cat(tx), b = store.budgets[cat] ?? 0
                c.body = b > 0 ? "\(cat) · noch \(Money.text(b - (spend[cat] ?? 0))) im Budget" : cat
            } else { c.body = t.1 < 0 ? "Abbuchung" : "Gutschrift" }
            c.sound = .default; c.threadIdentifier = "tx"
            UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "tx.\(t.2).\(t.1).\(i).\(Int(Date().timeIntervalSince1970))", content: c, trigger: nil))
        }
        store.checkBudgetAlerts()
        store.notifyInsights()
        store.notifyReportAndAlarms()
    }

    /// neue Mails im Eingang als Mitteilung von Ours (ohne Webapp)
    @MainActor static func checkMail() async {
        guard Notifier.flag("notify.mail", true) else { return }
        let d = UserDefaults.standard
        for a in Gmail.accounts {
            let key = "bg.mailSeen.\(a)"
            let first = d.object(forKey: key) == nil
            var seen = Set(d.stringArray(forKey: key) ?? [])
            guard let res = try? await Gmail.shared.list(a, label: "INBOX", q: "newer_than:2d", pageToken: nil, max: 15) else { continue }
            let ids = res.0
            let fresh = ids.filter { !seen.contains($0) }
            if !first {
                for id in fresh.prefix(6) {
                    guard let raw = try? await Gmail.shared.metadata(a, id), let m = MailItem.parse(raw, acct: a), m.unread else { continue }
                    let c = UNMutableNotificationContent()
                    c.title = "✉️ " + m.fromName
                    c.body = m.subject
                    c.subtitle = Gmail.accounts.count > 1 ? a : ""
                    c.sound = .default; c.threadIdentifier = "mail." + a
                    try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "mail.\(id)", content: c, trigger: nil))
                }
            }
            for id in ids { seen.insert(id) }
            d.set(Array(seen.suffix(300)), forKey: key)
        }
    }
}
