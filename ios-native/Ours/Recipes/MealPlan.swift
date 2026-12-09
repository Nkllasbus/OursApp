import SwiftUI
import MapKit
import CoreLocation
import FirebaseDatabase
import FirebaseAuth

// MARK: - Daten: spaces/<rezepte>/weeks/<Montag>

struct PlanMeal: Identifiable, Hashable {
    var id: String { day + slot }
    var day: String
    var slot: String            // breakfast | lunch | dinner
    var title: String
    var rid: String?            // eigenes Rezept
    var emoji: String?
    var minutes: Int
    var cost: Double
    var ingredients: [String]
    var steps: [String]
    var reuse: String
    var byAI: Bool
    var kcal: Double = 0, p: Double = 0, c: Double = 0, f: Double = 0   // pro Portion

    static func parse(day: String, slot: String, _ raw: Any?) -> PlanMeal? {
        let v = DB.dict(raw)
        guard let t = v["title"] as? String, !t.isEmpty else { return nil }
        let rid = (v["rid"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        return PlanMeal(day: day, slot: slot, title: t, rid: rid, emoji: v["emoji"] as? String, minutes: Int(DB.num(v["min"])), cost: DB.num(v["cost"]),
                        ingredients: Gym.stringList(v["ing"]), steps: Gym.stringList(v["steps"]), reuse: v["reuse"] as? String ?? "", byAI: (v["by"] as? String) == "ai",
                        kcal: DB.num(v["kcal"]), p: DB.num(v["p"]), c: DB.num(v["c"]), f: DB.num(v["f"]))
    }
    var dict: [String: Any] {
        var d: [String: Any] = ["title": title, "min": minutes, "cost": cost, "ing": ingredients, "steps": steps, "reuse": reuse, "by": byAI ? "ai" : "me"]
        if let rid { d["rid"] = rid }; if let emoji { d["emoji"] = emoji }
        if kcal > 0 { d["kcal"] = kcal; d["p"] = p; d["c"] = c; d["f"] = f }
        return d
    }
}

struct ShopItem: Identifiable, Hashable {
    let id: String
    var item: String, amount: String, section: String, price: Double, store: String, uses: Int, done: Bool
    var checked = false     // Preis im Internet nachgeschaut
    var src = ""            // Quelle, z. B. lidl.de
}

enum MealSlot2 {
    static let all = ["breakfast", "lunch", "dinner"]
    static func label(_ s: String) -> String { ["breakfast": "Frühstück", "lunch": "Mittag", "dinner": "Abend"][s] ?? s }
}

@MainActor
@Observable
final class MealPlanStore {
    let recipes: RecipeStore
    var monday: String = Gym.iso(Gym.monday(offsetWeeks: 0))
    var meals: [String: [String: PlanMeal]] = [:]   // Tag → Slot → Gericht
    var shop: [ShopItem] = []
    var total: Double = 0
    var shared: [String] = []
    var tip = ""
    var budget: Double = 0
    var priced = false
    var pricedAt: Double = 0
    var priceNote = ""
    var generating = false
    var error: String?
    /// Ladebildschirm beim Planen: sichtbar, bis man „Plan ansehen“ tippt
    var progressVisible = false
    var finished = false
    var lastOptions: Options?
    @ObservationIgnored private var handle: (DatabaseReference, UInt)?

    init(recipes: RecipeStore) { self.recipes = recipes }

    var days: [String] { (0..<7).map { Gym.iso(Calendar.current.date(byAdding: .day, value: $0, to: Gym.date(monday))!) } }
    private var ref: DatabaseReference? { recipes.sid.map { DB.root.child("spaces/\($0)/weeks/\(monday)") } }

    func setWeek(_ offset: Int) {
        monday = Gym.iso(Gym.monday(offsetWeeks: offset))
        attach()
    }

    func attach() {
        if let hh = handle { hh.0.removeObserver(withHandle: hh.1) }
        meals = [:]; shop = []; total = 0; shared = []; tip = ""
        guard let ref else { return }
        ref.keepSynced(true)
        let h = ref.observe(.value) { [weak self] snap in
            let v = DB.dict(snap.value)
            Task { @MainActor in self?.apply(v) }
        }
        handle = (ref, h)
    }

    private func apply(_ v: [String: Any]) {
        var m: [String: [String: PlanMeal]] = [:]
        for (d, slots) in DB.dict(v["days"]) { for (s, raw) in DB.dict(slots) { if let x = PlanMeal.parse(day: d, slot: s, raw) { m[d, default: [:]][s] = x } } }
        meals = m
        let shopRaw: [(String, Any)] = (v["shop"] as? [Any]).map { $0.enumerated().map { (String($0.offset), $0.element) } } ?? DB.dict(v["shop"]).map { ($0.key, $0.value) }
        shop = shopRaw.compactMap { k, raw in
            let x = DB.dict(raw); guard let it = x["item"] as? String else { return nil }
            return ShopItem(id: k, item: it, amount: x["amount"] as? String ?? "", section: x["section"] as? String ?? "Sonstiges", price: DB.num(x["price"]),
                            store: x["store"] as? String ?? "", uses: Int(DB.num(x["uses"])), done: (x["done"] as? Bool) ?? false,
                            checked: (x["checked"] as? Bool) ?? false, src: x["src"] as? String ?? "")
        }.sorted { (Int($0.id) ?? 0) < (Int($1.id) ?? 0) }
        total = DB.num(v["total"]); shared = Gym.stringList(v["shared"]); tip = v["tip"] as? String ?? ""
        priced = (v["priced"] as? Bool) ?? false; pricedAt = DB.num(v["pricedAt"]); priceNote = v["priceNote"] as? String ?? ""
        budget = DB.num(DB.dict(v["settings"])["budget"])
    }

    func meal(_ day: String, _ slot: String) -> PlanMeal? { meals[day]?[slot] }

    /// Nährwerte pro Portion: eigenes Rezept (berechnet) vor Schätzung aus dem Plan
    func nutrition(_ m: PlanMeal) -> (kcal: Double, p: Double, c: Double, f: Double)? {
        if let r = m.rid.flatMap({ recipes.recipes[$0] }), let n = r.nut, n["kcal"] > 0 { return (n["kcal"], n["p"], n["c"], n["f"]) }
        return m.kcal > 0 ? (m.kcal, m.p, m.c, m.f) : nil
    }
    func dayKcal(_ day: String) -> Double { (meals[day] ?? [:]).values.compactMap { nutrition($0)?.kcal }.reduce(0, +) }

    /// Gericht ins Essen-Tagebuch eintragen (users/<uid>/meals/<tag>/<mahlzeit>/<id>)
    func logToDiary(_ m: PlanMeal) {
        guard let uid = Auth.auth().currentUser?.uid else { return }
        let n = nutrition(m)
        var d: [String: Any] = ["title": m.title, "por": 1, "at": DB.nowMs,
                                "kcal": (n?.kcal ?? 0).rounded(), "p": n?.p ?? 0, "c": n?.c ?? 0, "f": n?.f ?? 0, "zu": 0, "bs": 0, "sa": 0, "fs": 0]
        if let rid = m.rid { d["rid"] = rid }
        if n == nil || m.rid == nil { d["part"] = n == nil }
        DB.root.child("users/\(uid)/meals/\(m.day)/\(m.slot)/\(RecipeStore.newID())").put(d)
        info = "Ins Essen-Tagebuch eingetragen"
    }
    var plannedCost: Double { meals.values.flatMap(\.values).reduce(0) { $0 + $1.cost } }

    // MARK: von Hand

    func set(_ m: PlanMeal) {
        ref?.child("days/\(m.day)/\(m.slot)").put(m.dict)
        meals[m.day, default: [:]][m.slot] = m
    }
    func remove(_ m: PlanMeal) {
        ref?.child("days/\(m.day)/\(m.slot)").drop()
        meals[m.day]?[m.slot] = nil
    }
    func toggleShop(_ s: ShopItem) {
        ref?.child("shop/\(s.id)/done").put(!s.done)
        if let i = shop.firstIndex(of: s) { shop[i].done.toggle() }
    }
    func clearWeek() { ref?.drop() }

    /// Gericht aus dem Plan als eigenes Rezept speichern
    func saveAsRecipe(_ m: PlanMeal) -> String {
        let r = Recipe(id: RecipeStore.newID(), title: m.title, cover: nil, category: "haupt", servings: max(1, settingsPersons), ingredients: m.ingredients,
                       steps: m.steps, source: nil, stars: nil, have: [], createdAt: DB.nowMs)
        recipes.save(r, isNew: true)
        var x = m; x.rid = r.id; set(x)
        return r.id
    }
    var settingsPersons: Int { UserDefaults.standard.object(forKey: "plan.persons") as? Int ?? 2 }

    // MARK: Einzelnes Gericht neu würfeln

    var rerolling: Set<String> = []

    /// Einstellungen aus dem letzten Planen (sonst die gespeicherten Vorgaben)
    func currentOptions() -> Options {
        if let o = lastOptions { return o }
        let d = UserDefaults.standard
        var slots = ["dinner"]; if d.bool(forKey: "plan.lunch") { slots.insert("lunch", at: 0) }; if d.bool(forKey: "plan.breakfast") { slots.insert("breakfast", at: 0) }
        return Options(budget: budget > 0 ? budget : (d.object(forKey: "plan.budget") as? Double ?? 60), persons: d.object(forKey: "plan.persons") as? Int ?? 2,
                       lazy: Int(d.object(forKey: "plan.lazy") as? Double ?? 2) + 1, slots: slots,
                       stores: (d.string(forKey: "plan.stores") ?? "").split(separator: "|").map(String.init),
                       useOwn: d.object(forKey: "plan.useOwn") as? Bool ?? true, diet: d.string(forKey: "plan.diet") ?? "alles",
                       avoid: d.string(forKey: "plan.avoid") ?? "", pantry: d.string(forKey: "plan.pantry") ?? "")
    }

    /// ein anderes Gericht für diesen Platz – passend zum Rest der Woche, Einkaufsliste wird angepasst
    func reroll(_ m: PlanMeal) async {
        guard let ref, !rerolling.contains(m.id) else { return }
        rerolling.insert(m.id); defer { rerolling.remove(m.id) }
        let o = currentOptions()
        let others = meals.values.flatMap(\.values).filter { $0.id != m.id }.map { "\($0.title) (\($0.ingredients.prefix(6).joined(separator: ", ")))" }
        let own: [[String: Any]] = o.useOwn ? recipes.list.prefix(40).map { ["id": $0.id, "title": $0.title, "ingredients": Array($0.ingredients.prefix(12))] } : []
        let body: [String: Any] = ["mode": "meal-swap", "old": m.title, "oldIngredients": m.ingredients, "slot": m.slot,
                                   "day": Gym.date(m.day).formatted(.dateTime.weekday(.wide)), "others": others,
                                   "shopping": shop.map { "\($0.item) \($0.amount)" }, "persons": o.persons, "lazy": o.lazy,
                                   "budget": max(0, o.budget - (total > 0 ? total : plannedCost) + m.cost), "stores": o.stores,
                                   "diet": o.diet, "avoid": o.avoid, "own": own, "used": meals.values.flatMap(\.values).map(\.title)]
        do {
            let d = try await Helper.post(body, timeout: 120)
            let x = DB.dict(d["meal"])
            guard let t = x["title"] as? String, !t.isEmpty else { throw MailError(text: "Claude hat kein Gericht vorgeschlagen.") }
            let rid = (x["rid"] as? String).flatMap { recipes.recipes[$0] != nil ? $0 : nil }
            let new = PlanMeal(day: m.day, slot: m.slot, title: t, rid: rid, emoji: (x["emoji"] as? String).flatMap { $0.isEmpty ? nil : $0 },
                               minutes: Int(DB.num(x["minutes"])), cost: DB.num(x["cost"]), ingredients: Gym.stringList(x["ingredients"]),
                               steps: Gym.stringList(x["steps"]), reuse: x["reuse"] as? String ?? "", byAI: true,
                               kcal: DB.num(x["kcal"]), p: DB.num(x["protein"]), c: DB.num(x["carbs"]), f: DB.num(x["fat"]))
            set(new)
            // Einkaufsliste: nicht mehr Gebrauchtes raus, Neues dazu
            let remove = Set(Gym.stringList(d["remove"]).map { $0.lowercased() })
            var list = shop.filter { !remove.contains($0.item.lowercased()) }.map { s -> [String: Any] in
                ["item": s.item, "amount": s.amount, "section": s.section, "price": s.price, "store": s.store, "uses": s.uses, "done": s.done] }
            for a in (d["add"] as? [Any]) ?? [] {
                let y = DB.dict(a)
                guard let it = y["item"] as? String, !it.isEmpty else { continue }
                list.append(["item": it, "amount": y["amount"] as? String ?? "", "section": y["section"] as? String ?? "Sonstiges",
                             "price": DB.num(y["price"]), "store": y["store"] as? String ?? "", "uses": 1, "done": false])
            }
            let newTotal = list.reduce(0.0) { $0 + DB.num($1["price"]) }
            ref.child("shop").put(list)
            ref.child("total").put(newTotal)
            if let note = d["note"] as? String, !note.isEmpty { info = note } else { info = "Neu gewürfelt: \(t)" }
        } catch {
            self.error = error.localizedDescription.contains("Unbekannte") ? "Der Helfer in Cloudflare ist noch nicht aktualisiert (Neu würfeln fehlt)." : error.localizedDescription
            progressVisible = false
            rerollError = self.error
        }
    }

    var info: String?
    var rerollError: String?

    // MARK: automatisch (Claude über den Helfer)

    struct Options {
        var budget: Double, persons: Int, lazy: Int, slots: [String], stores: [String], useOwn: Bool, diet: String, avoid: String, pantry: String
        var livePrices = true
    }

    func generate(_ o: Options) async {
        guard let ref else { return }
        generating = true; error = nil; finished = false; progressVisible = true; lastOptions = o
        defer { generating = false }
        let own: [[String: Any]] = o.useOwn ? recipes.list.prefix(40).map { ["id": $0.id, "title": $0.title, "ingredients": Array($0.ingredients.prefix(15))] } : []
        let body: [String: Any] = ["mode": "meal-plan", "budget": o.budget, "persons": o.persons, "lazy": o.lazy, "slots": o.slots, "stores": o.stores,
                                   "own": own, "diet": o.diet, "avoid": o.avoid, "pantry": o.pantry, "livePrices": o.livePrices, "days": days.map { Gym.date($0).formatted(.dateTime.weekday(.wide)) }]
        do {
            let d = try await Helper.post(body, timeout: o.livePrices ? 480 : 240)
            var daysOut: [String: Any] = [:]
            for (i, raw) in ((d["days"] as? [Any]) ?? []).enumerated() where i < 7 {
                var slots: [String: Any] = [:]
                for m in (DB.dict(raw)["meals"] as? [Any]) ?? [] {
                    let x = DB.dict(m)
                    guard let slot = x["slot"] as? String, o.slots.contains(slot), let t = x["title"] as? String else { continue }
                    let rid = (x["rid"] as? String).flatMap { id in recipes.recipes[id] != nil ? id : nil }
                    var e: [String: Any] = ["title": t, "min": Int(DB.num(x["minutes"])), "cost": DB.num(x["cost"]), "ing": Gym.stringList(x["ingredients"]),
                                            "steps": Gym.stringList(x["steps"]), "reuse": x["reuse"] as? String ?? "", "by": "ai",
                                            "kcal": DB.num(x["kcal"]), "p": DB.num(x["protein"]), "c": DB.num(x["carbs"]), "f": DB.num(x["fat"])]
                    if let rid { e["rid"] = rid }
                    if let em = x["emoji"] as? String, !em.isEmpty { e["emoji"] = em }
                    slots[slot] = e
                }
                daysOut[days[i]] = slots
            }
            let shopOut = ((d["shopping"] as? [Any]) ?? []).map { DB.dict($0) }.map { x -> [String: Any] in
                ["item": x["item"] as? String ?? "", "amount": x["amount"] as? String ?? "", "section": x["section"] as? String ?? "Sonstiges",
                 "price": DB.num(x["price"]), "store": x["store"] as? String ?? "", "uses": Int(DB.num(x["uses"])),
                 "checked": (x["checked"] as? Bool) ?? false, "src": x["src"] as? String ?? ""]
            }
            ref.put(["days": daysOut, "shop": shopOut, "total": DB.num(d["total"]), "shared": Gym.stringList(d["shared"]), "tip": d["tip"] as? String ?? "",
                     "priced": (d["priced"] as? Bool) ?? false, "pricedAt": DB.num(d["pricedAt"]), "priceNote": d["priceNote"] as? String ?? "",
                     "settings": ["budget": o.budget, "persons": o.persons, "lazy": o.lazy, "stores": o.stores], "at": DB.nowMs])
            finished = true
        } catch {
            self.error = error.localizedDescription.contains("Unbekannte") ? "Der Helfer in Cloudflare ist noch nicht aktualisiert (Wochenplan fehlt)." : error.localizedDescription
        }
    }
}

// MARK: - Supermärkte in der Nähe

@MainActor
@Observable
final class NearbyStores: NSObject, CLLocationManagerDelegate {
    var names: [(String, Int)] = []   // Kette, Entfernung in m
    var state = "idle"                // idle | locating | done | denied
    private let lm = CLLocationManager()

    static let common = ["Aldi", "Lidl", "Penny", "Netto", "Rewe", "Edeka", "Kaufland", "Norma", "Globus", "Tegut"]

    func find() {
        lm.delegate = self
        state = "locating"
        if lm.authorizationStatus == .notDetermined { lm.requestWhenInUseAuthorization() } else { lm.requestLocation() }
    }
    nonisolated func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        Task { @MainActor in
            switch m.authorizationStatus {
            case .authorizedWhenInUse, .authorizedAlways: m.requestLocation()
            case .denied, .restricted: self.state = "denied"
            default: break
            }
        }
    }
    nonisolated func locationManager(_ m: CLLocationManager, didFailWithError error: Error) { Task { @MainActor in if self.state == "locating" { self.state = "denied" } } }
    nonisolated func locationManager(_ m: CLLocationManager, didUpdateLocations locs: [CLLocation]) {
        guard let loc = locs.last else { return }
        Task { @MainActor in await self.search(loc) }
    }

    private func search(_ loc: CLLocation) async {
        let req = MKLocalSearch.Request()
        req.naturalLanguageQuery = "Supermarkt"
        req.region = MKCoordinateRegion(center: loc.coordinate, latitudinalMeters: 6000, longitudinalMeters: 6000)
        req.resultTypes = .pointOfInterest
        let items = (try? await MKLocalSearch(request: req).start())?.mapItems ?? []
        var best: [String: Int] = [:]
        for it in items {
            let raw = it.name ?? ""
            // Kette erkennen (z. B. „REWE Markt Müller“ → Rewe)
            let chain = Self.common.first { raw.lowercased().contains($0.lowercased()) } ?? raw.split(separator: " ").first.map(String.init) ?? raw
            guard !chain.isEmpty else { continue }
            let dist = Int(it.placemark.location?.distance(from: loc) ?? 99999)
            best[chain] = min(best[chain] ?? Int.max, dist)
        }
        names = best.sorted { $0.value < $1.value }.prefix(12).map { ($0.key, $0.value) }
        state = "done"
    }
}

// MARK: - Wochenansicht

struct WeekPlanView: View {
    let recipes: RecipeStore
    @State private var plan: MealPlanStore?
    @State private var offset = 0
    @State private var wizard = false
    @State private var picking: PickRef?
    @State private var openMeal: PlanMeal?
    @State private var showShop = false
    @State private var confirmClear = false

