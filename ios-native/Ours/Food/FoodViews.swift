import SwiftUI
import PhotosUI

/// Essen-Tagebuch im Gym: Tag, Kalorienring, Nährstoffe, Mahlzeiten
struct FoodDayView: View {
    let food: FoodStore
    let gym: GymStore
    @State private var off = 0
    @State private var adding: MealSlot?
    @State private var editing: EditRef?
    @State private var showBody = false

    struct EditRef: Identifiable { let di: String; let slot: MealSlot; let entry: MealEntry; var id: String { entry.id } }

    private var di: String { Gym.iso(Calendar.current.date(byAdding: .day, value: off, to: Date())!) }
    private var dayLabel: String {
        switch off {
        case 0: return "Heute"
        case -1: return "Gestern"
        case 1: return "Morgen"
        default: return Gym.date(di).formatted(.dateTime.weekday(.wide).locale(Locale(identifier: "de_DE")))
        }
    }

    var body: some View {
        let tg = food.body.targets
        let tot = food.dayTotal(di)
        let burned = food.burned(di, gym: gym)
        VStack(spacing: 16) {
            HStack {
                Button { off -= 1 } label: { Image(systemName: "chevron.left").frame(width: 36, height: 36) }
                Spacer()
                VStack(spacing: 1) {
                    Text(dayLabel).font(.headline)
                    HStack(spacing: 6) {
                        Text(Gym.date(di).formatted(.dateTime.day().month(.wide).locale(Locale(identifier: "de_DE")))).font(.caption).foregroundStyle(.secondary)
                        if off != 0 { Button("Heute") { off = 0 }.font(.caption.weight(.semibold)) }
                    }
                }
                Spacer()
                Button { off += 1 } label: { Image(systemName: "chevron.right").frame(width: 36, height: 36) }
            }
            .sensoryFeedback(.selection, trigger: off)

            if let tg {
                KcalCard(target: Int(tg["kcal"]), burned: burned, eaten: Int(tot["kcal"].rounded()))
                NutrientCard(tot: tot, tg: tg)
            } else if food.bodyLoaded {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Erst deine Angaben").font(.headline)
                    Text("Trag Geschlecht, Geburtsjahr, Größe, Gewicht, Aktivität und Ziel ein. Dann rechnet Ours deinen Tagesbedarf aus.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    Button("Meine Angaben") { showBody = true }.buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            }

            ForEach(MealSlot.allCases) { sl in
                MealSlotCard(food: food, di: di, slot: sl, tg: tg, add: { adding = sl }, edit: { editing = EditRef(di: di, slot: sl, entry: $0) })
            }

            if let tg, tot["kcal"] > 0 { DayReviewCard(tot: tot, tg: tg, goal: tg["kcal"] + Double(burned), off: off) }

            Button { showBody = true } label: {
                Label("Meine Angaben", systemImage: "person.text.rectangle").frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered).buttonBorderShape(.capsule).controlSize(.large)
        }
        .sheet(item: $adding) { sl in AddMealSheet(food: food, di: di, slot: sl) }
        .sheet(item: $editing) { e in
            NavigationStack { FoodFormView(food: food, di: e.di, slot: e.slot, edit: e.entry, done: { editing = nil }) }
        }
        .sheet(isPresented: $showBody) { BodySheet(food: food, gym: gym) }
    }
}

struct KcalCard: View {
    let target: Int, burned: Int, eaten: Int
    var body: some View {
        let goal = target + burned, left = goal - eaten
        let pc = goal > 0 ? min(1, Double(eaten) / Double(goal)) : 0
        HStack(spacing: 20) {
            ZStack {
                Circle().stroke(Color(.systemGray5), lineWidth: 12)
                Circle().trim(from: 0, to: pc)
                    .stroke(left < 0 ? Color(hex: 0xC4625A) : OursPage.gym.color, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.snappy, value: pc)
                VStack(spacing: 0) {
                    Text(abs(left).formatted(.number.locale(Locale(identifier: "de_DE")))).font(.title2.weight(.bold).monospacedDigit())
                        .contentTransition(.numericText())
                    Text(left < 0 ? "kcal zu viel" : "kcal offen").font(.caption2).foregroundStyle(.secondary)
                }
            }
            .frame(width: 120, height: 120)
            VStack(alignment: .leading, spacing: 8) {
                row("Ziel", target)
                if burned > 0 { row("+ Training", burned) }
                row("− Gegessen", eaten)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
    private func row(_ l: String, _ v: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(l).font(.caption).foregroundStyle(.secondary)
            Text(v.formatted(.number.locale(Locale(identifier: "de_DE")))).font(.headline.monospacedDigit())
        }
    }
}

struct NutrientCard: View {
    let tot: Nutrients, tg: Nutrients
    var body: some View {
        VStack(spacing: 10) {
            bar("p", "Eiweiß", max: false); bar("c", "Kohlenhydrate", max: false); bar("f", "Fett", max: false)
            bar("bs", "Ballaststoffe", max: false); bar("zu", "Zucker", max: true); bar("sa", "Salz", max: true)
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
    private func bar(_ k: String, _ l: String, max isMax: Bool) -> some View {
        let v = tot[k], m = tg[k], pc = m > 0 ? min(1, v / m) : 0, over = isMax && v > m
        return VStack(spacing: 4) {
            HStack {
                Text(l).font(.subheadline)
                Spacer()
                Text("\(Gym.fmtKg(k == "sa" ? (v * 10).rounded() / 10 : v.rounded())) / \(Gym.fmtKg(m)) g").font(.subheadline.monospacedDigit())
                    .foregroundStyle(over ? Color(hex: 0xC4625A) : .secondary)
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color(.systemGray5))
                    Capsule().fill(over ? Color(hex: 0xC4625A) : OursPage.gym.color).frame(width: g.size.width * pc)
                }
            }
            .frame(height: 6)
        }
    }
}

struct MealSlotCard: View {
    let food: FoodStore
    let di: String
    let slot: MealSlot
    let tg: Nutrients?
    let add: () -> Void
    let edit: (MealEntry) -> Void

    var body: some View {
        let list = food.list(di, slot), t = food.total(list)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text(slot.emoji).font(.title3)
                Text(slot.title).font(.headline)
                if !list.isEmpty { Text("\(Int(t["kcal"].rounded())) kcal").font(.subheadline).foregroundStyle(.secondary) }
                Spacer()
                Button(action: add) { Image(systemName: "plus").font(.body.weight(.semibold)).frame(width: 32, height: 32).background(Color(.tertiarySystemFill), in: Circle()) }
                    .accessibilityLabel("\(slot.title) eintragen")
            }
            .padding(.bottom, list.isEmpty ? 0 : 8)
            ForEach(list) { m in
                Divider()
                HStack(spacing: 10) {
                    Button { if m.food { edit(m) } } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(m.title).font(.body).foregroundStyle(.primary).lineLimit(2).multilineTextAlignment(.leading)
                            Text(detail(m)).font(.caption).foregroundStyle(.secondary).lineLimit(2).multilineTextAlignment(.leading)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    HStack(spacing: 0) {
                        Button { food.setPortion(di: di, slot: slot.rawValue, m, m.por - 0.5) } label: { Image(systemName: "minus").frame(width: 30, height: 30) }
                            .disabled(m.por <= 0.5)
                        Text(Gym.fmtKg(m.por)).font(.subheadline.monospacedDigit()).frame(minWidth: 26)
                        Button { food.setPortion(di: di, slot: slot.rawValue, m, m.por + 0.5) } label: { Image(systemName: "plus").frame(width: 30, height: 30) }
                    }
                    .font(.caption.weight(.bold))
                    .background(Color(.tertiarySystemFill), in: Capsule())
                }
                .padding(.vertical, 8)
                .contextMenu {
                    if m.food { Button { edit(m) } label: { Label("Bearbeiten", systemImage: "pencil") } }
                    Menu {
                        ForEach(MealSlot.allCases.filter { $0 != slot }) { s in
                            Button(s.title) { food.moveTo(di: di, from: slot.rawValue, to: s.rawValue, m) }
                        }
                    } label: { Label("Verschieben nach", systemImage: "arrow.right") }
                    Button(role: .destructive) { food.delete(di: di, slot: slot.rawValue, m) } label: { Label("Entfernen", systemImage: "trash") }
                }
            }
            if let fb = FoodStore.feedback(t, tg) {
                (Text(fb.0).bold() + Text(fb.1.isEmpty ? "" : " · \(fb.1)"))
                    .font(.caption)
                    .foregroundStyle(fb.2 == 2 ? Color(hex: 0x3F9467) : fb.2 == 1 ? Color.secondary : Color(hex: 0xC4625A))
                    .padding(.top, 6)
            }
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .sensoryFeedback(.selection, trigger: list.map(\.por))
    }

    private func detail(_ m: MealEntry) -> String {
        var p: [String] = []
        if m.food, let g = m.g { p.append("\(Gym.fmtKg((g * m.por).rounded())) g") }
        p.append("\(Int((m.nut["kcal"] * m.por).rounded())) kcal")
        p.append("\(Gym.fmtKg((m.nut["p"] * m.por).rounded())) g Eiweiß")
        if m.part { p.append("Nährwerte unvollständig") }
        if m.src == "est" { p.append("geschätzt") }
        return p.joined(separator: " · ")
    }
}

struct DayReviewCard: View {
    let tot: Nutrients, tg: Nutrients, goal: Double, off: Int
    var body: some View {
        let tips = ["Eiweiß": "Quark, Linsen, Tofu, Eier oder Hähnchen", "Ballaststoffe": "Haferflocken, Vollkorn, Hülsenfrüchte, Gemüse", "Kohlenhydrate": "Reis, Kartoffeln, Obst", "Fett": "Nüsse, Avocado, Olivenöl"]
        let miss: [(String, Int)] = [("p", "Eiweiß"), ("bs", "Ballaststoffe"), ("c", "Kohlenhydrate"), ("f", "Fett")].compactMap { k, l in
            let d = tg[k] - tot[k]; return d > tg[k] * 0.15 ? (l, Int(d.rounded())) : nil
        }
        var over: [String] = []
        if tot["zu"] > tg["zu"] { over.append("Zucker (\(Int(tot["zu"].rounded())) von max. \(Int(tg["zu"])) g)") }
        if tot["sa"] > tg["sa"] { over.append("Salz (\(Gym.fmtKg((tot["sa"] * 10).rounded() / 10)) von max. \(Int(tg["sa"])) g)") }
        if tot["fs"] > tg["fs"] { over.append("gesättigtes Fett (\(Int(tot["fs"].rounded())) von max. \(Int(tg["fs"])) g)") }
        let left = goal - tot["kcal"]
        let done = off < 0 || (off == 0 && Calendar.current.component(.hour, from: Date()) >= 20)
        return VStack(alignment: .leading, spacing: 8) {
            Text(done ? "Deine Tagesbilanz" : "Bis zum Ende des Tages").font(.headline)
            if miss.isEmpty {
                Label("Alle wichtigen Nährstoffe sind gedeckt.", systemImage: "checkmark.seal.fill").font(.subheadline).foregroundStyle(Color(hex: 0x3F9467))
            } else {
                Text("Es fehlen noch: \(miss.map { "\($0.1) g \($0.0)" }.joined(separator: ", ")).").font(.subheadline)
                ForEach(miss, id: \.0) { m in
                    Text("• \(m.0): z. B. \(tips[m.0] ?? "")").font(.caption).foregroundStyle(.secondary)
                }
            }
            if !over.isEmpty { Text("Etwas viel: \(over.joined(separator: ", ")).").font(.subheadline).foregroundStyle(Color(hex: 0xC4625A)) }
            Text((left > 150 ? "Du hast noch \(Int(left)) kcal Platz." : left < -150 ? "Du liegst \(Int(-left)) kcal über deinem Ziel." : "Kalorien passen genau zu deinem Ziel.") + " Richtwerte, keine Ernährungsberatung.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

// MARK: - Eintragen

struct AddMealSheet: View {
    let food: FoodStore
    let di: String
    @State var slot: MealSlot
    @Environment(\.dismiss) private var dismiss
    @AppStorage("gym.pickTab") private var tab = "rec"
    @State private var q = ""
    @State private var busy = false
    @State private var msg: String?
    @State private var manual = false
    @State private var busyRecipe: String?

    init(food: FoodStore, di: String, slot: MealSlot) {
        self.food = food; self.di = di; _slot = State(initialValue: slot)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Mahlzeit", selection: $slot) { ForEach(MealSlot.allCases) { Text($0.title).tag($0) } }
                    Picker("Art", selection: $tab) { Text("Rezept").tag("rec"); Text("Lebensmittel").tag("food") }.pickerStyle(.segmented)
                        .listRowBackground(Color.clear).listRowInsets(EdgeInsets())
                }
                if tab == "rec" { recipeList } else { foodList }
            }
            .searchable(text: $q, placement: .navigationBarDrawer(displayMode: .always), prompt: tab == "rec" ? "Rezept suchen" : "z. B. 1 Banane oder 30 g Nüsse")
            .onSubmit(of: .search) { if tab == "food" { Task { await estimate() } } }
            .navigationTitle("\(slot.emoji) \(slot.title)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Schließen") { dismiss() } } }
            .navigationDestination(isPresented: $manual) {
                FoodFormView(food: food, di: di, slot: slot, edit: nil, startName: q, done: { dismiss() })
            }
        }
        .presentationDragIndicator(.visible)
    }

    @ViewBuilder private var recipeList: some View {
        let all = food.recipes.filter { q.isEmpty || $0.title.localizedCaseInsensitiveContains(q) }
        let top = all.filter { slot.cats.contains($0.category ?? "") }, rest = all.filter { !slot.cats.contains($0.category ?? "") }
        if !food.recipesLoaded {
            Section { ProgressView() }
        } else if all.isEmpty {
            Section { Text(food.recipes.isEmpty ? "Du hast noch keine Rezepte. Leg sie unter „Rezepte“ an, dann kannst du sie hier eintragen." : "Kein Rezept gefunden.").foregroundStyle(.secondary) }
        } else {
            if !top.isEmpty { Section("Passt zu \(slot.title)") { ForEach(top) { recipeRow($0) } } }
            if !rest.isEmpty { Section(top.isEmpty ? "Deine Rezepte" : "Weitere Rezepte") { ForEach(rest) { recipeRow($0) } } }
        }
    }

    private func recipeRow(_ r: MealRecipe) -> some View {
        Button {
            if r.nut == nil || r.part, let rsid = food.recipeSid {
                busyRecipe = r.id
                Task {
                    await RecipeNutrition.ensure(sid: rsid, id: r.id)
                    let fresh = await food.recipe(r.id) ?? r
                    food.addRecipe(di: di, slot: slot.rawValue, recipe: fresh)
                    busyRecipe = nil
                    dismiss()
                }
            } else {
                food.addRecipe(di: di, slot: slot.rawValue, recipe: r)
                dismiss()
            }
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(r.title).foregroundStyle(.primary)
                    Text(r.nut.map { "\(Int($0["kcal"])) kcal · \(Gym.fmtKg($0["p"].rounded())) g Eiweiß pro Portion\(r.part ? " · teils ohne Nährwerte" : "")" }
                         ?? "Nährwerte werden beim Eintragen geschätzt.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if busyRecipe == r.id { ProgressView() } else { Image(systemName: "plus.circle.fill").foregroundStyle(.tint).font(.title3) }
            }
        }
    }

    @ViewBuilder private var foodList: some View {
        Section {
            Button { Task { await estimate() } } label: {
                HStack {
                    Label(q.isEmpty ? "Schreib oben, was du gegessen hast" : "„\(q)“ schätzen lassen", systemImage: "sparkles")
                    Spacer()
                    if busy { ProgressView() }
                }
            }
            .disabled(q.trimmingCharacters(in: .whitespaces).isEmpty || busy)
            Button { manual = true } label: { Label("Selbst eintragen oder Etikett fotografieren", systemImage: "camera.viewfinder") }
            if let msg { Text(msg).font(.footnote).foregroundStyle(Color(hex: 0xC4625A)) }
        } footer: {
            Text("Claude schätzt Menge und Nährwerte. Antippen des Eintrags, um Werte anzupassen.")
        }
        let recent = food.recentFoods(q)
        if !recent.isEmpty {
            Section("Schon gegessen") {
                ForEach(recent) { f in
                    Button {
                        food.saveFood(di: di, slot: slot.rawValue, editID: nil, name: f.title, grams: f.g, per: f.per, src: f.src ?? "man")
                        dismiss()
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(f.title).foregroundStyle(.primary)
                                Text("\(Gym.fmtKg(f.g.rounded())) g · \(Int(f.per.total(grams: f.g)["kcal"])) kcal").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "plus.circle.fill").foregroundStyle(.tint).font(.title3)
                        }
                    }
                    .swipeActions { Button("Nicht mehr vorschlagen", role: .destructive) { food.forget(f) } }
                }
            }
        }
    }

