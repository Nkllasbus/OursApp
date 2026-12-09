import SwiftUI
import FirebaseDatabase

/// „Mein Budget zeigen“: Budgets und Ausgaben je Kategorie (keine Konten, keine Umsätze) für eine Gruppe
/// budgetShares/<gruppe>/<uid> = {name, start, end, budgets{cat:cent}, spent{cat:cent}, at}
enum BudgetShare {
    static func groups(_ uid: String) -> Set<String> { Set(UserDefaults.standard.stringArray(forKey: "budget.share.\(uid)") ?? []) }

    static func set(_ gid: String, uid: String, name: String, on: Bool) {
        var s = groups(uid)
        if on { s.insert(gid) } else { s.remove(gid) }
        UserDefaults.standard.set(Array(s), forKey: "budget.share.\(uid)")
        let ref = DB.root.child("budgetShares/\(gid)/\(uid)")
        if on { ref.merge(["name": name, "at": DB.nowMs]) } else { ref.drop() }
    }

    /// aktuellen Stand an alle Gruppen schicken, mit denen ich mein Budget teile
    @MainActor static func publish(_ store: BudgetStore, uid: String, name: String) {
        let gs = groups(uid)
        guard !gs.isEmpty, !store.budgets.isEmpty || !store.allTx.isEmpty else { return }
        let si = store.salaryInfo(), spend = store.periodSpend(si)
        let cats = Set(store.budgets.keys).union(spend.keys).filter { !BudgetCats.income.contains($0) && !BudgetCats.noSpend.contains($0) }
        var sp: [String: Int] = [:]; for c in cats { sp[c] = spend[c] ?? 0 }
        let v: [String: Any] = ["name": name, "start": si.start, "end": si.end, "budgets": store.budgets, "spent": sp, "at": DB.nowMs]
        for g in gs { DB.root.child("budgetShares/\(g)/\(uid)").put(v) }
    }
}

struct SharedBudget: Identifiable {
    let id: String   // uid
    let name: String, start: String, end: String
    let budgets: [String: Int], spent: [String: Int], at: Double
    var pending: Bool { budgets.isEmpty && spent.isEmpty }
}

/// Budgets der anderen in einer Gruppe
struct SharedBudgetsSection: View {
    let group: OursGroup
    @Environment(GroupStore.self) private var store
    @Environment(Session.self) private var session
    @State private var shares: [SharedBudget] = []
    @State private var mine = false
    @State private var open: SharedBudget?

    var body: some View {
        let adult = group.role(of: store.uid) != .child || !group.isFamily
        if adult {
            Section {
                Toggle(isOn: Binding(get: { mine }, set: { v in mine = v; BudgetShare.set(group.id, uid: store.uid, name: session.name, on: v) })) {
                    Label("Mein Budget zeigen", systemImage: "chart.pie.fill")
                }
                ForEach(shares.filter { $0.id != store.uid }) { s in
                    Button { open = s } label: {
                        HStack {
                            Label("Budget von \(s.name)", systemImage: "person.crop.circle")
                            Spacer()
                            if s.pending { Text("wird geladen").font(.caption).foregroundStyle(.secondary) }
                            else {
                                let ok = s.budgets.filter { (s.spent[$0.key] ?? 0) <= $0.value }.count
                                Text("\(ok)/\(s.budgets.count) im Rahmen").font(.caption).foregroundStyle(.secondary)
                            }
                            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                        }
                    }
                    .foregroundStyle(.primary)
                }
            } header: { Text("Budgets") } footer: {
                Text("Nur wenn du willst: Die anderen sehen deine Budgets und wie viel davon ausgegeben ist – keine Konten, keine Kontostände, keine einzelnen Umsätze.\(group.isFamily ? " Kinder sehen es nicht." : "") Aktualisiert sich, wenn du Budget öffnest.")
            }
            .task(id: group.id) { observe() }
            .sheet(item: $open) { s in NavigationStack { SharedBudgetView(share: s) } }
        }
    }

    private func observe() {
        mine = BudgetShare.groups(store.uid).contains(group.id)
        DB.root.child("budgetShares/\(group.id)").observe(.value) { snap in
            let v = DB.dict(snap.value)
            let list = v.compactMap { uid, raw -> SharedBudget? in
                let x = DB.dict(raw)
                return SharedBudget(id: uid, name: x["name"] as? String ?? "Mitglied", start: x["start"] as? String ?? "", end: x["end"] as? String ?? "",
                                    budgets: DB.dict(x["budgets"]).mapValues { Int(DB.num($0)) }, spent: DB.dict(x["spent"]).mapValues { Int(DB.num($0)) }, at: DB.num(x["at"]))
            }.sorted { $0.name < $1.name }
            Task { @MainActor in shares = list; mine = list.contains { $0.id == store.uid } }
        } withCancel: { _ in }
    }
}

struct SharedBudgetView: View {
    let share: SharedBudget
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let cats = Set(share.budgets.keys).union(share.spent.keys).sorted { (share.budgets[$0] != nil ? 0 : 1, -(share.spent[$0] ?? 0)) < (share.budgets[$1] != nil ? 0 : 1, -(share.spent[$1] ?? 0)) }
        List {
            Section {
                if !share.start.isEmpty {
                    LabeledContent("Zeitraum", value: "\(Gym.date(share.start).formatted(.dateTime.day().month())) – \(Gym.date(share.end).formatted(.dateTime.day().month()))")
                }
                LabeledContent("Ausgegeben", value: Money.text(share.spent.values.reduce(0, +)))
                if share.at > 0 { LabeledContent("Stand", value: Date(timeIntervalSince1970: share.at / 1000).formatted(.dateTime.day().month().hour().minute())) }
            }
            Section("Kategorien") {
                ForEach(cats, id: \.self) { c in
                    let b = share.budgets[c] ?? 0, v = share.spent[c] ?? 0
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(c)
                            Spacer()
                            Text(Money.text(v)).bold()
                            if b > 0 { Text("/ \(Money.text(b))").foregroundStyle(.secondary) }
                        }
                        .font(.subheadline.monospacedDigit())
                        if b > 0 { ProgressView(value: min(1, Double(v) / Double(b))).tint(v > b ? BudgetCats.red : OursPage.budget.color) }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .navigationTitle("Budget von \(share.name)")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
    }
}
