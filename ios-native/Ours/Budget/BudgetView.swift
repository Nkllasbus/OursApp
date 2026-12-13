import SwiftUI
import Charts

/// Budget wie Finanzguru: eine Übersicht aus Karten, Antippen öffnet Verträge, Budgets, Analyse, Umsätze
struct BudgetView: View {
    @Environment(Session.self) private var session
    @State private var store = BudgetStore()
    @State private var openTx: Transaction?
    @State private var addExpense = false
    @State private var connectBank = false
    @State private var pickCSV = false
    @State private var csvData: CSVRef?

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if let m = store.message {
                    Text(m).font(.subheadline).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                }
                if !store.loaded {
                    ProgressView().padding(.top, 40)
                } else {
                    BudgetHomeView(store: store, openTx: $openTx)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 30)
        }
        .background(Color(.systemGroupedBackground))
        .refreshable { await store.refresh() }
        .navigationTitle("Budget")
        .tint(BudgetCats.green)
        .task {
            if let uid = session.uid { await store.start(uid: uid) }
            // automatisch aktualisieren, wenn der letzte Abruf älter als 30 Minuten ist
            for _ in 0..<20 where !store.loaded { try? await Task.sleep(nanoseconds: 250_000_000) }
            if !store.eb.isEmpty && DB.nowMs - store.lastSyncAt > 30 * 60_000 { await store.sync(manual: false) }
        }
        .onChange(of: store.rawTx.count) { store.checkBudgetAlerts() }
        .sheet(item: $openTx) { t in TxSheet(store: store, tx: t) }
        .navigationDestination(for: TxFilter.self) { f in TxListView(store: store, filter: f) }
        .navigationDestination(for: BudgetRoute.self) { r in BudgetPage(store: store, route: r) }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    if store.budgetSid != nil { Button("Ausgabe eintragen", systemImage: "square.and.pencil") { addExpense = true } }
                    Button("Konto verbinden", systemImage: "building.columns") { connectBank = true }
                    Button("CSV importieren", systemImage: "doc.text") { pickCSV = true }
                } label: { Image(systemName: "plus") }
            }
        }
        .sheet(isPresented: $addExpense) { ExpenseSheet(store: store, tx: nil) }
        .sheet(isPresented: $connectBank) { BankConnectSheet(store: store) }
        .sheet(item: $csvData) { ref in CSVImportSheet(store: store, data: ref.data) }
        .fileImporter(isPresented: $pickCSV, allowedContentTypes: [.commaSeparatedText, .plainText, .text, .data]) { res in
            guard case .success(let url) = res else { return }
            let ok = url.startAccessingSecurityScopedResource()
            defer { if ok { url.stopAccessingSecurityScopedResource() } }
            if let d = try? Data(contentsOf: url), let c = BudgetStore.readCSV(d, fileName: url.lastPathComponent), !c.body.isEmpty {
                csvData = CSVRef(data: c)
            } else {
                store.message = "In der Datei wurden keine Umsätze gefunden."
            }
        }
    }
}

struct CSVRef: Identifiable { let id = UUID(); let data: BudgetStore.CSVData }

/// Welche Umsätze die Liste zeigt (alle oder ein Konto)
struct TxFilter: Hashable { let account: String? }

struct Card<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

// MARK: - Übersicht

/// Unterseiten der Übersicht
enum BudgetRoute: Hashable { case contracts, budgets, analysis }

struct BudgetPage: View {
    let store: BudgetStore
    let route: BudgetRoute
    @State private var openTx: Transaction?
    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                switch route {
                case .contracts: ContractsView(store: store)
                case .budgets: BudgetPlanView(store: store, openTx: $openTx)
                case .analysis: BudgetStatsView(store: store, openTx: $openTx)
                }
            }
            .padding(.horizontal, 16).padding(.bottom, 30)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(route == .contracts ? "Verträge" : route == .budgets ? "Budgets" : "Analyse")
        .sheet(item: $openTx) { t in TxSheet(store: store, tx: t) }
    }
}

