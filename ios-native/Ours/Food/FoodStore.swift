import SwiftUI
import FirebaseDatabase

/// Nährwerte (gleiche Schlüssel wie auf der Webseite)
struct Nutrients: Equatable {
    var v: [String: Double] = [:]
    static let keys = ["kcal", "p", "c", "f", "zu", "bs", "sa", "fs"]
    static let names = ["kcal": "kcal", "p": "Eiweiß", "c": "Kohlenhydrate", "f": "Fett", "zu": "Zucker", "bs": "Ballaststoffe", "sa": "Salz", "fs": "Ges. Fett"]
    subscript(_ k: String) -> Double { get { v[k] ?? 0 } set { v[k] = newValue } }

    static func from(_ d: [String: Any]) -> Nutrients {
        var n = Nutrients(); for k in keys { n.v[k] = DB.num(d[k]) }; return n
    }
    /// Antwort des Helfers (kcal, protein, carbs …) → Schlüssel der App
    static func fromAPI(_ d: [String: Any]) -> Nutrients {
        let map = ["kcal": "kcal", "p": "protein", "c": "carbs", "f": "fat", "zu": "sugar", "bs": "fiber", "sa": "salt", "fs": "satfat"]
        var n = Nutrients(); for (k, a) in map { n.v[k] = DB.num(d[a]) }; return n
    }
    /// Werte pro 100 g × Menge (wie foodTot)
    func total(grams g: Double) -> Nutrients {
        var o = Nutrients()
        for k in Self.keys { o.v[k] = ((self[k] * g / 100) * 10).rounded() / 10 }
        o.v["kcal"] = o["kcal"].rounded()
        return o
    }
    var dict: [String: Any] { Dictionary(uniqueKeysWithValues: Self.keys.map { ($0, self[$0]) }) }
    static func + (a: Nutrients, b: Nutrients) -> Nutrients { var o = a; for k in keys { o.v[k] = a[k] + b[k] }; return o }
    func scaled(_ f: Double) -> Nutrients { var o = self; for k in Self.keys { o.v[k] = self[k] * f }; return o }
}

enum MealSlot: String, CaseIterable, Identifiable {
    case breakfast, lunch, dinner, snack
    var id: String { rawValue }
    var title: String { ["breakfast": "Frühstück", "lunch": "Mittagessen", "dinner": "Abendessen", "snack": "Snacks"][rawValue]! }
    var emoji: String { ["breakfast": "🥣", "lunch": "🍝", "dinner": "🍲", "snack": "🍎"][rawValue]! }
    /// passende Rezept-Kategorien zuerst
    var cats: [String] { ["breakfast": ["frueh"], "lunch": ["vor", "haupt", "suess"], "dinner": ["vor", "haupt", "suess"], "snack": ["snack", "backen", "suess"]][rawValue]! }
    static func now() -> MealSlot {
        let h = Calendar.current.component(.hour, from: Date())
        return h < 11 ? .breakfast : h < 15 ? .lunch : h < 17 ? .snack : h < 22 ? .dinner : .snack
    }
}

/// Eintrag im Essen-Tagebuch: users/<uid>/meals/<datum>/<slot>/<id>
struct MealEntry: Identifiable, Hashable {
    let id: String
    var title: String
    var food: Bool
    var g: Double?
    var per: Nutrients
    var src: String?
    var por: Double
    var at: Double
    var rid: String?
    var part: Bool
    var nut: Nutrients        // Werte für eine Portion
    static func == (a: MealEntry, b: MealEntry) -> Bool { a.id == b.id && a.por == b.por && a.title == b.title && a.nut == b.nut }
    func hash(into h: inout Hasher) { h.combine(id) }

    var eaten: Nutrients { nut.scaled(por) }

    static func parse(_ id: String, _ raw: Any?) -> MealEntry? {
        let v = DB.dict(raw)
        guard let t = v["title"] as? String, !t.isEmpty else { return nil }
        let por = DB.num(v["por"])
        return MealEntry(id: id, title: t, food: DB.num(v["food"]) == 1 || (v["food"] as? Bool) == true, g: v["g"].map { DB.num($0) },
                         per: Nutrients.from(DB.dict(v["per"])), src: v["src"] as? String, por: por > 0 ? por : 1, at: DB.num(v["at"]),
                         rid: v["rid"] as? String, part: (v["part"] as? Bool) ?? false, nut: Nutrients.from(v))
    }
}