    struct PickRef: Identifiable { let day: String; let slot: String; var id: String { day + slot } }

    var body: some View {
        Group {
            if let plan { content(plan) } else { ProgressView().padding(.top, 40) }
        }
        .onAppear {
            if plan == nil { let p = MealPlanStore(recipes: recipes); p.attach(); plan = p }
        }
        .onChange(of: recipes.sid) { plan?.attach() }
    }

    @ViewBuilder private func content(_ p: MealPlanStore) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            weekHeader(p)
            actionCard(p)
            if !p.shared.isEmpty || p.total > 0 { SummaryCard(plan: p) }
            ForEach(p.days, id: \.self) { d in
                DayPlanCard(plan: p, day: d, pick: { picking = PickRef(day: d, slot: $0) }, open: { openMeal = $0 })
            }
            if !p.meals.isEmpty {
                Button("Woche leeren", role: .destructive) { confirmClear = true }.frame(maxWidth: .infinity).padding(.top, 4)
            }
        }
        .padding(.horizontal, 16)
        .sheet(isPresented: $wizard) { PlanWizard(plan: p) }
        .sheet(item: $picking) { r in PickMealSheet(plan: p, day: r.day, slot: r.slot) }
        .sheet(item: $openMeal) { m in NavigationStack { PlanMealDetail(plan: p, meal: m) } }
        .sheet(isPresented: $showShop) { NavigationStack { ShoppingListView(plan: p) } }
        .confirmationDialog("Ganze Woche leeren?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Leeren", role: .destructive) { p.clearWeek() }
        }
        .fullScreenCover(isPresented: Binding(get: { p.progressVisible }, set: { p.progressVisible = $0 })) { PlanProgressView(plan: p) }
        .alert("Neu würfeln", isPresented: Binding(get: { p.rerollError != nil }, set: { if !$0 { p.rerollError = nil; p.error = nil } })) { Button("OK") {} } message: { Text(p.rerollError ?? "") }
        .overlay(alignment: .bottom) {
            if let t = p.info {
                Text(t).font(.subheadline.weight(.semibold)).foregroundStyle(.white).padding(.horizontal, 16).padding(.vertical, 10)
                    .background(Color.black.opacity(0.78), in: Capsule()).padding(.bottom, 10)
                    .task(id: t) { try? await Task.sleep(nanoseconds: 2_600_000_000); p.info = nil }
            }
        }
    }

    private func weekHeader(_ p: MealPlanStore) -> some View {
        HStack {
            Button { offset -= 1; p.setWeek(offset) } label: { Image(systemName: "chevron.left").frame(width: 36, height: 36) }
            Spacer()
            VStack(spacing: 1) {
                Text(offset == 0 ? "Diese Woche" : offset == 1 ? "Nächste Woche" : offset == -1 ? "Letzte Woche" : "Woche").font(.headline)
                Text("\(Gym.date(p.days[0]).formatted(.dateTime.day().month())) – \(Gym.date(p.days[6]).formatted(.dateTime.day().month()))")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button { offset += 1; p.setWeek(offset) } label: { Image(systemName: "chevron.right").frame(width: 36, height: 36) }
        }
        .sensoryFeedback(.selection, trigger: offset)
    }

    private func actionCard(_ p: MealPlanStore) -> some View {
        HStack(spacing: 10) {
            Button { wizard = true } label: {
                Label(p.generating ? "Plane …" : "Woche planen lassen", systemImage: "wand.and.stars")
                    .font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity).padding(.vertical, 12)
                    .foregroundStyle(.white).background(OursPage.recipes.color.gradient, in: Capsule())
            }
            .disabled(p.generating)
            if !p.shop.isEmpty {
                Button { showShop = true } label: {
                    Label("Einkauf", systemImage: "cart").font(.subheadline.weight(.semibold)).padding(.vertical, 12).padding(.horizontal, 16)
                        .background(Color(.secondarySystemGroupedBackground), in: Capsule())
                }
            }
        }
        .buttonStyle(PressStyle())
        .overlay(alignment: .bottom) {
            if p.generating {
                Text("Claude stellt deinen Plan zusammen – das dauert etwa eine Minute.").font(.caption).foregroundStyle(.secondary).offset(y: 22)
            }
        }
        .padding(.bottom, p.generating ? 18 : 0)
    }
}

