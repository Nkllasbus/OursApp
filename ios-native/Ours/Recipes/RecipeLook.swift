import SwiftUI

/// Passendes Emoji für ein Gericht (Platzhalter, wenn kein Foto gesetzt ist)
enum DishEmoji {
    /// Reihenfolge zählt: genauere Begriffe zuerst
    private static let map: [(String, String)] = [
        ("cheeseburger", "🍔"), ("burger", "🍔"), ("hot dog", "🌭"), ("hotdog", "🌭"), ("pizza", "🍕"), ("flammkuchen", "🍕"),
        ("lasagne", "🍝"), ("spaghetti", "🍝"), ("carbonara", "🍝"), ("bolognese", "🍝"), ("pasta", "🍝"), ("nudel", "🍝"), ("penne", "🍝"), ("tagliatelle", "🍝"),
        ("ramen", "🍜"), ("pho", "🍜"), ("nudelsuppe", "🍜"), ("sushi", "🍣"), ("bowl", "🥗"), ("salat", "🥗"),
        ("suppe", "🍲"), ("eintopf", "🍲"), ("chili", "🌶️"), ("curry", "🍛"), ("dal", "🍛"), ("risotto", "🍚"), ("reis", "🍚"), ("paella", "🥘"),
        ("taco", "🌮"), ("burrito", "🌯"), ("wrap", "🌯"), ("quesadilla", "🌮"), ("döner", "🥙"), ("kebab", "🥙"), ("gyros", "🥙"), ("falafel", "🧆"),
        ("sandwich", "🥪"), ("toast", "🥪"), ("bagel", "🥯"), ("pommes", "🍟"), ("fries", "🍟"),
        ("dumpling", "🥟"), ("gyoza", "🥟"), ("maultasche", "🥟"), ("ravioli", "🥟"), ("frühlingsrolle", "🥟"),
        ("steak", "🥩"), ("schnitzel", "🥩"), ("rind", "🥩"), ("braten", "🍖"), ("rippchen", "🍖"), ("ribs", "🍖"),
        ("hähnchen", "🍗"), ("hühnchen", "🍗"), ("chicken", "🍗"), ("pute", "🍗"), ("wings", "🍗"),
        ("garnele", "🍤"), ("shrimp", "🍤"), ("scampi", "🍤"), ("lachs", "🐟"), ("fisch", "🐟"), ("thunfisch", "🐟"), ("kabeljau", "🐟"),
        ("omelett", "🍳"), ("rührei", "🍳"), ("spiegelei", "🍳"), ("shakshuka", "🍳"), ("eier", "🥚"),
        ("pfannkuchen", "🥞"), ("pancake", "🥞"), ("crêpe", "🥞"), ("crepe", "🥞"), ("waffel", "🧇"),
        ("porridge", "🥣"), ("haferflocken", "🥣"), ("overnight", "🥣"), ("müsli", "🥣"), ("granola", "🥣"),
        ("smoothie", "🥤"), ("shake", "🥤"), ("kaffee", "☕️"), ("latte", "☕️"), ("tee", "🍵"), ("cocktail", "🍹"), ("limonade", "🍋"),
        ("torte", "🎂"), ("cheesecake", "🍰"), ("käsekuchen", "🍰"), ("kuchen", "🍰"), ("muffin", "🧁"), ("cupcake", "🧁"), ("brownie", "🍫"),
        ("cookie", "🍪"), ("keks", "🍪"), ("plätzchen", "🍪"), ("donut", "🍩"), ("berliner", "🍩"), ("croissant", "🥐"), ("brezel", "🥨"),
        ("brot", "🍞"), ("brötchen", "🥖"), ("baguette", "🥖"), ("pudding", "🍮"), ("tiramisu", "🍮"), ("mousse", "🍮"), ("eis", "🍨"),
        ("schoko", "🍫"), ("apfel", "🍎"), ("banane", "🍌"), ("erdbeer", "🍓"), ("beeren", "🫐"), ("avocado", "🥑"), ("guacamole", "🥑"),
        ("kartoffel", "🥔"), ("gnocchi", "🥔"), ("mais", "🌽"), ("brokkoli", "🥦"), ("gemüse", "🥦"), ("tofu", "🥢"), ("wok", "🥢"),
        ("käse", "🧀"), ("fondue", "🫕"), ("raclette", "🧀"), ("auflauf", "🥘"), ("gratin", "🥘"), ("quiche", "🥧"), ("tarte", "🥧"),
    ]

