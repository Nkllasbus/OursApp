import SwiftUI
import Charts
import UserNotifications

/// Sparziel (users/<uid>/fin/goals/<id>): {name, emoji, target, saved (Cent), by (Datum)}
struct SavingGoal: Identifiable, Hashable {
    let id: String
    var name: String, emoji: String, target: Int, saved: Int, by: String?
    static func parse(_ id: String, _ raw: Any?) -> SavingGoal? {
        let v = DB.dict(raw)
        guard let n = v["name"] as? String else { return nil }
        return SavingGoal(id: id, name: n, emoji: v["emoji"] as? String ?? "🎯", target: Int(DB.num(v["target"])), saved: Int(DB.num(v["saved"])), by: v["by"] as? String)
    }
    var left: Int { max(0, target - saved) }
    var perMonth: Int? {
        guard let by, left > 0 else { return nil }
        let cal = Calendar.current, d = Gym.date(by)
        let m = max(1, (cal.component(.year, from: d) - cal.component(.year, from: Date())) * 12 + cal.component(.month, from: d) - cal.component(.month, from: Date()))
        return Int((Double(left) / Double(m)).rounded(.up))
    }
}

/// Hinweis wie bei Finanzguru: doppelte Abbuchung, Preiserhöhung, Gebühren …
struct Insight: Identifiable, Hashable {
    let id: String
    let symbol: String
    let color: Color
    let title: String
    let text: String
    var tx: Transaction? = nil
    var notify = true
    static func == (a: Insight, b: Insight) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

/// Kontostand-Prognose bis zum Ende des Zeitraums
struct Forecast {
    let balance: Int        // Girokonten + PayPal jetzt
    let income: Int         // erwartete Einnahmen bis Zeitraumende
    let fixed: Int          // noch anstehende Verträge
    let variable: Int       // geschätzte übrige Ausgaben
    let end: Int            // erwarteter Stand am Ende
    let daysLeft: Int
    let upcoming: [(Contract, Date)]
}

extension BudgetStore {
    // MARK: Prognose

    func forecast() -> Forecast {
        let si = salaryInfo(), today = Gym.iso(Date()), cal = Calendar.current
        let giro = sortedAccounts.filter { [.giro, .wallet].contains(type($0)) }.reduce(0) { $0 + ($1.balance ?? 0) }
        let end = Gym.date(si.end)
        // Verträge, die bis zum Zeitraumende noch abgebucht werden
        var up: [(Contract, Date)] = []
        for c in contracts() where cancelled(c) == nil {
            var d = c.next
            while d <= end.addingTimeInterval(86400) {
                if Gym.iso(d) > today { up.append((c, d)) }
                guard let n = cal.date(byAdding: c.rhythm == "week" ? .day : .month, value: c.rhythm == "week" ? 7 : c.rhythm == "quarter" ? 3 : c.rhythm == "half" ? 6 : c.rhythm == "year" ? 12 : 1, to: d) else { break }
                d = n
            }
        }
        let fixed = up.reduce(0) { $0 + abs($1.0.avg) }
        // Gehalt schon da? sonst erwarten
        let gotSalary = allTx.contains { $0.amount > 0 && !$0.ex && cat($0) == "Gehalt" && $0.date >= si.start && $0.date <= today }
        let income = gotSalary ? 0 : si.amount
        // übrige Ausgaben: Durchschnitt pro Tag der letzten 60 Tage ohne Verträge
        let from = Gym.iso(cal.date(byAdding: .day, value: -60, to: Date())!)
        let contractTx = Set(contracts().flatMap { $0.txs.map(\.id) })
        let varSpend = allTx.filter { $0.amount < 0 && !$0.ex && $0.date >= from && $0.date <= today && !contractTx.contains($0.id) && !BudgetCats.noSpend.contains(cat($0)) }
            .reduce(0) { $0 - $1.amount }
        let daysLeft = max(0, Int(end.timeIntervalSince(cal.startOfDay(for: Date())) / 86400) + 1)
        let variable = Int(Double(varSpend) / 60.0 * Double(daysLeft))
        return Forecast(balance: giro, income: income, fixed: fixed, variable: variable, end: giro + income - fixed - variable,
                        daysLeft: daysLeft, upcoming: up.sorted { $0.1 < $1.1 })
    }