/// gespeichertes Lebensmittel: users/<uid>/foods/<schlüssel>
struct SavedFood: Identifiable, Hashable {
    let id: String
    var title: String
    var g: Double
    var per: Nutrients
    var src: String?
    var at: Double
    var n: Int
    static func == (a: SavedFood, b: SavedFood) -> Bool { a.id == b.id && a.at == b.at }
    func hash(into h: inout Hasher) { h.combine(id) }
}

/// Körperangaben: users/<uid>/body
struct BodyInfo: Equatable {
    var sex: String?        // m / w
    var birth: Int?
    var height: Double?
    var weight: Double?
    var fat: Double?
    var act: Int = 2
    var goal: String = "keep"

    static let acts: [(Int, Double, String, String)] = [
        (1, 1.2, "Sitzend", "Büro, kaum Bewegung, unter 5.000 Schritte"), (2, 1.375, "Leicht aktiv", "etwas zu Fuß, 5.000–7.500 Schritte"),
        (3, 1.55, "Mäßig aktiv", "viel auf den Beinen, 7.500–10.000 Schritte"), (4, 1.725, "Aktiv", "Job mit Bewegung, über 10.000 Schritte"),
        (5, 1.9, "Sehr aktiv", "schwere körperliche Arbeit")]
    static let goals: [(String, Double, String, String)] = [
        ("lose2", -550, "Abnehmen", "ca. 0,5 kg pro Woche"), ("lose1", -275, "Langsam abnehmen", "ca. 0,25 kg pro Woche"),
        ("keep", 0, "Gewicht halten", "so viel essen, wie du verbrauchst"), ("gain1", 250, "Langsam aufbauen", "wenig Fett, ca. 0,25 kg pro Woche"),
        ("gain2", 450, "Aufbauen", "schneller, ca. 0,5 kg pro Woche")]

    static func parse(_ raw: Any?) -> BodyInfo {
        let v = DB.dict(raw)
        let pos: (Any?) -> Double? = { x in
            let n = Double(String(describing: x ?? "").replacingOccurrences(of: ",", with: ".")) ?? (x as? NSNumber)?.doubleValue
            return n.flatMap { $0 > 0 ? $0 : nil }
        }
        var g = v["goal"] as? String ?? "keep"
        if g == "lose" { g = "lose2" } else if g == "gain" { g = "gain1" }
        let a = Int(DB.num(v["act"]))
        return BodyInfo(sex: v["sex"] as? String, birth: pos(v["birth"]).map { Int($0) }, height: pos(v["height"]), weight: pos(v["weight"]),
                        fat: pos(v["fat"]), act: (1...5).contains(a) ? a : 2, goal: goals.contains { $0.0 == g } ? g : "keep")
    }
    var dict: [String: Any] {
        var d: [String: Any] = ["act": act, "goal": goal]
        if let sex { d["sex"] = sex }; if let birth { d["birth"] = birth }; if let height { d["height"] = height }
        if let weight { d["weight"] = weight }; if let fat { d["fat"] = fat }
        return d
    }
    var age: Int? { birth.flatMap { $0 > 1900 ? Calendar.current.component(.year, from: Date()) - $0 : nil } }

    /// Grundumsatz: Katch-McArdle mit Körperfett, sonst Mifflin-St Jeor
    var bmr: Double? {
        guard let kg = weight else { return nil }
        if let bf = fat, bf > 3, bf < 60 { return 370 + 21.6 * kg * (1 - bf / 100) }
        guard let cm = height, let age, let sex else { return nil }
        let m = 10 * kg + 6.25 * cm - 5 * Double(age) + 5, w = 10 * kg + 6.25 * cm - 5 * Double(age) - 161
        return sex == "m" ? m : sex == "w" ? w : (m + w) / 2
    }
    struct Calc { let bmr: Int, tdee: Int, goal: Int, prot: Int, bmi: Double }
    var calc: Calc? {
        guard let bmr, let kg = weight, let cm = height, sex != nil, (birth ?? 0) > 1900 else { return nil }
        let f = Self.acts.first { $0.0 == act }?.1 ?? 1.375
        let off = Self.goals.first { $0.0 == goal }?.1 ?? 0
        let tdee = bmr * f
        let g = max((bmr * 1.05).rounded(), tdee + off)
        let prot = (kg * (goal == "keep" ? 1.4 : 1.8)).rounded()
        return Calc(bmr: Int(bmr.rounded()), tdee: Int(tdee.rounded()), goal: Int(g.rounded()), prot: Int(prot), bmi: kg / pow(cm / 100, 2))
    }
    /// Tagesziele (wie dayTargets)
    var targets: Nutrients? {
        guard let c = calc else { return nil }
        let kcal = Double(c.goal), p = Double(c.prot), f = (kcal * 0.28 / 9).rounded()
        var t = Nutrients()
        t.v = ["kcal": kcal, "p": p, "f": f, "c": (max(0, kcal - p * 4 - f * 9) / 4).rounded(), "bs": 30,
               "zu": (kcal * 0.1 / 4).rounded(), "sa": 6, "fs": (kcal * 0.1 / 9).rounded()]
        return t
    }
}