struct BudgetHomeView: View {
    let store: BudgetStore
    @Binding var openTx: Transaction?

    var body: some View {
        VStack(spacing: 16) {
            ForEach(Array(store.eb.keys), id: \.self) { k in
                if let vu = store.eb[k]?["validUntil"] as? String, let d = ISO8601DateFormatter().date(from: vu), d.timeIntervalSinceNow / 86400 < 14 {
                    Label("Die Freigabe für \(store.eb[k]?["bank"] as? String ?? "deine Bank") \(d < Date() ? "ist abgelaufen" : "läuft bald ab"). Verbinde sie über „+“ → Konto verbinden neu.",
                          systemImage: "exclamationmark.triangle.fill")
                        .font(.subheadline).foregroundStyle(.orange)
                }
            }
            BalanceHeader(store: store)
            ReportCard(store: store)
            InsightsCard(store: store, openTx: $openTx)
            ForecastCard(store: store)
            SpendingTeaser(store: store)
            ContractsTeaser(store: store)
            BudgetsTeaser(store: store)
            GoalsCard(store: store)
            RecentTxCard(store: store, openTx: $openTx)
        }
    }
}

/// Gesamtsaldo und Konten zum Wischen
struct BalanceHeader: View {
    let store: BudgetStore
    var body: some View {
        let accs = store.sortedAccounts
        let total = accs.reduce(0) { $0 + ($1.balance ?? 0) }
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text("Gesamtsaldo").font(.subheadline).foregroundStyle(.secondary)
                    Spacer()
                    if store.syncing { ProgressView().controlSize(.small) }
                    else if store.lastSyncAt > 0 { Text(ago(store.lastSyncAt)).font(.caption).foregroundStyle(.secondary) }
                }
                Text(Money.text(total)).font(.system(size: 40, weight: .bold)).foregroundStyle(total < 0 ? BudgetCats.red : Color.primary)
                    .contentTransition(.numericText())
            }
            if accs.isEmpty {
                Text("Noch kein Konto. Verbinde deine Bank oder importiere eine CSV-Datei über „+“.").font(.subheadline).foregroundStyle(.secondary)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(accs) { a in
                        NavigationLink(value: TxFilter(account: a.id)) {
                            VStack(alignment: .leading, spacing: 8) {
                                AccountLogo(store: store, account: a, size: 34)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(a.name).font(.caption.weight(.semibold)).foregroundStyle(.primary).lineLimit(1)
                                    Text(store.type(a).label).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                                }
                                Text(a.balance.map { Money.text($0) } ?? "–").font(.subheadline.weight(.bold).monospacedDigit())
                                    .foregroundStyle((a.balance ?? 0) < 0 ? BudgetCats.red : Color.primary)
                            }
                            .padding(12)
                            .frame(width: 140, alignment: .leading)
                            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        }
                        .buttonStyle(PressStyle())
                        .contextMenu {
                            Picker("Kontoart", selection: Binding(get: { store.type(a) }, set: { store.setType(a, $0) })) {
                                ForEach(AccountType.allCases) { Label($0.label, systemImage: $0.symbol).tag($0) }
                            }
                        }
                    }
                }
            }
        }
    }

    private func ago(_ t: Double) -> String {
        let m = Int((DB.nowMs - t) / 60000)
        return m < 1 ? "gerade eben" : m < 60 ? "vor \(m) Min." : m < 1440 ? "vor \(m / 60) Std." : "vor \(m / 1440) Tagen"
    }
}

/// Teaser-Karte mit „Alle anzeigen“-Kopf
struct TeaserCard<Content: View>: View {
    let title: String
    let route: BudgetRoute
    @ViewBuilder let content: Content
    var body: some View {
        NavigationLink(value: route) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(title).font(.title3.bold()).foregroundStyle(.primary)
                    Spacer()
                    Image(systemName: "chevron.right").font(.subheadline.weight(.semibold)).foregroundStyle(.tertiary)
                }
                content
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(PressStyle())
    }
}

