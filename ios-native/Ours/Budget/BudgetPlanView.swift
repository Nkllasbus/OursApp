import SwiftUI

// MARK: - Budgets (Gehalt einteilen)

struct BudgetPlanView: View {
    let store: BudgetStore
    @Binding var openTx: Transaction?
    @State private var openCat: String?
    @State private var newBudget = false
    @State private var editSalary = false
    @State private var editIncome: ExtraIncome?
    @State private var newIncome = false
    @State private var editPeriod = false
    /// 0 = aktueller Zeitraum, 1…11 = Monate zurück
    @State private var back = 0

    var body: some View {
        let si = store.salaryInfo(back: back), spend = store.periodSpend(si), inc = store.income(si)
        let bud = store.budgets(for: si, back: back)
        let planned = bud.values.reduce(0, +)
        let spentB = bud.keys.reduce(0) { $0 + (spend[$1] ?? 0) }
        let free = inc.total - planned
        let cats = Array(Set(bud.keys).union(spend.keys))
            .filter { !BudgetCats.income.contains($0) && !BudgetCats.noSpend.contains($0) }
            .sorted { ((bud[$0] != nil ? 0 : 1), -(spend[$0] ?? 0)) < ((bud[$1] != nil ? 0 : 1), -(spend[$1] ?? 0)) }
        VStack(spacing: 16) {
            PeriodSwitcher(store: store, back: $back)
            if back > 0 {
                PastSummary(store: store, si: si, budgets: bud, spend: spend)
            }
            Card {
                Text("ZUM EINTEILEN").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Text(Money.text(inc.total)).font(.system(size: 36, weight: .bold))
                Button { editSalary = true } label: {
                    HStack {
                        Text("💰 \(si.fromSalary ? "Gehalt" : "Einkommen")\(si.manual ? " (eigener Betrag)" : "")").foregroundStyle(.primary)
                        Spacer()
                        Text(si.amount > 0 ? Money.text(si.amount) : "eintragen").bold().foregroundStyle(.primary)
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                    }
                    .font(.subheadline)
                }
                ForEach(inc.extra) { x in
                    Button { editIncome = x } label: {
                        HStack {
                            Text("➕ \(x.n)").foregroundStyle(.primary)
                            Text(x.monthly ? "jeden Monat" : "nur dieser Zeitraum").font(.caption).foregroundStyle(.secondary)
                            Spacer()
                            Text(Money.text(x.a)).bold().foregroundStyle(.primary)
                            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                        }
                        .font(.subheadline)
                    }
                }
                Button { newIncome = true } label: { Label("Weitere Einnahme hinzufügen", systemImage: "plus").font(.subheadline.weight(.semibold)) }
                Button { editPeriod = true } label: {
                    HStack(spacing: 4) {
                        Text("Zeitraum \(Gym.date(si.start).formatted(.dateTime.day().month())) – \(Gym.date(si.end).formatted(.dateTime.day().month()))" + (back > 0 ? " · abgeschlossen" : " · noch \(si.daysLeft) \(si.daysLeft == 1 ? "Tag" : "Tage")"))
                        Image(systemName: "chevron.right").font(.caption2)
                    }
                    .font(.caption).foregroundStyle(.secondary)
                }
                HStack(spacing: 8) {
                    StatTile(value: Money.text(planned), label: "Eingeteilt")
                    StatTile(value: Money.text(spentB), label: "Ausgegeben")
                    StatTile(value: Money.text(abs(free)), label: free < 0 ? "Zu viel eingeteilt" : "Noch frei")
                }
                if inc.total > 0 {
                    ProgressView(value: min(1, Double(planned) / Double(inc.total))).tint(OursPage.budget.color)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Kategorien").font(.title3.bold())
                    Spacer()
                    if back == 0 {
                        Button { newBudget = true } label: { Label("Budget", systemImage: "plus") }
                            .buttonStyle(.bordered).buttonBorderShape(.capsule)
                    }
                }
                if cats.isEmpty { Text("Noch keine Ausgaben in diesem Zeitraum.").foregroundStyle(.secondary) }
                ForEach(cats, id: \.self) { c in
                    let b = bud[c] ?? 0, v = spend[c] ?? 0
                    Button { openCat = c } label: { BudgetRow(store: store, cat: c, budget: b, spent: v, daysLeft: si.daysLeft, past: back > 0) }
                        .buttonStyle(PressStyle())
                }
            }
            if back == 0 {
                Text("Bei 80 % und 100 % eines Budgets bekommst du eine Mitteilung (Du → Mitteilungen).")
                    .font(.caption).foregroundStyle(.secondary)
            }
            YearReview(store: store, back: $back)
        }
        .onAppear { store.snapshotBudgets(); BudgetShare.publish(store, uid: store.uid, name: Session.displayName) }
        .onChange(of: store.budgets) { store.snapshotBudgets() }
        .sensoryFeedback(.selection, trigger: back)
        .sheet(item: Binding(get: { openCat.map { CatRef(id: $0) } }, set: { openCat = $0?.id })) { ref in
            CategorySheet(store: store, cat: ref.id, openTx: $openTx, back: back)
        }
        .sheet(isPresented: $newBudget) { BudgetEditSheet(store: store, cat: nil) }
        .sheet(isPresented: $editSalary) { SalarySheet(store: store) }
        .sheet(item: $editIncome) { x in IncomeSheet(store: store, income: x) }
        .sheet(isPresented: $newIncome) { IncomeSheet(store: store, income: nil) }
        .sheet(isPresented: $editPeriod) { PeriodSheet(store: store) }
    }
}

