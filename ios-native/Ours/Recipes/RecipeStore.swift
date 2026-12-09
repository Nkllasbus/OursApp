import Foundation
import Observation
import SwiftUI
import UIKit
import FirebaseDatabase

/// Rezept-Kategorie wie auf der Webseite (CATS)
struct RecipeCat: Identifiable, Hashable {
    let id: String, label: String, one: String, emoji: String, alias: [String]
    static let all: [RecipeCat] = [
        .init(id: "frueh", label: "Frühstück", one: "Frühstück", emoji: "🥣", alias: ["Fruehstueck", "Breakfast"]),
        .init(id: "vor", label: "Vorspeisen", one: "Vorspeise", emoji: "🥗", alias: []),
        .init(id: "haupt", label: "Hauptspeisen", one: "Hauptspeise", emoji: "🍝", alias: ["Hauptgericht", "Hauptgerichte"]),
        .init(id: "suess", label: "Nachspeisen", one: "Nachspeise", emoji: "🍰", alias: ["Süßes", "Dessert"]),
        .init(id: "snack", label: "Snacks", one: "Snack", emoji: "🥨", alias: ["Kleine Snacks"]),
        .init(id: "backen", label: "Backen", one: "Backen", emoji: "🥐", alias: []),
    ]
    static func of(_ id: String?) -> RecipeCat? { all.first { $0.id == id } }
    /// Der Helfer antwortet mit dem deutschen Namen, z. B. „Hauptgericht“
    static func fromLabel(_ t: String?) -> String? {
        guard let t else { return nil }
        return all.first { $0.one == t || $0.label == t || $0.id == t || $0.alias.contains(t) }?.id
    }
}

/// Rezept (spaces/<rezepte>/recipes/<id>)
struct Recipe: Identifiable, Hashable {
    let id: String
    var title: String
    var cover: String?
    var category: String?
    var servings: Int
    var ingredients: [String]
    var steps: [String]
    var source: String?
    var stars: Int?
    var have: Set<String>
    var createdAt: Double
    var lookEmoji: String? = nil     // Emoji fürs Gericht (von Claude)
    var lookSteps: [String] = []     // Symbol je Schritt (von Claude)
    var lookHash: String? = nil      // zu welchem Stand von Titel/Schritten die Symbole passen
    var nut: Nutrients? = nil        // pro Portion
    var nutMissing = 0               // Zutaten ohne Nährwerte

    static func parse(_ id: String, _ raw: Any?) -> Recipe? {
        let v = DB.dict(raw)
        guard !v.isEmpty else { return nil }
        let s = Int(DB.num(v["servings"]))
        let st = Int(DB.num(v["stars"]))
        let n = RecipeNutrition.perServing(v)
        return Recipe(id: id, title: (v["title"] as? String) ?? "Ohne Namen", cover: v["cover"] as? String, category: v["category"] as? String,
                      servings: s > 0 ? s : 2, ingredients: Gym.stringList(v["ingredients"]), steps: Gym.stringList(v["steps"]),
                      source: v["source"] as? String, stars: st > 0 ? st : nil, have: Set(DB.dict(v["have"]).keys), createdAt: DB.num(v["createdAt"]),
                      lookEmoji: DB.dict(v["look"])["emoji"] as? String, lookSteps: Gym.stringList(DB.dict(v["look"])["steps"]),
                      lookHash: DB.dict(v["look"])["h"] as? String, nut: n?.0, nutMissing: n?.2 ?? 0)
    }
}

@MainActor
@Observable
final class RecipeStore {
    var sid: String?
    var loaded = false
    var recipes: [String: Recipe] = [:]
    var images: [String: UIImage] = [:]
    @ObservationIgnored private var loading = Set<String>()
    private(set) var uid = ""
    private var myName = ""
    private var handle: DatabaseHandle?
    private var db: DatabaseReference { DB.root }
    private var sharing = false

    func start(uid: String, name: String) async {
        guard self.uid != uid else { return }
        self.uid = uid; myName = name
        if let s = (await db.child("users/\(uid)/spaces/recipes").cached())?.value as? String, !s.isEmpty {
            attach(s)
            sharing = ((await db.child("shelf/\(uid)/recipes").cached())?.value as? String) == s
        } else { loaded = true }
    }

    private func attach(_ sid: String) {
        self.sid = sid
        let ref = db.child("spaces/\(sid)/recipes")
        ref.keepSynced(true)
        handle = ref.observe(.value, with: { [weak self] snap in
            let v = snap.value
            Task { @MainActor in
                guard let self else { return }
                var m: [String: Recipe] = [:]
                for (k, x) in DB.dict(v) { if let r = Recipe.parse(k, x) { m[k] = r } }
                self.recipes = m
                self.loaded = true
            }
        }, withCancel: { [weak self] _ in Task { @MainActor in self?.loaded = true } })
        // Vorrat („Was ich zu Hause habe“), gemeinsam für alle in der Sammlung
        db.child("spaces/\(sid)/pantry").observe(.value) { [weak self] snap in
            let v = Gym.stringList(snap.value)
            Task { @MainActor in self?.pantry = v }
        }
    }