/// Ausgaben im Zeitraum als Ring nach Kategorie
struct SpendingTeaser: View {
    let store: BudgetStore
    var body: some View {
        let si = store.salaryInfo(), sp = store.periodSpend(si)
            .filter { !BudgetCats.income.contains($0.key) && !BudgetCats.noSpend.contains($0.key) && $0.value > 0 }
        let sorted = sp.sorted { $0.value > $1.value }, total = sorted.reduce(0) { $0 + $1.value }
        TeaserCard(title: "Ausgaben", route: .analysis) {
            HStack(spacing: 16) {
                ZStack {
                    Chart(sorted, id: \.key) { c in
                        SectorMark(angle: .value("Betrag", c.value), innerRadius: .ratio(0.62), angularInset: 1.5)
                            .foregroundStyle(store.tint(c.key)).cornerRadius(3)
                    }
                    .frame(width: 112, height: 112)
                    VStack(spacing: 0) {
                        Text(Money.text(total)).font(.subheadline.weight(.bold).monospacedDigit()).minimumScaleFactor(0.6).lineLimit(1)
                        Text("seit \(Gym.date(si.start).formatted(.dateTime.day().month(.abbreviated)))").font(.caption2).foregroundStyle(.secondary)
                    }
                    .frame(width: 76)
                }
                VStack(alignment: .leading, spacing: 6) {
                    if sorted.isEmpty { Text("Noch keine Ausgaben in diesem Zeitraum.").font(.subheadline).foregroundStyle(.secondary) }
                    ForEach(sorted.prefix(4), id: \.key) { c in
                        HStack(spacing: 6) {
                            Circle().fill(store.tint(c.key)).frame(width: 8, height: 8)
                            Text(c.key).font(.caption).foregroundStyle(.primary).lineLimit(1)
                            Spacer(minLength: 4)
                            Text(Money.text(c.value)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }
}

/// Verträge: Summe und die nächsten Abbuchungen
struct ContractsTeaser: View {
    let store: BudgetStore
    var body: some View {
        let list = store.contracts().filter { store.cancelled($0) == nil }
        let pm = list.reduce(0) { $0 + $1.perMonth }
        let up = store.upcoming()
        TeaserCard(title: "Verträge", route: .contracts) {
            HStack(alignment: .firstTextBaseline) {
                Text(Money.text(pm)).font(.title2.bold())
                Text("pro Monat · \(list.count) Verträge").font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(Array(up.prefix(3).enumerated()), id: \.offset) { _, x in
                HStack(spacing: 10) {
                    Image(systemName: store.symbol(x.0.cat)).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                        .frame(width: 26, height: 26).background(store.tint(x.0.cat), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    Text(x.0.name).font(.subheadline).foregroundStyle(.primary).lineLimit(1)
                    Spacer()
                    Text(x.1.formatted(.dateTime.day().month(.abbreviated))).font(.caption).foregroundStyle(.secondary)
                    Text(Money.text(-abs(x.0.avg))).font(.subheadline.monospacedDigit()).foregroundStyle(.primary)
                }
            }
            if up.isEmpty && !list.isEmpty { Text("In den nächsten 30 Tagen keine Abbuchungen.").font(.caption).foregroundStyle(.secondary) }
        }
    }
}

/// Budgets: die drei vollsten
struct BudgetsTeaser: View {
    let store: BudgetStore
    var body: some View {
        let si = store.salaryInfo(), sp = store.periodSpend(si)
        let list = store.budgets.map { ($0.key, $0.value, sp[$0.key] ?? 0) }.sorted { Double($0.2) / Double(max(1, $0.1)) > Double($1.2) / Double(max(1, $1.1)) }
        TeaserCard(title: "Budgets", route: .budgets) {
            if list.isEmpty {
                Text("Teile dein Gehalt in Budgets ein – z. B. Essen, Freizeit, Shopping.").font(.subheadline).foregroundStyle(.secondary)
            } else {
                Text("\(list.filter { $0.2 <= $0.1 }.count) von \(list.count) im Rahmen · noch \(si.daysLeft) Tage").font(.subheadline).foregroundStyle(.secondary)
                ForEach(list.prefix(3), id: \.0) { c, b, v in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(c).font(.subheadline).foregroundStyle(.primary)
                            Spacer()
                            Text("\(Money.text(v)) / \(Money.text(b))").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        }
                        ProgressView(value: min(1, Double(v) / Double(max(1, b))))
                            .tint(v >= b ? BudgetCats.red : Double(v) >= Double(b) * 0.8 ? Color(hex: 0xC98B4E) : store.tint(c))
                    }
                }
            }
        }
    }
}

/// Die neuesten Umsätze
struct RecentTxCard: View {
    let store: BudgetStore
    @Binding var openTx: Transaction?
    var body: some View {
        let recent = store.allTx.sorted { $0.date != $1.date ? $0.date > $1.date : abs($0.amount) > abs($1.amount) }.prefix(5)
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Umsätze").font(.title3.bold())
                Spacer()
                NavigationLink("Alle", value: TxFilter(account: nil)).font(.subheadline.weight(.semibold))
            }
            VStack(spacing: 0) {
                ForEach(Array(recent)) { t in
                    TxRow(store: store, tx: t, showDate: true).onTapGesture { openTx = t }
                    if t.id != recent.last?.id { Divider().padding(.leading, 62) }
                }
            }
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }
}

/// Umsätze nach Tag gruppiert
struct TxDayList: View {
    let store: BudgetStore
    let list: [Transaction]
    @Binding var openTx: Transaction?

    var body: some View {
        let days = Dictionary(grouping: list, by: \.date).sorted { $0.key > $1.key }
        VStack(alignment: .leading, spacing: 6) {
            if list.isEmpty { Text("Noch keine Umsätze.").foregroundStyle(.secondary) }
            ForEach(days, id: \.key) { day, items in
                Text(dayLabel(day)).font(.caption.weight(.semibold)).foregroundStyle(.secondary).padding(.top, 6).padding(.leading, 4)
                VStack(spacing: 0) {
                    ForEach(items) { t in
                        TxRow(store: store, tx: t).onTapGesture { openTx = t }
                        if t.id != items.last?.id { Divider().padding(.leading, 62) }
                    }
                }
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
    }
}

func dayLabel(_ d: String) -> String {
    let cal = Calendar.current, x = Gym.date(d)
    if cal.isDateInToday(x) { return "Heute" }
    if cal.isDateInYesterday(x) { return "Gestern" }
    return x.formatted(.dateTime.weekday(.wide).day().month(.wide))
}

struct TxRow: View {
    let store: BudgetStore
    let tx: Transaction
    var showDate = false

    var body: some View {
        let c = store.cat(tx), name = store.label(tx)
        HStack(spacing: 12) {
            Image(systemName: store.symbol(c))
                .font(.system(size: 16, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 38, height: 38)
                .background(store.tint(c), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(name).font(.body.weight(.medium)).lineLimit(1)
                    if tx.pending { Text("vorgemerkt").font(.caption2).padding(.horizontal, 5).padding(.vertical, 1).background(Color(.tertiarySystemFill), in: Capsule()) }
                }
                Text(c + (showDate ? " · " + Gym.date(tx.date).formatted(.dateTime.day().month()) : ""))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text(Money.signed(tx.amount)).font(.body.weight(.semibold).monospacedDigit())
                .foregroundStyle(tx.amount > 0 ? BudgetCats.green : Color.primary)
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .opacity(tx.ex ? 0.45 : 1)
        .contentShape(Rectangle())
    }
}

struct MonthCard: View {
    let store: BudgetStore

    var body: some View {
        let now = Date(), cal = Calendar.current
        let t = store.totals(year: cal.component(.year, from: now), month: cal.component(.month, from: now))
        let cats = t.byCat.sorted { ($0.key == "Sonstiges" ? 1 : 0, -$0.value) < ($1.key == "Sonstiges" ? 1 : 0, -$1.value) }
        if !cats.isEmpty {
            Card {
                HStack {
                    Text(BudgetCats.months[cal.component(.month, from: now) - 1]).font(.title3.bold())
                    Spacer()
                    Text("+\(Money.text(t.inc)) · −\(Money.text(t.out))").font(.caption).foregroundStyle(.secondary)
                }
                HStack(spacing: 16) {
                    Chart(cats, id: \.key) { c in
                        SectorMark(angle: .value("Betrag", c.value), innerRadius: .ratio(0.62), angularInset: 1.5)
                            .foregroundStyle(store.tint(c.key))
                    }
                    .frame(width: 130, height: 130)
                    .overlay {
                        VStack(spacing: 0) {
                            Text("Ausgaben").font(.caption2).foregroundStyle(.secondary)
                            Text(Money.text(t.out)).font(.footnote.bold())
                        }
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(cats.prefix(6), id: \.key) { c in
                            HStack(spacing: 6) {
                                Circle().fill(store.tint(c.key)).frame(width: 8, height: 8)
                                Text(c.key).font(.caption).lineLimit(1)
                                Spacer(minLength: 4)
                                Text(Money.text(c.value)).font(.caption.weight(.semibold).monospacedDigit())
                            }
                        }
                    }
                }
            }
        }
    }
}

struct InOutCard: View {
    let store: BudgetStore
    struct Bar: Identifiable { let id = UUID(); let month: String; let kind: String; let value: Double }

    var body: some View {
        let cal = Calendar.current
        let bars: [Bar] = (0..<6).reversed().flatMap { i -> [Bar] in
            let d = cal.date(byAdding: .month, value: -i, to: Date())!
            let t = store.totals(year: cal.component(.year, from: d), month: cal.component(.month, from: d))
            let m = String(BudgetCats.months[cal.component(.month, from: d) - 1].prefix(3))
            return [Bar(month: m, kind: "Einnahmen", value: Double(t.inc) / 100), Bar(month: m, kind: "Ausgaben", value: Double(t.out) / 100)]
        }
        if !store.rawTx.isEmpty {
            Card {
                HStack {
                    Text("Rein und raus").font(.title3.bold())
                    Spacer()
                    Text("letzte 6 Monate").font(.caption).foregroundStyle(.secondary)
                }
                Chart(bars) { b in
                    BarMark(x: .value("Monat", b.month), y: .value("Euro", b.value))
                        .position(by: .value("Art", b.kind))
                        .foregroundStyle(by: .value("Art", b.kind))
                        .cornerRadius(4)
                }
                .chartForegroundStyleScale(["Einnahmen": BudgetCats.green, "Ausgaben": BudgetCats.red])
                .frame(height: 180)
            }
        }
    }
}

// MARK: - Alle Umsätze / Umsätze eines Kontos

struct TxListView: View {
    let store: BudgetStore
    let filter: TxFilter
    enum Kind: String, CaseIterable { case all = "Alle", out = "Ausgaben", back = "Rückzahlungen", inc = "Einnahmen" }
    @State private var kind: Kind = .all
    @State private var query = ""
    @State private var openTx: Transaction?
    @State private var shown = 150

    private var list: [Transaction] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return store.allTx.filter { t in
            if let a = filter.account, t.acc != a { return false }
            switch kind {
            case .all: break
            case .out: if t.amount >= 0 { return false }
            case .back: if !(t.amount > 0 && store.cat(t) == BudgetCats.back) { return false }
            case .inc: if !(t.amount > 0 && store.cat(t) != BudgetCats.back) { return false }
            }
            if q.isEmpty { return true }
            return "\(t.name) \(t.text) \(store.label(t)) \(store.cat(t))".lowercased().contains(q)
        }
        .sorted { $0.date != $1.date ? $0.date > $1.date : abs($0.amount) > abs($1.amount) }
    }

    var body: some View {
        let l = list
        let months = Dictionary(grouping: l.prefix(shown), by: { String($0.date.prefix(7)) }).sorted { $0.key > $1.key }
        List {
            if let a = filter.account.flatMap({ store.accounts[$0] }) {
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(a.subtitle) · \(a.name)").font(.caption).foregroundStyle(.secondary)
                        Text(a.balance.map { Money.text($0) } ?? "–").font(.title.bold())
                    }
                }
                AlarmRow(store: store, account: a)
            }
            Section {
                Picker("Art", selection: $kind) { ForEach(Kind.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
            }
            ForEach(months, id: \.key) { m, items in
                let p = m.split(separator: "-").compactMap { Int($0) }
                let out = items.filter { $0.amount < 0 && !$0.ex && !BudgetCats.noSpend.contains(store.cat($0)) }.reduce(0) { $0 - $1.amount }
                Section {
                    ForEach(items) { t in
                        TxRow(store: store, tx: t, showDate: true)
                            .listRowInsets(EdgeInsets())
                            .onTapGesture { openTx = t }
                    }
                } header: {
                    HStack {
                        Text(p.count == 2 ? "\(BudgetCats.months[p[1] - 1]) \(p[0])" : m)
                        Spacer()
                        Text("ausgegeben \(Money.text(out))").textCase(nil)
                    }
                }
            }
            if l.count > shown {
                Button("Mehr anzeigen") { shown += 150 }.frame(maxWidth: .infinity)
            }
            if l.isEmpty {
                Text(query.isEmpty ? "Noch keine Umsätze." : "Nichts gefunden.").foregroundStyle(.secondary)
            }
        }
        .searchable(text: $query, prompt: "Name, Zweck, Kategorie")
        .refreshable { await store.refresh() }
        .navigationTitle(filter.account.flatMap { store.accounts[$0]?.name } ?? "Alle Umsätze")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { ExportMenu(store: store, list: l, title: filter.account.flatMap { store.accounts[$0]?.name } ?? "Alle Umsätze") } }
        .sheet(item: $openTx) { t in TxSheet(store: store, tx: t) }
    }
}

// MARK: - Umsatz bearbeiten

struct TxSheet: View {
    let store: BudgetStore
    let tx: Transaction
    @Environment(\.dismiss) private var dismiss
    @State private var cat = ""
    @State private var name = ""
    @State private var remember = true
    @State private var exclude = false
    @State private var editManual = false
    @State private var filled = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(Money.signed(tx.amount)).font(.system(size: 34, weight: .bold).monospacedDigit())
                            .foregroundStyle(tx.amount > 0 ? BudgetCats.green : Color.primary)
                        Text("\(Gym.date(tx.date).formatted(.dateTime.weekday(.wide).day().month(.wide).year()))\(tx.acc.flatMap { store.accounts[$0]?.name }.map { " · \($0)" } ?? "")")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    .listRowBackground(Color.clear)
                }
                if let p = store.pairInfo(tx) {
                    Section {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Wird nicht doppelt gezählt").font(.headline)
                            Text(pairText(p)).font(.subheadline).foregroundStyle(.secondary)
                            Button("Trotzdem mitzählen") { store.setKeep(tx, true); dismiss() }.font(.subheadline.weight(.semibold))
                        }
                    }
                } else if store.ppKeep.contains(tx.id) {
                    Section {
                        Button("Wieder nicht doppelt zählen") { store.setKeep(tx, false); dismiss() }
                    } footer: { Text("Wird mitgezählt, obwohl es nach einer doppelten PayPal-Buchung aussieht.") }
                }
                if tx.src == "manual" {
                    Section {
                        Button("Ausgabe bearbeiten") { editManual = true }
                    } footer: { Text("Von Hand eingetragen.") }
                }
                if tx.src != "manual" {
                    Section("Name") { TextField("Name", text: $name) }
                    Section {
                        Toggle("Für alle Umsätze von „\(name.isEmpty ? store.label(tx) : name)“ merken", isOn: $remember)
                        Toggle("Nicht mitzählen", isOn: $exclude)
                    }
                    // Kategorie direkt hier wählen (Häkchen), ohne in eine eigene Liste zu springen
                    Section("Kategorie") {
                        ForEach(store.catList, id: \.self) { c in
                            Button { cat = c } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: store.symbol(c)).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                                        .frame(width: 28, height: 28).background(store.tint(c), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                                    Text(c).foregroundStyle(.primary)
                                    Spacer()
                                    if cat == c { Image(systemName: "checkmark").font(.body.weight(.semibold)).foregroundStyle(.tint) }
                                }
                            }
                        }
                    }
                }
                Section("Original") {
                    LabeledContent("Empfänger", value: tx.name.isEmpty ? "–" : tx.name)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Verwendungszweck").font(.caption).foregroundStyle(.secondary)
                        Text(tx.text.isEmpty ? "–" : tx.text).font(.subheadline)
                    }
                }
            }
            .sensoryFeedback(.selection, trigger: cat)
            .navigationTitle(store.label(tx))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                if tx.src != "manual" {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Sichern") {
                            store.saveTx(tx, cat: cat, exclude: exclude, remember: remember, name: name.trimmingCharacters(in: .whitespaces))
                            dismiss()
                        }
                    }
                }
            }
            // nur beim ersten Öffnen füllen – nach der Kategorie-Auswahl erscheint das Formular erneut
            .onAppear { if !filled { filled = true; cat = store.cat(tx); name = store.label(tx); exclude = tx.ex } }
            .sheet(isPresented: $editManual, onDismiss: { dismiss() }) { ExpenseSheet(store: store, tx: tx) }
        }
    }

    private func pairText(_ p: (with: Transaction?, kind: String)) -> String {
        switch p.kind {
        case "bank":
            if let w = p.with {
                let rest = -w.amount > -tx.amount ? " Den Rest hast du mit PayPal-Guthaben bezahlt." : ""
                return "Dieser Betrag ist schon im PayPal-Einkauf „\(store.label(w))“ über \(Money.text(-w.amount)) vom \(Gym.date(w.date).formatted(.dateTime.day().month())) enthalten.\(rest)"
            }
            return "Dieser Betrag ist schon in einem PayPal-Einkauf enthalten."
        case "topup": return "Das ist Geld von deinem Bankkonto auf PayPal, keine Einnahme."
        default: return "Das ist eine Auszahlung zwischen PayPal und deinem Bankkonto."
        }
    }
}