struct CatRef: Identifiable { let id: String }

struct BudgetRow: View {
    let store: BudgetStore
    let cat: String
    let budget: Int
    let spent: Int
    let daysLeft: Int
    var past = false

    var body: some View {
        let lv = budget == 0 ? 0 : spent >= budget ? 2 : Double(spent) >= Double(budget) * 0.8 ? 1 : 0
        let col: Color = lv == 2 ? BudgetCats.red : lv == 1 ? Color(hex: 0xC98B4E) : store.tint(cat)
        let left = budget - spent
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: store.symbol(cat)).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 28, height: 28).background(store.tint(cat), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                Text(cat).foregroundStyle(.primary)
                Spacer()
                Text(Money.text(spent)).bold().foregroundStyle(.primary)
                if budget > 0 { Text("/ \(Money.text(budget))").foregroundStyle(.secondary) }
            }
            .font(.body.monospacedDigit())
            if budget > 0 {
                ProgressView(value: min(1, Double(spent) / Double(budget))).tint(col)
            }
            Text(budget == 0 ? (past ? "Ohne Budget" : "Kein Budget festgelegt")
                 : past ? (left >= 0 ? "Geschafft ✓ · \(Money.text(left)) übrig" : "Nicht geschafft · \(Money.text(-left)) drüber")
                 : lv == 2 ? "\(Money.text(-left)) über dem Budget"
                 : "noch \(Money.text(left))\(left > 0 ? " · \(Money.text(left / max(1, daysLeft))) pro Tag" : "")\(lv == 1 ? " · fast aufgebraucht" : "")")
                .font(.caption).foregroundStyle(lv == 2 ? BudgetCats.red : (past && budget > 0 ? BudgetCats.green : Color.secondary))
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// Kategorie antippen: Abbuchungen im Zeitraum und Korrekturen
struct CategorySheet: View {
    let store: BudgetStore
    let cat: String
    @Binding var openTx: Transaction?
    var back = 0
    @Environment(\.dismiss) private var dismiss
    @State private var editAdj: BudgetAdjustment?
    @State private var newAdj = false
    @State private var editBudget = false
    @State private var showTx: Transaction?