struct SummaryCard: View {
    let plan: MealPlanStore
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(Money.euro(plan.total > 0 ? plan.total : plan.plannedCost)).font(.title2.bold())
                if plan.budget > 0 { Text("von \(Money.euro(plan.budget)) Budget").foregroundStyle(.secondary) }
                Spacer()
            }
            if plan.budget > 0 {
                ProgressView(value: min(1, (plan.total > 0 ? plan.total : plan.plannedCost) / plan.budget))
                    .tint((plan.total > plan.budget) ? BudgetCats.red : OursPage.recipes.color)
            }
            if !plan.shared.isEmpty {
                Text("Mehrfach verwendet").font(.caption.weight(.semibold)).foregroundStyle(.secondary).padding(.top, 2)
                FlowLayout(spacing: 6) {
                    ForEach(plan.shared, id: \.self) { s in
                        Text("♻︎ " + s).font(.caption).padding(.horizontal, 9).padding(.vertical, 4)
                            .background(Color(hex: 0x3F9467).opacity(0.12), in: Capsule()).foregroundStyle(Color(hex: 0x3F9467))
                    }
                }
            }
            if plan.priced {
                Label("Preise im Internet geprüft\(plan.pricedAt > 0 ? " am " + Date(timeIntervalSince1970: plan.pricedAt / 1000).formatted(.dateTime.day().month()) : "")", systemImage: "checkmark.seal.fill")
                    .font(.caption).foregroundStyle(Color(hex: 0x3F9467))
            } else if plan.total > 0 {
                Label(plan.priceNote.isEmpty ? "Preise geschätzt" : plan.priceNote, systemImage: "questionmark.circle").font(.caption).foregroundStyle(.secondary)
            }
            if !plan.tip.isEmpty { Text(plan.tip).font(.caption).foregroundStyle(.secondary) }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