    var pantry: [String] = []
    func setPantry(_ list: [String]) {
        let clean = Array(Set(list.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty })).sorted { $0.localizedCompare($1) == .orderedAscending }
        pantry = clean
        if let sid { db.child("spaces/\(sid)/pantry").put(clean.isEmpty ? nil : clean) }
    }

    func createSpace() async throws {
        let sid = DB.randomID()
        db.child("spaces/\(sid)/access/\(uid)").put("owner")   // offline: in der Warteschlange
        db.child("spaces/\(sid)/meta").put(["type": "recipes", "owner": uid, "createdAt": DB.nowMs])   // offline: in der Warteschlange
        db.child("users/\(uid)/spaces/recipes").put(sid)   // offline: in der Warteschlange
        attach(sid)
    }

    var list: [Recipe] { recipes.values.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending } }

    // MARK: Fotos (als Text in spaces/<sid>/photos/<id>, wie auf der Webseite)

    static func okID(_ p: String?) -> Bool { p.map { $0.count == 32 && $0.allSatisfy(\.isHexDigit) } ?? false }

    func image(_ id: String?) -> UIImage? {
        guard let id, Self.okID(id) else { return nil }
        if let i = images[id] { return i }
        if !loading.contains(id), let sid {
            loading.insert(id)
            db.child("spaces/\(sid)/photos/\(id)").getData { [weak self] _, snap in
                guard let s = snap?.value as? String, let img = Self.decode(s) else { return }
                Task { @MainActor in self?.images[id] = img }
            }
        }
        return nil
    }

    static func decode(_ dataURL: String) -> UIImage? {
        guard let comma = dataURL.firstIndex(of: ","), let d = Data(base64Encoded: String(dataURL[dataURL.index(after: comma)...])) else { return nil }
        return UIImage(data: d)
    }

    static func dataURL(_ img: UIImage, max: CGFloat = 1400, quality: CGFloat = 0.8) -> String? {
        let s = min(1, max / Swift.max(img.size.width, img.size.height))
        let size = CGSize(width: (img.size.width * s).rounded(), height: (img.size.height * s).rounded())
        let r = UIGraphicsImageRenderer(size: size)
        let out = r.image { _ in img.draw(in: CGRect(origin: .zero, size: size)) }
        guard let d = out.jpegData(compressionQuality: quality) else { return nil }
        return "data:image/jpeg;base64," + d.base64EncodedString()
    }

    func upload(_ img: UIImage) async -> String? {
        guard let sid, let url = Self.dataURL(img) else { return nil }
        let id = (0..<16).map { _ in String(format: "%02x", UInt8.random(in: 0...255)) }.joined()
        _ = try? await db.child("spaces/\(sid)/photos/\(id)").setValue(url)
        images[id] = img
        return id
    }

    func uploadDataURL(_ s: String) async -> String? {
        guard let img = Self.decode(s) else { return nil }
        return await upload(img)
    }

    // MARK: Speichern

    func save(_ r: Recipe, isNew: Bool) {
        guard let sid else { return }
        var v: [String: Any] = ["title": String(r.title.prefix(120)), "servings": r.servings,
                                "ingredients": r.ingredients.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty },
                                "steps": r.steps.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty },
                                "createdAt": r.createdAt > 0 ? r.createdAt : DB.nowMs]
        if let c = r.cover { v["cover"] = c }
        if let c = r.category { v["category"] = c }
        if let s = r.source, !s.isEmpty { v["source"] = s }
        if let s = r.stars { v["stars"] = s }
        if !r.have.isEmpty { v["have"] = Dictionary(uniqueKeysWithValues: r.have.map { ($0, true) }) }
        if isNew {
            db.child("spaces/\(sid)/recipes/\(r.id)").put(v)
            post(r)
        } else {
            // vorhandene Felder (z. B. Nährwerte, Bildausschnitt) behalten
            var upd = v
            for k in ["cover", "category", "source", "stars", "have"] where v[k] == nil { upd[k] = NSNull() }
            db.child("spaces/\(sid)/recipes/\(r.id)").merge(upd)
        }
        recipes[r.id] = r
        estimate(r.id)
        ensureLook(r)
    }

    // MARK: Symbole für Schritte und Emoji fürs Gericht (Claude über den Helfer, sonst nach Stichwörtern)

    static func lookHash(_ r: Recipe) -> String { ingKey(r.title + "|" + r.steps.joined(separator: "|")) }

    func icon(_ r: Recipe, step i: Int) -> StepIcon {
        if r.lookHash == Self.lookHash(r), i < r.lookSteps.count, let ic = StepIcon(rawValue: r.lookSteps[i]) { return ic }
        return StepIcon.guess(r.steps[i])
    }

    @ObservationIgnored private var lookRunning = Set<String>()

    /// Claude die Schritte ansehen lassen (einmal pro Stand des Rezepts)
    func ensureLook(_ r: Recipe) {
        guard let sid, !r.steps.isEmpty, r.lookHash != Self.lookHash(r), !lookRunning.contains(r.id) else { return }
        lookRunning.insert(r.id)
        let h = Self.lookHash(r)
        Task {
            defer { lookRunning.remove(r.id) }
            guard let d = try? await Helper.post(["mode": "recipe-look", "title": r.title, "steps": r.steps], timeout: 40) else { return }
            let keys = ((d["steps"] as? [Any]) ?? []).map { ($0 as? String).flatMap { StepIcon(rawValue: $0)?.rawValue } ?? StepIcon.prep.rawValue }
            var look: [String: Any] = ["steps": keys, "h": h]
            if let e = d["emoji"] as? String, !e.isEmpty, e.count <= 2 { look["emoji"] = e }
            db.child("spaces/\(sid)/recipes/\(r.id)/look").put(look)
            recipes[r.id]?.lookSteps = keys; recipes[r.id]?.lookHash = h; recipes[r.id]?.lookEmoji = look["emoji"] as? String
        }
    }

    /// fehlende Nährwerte der Zutaten im Hintergrund schätzen lassen
    func estimate(_ id: String) {
        guard let sid else { return }
        Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)   // erst speichern lassen
            await RecipeNutrition.ensure(sid: sid, id: id)
        }
    }

    func setStars(_ r: Recipe, _ s: Int?) {
        recipes[r.id]?.stars = s
        db.child("spaces/\(sid ?? "")/recipes/\(r.id)/stars").put(s)
    }

    func toggleHave(_ r: Recipe, key: String) {
        guard let sid else { return }
        var h = recipes[r.id]?.have ?? []
        if h.contains(key) { h.remove(key) } else { h.insert(key) }
        recipes[r.id]?.have = h
        db.child("spaces/\(sid)/recipes/\(r.id)/have").put(h.isEmpty ? nil : Dictionary(uniqueKeysWithValues: h.map { ($0, true) }))
    }

    func resetHave(_ r: Recipe) {
        recipes[r.id]?.have = []
        db.child("spaces/\(sid ?? "")/recipes/\(r.id)/have").put(nil)
    }

    func delete(_ r: Recipe) {
        guard let sid else { return }
        if Self.okID(r.cover) { db.child("spaces/\(sid)/photos/\(r.cover!)").drop() }
        db.child("spaces/\(sid)/recipes/\(r.id)").drop()
        db.child("posts/\(uid)/\(r.id)").drop()
        recipes[r.id] = nil
    }

    /// im Feed zeigen, wenn die Rezepte mit Freunden geteilt sind (wie postRecipe())
    private func post(_ r: Recipe) {
        guard sharing, let sid else { return }
        var v: [String: Any] = ["rid": r.id, "sid": sid, "title": r.title, "at": DB.nowMs, "name": myName]
        if let c = r.cover { v["cover"] = c }
        if let c = r.category { v["category"] = c }
        db.child("posts/\(uid)/\(r.id)").put(v)
    }

    static func newID() -> String { String(Int(Date().timeIntervalSince1970 * 1000), radix: 36) + DB.randomID(4).lowercased() }

    // MARK: Import über den Helfer (Video-Link oder Fotos)

    private func recipe(from d: [String: Any], cover: String?, source: String?) -> Recipe {
        let list: (Any?) -> [String] = { v in ((v as? [Any]) ?? []).compactMap { $0 as? String }.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.map { String($0.prefix(500)) } }
        let s = Int(DB.num(d["servings"]))
        return Recipe(id: Self.newID(), title: String(((d["title"] as? String) ?? "Neues Rezept").prefix(120)), cover: cover,
                      category: RecipeCat.fromLabel(d["category"] as? String), servings: (1...50).contains(s) ? s : 2,
                      ingredients: list(d["ingredients"]), steps: list(d["steps"]), source: source, stars: nil, have: [], createdAt: DB.nowMs)
    }

    func importLink(_ url: String) async throws -> Recipe {
        let d = try await Helper.post(["url": url], timeout: 120)
        var cover: String?
        if let c = d["cover"] as? String, c.hasPrefix("data:image/") { cover = await uploadDataURL(c) }
        let src = (d["source"] as? String).flatMap { $0.hasPrefix("https://") ? $0 : nil } ?? url
        let r = recipe(from: d, cover: cover, source: src)
        save(r, isNew: true)
        return r
    }

    func importPhotos(_ imgs: [UIImage]) async throws -> Recipe {
        let urls = imgs.prefix(4).compactMap { Self.dataURL($0, max: 1600, quality: 0.85) }
        let d = try await Helper.post(["mode": "photo", "images": urls], timeout: 120)
        let found = (d["found"] as? Bool) ?? false
        if !found && ((d["ingredients"] as? [Any]) ?? []).isEmpty {
            throw NSError(domain: "Ours", code: 4, userInfo: [NSLocalizedDescriptionKey: "Auf den Fotos war kein Rezept zu erkennen. Fotografier den Text möglichst gerade und scharf."])
        }
        var cover: String?
        let di = Int(DB.num(d["dishImage"]))
        if d["dishImage"] != nil, di >= 0, di < imgs.count { cover = await upload(imgs[di]) }
        let r = recipe(from: d, cover: cover, source: nil)
        save(r, isNew: true)
        return r
    }

    // MARK: Mengen umrechnen (wie scaleIng() auf der Webseite)

    private static let numRX = RX(#"^(\s*(?:ca\.?|etwa|circa)?\s*)((?:\d+\s+)?\d+\s*/\s*\d+|\d*[½¼¾⅓⅔⅛]|\d+(?:[.,]\d+)?)(?:\s*(?:-|–|bis)\s*((?:\d+\s+)?\d+\s*/\s*\d+|\d*[½¼¾⅓⅔⅛]|\d+(?:[.,]\d+)?))?"#)
    private static let frac: [Character: Double] = ["½": 0.5, "¼": 0.25, "¾": 0.75, "⅓": 1.0 / 3, "⅔": 2.0 / 3, "⅛": 0.125]

    private static func parseNum(_ t: String) -> Double? {
        let s = t.trimmingCharacters(in: .whitespaces)
        if let last = s.last, let f = frac[last] { return (Double(s.dropLast()) ?? 0) + f }
        if s.contains("/") {
            let parts = s.split(separator: " ")
            let whole = parts.count == 2 ? Double(parts[0]) ?? 0 : 0
            let fr = (parts.last ?? "").split(separator: "/").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
            return fr.count == 2 && fr[1] != 0 ? whole + fr[0] / fr[1] : nil
        }
        return Double(s.replacingOccurrences(of: ",", with: "."))
    }

    private static func fmtAmount(_ v: Double, unit: String) -> String {
        let u = String(unit.lowercased().prefix { $0.isLetter })
        if ["g", "gramm", "ml", "milliliter"].contains(u) {
            let r = v >= 500 ? (v / 10).rounded() * 10 : v >= 20 ? (v / 5).rounded() * 5 : v.rounded()
            return String(Int(max(1, r)))
        }
        if ["kg", "kilo", "l", "liter"].contains(u) {
            return String(format: "%g", (v * 100).rounded() / 100).replacingOccurrences(of: ".", with: ",")
        }
        var q = (v * 4).rounded() / 4; if q <= 0 { q = 0.25 }
        let whole = Int(q), part = q - Double(whole)
        let fr = [0.25: "¼", 0.5: "½", 0.75: "¾"][part] ?? ""
        return whole > 0 ? "\(whole)\(fr)" : (fr.isEmpty ? "0" : fr)
    }

    static func scale(_ text: String, _ f: Double) -> String {
        guard f != 1, let m = numRX.re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return text }
        func g(_ i: Int) -> String? { Range(m.range(at: i), in: text).map { String(text[$0]) } }
        guard let numS = g(2), let a = parseNum(numS) else { return text }
        let restStart = Range(m.range, in: text)!.upperBound
        let rest = String(text[restStart...])
        let unit = rest.trimmingCharacters(in: .whitespaces).split(separator: " ").first.map(String.init) ?? ""
        var out = (g(1) ?? "") + fmtAmount(a * f, unit: unit)
        if let bS = g(3), let b = parseNum(bS) { out += "–" + fmtAmount(b * f, unit: unit) }
        return out + rest
    }

    /// Schlüssel für „habe ich“ – gleich wie ingKey() auf der Webseite (djb2 über den kleingeschriebenen Text)
    static func ingKey(_ t: String) -> String {
        var h: UInt32 = 5381
        for sc in t.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().unicodeScalars {
            let code = UInt32(String(sc).utf16.first ?? 0)
            h = (h << 5) &+ h &+ code
        }
        return "i" + String(h, radix: 36)
    }
}
