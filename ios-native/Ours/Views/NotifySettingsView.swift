import SwiftUI
import FirebaseAuth
import UserNotifications

/// Du → Mitteilungen
struct NotifySettingsView: View {
    @Environment(Session.self) private var session
    @Environment(\.scenePhase) private var phase
    @State private var status: UNAuthorizationStatus = .notDetermined
    @AppStorage("notify.gym") private var gym = true
    @AppStorage("notify.gymMin") private var gymMin = 60
    @AppStorage("notify.food") private var food = false
    @AppStorage("notify.food.breakfast.on") private var fBreak = false
    @AppStorage("notify.food.lunch.on") private var fLunch = true
    @AppStorage("notify.food.dinner.on") private var fDinner = true
    @AppStorage("notify.food.breakfast") private var tBreak = "08:30"
    @AppStorage("notify.food.lunch") private var tLunch = "13:00"
    @AppStorage("notify.food.dinner") private var tDinner = "19:30"
    @AppStorage("notify.cal") private var cal = true
    @AppStorage("notify.rest") private var rest = true
    @AppStorage("notify.budget") private var budget = true
    @AppStorage("notify.mail") private var mailOn = true
    @AppStorage("notify.tx") private var txOn = true
    @State private var pending = 0
    @State private var sent = false

    var body: some View {
        List {
            Section {
                HStack(spacing: 14) {
                    Image(systemName: status == .authorized ? "bell.badge.fill" : "bell.slash.fill")
                        .font(.title2).foregroundStyle(.white)
                        .frame(width: 48, height: 48)
                        .background(status == .authorized ? Color.red : Color.gray, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(status == .authorized ? "Mitteilungen sind an" : status == .denied ? "Mitteilungen sind aus" : "Mitteilungen erlauben")
                            .font(.headline)
                        Text(status == .authorized ? "\(pending) geplant für die nächsten Tage" : status == .denied ? "In den iPhone-Einstellungen für Ours einschalten." : "Damit Ours dich an Training, Termine und Essen erinnern kann.")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
                if status == .notDetermined {
                    Button("Erlauben") { Task { _ = await Notifier.requestAuth(); await refresh() } }
                } else if status == .denied {
                    Button("iPhone-Einstellungen öffnen") {
                        if let u = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(u) }
                    }
                } else {
                    Button(sent ? "Kommt gleich …" : "Test-Mitteilung senden") { Notifier.test(); sent = true }
                        .disabled(sent)
                }
            }

            Section {
                Toggle(isOn: $gym) { label("Training", "dumbbell.fill", OursPage.gym.color) }
                if gym {
                    Picker("Erinnern", selection: $gymMin) {
                        Text("Zur Startzeit").tag(0); Text("15 Min. vorher").tag(15); Text("30 Min. vorher").tag(30)
                        Text("1 Std. vorher").tag(60); Text("2 Std. vorher").tag(120)
                    }
                }
            } footer: {
                Text("Für Workouts in deinem Wochenplan. Workouts ohne Uhrzeit um 9 Uhr. Eigene Hinweise im Workout gehen vor. Erledigte Trainings werden nicht mehr gemeldet.")
            }

            Section {
                Toggle(isOn: $food) { label("Essen eintragen", "fork.knife", .orange) }
                if food {
                    slotRow("Frühstück", $fBreak, $tBreak)
                    slotRow("Mittagessen", $fLunch, $tLunch)
                    slotRow("Abendessen", $fDinner, $tDinner)
                }
            } footer: {
                Text("Nur wenn für die Mahlzeit noch nichts eingetragen ist.")
            }

            Section {
                Toggle(isOn: $mailOn) { label("Neue Mails", "envelope.fill", Color(hex: 0x2F72C4)) }
                Toggle(isOn: $txOn) { label("Neue Umsätze", "creditcard.fill", OursPage.budget.color) }
            } header: { Text("Im Hintergrund") } footer: {
                Text("Ours schaut im Hintergrund nach neuen Mails und Umsätzen und meldet sie – ganz ohne Webapp. Wann genau, entscheidet iOS (meist alle 15 Minuten bis wenige Stunden, häufiger, wenn du Ours oft nutzt). Damit das klappt: Einstellungen → Allgemein → Hintergrundaktualisierung für Ours an lassen. Sofort und zu festen Zeiten geht es erst mit einem Apple-Entwicklerkonto.")
            }

            BankPushSection()

            Section {
                Toggle(isOn: $budget) { label("Budget-Warnungen", "eurosign", OursPage.budget.color) }
            } footer: {
                Text("Wenn eine Kategorie 80 % oder 100 % ihres Budgets erreicht – einmal pro Zeitraum.")
            }

            Section {
                Toggle(isOn: $cal) { label("Kalender-Hinweise", "calendar", OursPage.calendar.color) }
                Toggle(isOn: $rest) { label("Pausentimer", "timer", .indigo) }
            } footer: {
                Text("Kalender: die Hinweise, die du bei Terminen einstellst. Stehen deine Termine im iPhone-Kalender, meldet der sich selbst. Pausentimer: wenn die Satzpause im Training vorbei ist.")
            }
        }
        .navigationTitle("Mitteilungen")
        .navigationBarTitleDisplayMode(.inline)
        .task { await refresh() }
        .onChange(of: phase) { _, p in if p == .active { Task { await refresh() } } }
        .onChange(of: [gym, food, fBreak, fLunch, fDinner, cal, rest]) { _, _ in reschedule() }
        .onChange(of: [tBreak, tLunch, tDinner]) { _, _ in reschedule() }
        .onChange(of: gymMin) { _, _ in reschedule() }
        .sensoryFeedback(.selection, trigger: [gym, food, cal, rest])
    }

    private func reschedule() {
        guard let uid = session.uid else { return }
        Task {
            if status == .notDetermined { _ = await Notifier.requestAuth() }
            await Notifier.refreshAll(uid: uid)
            NotificationCenter.default.post(name: .oursNotifyChanged, object: nil)
            await refresh()
        }
    }

    private func refresh() async {
        status = await Notifier.status()
        pending = await UNUserNotificationCenter.current().pendingNotificationRequests().filter { $0.identifier != "test" }.count
    }

    private func label(_ t: String, _ s: String, _ c: Color) -> some View {
        Label {
            Text(t)
        } icon: {
            Image(systemName: s).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 29, height: 29).background(c, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
    }

    private func slotRow(_ t: String, _ on: Binding<Bool>, _ time: Binding<String>) -> some View {
        HStack {
            Toggle(t, isOn: on)
            if on.wrappedValue {
                DatePicker("", selection: Binding(get: {
                    let p = time.wrappedValue.split(separator: ":").compactMap { Int($0) }
                    return Calendar.current.date(bySettingHour: p.first ?? 12, minute: p.last ?? 0, second: 0, of: Date()) ?? Date()
                }, set: { d in
                    let c = Calendar.current.dateComponents([.hour, .minute], from: d)
                    time.wrappedValue = String(format: "%02d:%02d", c.hour ?? 12, c.minute ?? 0)
                }), displayedComponents: .hourAndMinute)
                .labelsHidden()
                .fixedSize()
            }
        }
    }
}

extension Notification.Name {
    static let oursNotifyChanged = Notification.Name("oursNotifyChanged")
}


/// Umsätze als Mitteilung, auch wenn Ours zu ist: der Helfer ruft die Bank um 7, 14, 18 und 0 Uhr ab
/// und schickt jede Abrechnung als Web-Mitteilung an die Ours-Webapp auf dem Home-Bildschirm
/// (eine kostenlose App ohne Apple-Entwicklerkonto kann keine Mitteilungen von einem Server empfangen).
struct BankPushSection: View {
    @State private var devices: Int?
    @State private var banks = 0
    @State private var txOn = true
    @State private var busy = false
    @State private var msg: String?

    var body: some View {
        Section {
            Toggle(isOn: Binding(get: { txOn }, set: { v in txOn = v; Task { await call(["tx": v]) } })) {
                Label {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Jede Abrechnung melden")
                        Text("Abruf um 7, 14, 18 und 0 Uhr").font(.caption).foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: "creditcard.fill").font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                        .frame(width: 29, height: 29).background(OursPage.budget.color, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
            }
            if let devices {
                LabeledContent("Empfangsgeräte", value: devices == 0 ? "keins" : "\(devices)")
                LabeledContent("Bankverbindungen", value: banks == 0 ? "noch keine" : "\(banks)")
            }
            if devices == 0 {
                Link(destination: URL(string: "https://nkllasbus.github.io/OursApp/home.html")!) {
                    Label("Empfang einrichten (einmalig)", systemImage: "plus.app")
                }
            } else if devices != nil {
                Button("Test-Mitteilung über den Helfer") { Task { await test() } }.disabled(busy)
            }
            if let msg { Text(msg).font(.footnote).foregroundStyle(.secondary) }
        } header: {
            Text("Zusätzlich über die Webapp (optional)")
        } footer: {
            Text(devices == 0
                 ? "So geht's: Link oben in Safari öffnen → Teilen → „Zum Home-Bildschirm“ → die Ours-Webapp vom Home-Bildschirm starten, anmelden und unter Einstellungen → Mitteilungen erlauben. Danach einmal hier im Budget „Aktualisieren“ tippen, damit sich der Helfer die Bank merkt."
                 : banks == 0 ? "Tippe einmal im Budget auf „Aktualisieren“, damit sich der Helfer deine Bankverbindung merkt."
                 : "Der Helfer schaut viermal am Tag bei deiner Bank nach (mehr erlauben Banken ohne dich nicht) und meldet jede neue Abbuchung mit Kategorie und Rest-Budget.")
        }
        .task { await call([:]) }
    }

    private func token() async -> String? { try? await Auth.auth().currentUser?.getIDToken() }

    private func call(_ cats: [String: Bool]) async {
        guard let t = await token() else { return }
        busy = true; defer { busy = false }
        do {
            let d = try await Helper.post(["mode": "push-cats", "token": t, "cats": cats])
            devices = Int(DB.num(d["devices"])); banks = Int(DB.num(d["banks"]))
            UserDefaults.standard.set(devices ?? 0, forKey: "push.devices")
            txOn = (DB.dict(d["cats"])["tx"] as? Bool) ?? true
            msg = nil
        } catch {
            msg = error.localizedDescription.contains("Unbekannte") ? "Bitte zuerst den neuen Helfer-Code in Cloudflare einfügen." : error.localizedDescription
        }
    }

    private func test() async {
        guard let t = await token() else { return }
        busy = true; defer { busy = false }
        do { _ = try await Helper.post(["mode": "push-test", "token": t]); msg = "Gesendet – sie sollte gleich kommen." }
        catch { msg = error.localizedDescription }
    }
}