    private func estimate() async {
        let text = q.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty, !busy else { return }
        busy = true; msg = nil
        do {
            let (g, per) = try await food.estimate(text)
            food.saveFood(di: di, slot: slot.rawValue, editID: nil, name: text.prefix(1).uppercased() + text.dropFirst(), grams: g, per: per, src: "est")
            busy = false
            dismiss()
        } catch {
            busy = false; msg = error.localizedDescription
        }
    }
}

/// Lebensmittel selbst eintragen / bearbeiten, Nährwerttabelle fotografieren
struct FoodFormView: View {
    let food: FoodStore
    let di: String
    let slot: MealSlot
    let edit: MealEntry?
    var startName = ""
    let done: () -> Void
    @State private var name = ""
    @State private var grams = ""
    @State private var per: [String: String] = [:]
    @State private var src = "man"
    @State private var filled = false
    @State private var photo: PhotosPickerItem?
    @State private var camera = false
    @State private var busy = false
    @State private var msg: String?

    private static let fields: [(String, String)] = [("kcal", "kcal"), ("p", "Eiweiß (g)"), ("c", "Kohlenhydrate (g)"), ("f", "Fett (g)"),
                                                      ("zu", "davon Zucker (g)"), ("fs", "ges. Fettsäuren (g)"), ("bs", "Ballaststoffe (g)"), ("sa", "Salz (g)")]
    private func num(_ s: String) -> Double? { Double(s.replacingOccurrences(of: ",", with: ".")).flatMap { $0 >= 0 ? $0 : nil } }
    private var perN: Nutrients { var n = Nutrients(); for (k, _) in Self.fields { n.v[k] = num(per[k] ?? "") ?? 0 }; return n }