/// Konto mit Logo der Bank; gedrückt halten ändert die Kontoart
struct AccountRow: View {
    let store: BudgetStore
    let account: BankAccount

    var body: some View {
        let t = store.type(account)
        NavigationLink(value: TxFilter(account: account.id)) {
            HStack(spacing: 12) {
                AccountLogo(store: store, account: account)
                VStack(alignment: .leading, spacing: 1) {
                    Text(account.name).font(.body.weight(.semibold)).foregroundStyle(.primary).lineLimit(1)
                    Text("\(account.bank ?? account.subtitle) · \(t.label)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                Text(account.balance.map { Money.text($0) } ?? "–").font(.body.weight(.semibold).monospacedDigit())
                    .foregroundStyle((account.balance ?? 0) < 0 ? BudgetCats.red : Color.primary)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
            }
            .padding(.vertical, 4)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Picker("Kontoart", selection: Binding(get: { t }, set: { store.setType(account, $0) })) {
                ForEach(AccountType.allCases) { Label($0.label, systemImage: $0.symbol).tag($0) }
            }
        }
    }
}

struct AccountLogo: View {
    let store: BudgetStore
    let account: BankAccount
    var size: CGFloat = 38

    var body: some View {
        let t = store.type(account)
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.26, style: .continuous).fill(Color.white)
            if let url = store.logoURL(account) {
                AsyncImage(url: url) { img in
                    img.resizable().interpolation(.high).scaledToFit().padding(size * 0.08)
                } placeholder: { fallback(t) }
            } else {
                fallback(t)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: size * 0.26, style: .continuous).stroke(Color.black.opacity(0.08), lineWidth: 0.5))
    }

    private func fallback(_ t: AccountType) -> some View {
        Image(systemName: t.symbol).font(.system(size: size * 0.42, weight: .semibold)).foregroundStyle(.white)
            .frame(width: size, height: size).background(BudgetCats.green)
    }
}