    static func guess(_ title: String) -> String? {
        let t = title.lowercased()
        return map.first { t.contains($0.0) }?.1
    }

    /// Emoji für ein Rezept: von Claude gewählt, sonst nach dem Titel, sonst nach der Kategorie
    static func of(_ r: Recipe) -> String {
        if let e = r.lookEmoji, !e.isEmpty { return e }
        return guess(r.title) ?? RecipeCat.of(r.category)?.emoji ?? "🍽️"
    }
}

/// Symbol für einen Arbeitsschritt (Schlüssel gleich wie beim Helfer)
enum StepIcon: String, CaseIterable {
    case fry, boil, bake, grill, cut, peel, wash, mix, knead, season, blend, rest, cool, serve, pour, add, marinate, grate, form, microwave, prep

    var emoji: String {
        switch self {
        case .fry: "🍳"; case .boil: "🍲"; case .bake: "🔥"; case .grill: "🔥"; case .cut: "🔪"; case .peel: "🥔"; case .wash: "💧"
        case .mix: "🥣"; case .knead: "🫓"; case .season: "🧂"; case .blend: "🌀"; case .rest: "⏲️"; case .cool: "🧊"; case .serve: "🍽️"
        case .pour: "🫗"; case .add: "🥄"; case .marinate: "🫙"; case .grate: "🧀"; case .form: "🤲"; case .microwave: "📟"; case .prep: "👨‍🍳"
        }
    }
    /// Backofen und Mikrowelle als iPhone-Symbol (dafür gibt es kein gutes Emoji)
    var symbol: String? { self == .bake ? "oven.fill" : self == .microwave ? "microwave.fill" : nil }
    /// heiß: kleiner Dampf über dem Symbol
    var steams: Bool { [.fry, .boil, .bake, .grill].contains(self) }
    var tint: Color {
        switch self {
        case .fry, .grill, .bake: Color(hex: 0xE8A25B)
        case .boil, .microwave: Color(hex: 0xD98E30)
        case .cut, .peel, .grate: Color(hex: 0x8E9AAF)
        case .wash, .pour, .cool: Color(hex: 0x5AA9E6)
        case .mix, .knead, .blend, .form: Color(hex: 0xC7A27C)
        case .season, .marinate, .add: Color(hex: 0x9BBF85)
        case .rest: Color(hex: 0xA48ED8)
        case .serve, .prep: Color(hex: 0x7FB3A6)
        }
    }

    private static let rules: [(StepIcon, [String])] = [
        (.microwave, ["mikrowelle"]),
        (.bake, ["backofen", "im ofen", "ofen", "backen", "überbacken", "gratinieren", "vorheizen", "umluft", "ober-/unterhitze", "°c"]),
        (.grill, ["grill", "flambier"]),
        (.fry, ["anbraten", "braten", "anschwitzen", "rösten", "frittier", "pfanne", "andünsten", "dünsten", "karamellis", "brutzeln"]),
        (.boil, ["kochen", "köcheln", "aufkochen", "sieden", "blanchieren", "garen", "simmern", "einkochen", "reduzieren", "topf", "dämpfen"]),
        (.blend, ["pürieren", "mixen", "mixer", "pürierstab", "zerkleinerer"]),
        (.knead, ["kneten", "ausrollen", "teig"]),
        (.grate, ["reiben", "raspeln", "hobeln"]),
        (.peel, ["schälen", "pellen", "entkernen"]),
        (.cut, ["schneiden", "hacken", "würfeln", "streifen", "scheiben", "zerkleinern", "halbieren", "vierteln", "klein machen"]),
        (.wash, ["waschen", "abspülen", "abbrausen", "abtropfen", "abgießen", "abseihen", "einweichen"]),
        (.marinate, ["marinieren", "einlegen", "marinade"]),
        (.pour, ["ablöschen", "aufgießen", "angießen", "übergießen", "gießen"]),
        (.mix, ["verrühren", "vermischen", "vermengen", "mischen", "unterheben", "rühren", "aufschlagen", "schlagen", "verquirlen"]),
        (.season, ["würzen", "salzen", "pfeffern", "abschmecken", "nachwürzen"]),
        (.cool, ["kühlschrank", "kalt stellen", "kühlen", "einfrieren", "abkühlen"]),
        (.rest, ["ruhen", "ziehen lassen", "quellen", "gehen lassen", "warten", "beiseite"]),
        (.form, ["formen", "rollen", "belegen", "füllen", "schichten", "bestreichen", "verteilen"]),
        (.serve, ["servieren", "anrichten", "garnieren", "genießen", "bestreuen", "guten appetit", "dazu reichen"]),
        (.add, ["hinzufügen", "dazugeben", "zugeben", "hinzugeben", "unterrühren"]),
    ]