    var body: some View {
        let si = store.salaryInfo(back: back), b = store.budgets(for: si, back: back)[cat] ?? 0
        let list = store.periodTx(si, cat: cat)
        let raw = list.reduce(0) { $0 - $1.amount }
        let adj = store.adjustments(si, cat: cat), adjSum = adj.reduce(0) { $0 + $1.a }
        let v = max(0, raw - adjSum)
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(Money.text(v)).font(.system(size: 34, weight: .bold))
                            Text(b > 0 ? "von \(Money.text(b)) Budget" : "ausgegeben").foregroundStyle(.secondary)
                        }
                        if b > 0 {
                            ProgressView(value: min(1, Double(v) / Double(b))).tint(v >= b ? BudgetCats.red : store.tint(cat))
                            Text(v >= b ? "\(Money.text(v - b)) über dem Budget" : "Noch \(Money.text(b - v)) frei")
                                .font(.subheadline.weight(v >= b ? .semibold : .regular)).foregroundStyle(v >= b ? BudgetCats.red : Color.secondary)
                        }
                        Text("Zeitraum \(Gym.date(si.start).formatted(.dateTime.day().month())) – \(Gym.date(si.end).formatted(.dateTime.day().month()))\(adj.isEmpty ? "" : " · \(Money.text(raw)) abgebucht \(adjSum >= 0 ? "−" : "+") \(Money.text(abs(adjSum))) Korrekturen")")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .listRowBackground(Color.clear)
                }
                Section("Korrekturen") {
                    ForEach(adj) { a in
                        Button { editAdj = a } label: {
                            HStack {
                                Image(systemName: a.a > 0 ? "arrow.uturn.backward.circle.fill" : "plus.circle.fill")
                                    .foregroundStyle(a.a > 0 ? BudgetCats.green : Color.secondary).font(.title3)
                                VStack(alignment: .leading) {
                                    Text(a.n ?? (a.a > 0 ? "Geld zurück" : "Ausgabe dazu")).foregroundStyle(.primary)
                                    Text(Gym.date(a.d).formatted(.dateTime.weekday(.abbreviated).day().month())).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text("\(a.a > 0 ? "−" : "+")\(Money.text(abs(a.a)))").monospacedDigit().foregroundStyle(a.a > 0 ? BudgetCats.green : Color.primary)
                            }
                        }
                    }
                    Button { newAdj = true } label: { Label(adj.isEmpty ? "Betrag hinzufügen oder abziehen" : "Weitere Korrektur", systemImage: "plus") }
                }
                let days = Dictionary(grouping: list, by: \.date).sorted { $0.key > $1.key }
                ForEach(days, id: \.key) { d, items in
                    Section(dayLabel(d)) {
                        ForEach(items) { t in
                            TxRow(store: store, tx: t).listRowInsets(EdgeInsets()).onTapGesture { showTx = t }
                        }
                    }
                }
                if list.isEmpty {
                    Text("In diesem Zeitraum gibt es noch keine Abbuchungen in „\(cat)“.").foregroundStyle(.secondary)
                }
            }
            .navigationTitle(cat)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(b > 0 ? "Budget ändern" : "Budget festlegen") { editBudget = true } }
                ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } }
            }
            .sheet(item: $editAdj) { a in AdjustmentSheet(store: store, cat: cat, adj: a) }
            .sheet(isPresented: $newAdj) { AdjustmentSheet(store: store, cat: cat, adj: nil) }
            .sheet(isPresented: $editBudget) { BudgetEditSheet(store: store, cat: cat) }
            .sheet(item: $showTx) { t in TxSheet(store: store, tx: t) }
        }
    }
}

struct AdjustmentSheet: View {
    let store: BudgetStore
    let cat: String
    let adj: BudgetAdjustment?
    @Environment(\.dismiss) private var dismiss
    @State private var back = true
    @State private var amount = ""
    @State private var note = ""
    @State private var date = Date()
    @State private var linked: String?
    @State private var confirmDelete = false