    var body: some View {
        Form {
            Section {
                TextField("Name, z. B. Skyr", text: $name)
                HStack {
                    TextField("Menge", text: $grams).keyboardType(.decimalPad)
                    Text("g").foregroundStyle(.secondary)
                }
            }
            Section {
                HStack {
                    PhotosPicker(selection: $photo, matching: .images) { Label("Foto wählen", systemImage: "photo") }
                    Spacer()
                    if UIImagePickerController.isSourceTypeAvailable(.camera) {
                        Button { camera = true } label: { Label("Fotografieren", systemImage: "camera") }.buttonStyle(.borderless)
                    }
                }
                if busy { HStack { ProgressView(); Text("Claude liest die Nährwerttabelle …").foregroundStyle(.secondary) } }
                if let msg { Text(msg).font(.footnote).foregroundStyle(.secondary) }
            } header: { Text("Nährwerttabelle") } footer: { Text("Fotografier die Tabelle auf der Packung – die Werte pro 100 g werden abgelesen.") }
            Section("Pro 100 g") {
                ForEach(Self.fields, id: \.0) { k, l in
                    HStack {
                        Text(l)
                        Spacer()
                        TextField("0", text: Binding(get: { per[k] ?? "" }, set: { per[k] = $0 }))
                            .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(maxWidth: 90)
                    }
                }
            }
            if let g = num(grams), g > 0 {
                Section("Gegessen") {
                    let t = perN.total(grams: g)
                    LabeledContent("Kalorien", value: "\(Int(t["kcal"])) kcal")
                    LabeledContent("Eiweiß · Kohlenh. · Fett", value: "\(Gym.fmtKg(t["p"].rounded())) · \(Gym.fmtKg(t["c"].rounded())) · \(Gym.fmtKg(t["f"].rounded())) g")
                }
            }
            if let edit {
                Section {
                    Button("Eintrag entfernen", role: .destructive) { food.delete(di: di, slot: slot.rawValue, edit); done() }
                }
            }
        }
        .navigationTitle(edit == nil ? "Lebensmittel" : "Bearbeiten")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if edit != nil { ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { done() } } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Sichern") {
                    food.saveFood(di: di, slot: slot.rawValue, editID: edit?.id, name: name.trimmingCharacters(in: .whitespaces), grams: num(grams) ?? 0, per: perN, src: src)
                    done()
                }
                .bold()
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || (num(grams) ?? 0) <= 0)
            }
        }
        .onAppear {
            guard !filled else { return }
            filled = true
            if let e = edit {
                name = e.title; grams = e.g.map { Gym.fmtKg($0) } ?? ""; src = e.src ?? "man"
                for (k, _) in Self.fields { per[k] = e.per[k] > 0 ? Gym.fmtKg(e.per[k]) : "" }
            } else { name = startName }
        }
        .onChange(of: photo) { _, item in
            guard let item else { return }
            Task {
                if let d = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: d) { await read(img) }
                photo = nil
            }
        }
        .fullScreenCover(isPresented: $camera) {
            CameraPicker { img in Task { await read(img) } }.ignoresSafeArea()
        }
    }

    private func read(_ img: UIImage) async {
        busy = true; msg = nil
        do {
            if let n = try await food.readLabel(img, name: name) {
                for (k, _) in Self.fields { per[k] = Gym.fmtKg(n[k]) }
                src = "label"
                msg = "Abgelesen. Trag noch ein, wie viel du gegessen hast."
            } else {
                msg = "Auf dem Foto war keine Nährwerttabelle zu erkennen. Fotografier sie möglichst gerade und scharf."
            }
        } catch { msg = error.localizedDescription }
        busy = false
    }
}