struct DayPlanCard: View {
    let plan: MealPlanStore
    let day: String
    let pick: (String) -> Void
    let open: (PlanMeal) -> Void

    var body: some View {
        let isToday = day == Gym.iso(Date())
        let slots = plan.meals.values.flatMap(\.keys).contains("breakfast") ? MealSlot2.all : ["lunch", "dinner"]
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(Gym.date(day).formatted(.dateTime.weekday(.wide))).font(.headline).foregroundStyle(isToday ? OursPage.recipes.color : .primary)
                Text(Gym.date(day).formatted(.dateTime.day().month())).font(.subheadline).foregroundStyle(.secondary)
                Spacer()
                if plan.dayKcal(day) > 0 { Text("≈ \(Int(plan.dayKcal(day))) kcal").font(.caption.monospacedDigit()).foregroundStyle(.secondary) }
            }
            ForEach(slots, id: \.self) { s in
                if let m = plan.meal(day, s) {
                    HStack(spacing: 6) {
                        Button { open(m) } label: { MealRow(meal: m, recipes: plan.recipes, kcal: plan.nutrition(m)?.kcal) }.buttonStyle(.plain)
                        DiceButton(busy: plan.rerolling.contains(m.id)) { Task { await plan.reroll(m) } }
                    }
                        .contextMenu {
                            Button("Neu würfeln", systemImage: "dice") { Task { await plan.reroll(m) } }
                            Button("Selbst aussuchen", systemImage: "arrow.triangle.2.circlepath") { pick(s) }
                            Button("Entfernen", systemImage: "trash", role: .destructive) { plan.remove(m) }
                        }
                } else {
                    Button { pick(s) } label: {
                        HStack {
                            Text(MealSlot2.label(s)).font(.caption.weight(.semibold)).foregroundStyle(.secondary).frame(width: 64, alignment: .leading)
                            Label("Gericht eintragen", systemImage: "plus").font(.subheadline).foregroundStyle(OursPage.recipes.color)
                            Spacer()
                        }
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

struct MealRow: View {
    let meal: PlanMeal
    let recipes: RecipeStore
    var kcal: Double? = nil
    var body: some View {
        let r = meal.rid.flatMap { recipes.recipes[$0] }
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(hex: 0xF5E9DA))
                if let r, let img = recipes.image(r.cover) { Image(uiImage: img).resizable().scaledToFill() }
                else { Text(meal.emoji ?? r.map { DishEmoji.of($0) } ?? DishEmoji.guess(meal.title) ?? "🍽️").font(.system(size: 24)) }
            }
            .frame(width: 46, height: 46).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(MealSlot2.label(meal.slot)).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                Text(meal.title).font(.subheadline.weight(.semibold)).lineLimit(2).foregroundStyle(.primary)
                HStack(spacing: 8) {
                    if meal.minutes > 0 { Label("\(meal.minutes) Min.", systemImage: "clock").font(.caption2).foregroundStyle(.secondary) }
                    if meal.cost > 0 { Text(Money.euro(meal.cost)).font(.caption2).foregroundStyle(.secondary) }
                    if let k = kcal { Label("\(Int(k)) kcal", systemImage: "flame").font(.caption2).foregroundStyle(.secondary) }
                    if r != nil { Label("Dein Rezept", systemImage: "book.closed").font(.caption2).foregroundStyle(OursPage.recipes.color) }
                }
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }
}

/// Würfel: ein anderes Gericht für diesen Platz
struct DiceButton: View {
    let busy: Bool
    let action: () -> Void
    @State private var spin = 0.0
    var body: some View {
        Button {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.6)) { spin += 360 }
            action()
        } label: {
            ZStack {
                Circle().fill(OursPage.recipes.color.opacity(0.12))
                if busy { ProgressView().controlSize(.small) }
                else { Image(systemName: "dice.fill").font(.system(size: 16)).foregroundStyle(OursPage.recipes.color).rotationEffect(.degrees(spin)) }
            }
            .frame(width: 38, height: 38)
        }
        .buttonStyle(.plain)
        .disabled(busy)
        .sensoryFeedback(.impact(weight: .medium), trigger: spin)
        .accessibilityLabel("Neu würfeln")
    }
}