    /// Verträge in den nächsten 30 Tagen
    func upcoming(days: Int = 30) -> [(Contract, Date)] {
        let limit = Date().addingTimeInterval(Double(days) * 86400)
        return contracts().filter { cancelled($0) == nil && $0.next <= limit && $0.next >= Calendar.current.startOfDay(for: Date()) }
            .map { ($0, $0.next) }.sorted { $0.1 < $1.1 }
    }

    // MARK: Hinweise

    func insights() -> [Insight] {
        var out: [Insight] = []
        let cal = Calendar.current, today = Gym.iso(Date())
        let d30 = Gym.iso(cal.date(byAdding: .day, value: -30, to: Date())!), d14 = Gym.iso(cal.date(byAdding: .day, value: -14, to: Date())!)
        let recent = allTx.filter { $0.amount < 0 && !$0.ex && !$0.pending && $0.date >= d30 }
        // doppelte Abbuchung: gleicher Händler, gleicher Betrag, höchstens 3 Tage Abstand
        let byKey = Dictionary(grouping: recent) { "\(label($0).lowercased())|\($0.amount)" }
        for (_, list) in byKey where list.count >= 2 {
            let s = list.sorted { $0.date < $1.date }
            for i in 1..<s.count where Gym.dayNumber(s[i].date) - Gym.dayNumber(s[i - 1].date) <= 3 && s[i].src != "manual" {
                out.append(Insight(id: "dup.\(s[i].id)", symbol: "doc.on.doc.fill", color: .orange, title: "Doppelt abgebucht?",
                                   text: "\(label(s[i])) hat \(Money.text(s[i].amount)) zweimal abgebucht (\(Gym.date(s[i - 1].date).formatted(.dateTime.day().month())) und \(Gym.date(s[i].date).formatted(.dateTime.day().month()))).", tx: s[i]))
            }
        }
        // ungewöhnlich hoch: mehr als doppelt so viel wie sonst bei diesem Händler
        let all = Dictionary(grouping: allTx.filter { $0.amount < 0 && !$0.ex }) { label($0).lowercased() }
        for t in recent where t.date >= d14 && -t.amount >= 2000 {
            let prev = (all[label(t).lowercased()] ?? []).filter { $0.id != t.id && $0.date < t.date }.map { -$0.amount }.sorted()
            guard prev.count >= 3 else { continue }
            let med = prev[prev.count / 2]
            if -t.amount > med * 2 {
                out.append(Insight(id: "high.\(t.id)", symbol: "exclamationmark.circle.fill", color: BudgetCats.red, title: "Ungewöhnlich hoch",
                                   text: "\(label(t)): \(Money.text(t.amount)) – sonst meist um \(Money.text(-med)).", tx: t))
            }
        }
        // Gebühren und Zinsen
        for t in recent where t.date >= d14 {
            let n = (t.name + " " + t.text).lowercased()
            if cat(t) == "Gebühren" || n.range(of: #"entgelt|gebühr|kontoführung|sollzins|dispo|überziehung"#, options: .regularExpression) != nil {
                out.append(Insight(id: "fee.\(t.id)", symbol: "eurosign.circle.fill", color: .orange, title: "Gebühr abgebucht",
                                   text: "\(label(t)): \(Money.text(t.amount)). Lohnt sich ein günstigeres Konto?", tx: t))
            }
        }
        // Verträge: teurer geworden, neu erkannt
        for c in contracts() where cancelled(c) == nil {
            if let r = c.raise {
                out.append(Insight(id: "raise.\(c.key).\(r.to)", symbol: "arrow.up.right.circle.fill", color: .orange, title: "\(c.name) ist teurer geworden",
                                   text: "\(Money.text(r.from)) → \(Money.text(r.to)) (\(c.rhythmLabel)). Das sind \(Money.text(abs(r.to - r.from) * ["week": 52, "month": 12, "quarter": 4, "half": 2, "year": 1][c.rhythm, default: 12])) mehr im Jahr."))
            }
            if c.isNew {
                out.append(Insight(id: "new.\(c.key)", symbol: "sparkles", color: .blue, title: "Neuer Vertrag erkannt",
                                   text: "\(c.name): \(Money.text(c.avg)) \(c.rhythmLabel.lowercased()). Brauchst du ihn wirklich?"))
            }
        }
        // Prognose: wird es knapp?
        let f = forecast()
        if f.end < 0 && f.daysLeft > 0 {
            out.append(Insight(id: "low.\(salaryInfo().start).\(f.end / 5000)", symbol: "chart.line.downtrend.xyaxis", color: BudgetCats.red, title: "Es könnte knapp werden",
                               text: "Bis zum \(Gym.date(salaryInfo().end).formatted(.dateTime.day().month())) rutscht dein Konto voraussichtlich auf \(Money.text(f.end))."))
        }
        // Budgets fast aufgebraucht
        let si = salaryInfo(), sp = periodSpend(si)
        for (c, b) in budgets where b > 0 {
            let v = sp[c] ?? 0
            if v >= b { out.append(Insight(id: "bud100.\(si.start).\(c)", symbol: "chart.pie.fill", color: BudgetCats.red, title: "Budget \(c) aufgebraucht", text: "\(Money.text(v)) von \(Money.text(b)) ausgegeben.", notify: false)) }
            else if Double(v) >= Double(b) * 0.8 { out.append(Insight(id: "bud80.\(si.start).\(c)", symbol: "chart.pie", color: .orange, title: "Budget \(c) fast aufgebraucht", text: "Noch \(Money.text(b - v)) bis zum \(Gym.date(si.end).formatted(.dateTime.day().month())).", notify: false)) }
        }
        let gone = Set(UserDefaults.standard.stringArray(forKey: "insight.gone.\(uid)") ?? [])
        _ = today
        return out.filter { !gone.contains($0.id) }
    }

