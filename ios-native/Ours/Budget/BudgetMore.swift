import SwiftUI
import UIKit
import UserNotifications

// MARK: - Rücklagen für Jahres-, Halbjahres- und Quartalsbeiträge

extension BudgetStore {
    /// Verträge, die nicht monatlich abgebucht werden: monatlich zurücklegen, bis zur nächsten Abbuchung angespart
    func reserves() -> [(c: Contract, monthly: Int, needNow: Int)] {
        let months: [String: Int] = ["quarter": 3, "half": 6, "year": 12]
        return contracts().filter { cancelled($0) == nil && months[$0.rhythm] != nil }.map { c in
            let n = months[c.rhythm]!
            let monthly = Int((Double(abs(c.avg)) / Double(n)).rounded(.up))
            // seit der letzten Abbuchung vergangene Monate → so viel sollte schon zurückgelegt sein
            let passed = max(0, min(n, Calendar.current.dateComponents([.month], from: c.last, to: Date()).month ?? 0))
            return (c, monthly, monthly * passed)
        }.sorted { $0.c.next < $1.c.next }
    }

    // MARK: Monatsbericht

    struct MonthReport { let si: SalaryInfo; let inc: Int; let out: Int; let top: [(String, Int)]; let ok: Int; let total: Int }

    /// Bericht über den letzten abgeschlossenen Zeitraum
    func lastReport() -> MonthReport {
        let si = salaryInfo(back: 1), sp = periodSpend(si), bud = budgets(for: si, back: 1)
        let inc = allTx.filter { $0.amount > 0 && !$0.ex && $0.date >= si.start && $0.date <= si.end && BudgetCats.income.contains(cat($0)) }.reduce(0) { $0 + $1.amount }
        let outs = sp.filter { !BudgetCats.income.contains($0.key) && !BudgetCats.noSpend.contains($0.key) }
        return MonthReport(si: si, inc: inc, out: outs.values.reduce(0, +), top: outs.sorted { $0.value > $1.value }.prefix(3).map { ($0.key, $0.value) },
                           ok: bud.filter { (sp[$0.key] ?? 0) <= $0.value }.count, total: bud.count)
    }

    /// Monatsbericht und Kontowecker als Mitteilung (Hintergrund)
    func notifyReportAndAlarms() {
        let d = UserDefaults.standard
        let r = lastReport()
        let key = "report.sent.\(uid)"
        if d.string(forKey: key) != r.si.start && !allTx.isEmpty {
            let c = UNMutableNotificationContent()
            c.title = "📊 Dein Monat ist abgeschlossen"
            let saved = r.inc - r.out
            c.body = "Rein \(Money.text(r.inc)), raus \(Money.text(r.out)) – \(saved >= 0 ? "\(Money.text(saved)) gespart" : "\(Money.text(-saved)) mehr ausgegeben")." + (r.total > 0 ? " \(r.ok)/\(r.total) Budgets geschafft." : "")
            c.sound = .default
            UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "report.\(r.si.start)", content: c, trigger: nil))
            d.set(r.si.start, forKey: key)
        }
        let today = Gym.iso(Date())
        for (a, lim) in alarmHits() where d.string(forKey: "alarm.sent.\(a.id)") != today {
            let c = UNMutableNotificationContent()
            c.title = "⏰ Kontowecker: \(a.name)"
            c.body = "Nur noch \(Money.text(a.balance ?? 0)) – unter deiner Grenze von \(Money.text(lim))."
            c.sound = .default
            UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "alarm.\(a.id).\(today)", content: c, trigger: nil))
            d.set(today, forKey: "alarm.sent.\(a.id)")
        }
    }

    // MARK: Export

    func csv(_ list: [Transaction]) -> String {
        let esc: (String) -> String = { "\"" + $0.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
        var lines = ["Datum;Konto;Empfänger;Verwendungszweck;Kategorie;Betrag"]
        for t in list {
            lines.append([t.date, esc(t.acc.flatMap { accounts[$0]?.name } ?? "Bar"), esc(label(t)), esc(t.text), esc(cat(t)),
                          String(format: "%.2f", Double(t.amount) / 100).replacingOccurrences(of: ".", with: ",")].joined(separator: ";"))
        }
        return lines.joined(separator: "\n")
    }

    /// Umsätze als Datei (CSV oder PDF) zum Teilen
    func exportFile(_ list: [Transaction], pdf: Bool, title: String) -> URL? {
        let name = "Ours-Umsaetze-\(Gym.iso(Date()))." + (pdf ? "pdf" : "csv")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        if !pdf {
            guard let d = ("\u{FEFF}" + csv(list)).data(using: .utf8) else { return nil }
            try? d.write(to: url); return url
        }
        let page = CGRect(x: 0, y: 0, width: 595, height: 842)   // A4
        let r = UIGraphicsPDFRenderer(bounds: page)
        let data = r.pdfData { ctx in
            var y: CGFloat = 0
            let font = UIFont.systemFont(ofSize: 9), bold = UIFont.boldSystemFont(ofSize: 9)
            func newPage() {
                ctx.beginPage(); y = 40
                (title as NSString).draw(at: CGPoint(x: 40, y: y), withAttributes: [.font: UIFont.boldSystemFont(ofSize: 15)]); y += 26
                for (x, h) in [(40, "Datum"), (100, "Empfänger"), (290, "Kategorie"), (420, "Konto"), (500, "Betrag")] {
                    (h as NSString).draw(at: CGPoint(x: CGFloat(x), y: y), withAttributes: [.font: bold])
                }
                y += 16
            }
            newPage()
            var sum = 0
            for t in list {
                if y > 800 { newPage() }
                let cols: [(CGFloat, CGFloat, String)] = [(40, 58, Gym.date(t.date).formatted(.dateTime.day(.twoDigits).month(.twoDigits).year())), (100, 185, label(t)),
                                                          (290, 125, cat(t)), (420, 75, t.acc.flatMap { accounts[$0]?.name } ?? "Bar")]
                for (x, w, s) in cols {
                    (s as NSString).draw(in: CGRect(x: x, y: y, width: w, height: 12), withAttributes: [.font: font])
                }
                let amt = Money.text(t.amount) as NSString
                let size = amt.size(withAttributes: [.font: font])
                amt.draw(at: CGPoint(x: 555 - size.width, y: y), withAttributes: [.font: font, .foregroundColor: t.amount < 0 ? UIColor.black : UIColor.systemGreen])
                sum += t.amount; y += 14
            }
            y += 8
            ("Summe: " + Money.text(sum) + " · \(list.count) Umsätze" as NSString).draw(at: CGPoint(x: 40, y: y), withAttributes: [.font: bold])
        }
        try? data.write(to: url); return url
    }
}

