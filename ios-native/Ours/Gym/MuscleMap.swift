import SwiftUI

/// Sätze pro Muskelgruppe in einer Woche (wie muscleSets() auf der Webseite):
/// geplante Workouts, je Übung die Vorgabe-Sätze (sonst 3); Grundübungen zählen für Hilfsmuskeln halb
enum MuscleCount {
    private static let second: [(RX, [String])] = [
        (RX(#"Bench_Press|Pushups|Dips_-_Chest"#, ci: false), ["trizeps", "schulter"]), (RX(#"Close-Grip"#, ci: false), ["brust", "schulter"]),
        (RX(#"Dips_-_Triceps"#, ci: false), ["brust"]), (RX(#"Shoulder_Press|Arnold"#, ci: false), ["trizeps"]),
        (RX(#"Pullups|Lat_Pulldown|Row"#, ci: false), ["bizeps"]), (RX(#"Upright_Barbell_Row"#, ci: false), ["schulter"]),
        (RX(#"Barbell_Deadlift"#, ci: false), ["hams", "po", "unterarme"]), (RX(#"Romanian_Deadlift"#, ci: false), ["po", "ruecken"]),
        (RX(#"Squat|Leg_Press|Lunges"#, ci: false), ["po"]), (RX(#"Hip_Thrust|Glute_Bridge"#, ci: false), ["hams"]),
        (RX(#"Farmers_Walk"#, ci: false), ["schulter"]), (RX(#"Face_Pull|Reverse_Flyes"#, ci: false), ["ruecken"]),
    ]

    static func secondary(_ x: Exercise) -> [String] {
        guard let img = x.img, !img.isEmpty else { return [] }
        for (re, g) in second where re.test(img) { return g.filter { $0 != x.group } }
        return []
    }

    @MainActor
    static func sets(_ store: GymStore, days: [String]) -> [String: Double] {
        var n: [String: Double] = [:]
        for d in days {
            for e in store.entries(on: d) {
                for x in store.exercises(of: store.templates[e.tpl]) where x.group != "cardio" {
                    let k = Double(x.sets ?? 3)
                    n[x.group, default: 0] += k
                    for g in secondary(x) { n[g, default: 0] += k / 2 }
                }
            }
        }
        return n.mapValues { ($0 * 2).rounded() / 2 }
    }

    /// 0 = nicht trainiert, 1 = wenig (unter 10), 2 = gut (10–20), 3 = viel (über 20)
    static func level(_ v: Double) -> Int { v == 0 ? 0 : v < 10 ? 1 : v <= 20 ? 2 : 3 }

    static func color(_ level: Int) -> Color {
        switch level {
        case 1: return Color(red: 214 / 255, green: 69 / 255, blue: 65 / 255).opacity(0.38)
        case 2: return Color(red: 214 / 255, green: 69 / 255, blue: 65 / 255)
        case 3: return Color(red: 122 / 255, green: 18 / 255, blue: 18 / 255)
        default: return Color(.systemGray4)
        }
    }
}

/// Körper von vorne oder hinten (gleiche Formen wie auf der Webseite, Zeichenfläche 100 × 204)
struct BodyFigure: View {
    let back: Bool
    let levels: [String: Int]
    var selected: String?

    private enum Shape { case circle(CGFloat, CGFloat, CGFloat), ellipse(CGFloat, CGFloat, CGFloat, CGFloat), rect(CGFloat, CGFloat, CGFloat, CGFloat, CGFloat), poly([CGPoint]) }

    private var base: [Shape] {
        [.circle(50, 15, 10), .rect(45, 24, 10, 9, 3), .circle(19, 102, 4.2), .circle(81, 102, 4.2),
         .ellipse(42, 196, 6.5, 3.5), .ellipse(58, 196, 6.5, 3.5), .circle(42, 150, 4.5), .circle(58, 150, 4.5)]
        + (back ? [] : [.poly([CGPoint(x: 37, y: 90), CGPoint(x: 63, y: 90), CGPoint(x: 61, y: 104), CGPoint(x: 39, y: 104)])])
    }

    private var muscles: [(String, [Shape])] {
        if back {
            return [("schulter", [.ellipse(30, 41, 8, 7), .ellipse(70, 41, 8, 7)]),
                    ("ruecken", [.poly([CGPoint(x: 38, y: 33), CGPoint(x: 62, y: 33), CGPoint(x: 67, y: 48), CGPoint(x: 61, y: 87), CGPoint(x: 39, y: 87), CGPoint(x: 33, y: 48)])]),
                    ("trizeps", [.ellipse(25, 62, 5.2, 12), .ellipse(75, 62, 5.2, 12)]),
                    ("unterarme", [.ellipse(21.5, 86, 4.4, 11), .ellipse(78.5, 86, 4.4, 11)]),
                    ("po", [.ellipse(43, 99, 8, 9), .ellipse(57, 99, 8, 9)]),
                    ("hams", [.ellipse(42.5, 129, 7.5, 18), .ellipse(57.5, 129, 7.5, 18)]),
                    ("waden", [.ellipse(42, 170, 6, 15), .ellipse(58, 170, 6, 15)])]
        }
        return [("schulter", [.ellipse(30, 41, 8, 7), .ellipse(70, 41, 8, 7)]),
                ("brust", [.rect(34, 35, 15.5, 17, 6), .rect(50.5, 35, 15.5, 17, 6)]),
                ("bauch", [.rect(40, 54, 20, 35, 6)]),
                ("bizeps", [.ellipse(25, 62, 5.2, 12), .ellipse(75, 62, 5.2, 12)]),
                ("unterarme", [.ellipse(21.5, 86, 4.4, 11), .ellipse(78.5, 86, 4.4, 11)]),
                ("quads", [.ellipse(42.5, 125, 8, 21), .ellipse(57.5, 125, 8, 21)]),
                ("waden", [.ellipse(42, 172, 5.2, 16), .ellipse(58, 172, 5.2, 16)])]
    }

    private func path(_ s: Shape, _ k: CGFloat) -> Path {
        switch s {
        case .circle(let x, let y, let r): return Path(ellipseIn: CGRect(x: (x - r) * k, y: (y - r) * k, width: 2 * r * k, height: 2 * r * k))
        case .ellipse(let x, let y, let rx, let ry): return Path(ellipseIn: CGRect(x: (x - rx) * k, y: (y - ry) * k, width: 2 * rx * k, height: 2 * ry * k))
        case .rect(let x, let y, let w, let h, let r): return Path(roundedRect: CGRect(x: x * k, y: y * k, width: w * k, height: h * k), cornerRadius: r * k)
        case .poly(let pts):
            var p = Path(); p.addLines(pts.map { CGPoint(x: $0.x * k, y: $0.y * k) }); p.closeSubpath(); return p
        }
    }

    var body: some View {
        Canvas { ctx, size in
            let k = min(size.width / 100, size.height / 204)
            for s in base { ctx.fill(path(s, k), with: .color(Color(.systemGray5))) }
            for (g, shapes) in muscles {
                let c = MuscleCount.color(levels[g] ?? 0)
                for s in shapes {
                    let p = path(s, k)
                    ctx.fill(p, with: .color(c))
                    if selected == g { ctx.stroke(p, with: .color(.primary), lineWidth: 1.5) }
                }
            }
        }
        .aspectRatio(100.0 / 204.0, contentMode: .fit)
    }
}

/// Karte „Muskeln diese Woche“ im Plan
struct MuscleCard: View {
    let store: GymStore
    let days: [String]
    let thisWeek: Bool
    @State private var open = UserDefaults.standard.object(forKey: "gym.musOpen") as? Bool ?? true
    @State private var selected: String?

    var body: some View {
        let n = MuscleCount.sets(store, days: days)
        let levels = n.mapValues { MuscleCount.level($0) }
        VStack(alignment: .leading, spacing: 12) {
            Button {
                withAnimation(.snappy) { open.toggle() }
                UserDefaults.standard.set(open, forKey: "gym.musOpen")
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Muskeln \(thisWeek ? "diese Woche" : "in dieser Woche")").font(.headline).foregroundStyle(.primary)
                        Text(n.isEmpty ? "noch nichts geplant" : "\(n.count) \(n.count == 1 ? "Muskelgruppe" : "Muskelgruppen")").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.down").rotationEffect(.degrees(open ? 0 : -90)).foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.plain)
            if open {
                HStack(spacing: 24) {
                    VStack(spacing: 4) { BodyFigure(back: false, levels: levels, selected: selected).frame(height: 190); Text("Vorne").font(.caption).foregroundStyle(.secondary) }
                    VStack(spacing: 4) { BodyFigure(back: true, levels: levels, selected: selected).frame(height: 190); Text("Hinten").font(.caption).foregroundStyle(.secondary) }
                }
                .frame(maxWidth: .infinity)
                HStack(spacing: 12) {
                    legend(1, "unter 10"); legend(2, "10–20"); legend(3, "über 20")
                }
                .font(.caption2).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                if n.isEmpty {
                    Text("Sobald Workouts in dieser Woche geplant sind, siehst du hier, welche Muskeln du trainierst.").font(.subheadline).foregroundStyle(.secondary)
                } else {
                    FlowChips(items: MuscleGroup.all.filter { $0.id != "cardio" }.map { g in
                        (g.id, "\(g.name) \(Gym.fmtKg(n[g.id] ?? 0))", MuscleCount.level(n[g.id] ?? 0))
                    }, selected: $selected)
                    if let s = selected {
                        let v = n[s] ?? 0, lv = MuscleCount.level(v)
                        Text("\(MuscleGroup.of(s).name): \(Gym.fmtKg(v)) Sätze – \(lv == 0 ? "gar nicht trainiert" : lv == 1 ? "eher wenig" : lv == 2 ? "gut so" : "recht viel, achte auf Erholung").")
                            .font(.subheadline)
                    }
                }
                Text("Sätze pro Woche aus deinem Plan. Grundübungen zählen für Hilfsmuskeln halb (z. B. Bankdrücken für Trizeps).")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .sensoryFeedback(.selection, trigger: selected)
    }

    private func legend(_ lv: Int, _ t: String) -> some View {
        HStack(spacing: 4) { RoundedRectangle(cornerRadius: 3).fill(MuscleCount.color(lv)).frame(width: 14, height: 10); Text(t) }
    }
}

/// Kapseln, die in mehrere Zeilen umbrechen
struct FlowChips: View {
    let items: [(String, String, Int)]
    @Binding var selected: String?

    var body: some View {
        FlowLayout(spacing: 6) {
            ForEach(items, id: \.0) { id, title, lv in
                Button { selected = selected == id ? nil : id } label: {
                    Text(title).font(.caption.weight(.semibold))
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .foregroundStyle(lv >= 2 ? Color.white : Color.primary)
                        .background(lv == 0 ? Color(.tertiarySystemFill) : MuscleCount.color(lv), in: Capsule())
                        .overlay(Capsule().stroke(Color.primary.opacity(selected == id ? 0.6 : 0), lineWidth: 1.5))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct FlowLayout: Layout {
    var spacing: CGFloat = 6
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let w = proposal.width ?? 320
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x + sz.width > w && x > 0 { x = 0; y += row + spacing; row = 0 }
            x += sz.width + spacing; row = max(row, sz.height)
        }
        return CGSize(width: w, height: y + row)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, row: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x + sz.width > bounds.maxX && x > bounds.minX { x = bounds.minX; y += row + spacing; row = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(sz))
            x += sz.width + spacing; row = max(row, sz.height)
        }
    }
}