    var body: some View {
        let si = store.salaryInfo()
        let linkedIDs = Set(store.adj.values.compactMap(\.tx))
        let sug = adj == nil ? store.allTx.filter { $0.amount > 0 && !$0.ex && $0.date >= si.start && $0.date <= si.end && !linkedIDs.contains($0.id)
            && [BudgetCats.back, "Sonstige Einnahmen"].contains(store.cat($0)) }.sorted { $0.date > $1.date }.prefix(6) : []
        NavigationStack {
            Form {
                Section {
                    Picker("Art", selection: $back) {
                        Text("Geld zurück").tag(true)
                        Text("Ausgabe dazu").tag(false)
                    }
                    .pickerStyle(.segmented)
                } footer: {
                    Text(back ? "Zieht den Betrag von „\(cat)“ ab, z. B. wenn dir Freunde Geld zurückgegeben haben." : "Rechnet den Betrag zu „\(cat)“ dazu, z. B. wenn du bar bezahlt hast.")
                }
                if !sug.isEmpty {
                    Section("Eingegangen in diesem Zeitraum") {
                        ForEach(Array(sug)) { t in
                            Button {
                                linked = linked == t.id ? nil : t.id
                                if linked != nil {
                                    amount = String(format: "%.2f", Double(t.amount) / 100).replacingOccurrences(of: ".", with: ",")
                                    if note.isEmpty { note = "Von \(store.label(t))" }
                                    date = Gym.date(t.date); back = true
                                }
                            } label: {
                                HStack {
                                    Image(systemName: linked == t.id ? "checkmark.circle.fill" : "circle").foregroundStyle(OursPage.budget.color)
                                    Text(store.label(t)).foregroundStyle(.primary)
                                    Spacer()
                                    Text(Money.text(t.amount)).bold().foregroundStyle(.primary)
                                }
                            }
                        }
                    }
                }
                Section("Betrag") {
                    HStack {
                        Text(back ? "−" : "+").font(.title2.bold()).foregroundStyle(.secondary)
                        TextField("0,00", text: $amount).keyboardType(.decimalPad).font(.title2.bold())
                        Text("€").foregroundStyle(.secondary)
                    }
                }
                Section {
                    TextField(back ? "z. B. Von Freunden fürs Kino" : "z. B. Bar bezahlt", text: $note)
                    DatePicker("Datum", selection: $date, displayedComponents: .date)
                }
                if adj != nil {
                    Section { Button("Löschen", role: .destructive) { confirmDelete = true } }
                }
            }
            .navigationTitle(adj == nil ? "Betrag anpassen" : "Korrektur")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") {
                        guard let c = Money.parse(amount) else { return }
                        store.saveAdjustment(id: adj?.id, cat: cat, cents: back ? c : -c, note: note.trimmingCharacters(in: .whitespaces),
                                             date: Gym.iso(date), tx: linked)
                        dismiss()
                    }
                    .disabled(Money.parse(amount) == nil)
                }
            }
            .confirmationDialog("Korrektur löschen?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Löschen", role: .destructive) { if let adj { store.deleteAdjustment(adj) }; dismiss() }
            }
            .onAppear {
                if let a = adj {
                    back = a.a > 0; note = a.n ?? ""; date = Gym.date(a.d); linked = a.tx
                    amount = String(format: "%.2f", Double(abs(a.a)) / 100).replacingOccurrences(of: ".", with: ",")
                }
            }
        }
        .presentationDetents([.large])
    }
}

struct BudgetEditSheet: View {
    let store: BudgetStore
    let cat: String?
    @Environment(\.dismiss) private var dismiss
    @State private var pick = ""
    @State private var amount = ""

    var body: some View {
        NavigationStack {
            Form {
                if cat == nil {
                    Section("Kategorie") {
                        Picker("Kategorie", selection: $pick) {
                            ForEach(store.catList.filter { !BudgetCats.income.contains($0) && !BudgetCats.noSpend.contains($0) }, id: \.self) { Text($0).tag($0) }
                        }
                    }
                }
                Section {
                    HStack {
                        TextField("0", text: $amount).keyboardType(.decimalPad).font(.title2.bold())
                        Text("€").foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Budget bis zum nächsten Gehalt")
                }
                if let cat, store.budgets[cat] != nil {
                    Section { Button("Budget entfernen", role: .destructive) { store.setBudget(cat, cents: nil); dismiss() } }
                }
            }
            .navigationTitle(cat ?? "Budget festlegen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") {
                        let c = cat ?? pick
                        guard !c.isEmpty, let v = Money.parse(amount) else { return }
                        store.setBudget(c, cents: v); dismiss()
                    }
                    .disabled((cat ?? pick).isEmpty || Money.parse(amount) == nil)
                }
            }
            .onAppear {
                pick = store.catList.first ?? ""
                if let cat, let b = store.budgets[cat] { amount = String(format: "%.2f", Double(b) / 100).replacingOccurrences(of: ".", with: ",") }
            }
        }
        .presentationDetents([.medium])
    }
}