/// Rezept mit Nährwerten (aus dem Rezept-Bereich)
struct MealRecipe: Identifiable {
    let id: String
    let title: String
    let category: String?
    let nut: Nutrients?
    let part: Bool
}

@MainActor
@Observable
final class FoodStore {
    private(set) var uid = ""
    private(set) var meals: [String: [String: [MealEntry]]] = [:]
    private(set) var foods: [String: SavedFood] = [:]
    private(set) var hiddenFoods: Set<String> = []
    private(set) var body = BodyInfo()
    private(set) var bodyLoaded = false
    private(set) var recipes: [MealRecipe] = []
    private(set) var recipesLoaded = false
    @ObservationIgnored private let db = Database.database().reference()
    @ObservationIgnored private var handles: [(DatabaseQuery, UInt)] = []

    func start(uid: String) async {
        guard self.uid != uid else { return }
        self.uid = uid
        let from = Gym.iso(Calendar.current.date(byAdding: .day, value: -60, to: Date())!)
        observe(db.child("users/\(uid)/meals").queryOrderedByKey().queryStarting(atValue: from)) { [weak self] v in
            var out: [String: [String: [MealEntry]]] = [:]
            for (di, slots) in DB.dict(v) {
                for (sl, items) in DB.dict(slots) {
                    out[di, default: [:]][sl] = DB.dict(items).compactMap { MealEntry.parse($0.key, $0.value) }.sorted { $0.at < $1.at }
                }
            }
            self?.meals = out
            var filled: Set<String> = []
            for (di, slots) in out { for (sl, l) in slots where !l.isEmpty { filled.insert("\(di)|\(sl)") } }
            Notifier.scheduleFood(filled: filled)
        }
        observe(db.child("users/\(uid)/foods")) { [weak self] v in
            var f: [String: SavedFood] = [:], h: Set<String> = []
            for (k, raw) in DB.dict(v) {
                let d = DB.dict(raw)
                if (d["hidden"] as? Bool) == true || DB.num(d["hidden"]) == 1 { h.insert(k); continue }
                guard let t = d["title"] as? String, d["per"] != nil else { continue }
                f[k] = SavedFood(id: k, title: t, g: DB.num(d["g"]), per: Nutrients.from(DB.dict(d["per"])), src: d["src"] as? String, at: DB.num(d["at"]), n: Int(DB.num(d["n"])))
            }
            self?.foods = f; self?.hiddenFoods = h
        }
        observe(db.child("users/\(uid)/body")) { [weak self] v in
            self?.body = BodyInfo.parse(v); self?.bodyLoaded = true
        }
        if let s = try? await db.child("users/\(uid)/spaces/recipes").getData(), let rsid = s.value as? String {
            observe(db.child("spaces/\(rsid)/recipes")) { [weak self] v in
                self?.recipes = DB.dict(v).compactMap { id, raw in
                    let r = DB.dict(raw)
                    guard let t = r["title"] as? String else { return nil }
                    let n = Self.recipeNut(r)
                    return MealRecipe(id: id, title: t, category: r["category"] as? String, nut: n?.0, part: n?.1 ?? false)
                }.sorted { $0.title.localizedCompare($1.title) == .orderedAscending }
                self?.recipesLoaded = true
            }
        } else { recipesLoaded = true }
    }

    private func observe(_ q: DatabaseQuery, _ f: @escaping @MainActor (Any?) -> Void) {
        let h = q.observe(.value) { snap in
            let v = snap.value
            Task { @MainActor in f(v) }
        }
        handles.append((q, h))
    }