// MARK: - Gericht von Hand eintragen

struct PickMealSheet: View {
    let plan: MealPlanStore
    let day: String
    let slot: String
    @Environment(\.dismiss) private var dismiss
    @State private var q = ""

    var body: some View {
        NavigationStack {
            List {
                if !q.trimmingCharacters(in: .whitespaces).isEmpty {
                    Section {
                        Button { add(title: q.trimmingCharacters(in: .whitespaces), rid: nil) } label: { Label("„\(q)“ eintragen", systemImage: "square.and.pencil") }
                    }
                }
                Section("Deine Rezepte") {
                    let list = plan.recipes.list.filter { q.isEmpty || $0.title.localizedCaseInsensitiveContains(q) }
                    if list.isEmpty { Text("Keine passenden Rezepte.").foregroundStyle(.secondary) }
                    ForEach(list) { r in
                        Button { add(title: r.title, rid: r.id) } label: {
                            HStack { Text(DishEmoji.of(r)); Text(r.title).foregroundStyle(.primary) }
                        }
                    }
                }
            }
            .searchable(text: $q, placement: .navigationBarDrawer(displayMode: .always), prompt: "Rezept suchen oder Gericht eintippen")
            .navigationTitle("\(Gym.date(day).formatted(.dateTime.weekday(.wide))) · \(MealSlot2.label(slot))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } } }
        }
    }

    private func add(title: String, rid: String?) {
        plan.set(PlanMeal(day: day, slot: slot, title: title, rid: rid, emoji: nil, minutes: 0, cost: 0, ingredients: [], steps: [], reuse: "", byAI: false))
        dismiss()
    }
}

// MARK: - Gericht ansehen

struct PlanMealDetail: View {
    let plan: MealPlanStore
    let meal: PlanMeal
    @Environment(\.dismiss) private var dismiss
    @State private var openRecipe: String?

