import SwiftUI

/// Grundlage eines Gerichts (Nudeln, Reis …) – erkannt an Titel und Zutaten
enum RecipeBase: String, CaseIterable, Identifiable {
    case nudeln, reis, kartoffel, brot, fleisch, gefluegel, fisch, vegetarisch, vegan, schnell
    var id: String { rawValue }

    var label: String {
        switch self {
        case .nudeln: "🍝 Nudeln"; case .reis: "🍚 Reis"; case .kartoffel: "🥔 Kartoffeln"; case .brot: "🥪 Brot & Wraps"
        case .fleisch: "🥩 Fleisch"; case .gefluegel: "🍗 Geflügel"; case .fisch: "🐟 Fisch"; case .vegetarisch: "🥦 Vegetarisch"
        case .vegan: "🌱 Vegan"; case .schnell: "⚡️ Schnell"
        }
    }

    private static let words: [RecipeBase: [String]] = [
        .nudeln: ["nudel", "pasta", "spaghetti", "penne", "fusilli", "tagliatelle", "farfalle", "lasagne", "makkaroni", "maccheroni", "rigatoni", "linguine", "gnocchi", "tortellini", "ravioli", "spätzle", "ramen", "udon", "glasnudel", "orzo"],
        .reis: ["reis", "risotto", "basmati", "jasmin", "sushi", "paella", "milchreis", "bulgur", "couscous", "quinoa"],
        .kartoffel: ["kartoffel", "pommes", "süßkartoffel", "rösti", "gratin", "püree", "bratkartoffel", "kroketten"],
        .brot: ["brot", "brötchen", "toast", "wrap", "tortilla", "burger", "baguette", "pita", "fladenbrot", "sandwich", "bagel", "naan"],
        .fleisch: ["rind", "hack", "schwein", "speck", "bacon", "schinken", "wurst", "salami", "steak", "lamm", "kalb", "chorizo", "gyros", "frikadelle", "schnitzel"],
        .gefluegel: ["hähnchen", "huhn", "hühnchen", "chicken", "pute", "truthahn", "ente", "geflügel", "chicken wings"],
        .fisch: ["fisch", "lachs", "thunfisch", "garnele", "shrimp", "scampi", "kabeljau", "forelle", "seelachs", "dorsch", "muschel", "tintenfisch", "sardine", "hering"],
    ]
    private static let animal = ["ei ", "eier", "eigelb", "eiweiß", "milch", "butter", "sahne", "käse", "joghurt", "quark", "honig", "schmand", "crème fraîche", "mozzarella", "parmesan", "feta", "frischkäse", "mascarpone", "ricotta"]

    static func text(_ r: Recipe) -> String { (r.title + " | " + r.ingredients.joined(separator: " | ")).lowercased() + " " }

    func matches(_ r: Recipe) -> Bool {
        let t = Self.text(r)
        let has: (RecipeBase) -> Bool = { b in (Self.words[b] ?? []).contains { t.contains($0) } }
        switch self {
        case .vegetarisch: return !has(.fleisch) && !has(.gefluegel) && !has(.fisch) && !r.ingredients.isEmpty
        case .vegan: return RecipeBase.vegetarisch.matches(r) && !Self.animal.contains { t.contains($0) }
        case .schnell:
            // höchstens 4 Schritte oder alle Zeitangaben zusammen bis 25 Minuten
            let mins = r.steps.compactMap { StepIcon.duration($0) }.compactMap { Int($0.prefix { $0.isNumber }) }.reduce(0, +)
            return (!r.steps.isEmpty && r.steps.count <= 4) || (mins > 0 && mins <= 25)
        default: return has(self)
        }
    }
}

/// Was fehlt mir für ein Rezept? (Vorrat = Zutaten, die man zu Hause hat)
enum PantryMatch {
    /// das hat man praktisch immer da
    static let basics = ["salz", "pfeffer", "wasser", "öl", "olivenöl", "zucker"]

    /// „200 g Spaghetti (Vollkorn)“ → „spaghetti vollkorn“
    static func core(_ ing: String) -> String {
        var t = ing.lowercased()
        t = t.replacingOccurrences(of: #"[\d½¼¾⅓⅔⅛.,/–-]+"#, with: " ", options: .regularExpression)
        let units = ["g", "kg", "ml", "l", "el", "tl", "prise", "prisen", "stück", "stk", "dose", "dosen", "pck", "packung", "becher", "bund", "zehe", "zehen", "tasse", "tassen", "handvoll", "etwas", "ca", "n. b.", "nach belieben"]
        let words = t.split(whereSeparator: { " ()".contains($0) }).map(String.init).filter { !units.contains($0) && $0.count > 1 }
        return words.joined(separator: " ")
    }

    static func have(_ ing: String, _ pantry: [String]) -> Bool {
        let c = core(ing)
        if c.isEmpty || basics.contains(where: { c == $0 || c.hasPrefix($0 + " ") || c.hasSuffix(" " + $0) }) { return true }
        return pantry.contains { p in
            let x = p.lowercased().trimmingCharacters(in: .whitespaces)
            return x.count >= 3 && (c.contains(x) || x.contains(c))
        }
    }

    static func missing(_ r: Recipe, _ pantry: [String]) -> [String] {
        r.ingredients.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty && !have($0, pantry) }.map { core($0) }
    }
}

/// Vorrat bearbeiten
struct PantrySheet: View {
    let store: RecipeStore
    @Environment(\.dismiss) private var dismiss
    @State private var items: [String] = []
    @State private var new = ""
    private static let ideas = ["Nudeln", "Reis", "Kartoffeln", "Eier", "Zwiebeln", "Knoblauch", "Butter", "Milch", "Sahne", "Käse", "Tomaten", "Passierte Tomaten",
                                "Paprika", "Möhren", "Mehl", "Hähnchen", "Hackfleisch", "Thunfisch", "Kichererbsen", "Linsen", "Brot", "Joghurt", "Zitrone", "Brühe"]

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        TextField("Zutat hinzufügen, z. B. Paprika", text: $new).onSubmit(add)
                        Button("Hinzufügen", action: add).disabled(new.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                } footer: { Text("Salz, Pfeffer, Öl und Zucker zählen immer als vorhanden.") }
                if !items.isEmpty {
                    Section("Habe ich zu Hause") {
                        ForEach(items, id: \.self) { Text($0) }
                            .onDelete { items.remove(atOffsets: $0) }
                    }
                }
                Section("Schnell dazu") {
                    FlowLayout(spacing: 6) {
                        ForEach(Self.ideas.filter { i in !items.contains { $0.lowercased() == i.lowercased() } }, id: \.self) { i in
                            Button { items.append(i) } label: {
                                Text("+ " + i).font(.subheadline).padding(.horizontal, 10).padding(.vertical, 6)
                                    .background(Color(.tertiarySystemFill), in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            .navigationTitle("Was habe ich?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Fertig") { store.setPantry(items); dismiss() }.bold() }
                ToolbarItem(placement: .bottomBar) { if !items.isEmpty { Button("Alles leeren", role: .destructive) { items = [] } } }
            }
            .onAppear { items = store.pantry }
            .sensoryFeedback(.selection, trigger: items.count)
        }
    }

    private func add() {
        let t = new.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return }
        for part in t.split(separator: ",") { let p = part.trimmingCharacters(in: .whitespaces); if !p.isEmpty && !items.contains(p) { items.append(p) } }
        new = ""
    }
}