    func dismiss(_ i: Insight) {
        var gone = UserDefaults.standard.stringArray(forKey: "insight.gone.\(uid)") ?? []
        gone.append(i.id)
        UserDefaults.standard.set(Array(gone.suffix(500)), forKey: "insight.gone.\(uid)")
    }

    /// neue Hinweise einmal als Mitteilung (Hintergrund-Abruf)
    func notifyInsights() {
        let d = UserDefaults.standard, key = "insight.sent.\(uid)"
        var sent = Set(d.stringArray(forKey: key) ?? [])
        for i in insights() where i.notify && !sent.contains(i.id) {
            let c = UNMutableNotificationContent()
            c.title = i.title; c.body = i.text; c.sound = .default; c.threadIdentifier = "insight"
            UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "ins.\(i.id)", content: c, trigger: nil))
            sent.insert(i.id)
        }
        d.set(Array(sent.suffix(500)), forKey: key)
    }

    // MARK: Verlauf für die Analyse

    func lastMonths(_ n: Int = 12) -> [(Date, Int, Int)] {
        let cal = Calendar.current
        return (0..<n).reversed().map { k in
            let d = cal.date(byAdding: .month, value: -k, to: Date())!
            let t = totals(year: cal.component(.year, from: d), month: cal.component(.month, from: d))
            return (d, t.inc, t.out)
        }
    }
}

// MARK: - Karten für die Übersicht

/// Prognose: so viel ist bis zum Zeitraumende frei
struct ForecastCard: View {
    let store: BudgetStore
    @State private var details = false

    var body: some View {
        let f = store.forecast()
        Card {
            HStack {
                Text("PROGNOSE").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Spacer()
                Button(details ? "Weniger" : "Wie gerechnet?") { withAnimation(.snappy) { details.toggle() } }.font(.caption.weight(.semibold))
            }
            Text(Money.text(f.end)).font(.system(size: 30, weight: .bold)).foregroundStyle(f.end < 0 ? BudgetCats.red : Color.primary)
            Text("voraussichtlich am \(Gym.date(store.salaryInfo().end).formatted(.dateTime.day().month(.wide))) auf deinem Konto")
                .font(.subheadline).foregroundStyle(.secondary)
            if f.end > 0 && f.daysLeft > 0 {
                Label("Frei verfügbar: \(Money.text(f.end / max(1, f.daysLeft))) pro Tag", systemImage: "leaf.fill")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(BudgetCats.green)
            }
            if details {
                VStack(spacing: 6) {
                    row("Girokonten & PayPal jetzt", f.balance)
                    if f.income > 0 { row("+ erwartetes Gehalt", f.income) }
                    row("− noch anstehende Verträge (\(f.upcoming.count))", -f.fixed)
                    row("− übrige Ausgaben (geschätzt, \(f.daysLeft) Tage)", -f.variable)
                }
                .font(.caption)
                .transition(.opacity)
            }
        }
    }