    var body: some View {
        let r = meal.rid.flatMap { plan.recipes.recipes[$0] }
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text(meal.emoji ?? r.map { DishEmoji.of($0) } ?? DishEmoji.guess(meal.title) ?? "🍽️").font(.system(size: 54))
                    Text(meal.title).font(.title2.bold())
                    HStack(spacing: 12) {
                        if meal.minutes > 0 { Label("\(meal.minutes) Min.", systemImage: "clock") }
                        if meal.cost > 0 { Label("ca. \(Money.euro(meal.cost))", systemImage: "eurosign.circle") }
                    }
                    .font(.subheadline).foregroundStyle(.secondary)
                    if !meal.reuse.isEmpty { Label(meal.reuse, systemImage: "arrow.3.trianglepath").font(.subheadline).foregroundStyle(Color(hex: 0x3F9467)) }
                }
                .padding(.vertical, 4)
            }
            if let n = plan.nutrition(meal) {
                Section {
                    HStack {
                        nut("\(Int(n.kcal))", "kcal"); nut("\(Int(n.p.rounded())) g", "Eiweiß"); nut("\(Int(n.c.rounded())) g", "Kohlenh."); nut("\(Int(n.f.rounded())) g", "Fett")
                    }
                } header: { Text("Nährwerte pro Portion") } footer: { Text(meal.rid != nil && r?.nut != nil ? "Aus deinem Rezept berechnet." : "Geschätzt – Richtwerte.") }
            }
            Section { Button { plan.logToDiary(meal) } label: { Label("Gegessen – ins Essen-Tagebuch", systemImage: "fork.knife.circle") } }
            if let r {
                Section { Button { openRecipe = r.id } label: { Label("Rezept öffnen", systemImage: "book.closed") } }
            } else {
                if !meal.ingredients.isEmpty { Section("Zutaten") { ForEach(meal.ingredients, id: \.self) { Text($0) } } }
                if !meal.steps.isEmpty {
                    Section("Zubereitung") {
                        ForEach(Array(meal.steps.enumerated()), id: \.offset) { i, s in StepCard(index: i, text: s, icon: StepIcon.guess(s)) }
                    }
                }
                if !meal.ingredients.isEmpty || !meal.steps.isEmpty {
                    Section { Button { openRecipe = plan.saveAsRecipe(meal) } label: { Label("Als Rezept speichern", systemImage: "square.and.arrow.down") } }
                }
            }
            Section {
                Button { Task { await plan.reroll(meal); dismiss() } } label: {
                    HStack { Label("Neues Gericht würfeln", systemImage: "dice"); if plan.rerolling.contains(meal.id) { Spacer(); ProgressView() } }
                }
                .disabled(plan.rerolling.contains(meal.id))
            } footer: { Text("Claude sucht ein anderes Gericht, das zum Rest der Woche passt, und passt die Einkaufsliste an.") }
            Section { Button("Aus dem Plan nehmen", role: .destructive) { plan.remove(meal); dismiss() } }
        }
        .navigationTitle(MealSlot2.label(meal.slot))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
        .sheet(item: Binding(get: { openRecipe.map { RidRef(id: $0) } }, set: { openRecipe = $0?.id })) { x in
            NavigationStack { RecipeDetailView(store: plan.recipes, id: x.id) }
        }
    }
}

struct RidRef: Identifiable { let id: String }

private func nut(_ v: String, _ l: String) -> some View {
    VStack(spacing: 2) { Text(v).font(.headline.monospacedDigit()); Text(l).font(.caption).foregroundStyle(.secondary) }.frame(maxWidth: .infinity)
}

// MARK: - Einkaufsliste

struct ShoppingListView: View {
    let plan: MealPlanStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let groups = Dictionary(grouping: plan.shop, by: \.section).sorted { $0.key < $1.key }
        let open = plan.shop.filter { !$0.done }.reduce(0) { $0 + $1.price }
        List {
            Section {
                HStack {
                    Text("Noch zu kaufen").foregroundStyle(.secondary)
                    Spacer()
                    Text("ca. \(Money.euro(open))").bold()
                }
            }
            ForEach(groups, id: \.key) { sec, items in
                Section(sec) {
                    ForEach(items) { s in
                        Button { plan.toggleShop(s) } label: {
                            HStack(spacing: 10) {
                                Image(systemName: s.done ? "checkmark.circle.fill" : "circle").foregroundStyle(s.done ? OursPage.recipes.color : Color.secondary).font(.title3)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(s.item).strikethrough(s.done).foregroundStyle(s.done ? Color.secondary : Color.primary)
                                    Text([s.amount, s.store, s.uses > 1 ? "für \(s.uses) Gerichte" : ""].filter { !$0.isEmpty }.joined(separator: " · "))
                                        .font(.caption).foregroundStyle(.secondary)
                                    if s.checked {
                                        Label("aktueller Preis\(s.src.isEmpty ? "" : " · " + s.src)", systemImage: "checkmark.seal.fill").font(.caption2).foregroundStyle(Color(hex: 0x3F9467))
                                    } else if s.price > 0 {
                                        Text("geschätzt").font(.caption2).foregroundStyle(.tertiary)
                                    }
                                }
                                Spacer()
                                if s.price > 0 { Text(Money.euro(s.price)).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary) }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .navigationTitle("Einkaufsliste")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } }
            ToolbarItem(placement: .topBarLeading) {
                ShareLink(item: groups.map { "\($0.key):\n" + $0.value.map { "• \($0.item) \($0.amount)" }.joined(separator: "\n") }.joined(separator: "\n\n")) {
                    Image(systemName: "square.and.arrow.up")
                }
            }
        }
        .sensoryFeedback(.selection, trigger: plan.shop.map(\.done))
    }
}

// MARK: - Woche planen lassen

struct PlanWizard: View {
    let plan: MealPlanStore
    @Environment(\.dismiss) private var dismiss
    @State private var near = NearbyStores()
    @AppStorage("plan.budget") private var budget: Double = 60
    @AppStorage("plan.lazy") private var lazy: Double = 2
    @AppStorage("plan.persons") private var persons = 2
    @AppStorage("plan.useOwn") private var useOwn = true
    @AppStorage("plan.lunch") private var lunch = false
    @AppStorage("plan.breakfast") private var breakfast = false
    @AppStorage("plan.diet") private var diet = "alles"
    @AppStorage("plan.stores") private var storesRaw = ""
    @AppStorage("plan.avoid") private var avoid = ""
    @AppStorage("plan.pantry") private var pantry = ""
    @AppStorage("plan.livePrices") private var livePrices = true

    private var stores: Set<String> {
        get { Set(storesRaw.split(separator: "|").map(String.init)) }
    }
    private func toggle(_ s: String) {
        var x = stores; if x.contains(s) { x.remove(s) } else { x.insert(s) }
        storesRaw = x.sorted().joined(separator: "|")
    }

