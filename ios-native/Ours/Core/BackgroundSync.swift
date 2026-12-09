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

    /// nächste Abrufzeit anmelden
    static func schedule() {
        let cal = Calendar.current, now = Date()
        let next = (0..<3).flatMap { day in slots.compactMap { h in
            cal.date(bySettingHour: h, minute: 2, second: 0, of: cal.date(byAdding: .day, value: day, to: now)!)
        } }.filter { $0 > now.addingTimeInterval(60) }.min() ?? now.addingTimeInterval(4 * 3600)
        let req = BGAppRefreshTaskRequest(identifier: taskID)
        req.earliestBeginDate = next
        try? BGTaskScheduler.shared.submit(req)
    }

    /// im Hintergrund ausführen
    @MainActor static func run() async {
        schedule()
        guard let uid = Auth.auth().currentUser?.uid else { return }
        let store = BudgetStore()
        await store.start(uid: uid)
        for _ in 0..<40 where !store.loaded { try? await Task.sleep(nanoseconds: 250_000_000) }
        guard !store.eb.isEmpty else { return }
        await store.sync(manual: false)
        notify(store)
    }

    /// jede neue Abrechnung als Mitteilung (nur wenn der Helfer nicht schon über die Webapp meldet)
    @MainActor static func notify(_ store: BudgetStore) {
        guard Notifier.flag("notify.tx", true), UserDefaults.standard.integer(forKey: "push.devices") == 0 else { return }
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
    }
}
