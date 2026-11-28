import Foundation
import FirebaseDatabase

/// Nährwerte je Zutat (spaces/<sid>/recipes/<id>/nutri/<k>): {g, kcal, p, c, f, zu, bs, sa, fs (pro 100 g), src: est|label|man, t: Zutat-Text, x: 1}
/// Gleiches Format wie die Rezeptseite der Webseite – fehlende Zutaten schätzt die App selbst über den Helfer.
enum RecipeNutrition {
    @MainActor private static var running = Set<String>()

    /// Eintrag zählt nur, wenn eine Schätzung noch zur Zutat passt (Zutat geändert → neu schätzen)
    static func entry(_ nutri: Any?, _ k: Int, text: String) -> [String: Any]? {
        let e: [String: Any]
        if let arr = nutri as? [Any] { e = k < arr.count ? DB.dict(arr[k]) : [:] } else { e = DB.dict(DB.dict(nutri)[String(k)]) }
        if e.isEmpty { return nil }
        if (e["src"] as? String) == "est" && ((e["t"] as? String) != text || e["x"] == nil) { return nil }
        return e
    }

    /// Nährwerte pro Portion, ob unvollständig, wie viele Zutaten fehlen
    static func perServing(_ r: [String: Any]) -> (Nutrients, Bool, Int)? {
        let ing = Gym.stringList(r["ingredients"]).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        let all = Gym.stringList(r["ingredients"])
        let sv = Int(DB.num(r["servings"])) > 0 ? Double(Int(DB.num(r["servings"]))) : 2
        var t = Nutrients(); var have = 0
        for (k, text) in all.enumerated() where !text.trimmingCharacters(in: .whitespaces).isEmpty {
            guard let e = entry(r["nutri"], k, text: text) else { continue }
            have += 1
            let g = DB.num(e["g"]) / 100
            for n in Nutrients.keys { t.v[n] = t[n] + g * DB.num(e[n]) }
        }
        let missing = ing.count - have
        guard have > 0 else { return ing.isEmpty ? nil : (Nutrients(), true, missing) }
        var o = Nutrients()
        for n in Nutrients.keys { o.v[n] = (t[n] / sv * 10).rounded() / 10 }
        o.v["kcal"] = o["kcal"].rounded()
        return (o, missing > 0, missing)
    }

    /// fehlende Zutaten schätzen lassen und speichern; true, wenn etwas dazukam
    @discardableResult @MainActor
    static func ensure(sid: String, id: String) async -> Bool {
        let key = "\(sid)/\(id)"
        guard !running.contains(key) else { return false }
        running.insert(key); defer { running.remove(key) }
        let ref = DB.root.child("spaces/\(sid)/recipes/\(id)")
        guard let snap = try? await ref.getData() else { return false }
        let r = DB.dict(snap.value)
        let ing = Gym.stringList(r["ingredients"])
        let miss = ing.enumerated().filter { k, t in !t.trimmingCharacters(in: .whitespaces).isEmpty && entry(r["nutri"], k, text: t) == nil }
        guard !miss.isEmpty else { return false }
        guard let d = try? await Helper.post(["mode": "nutrition", "items": miss.map(\.element)]), let items = d["items"] as? [Any] else { return false }
        var upd: [String: Any] = [:]
        for (i, m) in miss.enumerated() where i < items.count {
            let x = DB.dict(items[i])
            var e: [String: Any] = ["g": DB.num(x["grams"]), "kcal": DB.num(x["kcal"]), "p": DB.num(x["protein"]), "c": DB.num(x["carbs"]),
                                    "f": DB.num(x["fat"]), "src": "est", "t": m.element, "x": 1]
            if x["fiber"] != nil { e["zu"] = DB.num(x["sugar"]); e["bs"] = DB.num(x["fiber"]); e["sa"] = DB.num(x["salt"]); e["fs"] = DB.num(x["satfat"]) }
            upd["nutri/\(m.offset)"] = e
        }
        guard !upd.isEmpty else { return false }
        _ = try? await ref.updateChildValues(upd)
        return true
    }
}