    private func row(_ l: String, _ v: Int) -> some View {
        HStack { Text(l).foregroundStyle(.secondary); Spacer(); Text(Money.text(v)).monospacedDigit() }
    }
}

/// Hinweise: doppelte Abbuchungen, Preiserhöhungen, Gebühren …
struct InsightsCard: View {
    let store: BudgetStore
    @Binding var openTx: Transaction?
    @State private var tick = 0

    var body: some View {
        let list = store.insights()
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Hinweise").font(.title3.bold())
                    Text("\(list.count)").font(.caption.weight(.bold)).foregroundStyle(.white)
                        .padding(.horizontal, 7).padding(.vertical, 2).background(Color.orange, in: Capsule())
                }
                ForEach(list.prefix(6)) { i in
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: i.symbol).font(.title3).foregroundStyle(i.color).frame(width: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(i.title).font(.subheadline.weight(.semibold))
                            Text(i.text).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                            if let t = i.tx { Button("Umsatz ansehen") { openTx = t }.font(.caption.weight(.semibold)) }
                        }
                        Spacer(minLength: 0)
                        Button { store.dismiss(i); tick += 1 } label: { Image(systemName: "xmark").font(.caption.weight(.bold)).foregroundStyle(.tertiary) }
                            .buttonStyle(.plain)
                    }
                    .padding(12)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
            }
            .id(tick)
            .sensoryFeedback(.selection, trigger: tick)
        }
    }
}

/// Demnächst abgebucht (nächste 30 Tage)
struct UpcomingCard: View {
    let store: BudgetStore
    var body: some View {
        let up = store.upcoming()
        if !up.isEmpty {
            Card {
                HStack {
                    Text("DEMNÄCHST").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Spacer()
                    Text("\(Money.text(-up.reduce(0) { $0 + abs($1.0.avg) })) in 30 Tagen").font(.caption).foregroundStyle(.secondary)
                }
                ForEach(Array(up.prefix(6).enumerated()), id: \.offset) { _, item in
                    let c = item.0, d = item.1
                    HStack(spacing: 10) {
                        Image(systemName: store.symbol(c.cat)).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                            .frame(width: 26, height: 26).background(store.tint(c.cat), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                        VStack(alignment: .leading, spacing: 0) {
                            Text(c.name).font(.subheadline).lineLimit(1)
                            Text(Calendar.current.isDateInToday(d) ? "heute" : Calendar.current.isDateInTomorrow(d) ? "morgen" : d.formatted(.dateTime.weekday(.abbreviated).day().month()))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(Money.text(-abs(c.avg))).font(.subheadline.monospacedDigit())
                    }
                }
            }
        }
    }
}

/// Sparziele
struct GoalsCard: View {
    let store: BudgetStore
    @State private var edit: SavingGoal?
    @State private var add = false

    var body: some View {
        Card {
            HStack {
                Text("SPARZIELE").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Spacer()
                Button { add = true } label: { Image(systemName: "plus.circle.fill").font(.title3) }
            }
            if store.goals.isEmpty {
                Text("Leg ein Sparziel an, z. B. Urlaub, neues Handy oder Notgroschen.").font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(store.goals) { g in
                Button { edit = g } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("\(g.emoji) \(g.name)").foregroundStyle(.primary)
                            Spacer()
                            Text("\(Money.text(g.saved)) / \(Money.text(g.target))").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                        }
                        ProgressView(value: g.target > 0 ? min(1, Double(g.saved) / Double(g.target)) : 0).tint(BudgetCats.green)
                        Text(g.left == 0 ? "Ziel erreicht! 🎉" : "noch \(Money.text(g.left))" + (g.perMonth.map { " · \(Money.text($0)) pro Monat bis \(Gym.date(g.by!).formatted(.dateTime.month(.abbreviated).year()))" } ?? ""))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .sheet(item: $edit) { g in GoalSheet(store: store, goal: g) }
        .sheet(isPresented: $add) { GoalSheet(store: store, goal: nil) }
    }
}

struct GoalSheet: View {
    let store: BudgetStore
    let goal: SavingGoal?
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var emoji = "🎯"
    @State private var target = ""
    @State private var saved = ""
    @State private var hasDate = false
    @State private var by = Calendar.current.date(byAdding: .month, value: 6, to: Date())!
    @State private var filled = false
    private static let emojis = ["🎯", "🏖️", "📱", "🚗", "🏠", "💍", "🎓", "🛟", "🎁", "💻", "🚲", "✈️"]

    private func cents(_ s: String) -> Int? { Double(s.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".")).map { Int(($0 * 100).rounded()) } }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name, z. B. Urlaub", text: $name)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack { ForEach(Self.emojis, id: \.self) { e in
                            Text(e).font(.title2).padding(6).background(emoji == e ? Color(.tertiarySystemFill) : .clear, in: Circle()).onTapGesture { emoji = e }
                        } }
                    }
                }
                Section("Beträge") {
                    HStack { Text("Ziel"); Spacer(); TextField("0,00", text: $target).keyboardType(.decimalPad).multilineTextAlignment(.trailing); Text("€") }
                    HStack { Text("Schon gespart"); Spacer(); TextField("0,00", text: $saved).keyboardType(.decimalPad).multilineTextAlignment(.trailing); Text("€") }
                    HStack {
                        ForEach([10, 50, 100], id: \.self) { v in
                            Button("+\(v) €") { saved = String(format: "%.2f", Double((cents(saved) ?? 0) + v * 100) / 100).replacingOccurrences(of: ".", with: ",") }
                                .buttonStyle(.bordered).buttonBorderShape(.capsule)
                        }
                    }
                }
                Section {
                    Toggle("Bis zu einem Datum", isOn: $hasDate)
                    if hasDate { DatePicker("Bis", selection: $by, in: Date()..., displayedComponents: .date) }
                } footer: { Text("Dann zeigt Ours, wie viel du jeden Monat zurücklegen solltest.") }
                if let g = goal {
                    Section { Button("Sparziel löschen", role: .destructive) { store.deleteGoal(g); dismiss() } }
                }
            }
            .navigationTitle(goal == nil ? "Neues Sparziel" : goal!.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") {
                        store.saveGoal(SavingGoal(id: goal?.id ?? "g" + String(Int(Date().timeIntervalSince1970), radix: 36), name: name.trimmingCharacters(in: .whitespaces),
                                                  emoji: emoji, target: cents(target) ?? 0, saved: cents(saved) ?? 0, by: hasDate ? Gym.iso(by) : nil))
                        dismiss()
                    }
                    .bold().disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || (cents(target) ?? 0) <= 0)
                }
            }
            .onAppear {
                guard !filled else { return }
                filled = true
                if let g = goal {
                    name = g.name; emoji = g.emoji
                    target = String(format: "%.2f", Double(g.target) / 100).replacingOccurrences(of: ".", with: ",")
                    saved = String(format: "%.2f", Double(g.saved) / 100).replacingOccurrences(of: ".", with: ",")
                    if let b = g.by { hasDate = true; by = Gym.date(b) }
                }
            }
        }
    }
}