// MARK: - Karten und Ansichten

/// Rücklagen (Verträge-Reiter)
struct ReservesCard: View {
    let store: BudgetStore
    var body: some View {
        let r = store.reserves()
        if !r.isEmpty {
            Card {
                Text("RÜCKLAGEN").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Text("\(Money.text(r.reduce(0) { $0 + $1.monthly })) pro Monat zurücklegen").font(.title3.bold())
                Text("Für Beiträge, die nur ein paar Mal im Jahr kommen – dann bist du nicht überrascht.").font(.caption).foregroundStyle(.secondary)
                ForEach(Array(r.enumerated()), id: \.offset) { _, x in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(x.c.name).font(.subheadline.weight(.semibold))
                            Spacer()
                            Text("\(Money.text(x.monthly))/Monat").font(.subheadline.monospacedDigit())
                        }
                        ProgressView(value: min(1, Double(x.needNow) / Double(max(1, abs(x.c.avg))))).tint(BudgetCats.green)
                        Text("\(Money.text(abs(x.c.avg))) am \(x.c.next.formatted(.dateTime.day().month().year())) · bis jetzt sollten \(Money.text(x.needNow)) zurückgelegt sein")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }
}

/// Monatsbericht in den ersten Tagen eines neuen Zeitraums (Übersicht)
struct ReportCard: View {
    let store: BudgetStore
    @State private var hidden = false
    var body: some View {
        let r = store.lastReport()
        let key = "report.hide.\(store.uid).\(r.si.start)"
        let fresh = (Calendar.current.dateComponents([.day], from: Gym.date(store.salaryInfo().start), to: Date()).day ?? 99) < 7
        if fresh && !hidden && !UserDefaults.standard.bool(forKey: key) && (r.inc > 0 || r.out > 0) {
            Card {
                HStack {
                    Text("DEIN \(Gym.date(r.si.start).formatted(.dateTime.month(.wide)).uppercased())").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Spacer()
                    Button { UserDefaults.standard.set(true, forKey: key); withAnimation { hidden = true } } label: { Image(systemName: "xmark").font(.caption.weight(.bold)) }
                        .foregroundStyle(.tertiary)
                }
                let saved = r.inc - r.out
                Text(saved >= 0 ? "\(Money.text(saved)) gespart 🎉" : "\(Money.text(-saved)) mehr ausgegeben als eingenommen").font(.title3.bold())
                    .foregroundStyle(saved >= 0 ? BudgetCats.green : BudgetCats.red)
                HStack(spacing: 8) {
                    StatTile(value: Money.text(r.inc), label: "Rein")
                    StatTile(value: Money.text(r.out), label: "Raus")
                    if r.total > 0 { StatTile(value: "\(r.ok)/\(r.total)", label: "Budgets") }
                }
                if !r.top.isEmpty {
                    Text("Am meisten: " + r.top.map { "\($0.0) \(Money.text($0.1))" }.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }
}

/// Kontowecker-Einstellung eines Kontos
struct AlarmRow: View {
    let store: BudgetStore
    let account: BankAccount
    @State private var text = ""
    @State private var on = false
    @State private var filled = false

    var body: some View {
        Section {
            Toggle(isOn: Binding(get: { on }, set: { v in on = v; save() })) { Label("Kontowecker", systemImage: "alarm.fill") }
            if on {
                HStack {
                    Text("Melden unter")
                    Spacer()
                    TextField("100", text: $text).keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(maxWidth: 90).onSubmit(save)
                    Text("€")
                }
            }
        } footer: { Text("Ours meldet sich, sobald der Kontostand unter diese Grenze fällt – höchstens einmal am Tag.") }
        .onAppear {
            guard !filled else { return }
            filled = true
            if let l = store.alarms[account.id] { on = true; text = String(l / 100) }
        }
        .onChange(of: text) { save() }
    }

    private func save() {
        let v = Double(text.replacingOccurrences(of: ",", with: ".")).map { Int($0 * 100) }
        store.setAlarm(account, on ? (v ?? 10000) : nil)
    }
}

// MARK: - Wechsel-Check (Claude sucht günstigere Tarife im Internet)

struct SwitchOffer: Identifiable { let id = UUID(); let provider: String; let tariff: String; let price: String; let saving: String; let note: String; let url: String }

struct SwitchCheckView: View {
    let store: BudgetStore
    let contract: Contract
    @State private var offers: [SwitchOffer] = []
    @State private var summary = ""
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(contract.name) · \(Money.text(abs(contract.avg))) \(contract.rhythmLabel.lowercased())").font(.headline)
                    Text("Claude sucht aktuelle Tarife im Internet und vergleicht sie mit deinem Vertrag.").font(.caption).foregroundStyle(.secondary)
                }
                if offers.isEmpty && !busy {
                    Button { Task { await run() } } label: { Label("Günstigere Angebote suchen", systemImage: "magnifyingglass") }
                }
                if busy { HStack { ProgressView(); Text("Suche Angebote … (ca. 1 Minute)").foregroundStyle(.secondary) } }
                if let error { Text(error).font(.footnote).foregroundStyle(.red) }
            }
            if !summary.isEmpty { Section { Text(summary).font(.subheadline) } }
            if !offers.isEmpty {
                Section("Angebote") {
                    ForEach(offers) { o in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(o.provider).font(.subheadline.weight(.semibold))
                                Spacer()
                                Text(o.price).font(.subheadline.monospacedDigit())
                            }
                            if !o.tariff.isEmpty { Text(o.tariff).font(.caption) }
                            if !o.saving.isEmpty { Label(o.saving, systemImage: "arrow.down.circle.fill").font(.caption.weight(.semibold)).foregroundStyle(BudgetCats.green) }
                            if !o.note.isEmpty { Text(o.note).font(.caption).foregroundStyle(.secondary) }
                            if let u = URL(string: o.url), !o.url.isEmpty { Link("Zum Angebot", destination: u).font(.caption.weight(.semibold)) }
                        }
                        .padding(.vertical, 2)
                    }
                }
                Section { Text("Angaben ohne Gewähr – prüf Laufzeit, Bedingungen und Kündigungsfrist deines Vertrags, bevor du wechselst.").font(.caption).foregroundStyle(.secondary) }
            }
        }
        .navigationTitle("Wechsel-Check")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func run() async {
        busy = true; error = nil
        defer { busy = false }
        let tx = contract.txs.prefix(3).map { "\($0.name) \($0.text)" }.joined(separator: " | ")
        do {
            let d = try await Helper.post(["mode": "fin-switch", "name": contract.name, "cat": contract.cat, "amount": abs(contract.avg),
                                           "rhythm": contract.rhythmLabel, "info": String(tx.prefix(400))], timeout: 240)
            summary = d["summary"] as? String ?? ""
            offers = ((d["offers"] as? [Any]) ?? []).map { DB.dict($0) }.map {
                SwitchOffer(provider: $0["provider"] as? String ?? "", tariff: $0["tariff"] as? String ?? "", price: $0["price"] as? String ?? "",
                            saving: $0["saving"] as? String ?? "", note: $0["note"] as? String ?? "", url: $0["url"] as? String ?? "")
            }
            if offers.isEmpty && summary.isEmpty { error = "Keine passenden Angebote gefunden." }
        } catch {
            self.error = error.localizedDescription.contains("Unbekannte") ? "Bitte zuerst den neuen Helfer-Code in Cloudflare einfügen." : error.localizedDescription
        }
    }
}

/// Export-Knopf für die Umsatzliste
struct ExportMenu: View {
    let store: BudgetStore
    let list: [Transaction]
    let title: String
    @State private var file: URL?

    var body: some View {
        Menu {
            Button("Als CSV (Excel)", systemImage: "tablecells") { file = store.exportFile(list, pdf: false, title: title) }
            Button("Als PDF", systemImage: "doc.richtext") { file = store.exportFile(list, pdf: true, title: title) }
        } label: { Image(systemName: "square.and.arrow.up") }
        .sheet(item: Binding(get: { file.map { FileRef(url: $0) } }, set: { file = $0?.url })) { f in ShareSheet(url: f.url) }
    }
}

struct FileRef: Identifiable { let url: URL; var id: String { url.path } }

struct ShareSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: [url], applicationActivities: nil) }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}