    /// Nährwerte pro Portion aus den Angaben der Rezeptseite (wie recipeNut)
    static func recipeNut(_ r: [String: Any]) -> (Nutrients, Bool)? {
        let ing = Gym.stringList(r["ingredients"])
        let nu = r["nutri"]
        let sv = Int(DB.num(r["servings"])) > 0 ? Double(Int(DB.num(r["servings"]))) : 2
        var t = Nutrients(); var have = 0
        for k in ing.indices {
            let e: [String: Any]
            if let arr = nu as? [Any], k < arr.count { e = DB.dict(arr[k]) } else { e = DB.dict(DB.dict(nu)[String(k)]) }
            if e.isEmpty { continue }
            have += 1
            let g = DB.num(e["g"]) / 100
            for n in Nutrients.keys { t.v[n] = t[n] + g * DB.num(e[n]) }
        }
        guard have > 0 else { return nil }
        var o = Nutrients()
        for n in Nutrients.keys { o.v[n] = (t[n] / sv * 10).rounded() / 10 }
        o.v["kcal"] = o["kcal"].rounded()
        return (o, have < ing.count)
    }

    // MARK: Abfragen

    func list(_ di: String, _ slot: MealSlot) -> [MealEntry] { meals[di]?[slot.rawValue] ?? [] }
    func total(_ list: [MealEntry]) -> Nutrients { list.reduce(Nutrients()) { $0 + $1.eaten } }
    func dayTotal(_ di: String) -> Nutrients { total(MealSlot.allCases.flatMap { list(di, $0) }) }

    /// verbrannte kcal durch abgeschlossene Trainings an dem Tag
    func burned(_ di: String, gym: GymStore) -> Int {
        let perHour = (body.bmr ?? 1700) / 24
        return Int(gym.mySessions.filter { $0.end != nil && $0.date == di }.reduce(0.0) { a, s in
            if s.kcal > 0 { return a + s.kcal }
            let ex = gym.exercises(in: s), cardio = !ex.isEmpty && Double(ex.filter(\.isCardio).count) >= Double(ex.count) / 2
            return a + (cardio ? 7 : 5) * perHour * (s.dur / 3600)
        }.rounded())
    }

    /// zuletzt gegessene Lebensmittel, die häufigsten zuerst
    func recentFoods(_ q: String) -> [SavedFood] {
        let ql = q.trimmingCharacters(in: .whitespaces).lowercased()
        var seen = foods
        for di in meals.keys.sorted(by: >) {
            for (_, items) in meals[di] ?? [:] {
                for m in items where m.food && m.g != nil {
                    let k = Self.foodKey(m.title)
                    if seen[k] == nil && !hiddenFoods.contains(k) { seen[k] = SavedFood(id: k, title: m.title, g: m.g ?? 100, per: m.per, src: m.src, at: m.at, n: 1) }
                }
            }
        }
        return seen.values.filter { ql.isEmpty || $0.title.lowercased().contains(ql) }
            .sorted { ($0.n, $0.at) > ($1.n, $1.at) }.prefix(ql.isEmpty ? 12 : 30).map { $0 }
    }

    static func foodKey(_ t: String) -> String {
        var s = t.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        for c in [".", "#", "$", "[", "]", "/"] { s = s.replacingOccurrences(of: c, with: "_") }
        return String(s.prefix(80))
    }

    // MARK: Schreiben

    private func ref(_ di: String, _ sl: String, _ id: String) -> DatabaseReference { db.child("users/\(uid)/meals/\(di)/\(sl)/\(id)") }

    private func patchLocal(_ di: String, _ sl: String, _ m: MealEntry?) {
        var l = meals[di]?[sl] ?? []
        if let m {
            if let i = l.firstIndex(where: { $0.id == m.id }) { l[i] = m } else { l.append(m) }
        }
        meals[di, default: [:]][sl] = l
    }

    func saveFood(di: String, slot: String, editID: String?, name: String, grams: Double, per: Nutrients, src: String) {
        let id = editID ?? RecipeStore.newID()
        let old = list(di, MealSlot(rawValue: slot) ?? .snack).first { $0.id == id }
        let tot = per.total(grams: grams)
        var d: [String: Any] = tot.dict
        d["food"] = 1; d["title"] = name; d["g"] = grams; d["per"] = per.dict; d["src"] = src
        d["por"] = old?.por ?? 1; d["at"] = old?.at ?? DB.nowMs
        ref(di, slot, id).put(d)
        patchLocal(di, slot, MealEntry.parse(id, d))
        let fk = Self.foodKey(name)
        if !fk.isEmpty {
            let n = (foods[fk]?.n ?? 0) + (editID == nil ? 1 : 0)
            db.child("users/\(uid)/foods/\(fk)").put(["title": name, "g": grams, "per": per.dict, "src": src, "at": DB.nowMs, "n": n])
        }
    }