// MARK: - Kündigen

/// Kündigungsschreiben erstellen (zum Teilen, per Mail oder Ausdrucken) und Kündigung vermerken
struct CancelSheet: View {
    let store: BudgetStore
    let contract: Contract
    @Environment(\.dismiss) private var dismiss
    @AppStorage("cancel.name") private var name = ""
    @AppStorage("cancel.street") private var street = ""
    @AppStorage("cancel.city") private var city = ""
    @AppStorage("cancel.email") private var myMail = ""
    @State private var number = ""
    @State private var toMail = ""
    @State private var asap = true
    @State private var date = Calendar.current.date(byAdding: .month, value: 1, to: Date())!

    private var letter: String {
        let today = Date().formatted(.dateTime.day().month(.wide).year())
        let when = asap ? "zum nächstmöglichen Zeitpunkt" : "zum \(date.formatted(.dateTime.day().month(.wide).year()))"
        return """
        \(name)
        \(street)
        \(city)\(myMail.isEmpty ? "" : "\n" + myMail)

        \(contract.name)

        \(city.split(separator: " ").last.map(String.init) ?? ""), \(today)

        Kündigung meines Vertrags\(number.isEmpty ? "" : " – Kunden-/Vertragsnummer \(number)")

        Sehr geehrte Damen und Herren,

        hiermit kündige ich meinen Vertrag \(when).

        Bitte bestätigen Sie mir die Kündigung und das Vertragsende schriftlich\(myMail.isEmpty ? "" : " an \(myMail)"). Einer weiteren Nutzung meiner Daten zu Werbezwecken widerspreche ich. Eine erteilte Einzugsermächtigung (SEPA-Lastschrift) widerrufe ich zum Vertragsende.

        Mit freundlichen Grüßen
        \(name)
        """
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Dein Name", text: $name).textContentType(.name)
                    TextField("Straße und Hausnummer", text: $street).textContentType(.fullStreetAddress)
                    TextField("PLZ und Ort", text: $city)
                    TextField("Deine E-Mail (für die Bestätigung)", text: $myMail).keyboardType(.emailAddress).textInputAutocapitalization(.never)
                } header: { Text("Absender") } footer: { Text("Wird auf diesem Gerät gemerkt.") }
                Section("Vertrag") {
                    TextField("Kunden- oder Vertragsnummer", text: $number)
                    Toggle("Zum nächstmöglichen Zeitpunkt", isOn: $asap)
                    if !asap { DatePicker("Zum", selection: $date, in: Date()..., displayedComponents: .date) }
                    TextField("E-Mail des Anbieters (falls bekannt)", text: $toMail).keyboardType(.emailAddress).textInputAutocapitalization(.never)
                }
                Section("Vorschau") { Text(letter).font(.footnote).textSelection(.enabled) }
                Section {
                    ShareLink(item: letter) { Label("Teilen, drucken oder als PDF sichern", systemImage: "square.and.arrow.up") }
                    Button { mail() } label: { Label("Per E-Mail senden", systemImage: "envelope") }
                    Button { UIPasteboard.general.string = letter } label: { Label("Text kopieren", systemImage: "doc.on.doc") }
                } footer: {
                    Text("Tipp: Kündigungen am besten per E-Mail mit Lesebestätigung, über das Kündigungsformular des Anbieters („Vertrag hier kündigen“-Button, Pflicht in Deutschland) oder per Einschreiben verschicken.")
                }
                Section {
                    if let c = store.cancelled(contract) {
                        LabeledContent("Gekündigt am", value: Gym.date(c).formatted(.dateTime.day().month().year()))
                        Button("Kündigung zurücknehmen", role: .destructive) { store.setCancelled(contract, nil) }
                    } else {
                        Button { store.setCancelled(contract, Gym.iso(Date())); dismiss() } label: { Label("Als gekündigt markieren", systemImage: "checkmark.seal") }
                    }
                } footer: { Text("Gekündigte Verträge zählen nicht mehr zur Prognose.") }
            }
            .navigationTitle("\(contract.name) kündigen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
            .onAppear { if name.isEmpty { name = Session.displayName } }
        }
    }

    private func mail() {
        var c = URLComponents(); c.scheme = "mailto"; c.path = toMail
        c.queryItems = [.init(name: "subject", value: "Kündigung meines Vertrags" + (number.isEmpty ? "" : " – \(number)")), .init(name: "body", value: letter)]
        if let u = c.url { UIApplication.shared.open(u) }
    }
}