// MARK: - Verträge

struct ContractsView: View {
    let store: BudgetStore
    @State private var open: Contract?
    @State private var add = false

    var body: some View {
        let list = store.contracts()
        let pm = list.reduce(0) { $0 + $1.perMonth }
        VStack(alignment: .leading, spacing: 10) {
            Card {
                Text("VERTRÄGE & ABOS").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Text("\(Money.text(pm)) pro Monat").font(.system(size: 30, weight: .bold))
                Text("\(Money.text(pm * 12)) im Jahr").font(.subheadline).foregroundStyle(.secondary)
                Text("\(list.count) Verträge · erkannt aus wiederkehrenden Abbuchungen oder von dir eingetragen").font(.caption).foregroundStyle(.secondary)
                if store.budgetSid != nil {
                    Button { add = true } label: { Label("Vertrag hinzufügen", systemImage: "plus").frame(maxWidth: .infinity) }
                        .buttonStyle(.bordered).buttonBorderShape(.capsule)
                }
            }
            ReservesCard(store: store)
            if list.isEmpty { Text("Noch keine wiederkehrenden Abbuchungen erkannt.").foregroundStyle(.secondary) }
            ForEach(list) { c in
                Button { open = c } label: {
                    HStack(spacing: 12) {
                        Image(systemName: store.symbol(c.cat)).font(.system(size: 16, weight: .semibold)).foregroundStyle(.white)
                            .frame(width: 38, height: 38)
                            .background(store.tint(c.cat), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(c.name).font(.body.weight(.semibold)).foregroundStyle(.primary).lineLimit(1)
                                if c.isNew { Text("neu").font(.caption2.bold()).foregroundStyle(.blue) }
                                if c.raise != nil { Text("teurer").font(.caption2.bold()).foregroundStyle(.orange) }
                                if store.cancelled(c) != nil { Text("gekündigt").font(.caption2.bold()).foregroundStyle(.secondary) }
                            }
                            Text("\(c.rhythmLabel) · nächste \(c.next.formatted(.dateTime.day().month()))").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(Money.text(c.avg)).font(.body.weight(.semibold).monospacedDigit()).foregroundStyle(.primary)
                    }
                    .padding(12)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(PressStyle())
            }
        }
        .sheet(item: $open) { c in
            if let id = c.manualID { ContractEditSheet(store: store, id: id, raw: store.recurring[id]) }
            else { ContractSheet(store: store, contract: c) }
        }
        .sheet(isPresented: $add) { ContractEditSheet(store: store, id: nil, raw: nil) }
    }
}

struct ContractSheet: View {
    let store: BudgetStore
    let contract: Contract
    @Environment(\.dismiss) private var dismiss
    @State private var cancel = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent("Betrag", value: Money.text(contract.avg))
                    LabeledContent("Rhythmus", value: contract.rhythmLabel)
                    LabeledContent("Pro Monat", value: Money.text(contract.perMonth))
                    LabeledContent("Nächste Abbuchung", value: contract.next.formatted(.dateTime.weekday(.abbreviated).day().month()))
                    LabeledContent("Kategorie", value: contract.cat)
                    if let r = contract.raise {
                        Text("Preis gestiegen: \(Money.text(r.from)) → \(Money.text(r.to))").foregroundStyle(.orange)
                    }
                }
                Section("Bisherige Abbuchungen") {
                    ForEach(contract.txs) { t in TxRow(store: store, tx: t, showDate: true).listRowInsets(EdgeInsets()) }
                }
                Section {
                    Button { cancel = true } label: {
                        Label(store.cancelled(contract) == nil ? "Kündigen" : "Gekündigt am \(Gym.date(store.cancelled(contract)!).formatted(.dateTime.day().month().year()))",
                              systemImage: "scissors")
                    }
                    NavigationLink { SwitchCheckView(store: store, contract: contract) } label: { Label("Günstiger möglich? Wechsel-Check", systemImage: "arrow.triangle.swap") }
                } footer: { Text("Ours schreibt dir das Kündigungsschreiben – zum Teilen, Ausdrucken oder per E-Mail. Der Wechsel-Check sucht aktuelle Tarife im Internet.") }
                Section {
                    Button("Ist kein Vertrag – entfernen", role: .destructive) { store.hideContract(contract); dismiss() }
                }
            }
            .navigationTitle(contract.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
            .sheet(isPresented: $cancel) { CancelSheet(store: store, contract: contract) }
        }
    }
}