    func addRecipe(di: String, slot: String, recipe r: MealRecipe) {
        let id = RecipeStore.newID()
        var d: [String: Any] = (r.nut ?? Nutrients()).dict
        d["rid"] = r.id; d["title"] = r.title; d["por"] = 1; d["at"] = DB.nowMs
        if r.part { d["part"] = true }
        ref(di, slot, id).put(d)
        patchLocal(di, slot, MealEntry.parse(id, d))
    }

    func setPortion(di: String, slot: String, _ m: MealEntry, _ por: Double) {
        let p = max(0.5, (por * 2).rounded() / 2)
        ref(di, slot, m.id).child("por").put(p)
        var x = m; x.por = p; patchLocal(di, slot, x)
    }

    func delete(di: String, slot: String, _ m: MealEntry) {
        ref(di, slot, m.id).drop()
        meals[di]?[slot]?.removeAll { $0.id == m.id }
    }

    func moveTo(di: String, from: String, to: String, _ m: MealEntry) {
        guard from != to else { return }
        Task {
            guard let snap = try? await ref(di, from, m.id).getData(), let v = snap.value, !(v is NSNull) else { return }
            ref(di, to, m.id).put(v)
            ref(di, from, m.id).drop()
        }
        meals[di]?[from]?.removeAll { $0.id == m.id }
        patchLocal(di, to, m)
    }

    func forget(_ f: SavedFood) {
        db.child("users/\(uid)/foods/\(f.id)").put(["hidden": true, "title": f.title])
        foods[f.id] = nil; hiddenFoods.insert(f.id)
    }

    func saveBody(_ b: BodyInfo) {
        db.child("users/\(uid)/body").put(b.dict)
        body = b
    }

    // MARK: Helfer (Claude schätzt / liest Etiketten)

    func estimate(_ q: String) async throws -> (Double, Nutrients) {
        let d = try await worker(["mode": "nutrition", "items": [q]])
        guard let x = (d["items"] as? [Any])?.first.map({ DB.dict($0) }), DB.num(x["grams"]) > 0 else {
            throw NSError(domain: "Ours", code: 0, userInfo: [NSLocalizedDescriptionKey: "Dazu konnte nichts geschätzt werden. Schreib es etwas genauer, z. B. „30 g Cashewkerne“."])
        }
        return (DB.num(x["grams"]), Nutrients.fromAPI(x))
    }

    func readLabel(_ img: UIImage, name: String) async throws -> Nutrients? {
        guard let url = RecipeStore.dataURL(img, max: 1400, quality: 0.85) else { return nil }
        let d = try await worker(["mode": "label", "image": url, "name": name])
        guard (d["found"] as? Bool) == true else { return nil }
        return Nutrients.fromAPI(d)
    }

    private func worker(_ body: [String: Any]) async throws -> [String: Any] {
        var req = URLRequest(url: BudgetStore.worker)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("https://nkllasbus.github.io", forHTTPHeaderField: "Origin")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        req.timeoutInterval = 90
        let (data, resp) = try await URLSession.shared.data(for: req)
        let d = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        if let h = resp as? HTTPURLResponse, h.statusCode >= 400 {
            throw NSError(domain: "Ours", code: h.statusCode, userInfo: [NSLocalizedDescriptionKey: d["error"] as? String ?? "Der Helfer hat nicht geantwortet."])
        }
        return d
    }

    // MARK: Bewertung

    static func feedback(_ t: Nutrients, _ tg: Nutrients?) -> (String, String, Int)? {
        guard t["kcal"] > 0 else { return nil }
        var good: [String] = [], warn: [String] = []
        if t["p"] >= 25 { good.append("eiweißreich") } else if t["p"] < 10 { warn.append("wenig Eiweiß") }
        if t["bs"] >= 7 { good.append("viele Ballaststoffe") } else if t["bs"] < 3 && t["kcal"] > 250 { warn.append("wenig Ballaststoffe") }
        if t["zu"] > 25 { warn.append("viel Zucker") }
        if t["sa"] > 2.5 { warn.append("recht salzig") }
        if let tg, t["fs"] > tg["fs"] * 0.5 { warn.append("viel gesättigtes Fett") }
        if let tg, tg["kcal"] > 0, t["kcal"] / tg["kcal"] > 0.5 { warn.append("über die Hälfte deines Tagesbedarfs") }
        let score = good.count * 2 - warn.count
        let lead = score >= 2 ? "Sehr nahrhaft" : score >= 0 ? "Ausgewogen" : "Eher wenig nahrhaft"
        return (lead, (good + warn).joined(separator: ", "), score >= 2 ? 2 : score >= 0 ? 1 : 0)
    }
}