    private static let lazyText: [(String, String)] = [
        ("Sehr faul", "max. 15 Minuten, kaum Abwasch, gern One-Pot"),
        ("Eher faul", "bis 25 Minuten, einfache Schritte"),
        ("Normal", "bis 40 Minuten"),
        ("Koche gern", "bis 60 Minuten, auch mal etwas Neues"),
        ("Profi", "aufwendig ist kein Problem"),
    ]

    var body: some View {
        NavigationStack {
            Form {
                storeSection
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Wochenbudget")
                            Spacer()
                            Text(budget == 0 ? "egal" : "\(Int(budget)) €").font(.title3.bold().monospacedDigit()).foregroundStyle(OursPage.recipes.color)
                                .contentTransition(.numericText())
                        }
                        Slider(value: $budget, in: 0...200, step: 5) { Text("Budget") } minimumValueLabel: { Text("0 €").font(.caption) } maximumValueLabel: { Text("200 €").font(.caption) }
                    }
                } footer: { Text("Für alle Einkäufe der Woche. 0 € = Budget egal.") }
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Wie faul bist du?")
                            Spacer()
                            Text(Self.lazyText[Int(lazy)].0).bold().foregroundStyle(OursPage.recipes.color)
                        }
                        Slider(value: $lazy, in: 0...4, step: 1) { Text("Aufwand") } minimumValueLabel: { Text("😴") } maximumValueLabel: { Text("👨‍🍳") }
                        Text(Self.lazyText[Int(lazy)].1).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Section("Mahlzeiten") {
                    Stepper("Für \(persons) \(persons == 1 ? "Person" : "Personen")", value: $persons, in: 1...8)
                    Toggle("Abendessen", isOn: .constant(true)).disabled(true)
                    Toggle("Mittagessen", isOn: $lunch)
                    Toggle("Frühstück", isOn: $breakfast)
                    Picker("Ernährung", selection: $diet) {
                        Text("Alles").tag("alles"); Text("Vegetarisch").tag("vegetarisch"); Text("Vegan").tag("vegan"); Text("Wenig Fleisch").tag("wenig Fleisch")
                    }
                }
                Section {
                    Toggle("Meine Rezepte mit einbeziehen", isOn: $useOwn)
                    TextField("Mag ich nicht / Allergien, z. B. Pilze, Nüsse", text: $avoid)
                    TextField("Habe ich schon zu Hause, z. B. Reis, Nudeln, Eier", text: $pantry)
                } footer: { Text("Claude plant so, dass sich Zutaten über die Woche verteilen – z. B. ein Becher Sahne für zwei Gerichte – und kaum etwas übrig bleibt.") }
            }
            .navigationTitle("Woche planen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Planen") { start() }.bold() }
            }
            .sensoryFeedback(.selection, trigger: Int(budget / 5))
            .sensoryFeedback(.selection, trigger: Int(lazy))
        }
    }

    @ViewBuilder private var storeSection: some View {
        Section {
            switch near.state {
            case "locating": HStack { ProgressView(); Text("Suche Supermärkte in der Nähe …").foregroundStyle(.secondary) }
            case "done" where !near.names.isEmpty:
                ForEach(near.names, id: \.0) { n, d in storeRow(n, dist: d) }
            default:
                Button { near.find() } label: { Label("Supermärkte in der Nähe finden", systemImage: "location.fill") }
                if near.state == "denied" { Text("Ohne Standort: wähle unten deine Läden.").font(.caption).foregroundStyle(.secondary) }
            }
            if near.state != "done" || near.names.isEmpty {
                ForEach(NearbyStores.common, id: \.self) { n in storeRow(n, dist: nil) }
            }
            Toggle("Aktuelle Preise im Internet nachschauen", isOn: $livePrices)
        } header: { Text("Wo kaufst du ein?") } footer: {
            Text(livePrices ? "Claude sucht die Preise auf den Websites und in den Prospekten der Läden. Das dauert 1–2 Minuten länger." : "Ohne Internetsuche schätzt Claude die Preise – oft etwas zu niedrig.")
        }
    }

    private func storeRow(_ n: String, dist: Int?) -> some View {
        Button { toggle(n) } label: {
            HStack {
                Text(n).foregroundStyle(.primary)
                if let dist { Text(dist < 1000 ? "\(dist) m" : String(format: "%.1f km", Double(dist) / 1000).replacingOccurrences(of: ".", with: ",")).font(.caption).foregroundStyle(.secondary) }
                Spacer()
                if stores.contains(n) { Image(systemName: "checkmark").foregroundStyle(.tint).fontWeight(.semibold) }
            }
        }
    }

    private func start() {
        var slots = ["dinner"]; if lunch { slots.insert("lunch", at: 0) }; if breakfast { slots.insert("breakfast", at: 0) }
        let o = MealPlanStore.Options(budget: budget, persons: persons, lazy: Int(lazy) + 1, slots: slots, stores: stores.sorted(), useOwn: useOwn,
                                      diet: diet, avoid: avoid, pantry: pantry, livePrices: livePrices)
        dismiss()
        Task { await plan.generate(o) }
    }
}

extension Money {
    /// Euro-Betrag aus einer Kommazahl („12,50 €“)
    static func euro(_ v: Double) -> String { text(Int((v * 100).rounded())) }
}


// MARK: - Ladebildschirm beim Planen

struct PlanProgressView: View {
    let plan: MealPlanStore
    @State private var step = 0
    @State private var started = Date()

    private struct Stage { let icon: String; let title: String; let detail: String; let after: Double }