// MARK: - Analyse

struct BudgetStatsView: View {
    let store: BudgetStore
    @Binding var openTx: Transaction?
    @State private var offset = 0
    @State private var openCat: String?

    var body: some View {
        let cal = Calendar.current
        let d = cal.date(byAdding: .month, value: offset, to: Date())!
        let y = cal.component(.year, from: d), m = cal.component(.month, from: d)
        let t = store.totals(year: y, month: m)
        let cats = t.byCat.sorted { $0.value > $1.value }
        let mx = max(1, cats.first?.value ?? 1)
        VStack(spacing: 14) {
            YearChartCard(store: store)
            HStack {
                Button { offset -= 1 } label: { Image(systemName: "chevron.left") }
                Spacer()
                Text("\(BudgetCats.months[m - 1]) \(String(y))").font(.headline)
                Spacer()
                Button { offset += 1 } label: { Image(systemName: "chevron.right") }.disabled(offset >= 0)
            }
            .font(.title3.weight(.semibold))
            HStack(spacing: 8) {
                StatTile(value: Money.text(t.inc), label: "Einnahmen")
                StatTile(value: Money.text(t.out), label: "Ausgaben")
                StatTile(value: Money.text(t.left), label: t.left >= 0 ? "Übrig" : "Minus")
            }
            Card {
                Text("Nach Kategorie").font(.headline)
                if cats.isEmpty { Text("Keine Ausgaben in diesem Monat.").foregroundStyle(.secondary) }
                ForEach(cats, id: \.key) { c in
                    Button { openCat = c.key } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text(c.key).foregroundStyle(.primary)
                                Spacer()
                                Text(Money.text(c.value)).bold().monospacedDigit().foregroundStyle(.primary)
                            }
                            GeometryReader { g in
                                Capsule().fill(store.tint(c.key))
                                    .frame(width: max(6, g.size.width * CGFloat(c.value) / CGFloat(mx)), height: 7)
                            }
                            .frame(height: 7)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .sheet(item: Binding(get: { openCat.map { CatRef(id: $0) } }, set: { openCat = $0?.id })) { ref in
            NavigationStack {
                List {
                    ForEach((t.txByCat[ref.id] ?? []).sorted { $0.date > $1.date }) { x in
                        TxRow(store: store, tx: x, showDate: true).listRowInsets(EdgeInsets())
                    }
                }
                .navigationTitle(ref.id)
                .navigationBarTitleDisplayMode(.inline)
            }
            .presentationDetents([.medium, .large])
        }
    }
}

/// Budget-Zeitraum: ab welchem Tag ein Monat beginnt
struct PeriodSheet: View {
    let store: BudgetStore
    @Environment(\.dismiss) private var dismiss
    @State private var day = 1

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Beginnt am", selection: $day) {
                        ForEach(1...28, id: \.self) { d in Text("\(d).").tag(d) }
                    }
                    .pickerStyle(.wheel)
                } footer: {
                    Text(day == 1 ? "Dein Budget gilt immer vom 1. bis zum Monatsende." : "Dein Budget gilt immer vom \(day). bis zum \(day - 1). des nächsten Monats – praktisch, wenn dein Gehalt z. B. am \(day). kommt.")
                }
            }
            .navigationTitle("Zeitraum")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Sichern") { store.setPeriodDay(day); dismiss() } }
            }
            .onAppear { day = store.periodDay }
        }
        .presentationDetents([.medium])
    }
}