    static func guess(_ step: String) -> StepIcon {
        let t = step.lowercased()
        return rules.first { $0.1.contains { t.contains($0) } }?.0 ?? .prep
    }

    /// „10 Minuten“, „1 Std.“ → Zeit-Hinweis neben dem Schritt
    static func duration(_ step: String) -> String? {
        guard let r = step.range(of: #"(\d+([,.]\d+)?\s*(-|–|bis)\s*)?\d+([,.]\d+)?\s*(Minuten|Minute|Min\.?|Stunden|Stunde|Std\.?|Sekunden|Sek\.?)"#, options: [.regularExpression, .caseInsensitive]) else { return nil }
        return String(step[r]).replacingOccurrences(of: "Minuten", with: "Min.").replacingOccurrences(of: "Minute", with: "Min.")
            .replacingOccurrences(of: "Stunden", with: "Std.").replacingOccurrences(of: "Stunde", with: "Std.")
    }
}

/// Symbol-Kachel eines Schritts, bei Hitze mit aufsteigendem Dampf
struct StepIconTile: View {
    let icon: StepIcon
    var size: CGFloat = 44
    @State private var up = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous).fill(icon.tint.opacity(0.16))
            if let s = icon.symbol {
                Image(systemName: s).font(.system(size: size * 0.44, weight: .semibold)).foregroundStyle(icon.tint)
            } else {
                Text(icon.emoji).font(.system(size: size * 0.5))
            }
            if icon.steams {
                // drei kleine Dampfwellen
                HStack(spacing: size * 0.06) {
                    ForEach(0..<3, id: \.self) { i in
                        Image(systemName: "water.waves").rotationEffect(.degrees(90))
                            .font(.system(size: size * 0.16, weight: .semibold))
                            .foregroundStyle(Color.gray.opacity(0.55))
                            .offset(y: up ? -size * 0.08 : size * 0.02)
                            .opacity(up ? 0.25 : 0.85)
                            .animation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true).delay(Double(i) * 0.25), value: up)
                    }
                }
                .offset(y: -size * 0.42)
            }
        }
        .frame(width: size, height: size)
        .onAppear { if icon.steams { up = true } }
        .accessibilityHidden(true)
    }
}

/// Ein Arbeitsschritt: Symbol, Nummer, Text, Zeit
struct StepCard: View {
    let index: Int
    let text: String
    let icon: StepIcon
    var done: Bool = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            StepIconTile(icon: icon)
                .padding(.top, icon.steams ? 6 : 0)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text("Schritt \(index + 1)").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    if let d = StepIcon.duration(text) {
                        Label(d, systemImage: "timer").font(.caption2.weight(.semibold)).foregroundStyle(OursPage.recipes.color)
                            .padding(.horizontal, 7).padding(.vertical, 2).background(OursPage.recipes.color.opacity(0.12), in: Capsule())
                    }
                }
                Text(text).strikethrough(done).foregroundStyle(done ? Color.secondary : Color.primary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}