    /// Schritte mit Zeitpunkt (Sekunden); der letzte wartet auf die Antwort
    private var stages: [Stage] {
        let o = plan.lastOptions
        let shops = (o?.stores ?? []).prefix(3).joined(separator: ", ")
        let own = (o?.useOwn ?? false) ? plan.recipes.list.count : 0
        let lazy = ["sehr schnelle", "schnelle", "alltagstaugliche", "liebevolle", "aufwendige"][max(0, min(4, (o?.lazy ?? 2) - 1))]
        return [
            Stage(icon: "cart.fill", title: "Einkauf vorbereiten", detail: shops.isEmpty ? "Budget und Vorlieben prüfen" : "Preise bei \(shops) im Blick", after: 0),
            Stage(icon: "book.closed.fill", title: own > 0 ? "Deine Rezepte durchsehen" : "Ideen sammeln", detail: own > 0 ? "\(own) Rezepte aus deiner Sammlung" : "Gerichte, die zu dir passen", after: 4),
            Stage(icon: "magnifyingglass", title: "Passende Gerichte finden", detail: "\(lazy.prefix(1).uppercased() + lazy.dropFirst()) Gerichte für \(o?.persons ?? 2) \((o?.persons ?? 2) == 1 ? "Person" : "Personen")", after: 12),
            Stage(icon: "arrow.3.trianglepath", title: "Zutaten clever teilen", detail: "Damit angebrochene Packungen aufgebraucht werden", after: 26),
            Stage(icon: "calendar", title: "Auf die Woche verteilen", detail: "Schnelles an vollen Tagen, Reste am nächsten Tag", after: 40),
            Stage(icon: "eurosign.circle.fill", title: (o?.budget ?? 0) > 0 ? "Budget einhalten" : "Kosten schätzen", detail: (o?.budget ?? 0) > 0 ? "Höchstens \(Int(o?.budget ?? 0)) € für die Woche" : "Realistische Preise für deine Läden", after: 55),
            Stage(icon: "list.bullet.clipboard.fill", title: "Einkaufsliste schreiben", detail: "Nach Abteilungen sortiert", after: 70),
        ] + ((o?.livePrices ?? false) ? [
            Stage(icon: "globe", title: "Aktuelle Preise nachschauen", detail: shops.isEmpty ? "Auf den Websites der Läden" : "Bei \(shops) im Internet", after: 85),
            Stage(icon: "checkmark.seal.fill", title: "Einkaufsliste mit echten Preisen", detail: "Summe und Gerichte anpassen", after: 150),
        ] : [])
    }

    var body: some View {
        let st = stages
        VStack(spacing: 0) {
            Spacer(minLength: 20)
            ZStack {
                Circle().fill(OursPage.recipes.color.opacity(0.12)).frame(width: 120, height: 120)
                if plan.finished {
                    Image(systemName: "checkmark").font(.system(size: 50, weight: .bold)).foregroundStyle(OursPage.recipes.color)
                        .transition(.scale.combined(with: .opacity))
                } else if plan.error != nil {
                    Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 46)).foregroundStyle(.orange)
                } else {
                    Text(["🥕", "🍅", "🧅", "🥦", "🍝", "🍳", "🥘"][step % 7]).font(.system(size: 54))
                        .id(step).transition(.scale.combined(with: .opacity))
                }
            }
            .padding(.bottom, 18)
            Text(plan.finished ? "Dein Wochenplan ist fertig" : plan.error != nil ? "Das hat nicht geklappt" : "Ich plane deine Woche …")
                .font(.title2.bold())
            Text(plan.finished ? summary : plan.error ?? ((plan.lastOptions?.livePrices ?? false) ? "Das dauert etwa 2–3 Minuten." : "Das dauert etwa eine Minute."))
                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.horizontal, 30).padding(.top, 4)

            VStack(alignment: .leading, spacing: 14) {
                ForEach(Array(st.enumerated()), id: \.offset) { i, s in
                    ProgressStageRow(icon: s.icon, title: s.title, detail: s.detail,
                                     state: plan.finished || i < step ? 2 : (i == step && plan.error == nil ? 1 : 0))
                }
            }
            .padding(20)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .padding(.horizontal, 20).padding(.top, 24)
            Spacer()
            if plan.finished {
                Button { plan.progressVisible = false } label: {
                    Text("Plan ansehen").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 15)
                        .foregroundStyle(.white).background(OursPage.recipes.color.gradient, in: Capsule())
                }
                .padding(.horizontal, 24).padding(.bottom, 20)
            } else if plan.error != nil {
                HStack(spacing: 12) {
                    Button("Schließen") { plan.progressVisible = false; plan.error = nil }
                        .buttonStyle(.bordered).buttonBorderShape(.capsule).controlSize(.large)
                    if let o = plan.lastOptions {
                        Button("Nochmal versuchen") { step = 0; started = Date(); Task { await plan.generate(o) } }
                            .buttonStyle(.borderedProminent).buttonBorderShape(.capsule).controlSize(.large)
                    }
                }
                .padding(.bottom, 20)
            } else {
                Text("Du kannst die App solange offen lassen.").font(.caption).foregroundStyle(.tertiary).padding(.bottom, 20)
            }
        }
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .animation(.spring(response: 0.45, dampingFraction: 0.85), value: step)
        .animation(.spring(response: 0.45, dampingFraction: 0.85), value: plan.finished)
        .sensoryFeedback(.selection, trigger: step)
        .sensoryFeedback(.success, trigger: plan.finished) { _, n in n }
        .sensoryFeedback(.error, trigger: plan.error != nil) { _, n in n }
        // Schritte nach Zeit weiterschalten; der letzte bleibt, bis die Antwort da ist
        .task {
            started = Date()
            while !Task.isCancelled && !plan.finished && plan.error == nil {
                try? await Task.sleep(nanoseconds: 500_000_000)
                let t = Date().timeIntervalSince(started)
                let target = (st.lastIndex { $0.after <= t } ?? 0)
                if target > step && step < st.count - 1 { step = min(target, st.count - 1) }
            }
            // Antwort früher da: restliche Schritte zügig abhaken
            while plan.finished && step < st.count {
                try? await Task.sleep(nanoseconds: 280_000_000)
                step += 1
            }
        }
        .interactiveDismissDisabled(plan.generating)
    }

    private var summary: String {
        let n = plan.meals.values.reduce(0) { $0 + $1.count }
        var t = "\(n) Gerichte geplant"
        if plan.total > 0 { t += " · ca. \(Money.euro(plan.total))" }
        if !plan.shared.isEmpty { t += " · \(plan.shared.count)× Zutaten geteilt" }
        if plan.priced { t += " · Preise geprüft" }
        return t
    }
}

struct ProgressStageRow: View {
    let icon: String, title: String, detail: String
    let state: Int   // 0 offen, 1 läuft, 2 fertig

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle().fill(state == 2 ? OursPage.recipes.color : state == 1 ? OursPage.recipes.color.opacity(0.15) : Color(.systemGray6))
                    .frame(width: 34, height: 34)
                if state == 2 { Image(systemName: "checkmark").font(.system(size: 14, weight: .bold)).foregroundStyle(.white) }
                else if state == 1 { ProgressView().controlSize(.small) }
                else { Image(systemName: icon).font(.system(size: 13, weight: .semibold)).foregroundStyle(Color(.systemGray2)) }
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.subheadline.weight(state == 1 ? .semibold : .regular)).foregroundStyle(state == 0 ? Color.secondary : Color.primary)
                if state == 1 { Text(detail).font(.caption).foregroundStyle(.secondary).transition(.opacity) }
            }
            Spacer()
        }
    }
}