/// Vertrag von Hand (spaces/<budget>/recurring/<id>): {amount, name, kind, every, start, cat}
struct ContractEditSheet: View {
    let store: BudgetStore
    let id: String?
    let raw: [String: Any]?
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var amount = ""
    @State private var kind = "abo"
    @State private var every = "month"
    @State private var start = Date()
    @State private var cat = "Medien & Abos"
    @State private var confirmDelete = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name, z. B. Netflix, Miete, Handy", text: $name)
                    HStack {
                        TextField("0,00", text: $amount).keyboardType(.decimalPad).font(.title3.bold())
                        Text("€").foregroundStyle(.secondary)
                    }
                }
                Section {
                    Picker("Art", selection: $kind) {
                        Text("Abo").tag("abo")
                        Text("Fixkosten").tag("fix")
                    }
                    .pickerStyle(.segmented)
                    Picker("Wie oft", selection: $every) {
                        Text("Wöchentlich").tag("week"); Text("Monatlich").tag("month")
                        Text("Vierteljährlich").tag("quarter"); Text("Jährlich").tag("year")
                    }
                    DatePicker("Erste bzw. nächste Abbuchung", selection: $start, displayedComponents: .date)
                    Picker("Kategorie", selection: $cat) {
                        ForEach(store.catList.filter { !BudgetCats.income.contains($0) && !BudgetCats.noSpend.contains($0) }, id: \.self) { Text($0).tag($0) }
                    }
                }
                if id != nil {
                    Section { Button("Vertrag löschen", role: .destructive) { confirmDelete = true } }
                }
            }
            .navigationTitle(id == nil ? "Vertrag hinzufügen" : "Vertrag")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") {
                        guard let c = Money.parse(amount) else { return }
                        store.saveRecurring(id: id, name: name.trimmingCharacters(in: .whitespaces), cents: c, kind: kind, every: every, start: Gym.iso(start), cat: cat)
                        dismiss()
                    }
                    .disabled(Money.parse(amount) == nil || name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .confirmationDialog("Vertrag löschen?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Löschen", role: .destructive) { if let id { store.deleteRecurring(id) }; dismiss() }
            }
            .onAppear {
                guard let r = raw else { return }
                name = r["name"] as? String ?? ""
                amount = String(format: "%.2f", DB.num(r["amount"]) / 100).replacingOccurrences(of: ".", with: ",")
                kind = r["kind"] as? String ?? "abo"; every = r["every"] as? String ?? "month"
                start = Gym.date(r["start"] as? String ?? Gym.iso(Date())); cat = r["cat"] as? String ?? "Sonstiges"
            }
        }
    }
}


/// ‹ November 2026 › – bis zu 11 Monate zurück
struct PeriodSwitcher: View {
    let store: BudgetStore
    @Binding var back: Int

    var body: some View {
        let si = store.salaryInfo(back: back)
        HStack {
            Button { withAnimation(.snappy) { back = min(11, back + 1) } } label: { Image(systemName: "chevron.left").frame(width: 36, height: 36) }
                .disabled(back >= 11)
            Spacer()
            VStack(spacing: 1) {
                Text(title(si)).font(.headline)
                if back > 0 { Button("Zum aktuellen Monat") { withAnimation(.snappy) { back = 0 } }.font(.caption.weight(.semibold)) }
                else { Text("aktueller Zeitraum").font(.caption).foregroundStyle(.secondary) }
            }
            Spacer()
            Button { withAnimation(.snappy) { back = max(0, back - 1) } } label: { Image(systemName: "chevron.right").frame(width: 36, height: 36) }
                .disabled(back == 0)
        }
    }

    private func title(_ si: SalaryInfo) -> String {
        let s = Gym.date(si.start), e = Gym.date(si.end)
        // ganzer Kalendermonat: „November 2026“, sonst „23. Okt. – 22. Nov.“
        if Calendar.current.component(.day, from: s) == 1 && Calendar.current.isDate(s, equalTo: e, toGranularity: .month) {
            return s.formatted(.dateTime.month(.wide).year())
        }
        return "\(s.formatted(.dateTime.day().month(.abbreviated))) – \(e.formatted(.dateTime.day().month(.abbreviated).year()))"
    }
}

/// abgeschlossener Monat: wie viele Budgets geschafft
struct PastSummary: View {
    let store: BudgetStore
    let si: SalaryInfo
    let budgets: [String: Int]
    let spend: [String: Int]