struct CameraPicker: UIViewControllerRepresentable {
    let onImage: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let p = UIImagePickerController(); p.sourceType = .camera; p.delegate = context.coordinator; return p
    }
    func updateUIViewController(_ vc: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coord { Coord(self) }
    final class Coord: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let p: CameraPicker
        init(_ p: CameraPicker) { self.p = p }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let img = info[.originalImage] as? UIImage { p.onImage(img) }
            p.dismiss()
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { p.dismiss() }
    }
}

// MARK: - Meine Angaben

struct BodySheet: View {
    let food: FoodStore
    let gym: GymStore
    @Environment(\.dismiss) private var dismiss
    @State private var b = BodyInfo()
    @State private var birth = ""
    @State private var height = ""
    @State private var weight = ""
    @State private var fat = ""
    @State private var filled = false

    private func num(_ s: String) -> Double? { Double(s.replacingOccurrences(of: ",", with: ".")).flatMap { $0 > 0 ? $0 : nil } }
    private var draft: BodyInfo {
        var x = b; x.birth = num(birth).map { Int($0) }; x.height = num(height); x.weight = num(weight); x.fat = num(fat); return x
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Geschlecht", selection: Binding(get: { b.sex ?? "" }, set: { b.sex = $0.isEmpty ? nil : $0 })) {
                        Text("Männlich").tag("m"); Text("Weiblich").tag("w"); Text("Divers").tag("d")
                    }
                    .pickerStyle(.segmented)
                    field("Geburtsjahr", $birth, "z. B. 1998", "")
                    field("Größe", $height, "180", "cm")
                    field("Gewicht", $weight, "75", "kg")
                    field("Körperfett (optional)", $fat, "–", "%")
                } header: { Text("Körper") } footer: {
                    Text("Diese Angaben brauchen wir, um deinen Kalorienbedarf zu berechnen. Sie bleiben bei dir, Freunde sehen sie nicht.")
                }
                Section("Aktivität im Alltag") {
                    ForEach(BodyInfo.acts, id: \.0) { a in
                        choice(a.2, a.3, b.act == a.0) { b.act = a.0 }
                    }
                }
                Section("Ziel") {
                    ForEach(BodyInfo.goals, id: \.0) { g in
                        choice(g.2, g.3, b.goal == g.0) { b.goal = g.0 }
                    }
                }
                if let c = draft.calc, let t = draft.targets {
                    Section {
                        LabeledContent("Grundumsatz", value: "\(c.bmr) kcal")
                        LabeledContent("Verbrauch im Alltag", value: "\(c.tdee) kcal")
                        LabeledContent("Dein Tagesziel", value: "\(c.goal) kcal").bold()
                        LabeledContent("Eiweiß · Kohlenh. · Fett", value: "\(Int(t["p"])) · \(Int(t["c"])) · \(Int(t["f"])) g")
                        LabeledContent("BMI", value: "\(Gym.fmtKg((c.bmi * 10).rounded() / 10)) · \(c.bmi < 18.5 ? "Untergewicht" : c.bmi < 25 ? "Normalgewicht" : c.bmi < 30 ? "Übergewicht" : "Adipositas")")
                    } header: { Text("Ergebnis") } footer: {
                        Text("Training kommt an Trainingstagen dazu. \(draft.fat != nil ? "Mit Körperfett (Katch-McArdle)" : "Nach Mifflin-St Jeor") – Richtwerte, keine Ernährungsberatung.")
                    }
                } else {
                    Section { Text("Es fehlen noch: \([b.sex == nil ? "Geschlecht" : nil, (draft.birth ?? 0) > 1900 ? nil : "Geburtsjahr", draft.height == nil ? "Größe" : nil, draft.weight == nil ? "Gewicht" : nil].compactMap { $0 }.joined(separator: ", "))").foregroundStyle(.secondary) }
                }
            }
            .navigationTitle("Meine Angaben")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Sichern") { food.saveBody(draft); dismiss() }.bold() }
            }
            .onAppear {
                guard !filled else { return }
                filled = true
                b = food.body
                birth = b.birth.map(String.init) ?? ""; height = b.height.map { Gym.fmtKg($0) } ?? ""
                weight = b.weight.map { Gym.fmtKg($0) } ?? ""; fat = b.fat.map { Gym.fmtKg($0) } ?? ""
            }
            .sensoryFeedback(.selection, trigger: b)
        }
    }

    private func field(_ l: String, _ v: Binding<String>, _ ph: String, _ unit: String) -> some View {
        HStack {
            Text(l)
            Spacer()
            TextField(ph, text: v).keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(maxWidth: 90)
            if !unit.isEmpty { Text(unit).foregroundStyle(.secondary) }
        }
    }

    private func choice(_ t: String, _ sub: String, _ on: Bool, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(t).foregroundStyle(.primary)
                    Text(sub).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if on { Image(systemName: "checkmark").foregroundStyle(.tint).fontWeight(.semibold) }
            }
        }
    }
}