/// Einnahmen und Ausgaben der letzten 12 Monate
struct YearChartCard: View {
    let store: BudgetStore
    var body: some View {
        let data = store.lastMonths()
        Card {
            Text("12 MONATE").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            Chart {
                ForEach(data, id: \.0) { d, inc, out in
                    BarMark(x: .value("Monat", d, unit: .month), y: .value("Betrag", Double(inc) / 100))
                        .foregroundStyle(by: .value("Art", "Einnahmen")).position(by: .value("Art", "Einnahmen"))
                    BarMark(x: .value("Monat", d, unit: .month), y: .value("Betrag", Double(out) / 100))
                        .foregroundStyle(by: .value("Art", "Ausgaben")).position(by: .value("Art", "Ausgaben"))
                }
            }
            .chartForegroundStyleScale(["Einnahmen": BudgetCats.green, "Ausgaben": BudgetCats.red])
            .chartXAxis { AxisMarks(values: .stride(by: .month, count: 2)) { _ in AxisValueLabel(format: .dateTime.month(.narrow)) } }
            .frame(height: 170)
            let avgOut = data.map(\.2).reduce(0, +) / max(1, data.filter { $0.2 > 0 }.count)
            let avgIn = data.map(\.1).reduce(0, +) / max(1, data.filter { $0.1 > 0 }.count)
            Text("Im Schnitt \(Money.text(avgIn)) rein, \(Money.text(avgOut)) raus pro Monat · Sparquote \(avgIn > 0 ? Int(Double(avgIn - avgOut) / Double(avgIn) * 100) : 0) %")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}