    var body: some View {
        let ok = budgets.filter { (spend[$0.key] ?? 0) <= $0.value }.count
        let total = budgets.count
        let spent = spend.filter { !BudgetCats.income.contains($0.key) && !BudgetCats.noSpend.contains($0.key) }.values.reduce(0, +)
        Card {
            HStack(spacing: 14) {
                ZStack {
                    Circle().stroke(Color(.systemGray5), lineWidth: 8)
                    Circle().trim(from: 0, to: total == 0 ? 0 : Double(ok) / Double(total))
                        .stroke(ok == total ? BudgetCats.green : Color(hex: 0xC98B4E), style: StrokeStyle(lineWidth: 8, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text("\(ok)/\(total)").font(.headline.monospacedDigit())
                }
                .frame(width: 70, height: 70)
                VStack(alignment: .leading, spacing: 3) {
                    Text(total == 0 ? "Keine Budgets in diesem Monat" : ok == total ? "Alle Budgets geschafft 🎉" : "\(ok) von \(total) Budgets geschafft")
                        .font(.headline)
                    Text("Ausgegeben: \(Money.text(spent))").font(.subheadline).foregroundStyle(.secondary)
                    if store.budgetHist[si.start] == nil && total > 0 {
                        Text("Verglichen mit deinen heutigen Budgets").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }
}

/// Jahresrückblick: die letzten 12 Monate auf einen Blick, antippen zum Hinspringen
struct YearReview: View {
    let store: BudgetStore
    @Binding var back: Int

    var body: some View {
        let rows: [(Int, SalaryInfo, Int, Int, Int)] = (0..<12).map { b in
            let si = store.salaryInfo(back: b), sp = store.periodSpend(si), bud = store.budgets(for: si, back: b)
            let ok = bud.filter { (sp[$0.key] ?? 0) <= $0.value }.count
            let spent = sp.filter { !BudgetCats.income.contains($0.key) && !BudgetCats.noSpend.contains($0.key) }.values.reduce(0, +)
            return (b, si, ok, bud.count, spent)
        }
        let maxSpent = max(1, rows.map(\.4).max() ?? 1)
        VStack(alignment: .leading, spacing: 8) {
            Text("Rückblick (12 Monate)").font(.title3.bold())
            VStack(spacing: 0) {
                ForEach(rows, id: \.0) { r in
                    Button { withAnimation(.snappy) { back = r.0 } } label: {
                        HStack(spacing: 10) {
                            Text(Gym.date(r.1.start).formatted(.dateTime.month(.abbreviated).year(.twoDigits)))
                                .font(.subheadline).frame(width: 64, alignment: .leading).foregroundStyle(.primary)
                            GeometryReader { g in
                                Capsule().fill(r.3 > 0 && r.2 < r.3 ? Color(hex: 0xC98B4E) : OursPage.budget.color)
                                    .frame(width: max(4, g.size.width * CGFloat(r.4) / CGFloat(maxSpent)), height: 8)
                                    .frame(maxHeight: .infinity, alignment: .center)
                            }
                            .frame(height: 20)
                            Text(Money.text(r.4)).font(.caption.monospacedDigit()).foregroundStyle(.secondary).frame(width: 80, alignment: .trailing)
                            Group {
                                if r.0 == 0 { Text("läuft").foregroundStyle(.secondary) }
                                else if r.3 == 0 { Text("–").foregroundStyle(.secondary) }
                                else { Text("\(r.2)/\(r.3)").foregroundStyle(r.2 == r.3 ? BudgetCats.green : Color(hex: 0xC98B4E)) }
                            }
                            .font(.caption.weight(.semibold).monospacedDigit()).frame(width: 36, alignment: .trailing)
                        }
                        .padding(.horizontal, 14).padding(.vertical, 9)
                        .background(r.0 == back ? Color(.tertiarySystemFill) : Color.clear)
                    }
                    .buttonStyle(.plain)
                    if r.0 < 11 { Divider().padding(.leading, 14) }
                }
            }
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            Text("Balken = Ausgaben im Monat · Zahl = geschaffte Budgets. Antippen zeigt den Monat.").font(.caption).foregroundStyle(.secondary)
        }
    }
}
