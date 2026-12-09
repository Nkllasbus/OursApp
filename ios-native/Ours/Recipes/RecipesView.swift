import SwiftUI
import PhotosUI
import UIKit

/// Rezepte: Sammlung mit Fotos, Kategorien, Suche; neue Rezepte selbst, per Link oder per Foto
struct RecipesView: View {
    @Environment(Session.self) private var session
    @State private var store = RecipeStore()
    @State private var query = ""
    @State private var cat: String? = nil
    @State private var newRecipe = false
    @State private var linkImport = false
    @State private var photoImport = false
    @State private var open: Recipe?
    @State private var creating = false
    @AppStorage("recipes.tab") private var tab = "list"
    @State private var base: RecipeBase?
    @State private var haveMode = false
    @State private var editPantry = false
    private let cols = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        Group {
            if !store.loaded {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if store.sid == nil {
                ContentUnavailableView {
                    Label("Noch keine Rezeptsammlung", systemImage: "fork.knife")
                } description: {
                    Text("Leg eine Sammlung an. Rezepte trägst du selbst ein oder lässt sie aus einem Video-Link oder Foto erstellen.")
                } actions: {
                    Button("Sammlung anlegen") { creating = true; Task { try? await store.createSpace(); creating = false } }
                        .buttonStyle(.borderedProminent).buttonBorderShape(.capsule).disabled(creating)
                }
            } else if tab == "week" {
                ScrollView {
                    VStack(spacing: 14) {
                        tabPicker
                        WeekPlanView(recipes: store)
                    }
                    .padding(.bottom, 30)
                }
                .background(Color(.systemGroupedBackground))
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        tabPicker
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                chip("Alle", nil)
                                ForEach(RecipeCat.all) { c in chip("\(c.emoji) \(c.label)", c.id) }
                            }
                            .padding(.horizontal, 16)
                        }
                        filterRow
                        if haveMode { pantryBar }
                        let list = filtered
                        if list.isEmpty {
                            ContentUnavailableView(query.isEmpty ? "Noch keine Rezepte" : "Nichts gefunden", systemImage: "fork.knife",
                                                   description: Text(query.isEmpty ? "Tipp oben auf „+“, um ein Rezept hinzuzufügen." : "Versuch einen anderen Suchbegriff."))
                                .padding(.top, 30)
                        }
                        LazyVGrid(columns: cols, spacing: 14) {
                            ForEach(list) { r in
                                Button { open = r } label: { RecipeCard(store: store, recipe: r, missing: haveMode ? PantryMatch.missing(r, store.pantry) : nil) }
                                    .buttonStyle(PressStyle())
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                    .padding(.bottom, 30)
                }
                .background(Color(.systemGroupedBackground))
                .searchable(text: $query, prompt: "Rezepte oder Zutaten suchen")
                .refreshable { try? await Task.sleep(nanoseconds: 400_000_000) }
            }
        }
        .navigationTitle(tab == "week" ? "Wochenplan" : "Rezepte")
        .sensoryFeedback(.selection, trigger: tab)
        .tint(OursPage.recipes.color)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button("Selbst eintragen", systemImage: "square.and.pencil") { newRecipe = true }
                    Button("Per Link (TikTok, Instagram, YouTube)", systemImage: "link") { linkImport = true }
                    Button("Per Foto", systemImage: "camera") { photoImport = true }
                } label: { Image(systemName: "plus") }
                .disabled(store.sid == nil)
            }
        }
        .task { if let uid = session.uid { await store.start(uid: uid, name: session.name) } }
        // ältere Rezepte nach und nach mit Symbolen und passendem Emoji versehen
        .task(id: store.recipes.count) {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            for r in store.list.filter({ !$0.steps.isEmpty && $0.lookHash != RecipeStore.lookHash($0) }).prefix(12) { store.ensureLook(r) }
        }
        .sheet(item: $open) { r in NavigationStack { RecipeDetailView(store: store, id: r.id) } }
        .sheet(isPresented: $newRecipe) { RecipeEditView(store: store, recipe: nil) }
        .sheet(isPresented: $linkImport) { LinkImportSheet(store: store) { open = $0 } }
        .sheet(isPresented: $photoImport) { PhotoImportSheet(store: store) { open = $0 } }
    }

    private var filtered: [Recipe] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        let list: [Recipe] = store.list.filter { (r: Recipe) -> Bool in
            if let c = cat, r.category != c { return false }
            if let b = base, !b.matches(r) { return false }
            if q.isEmpty { return true }
            if r.title.lowercased().contains(q) { return true }
            return r.ingredients.contains { (i: String) -> Bool in i.lowercased().contains(q) }
        }
        guard haveMode else { return list }
        // mit dem Vorrat: am wenigsten fehlende Zutaten zuerst
        let pantry = store.pantry
        var scored: [(Recipe, Int)] = []
        for r in list { scored.append((r, PantryMatch.missing(r, pantry).count)) }
        scored.sort { (a: (Recipe, Int), b: (Recipe, Int)) -> Bool in a.1 != b.1 ? a.1 < b.1 : a.0.title < b.0.title }
        return scored.map { $0.0 }
    }

    /// zweite Reihe: Grundlage (Nudeln, Reis …) und „Was ich habe“
    private var filterRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Button { withAnimation(.snappy) { if store.pantry.isEmpty && !haveMode { editPantry = true }; haveMode.toggle() } } label: {
                    Label("Was ich habe", systemImage: "basket.fill").font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .foregroundStyle(haveMode ? Color.white : Color(hex: 0x3F9467))
                        .background(haveMode ? AnyShapeStyle(Color(hex: 0x3F9467)) : AnyShapeStyle(Color(hex: 0x3F9467).opacity(0.12)), in: Capsule())
                }
                .buttonStyle(.plain)
                ForEach(RecipeBase.allCases) { b in
                    Button { withAnimation(.snappy) { base = base == b ? nil : b } } label: {
                        Text(b.label).font(.subheadline)
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .foregroundStyle(base == b ? Color.white : Color.primary)
                            .background(base == b ? OursPage.recipes.color.opacity(0.85) : Color(.tertiarySystemFill), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
        }
        .sensoryFeedback(.selection, trigger: base)
        .sensoryFeedback(.selection, trigger: haveMode)
        .sheet(isPresented: $editPantry) { PantrySheet(store: store) }
    }

    private var pantryBar: some View {
        Button { editPantry = true } label: {
            HStack(spacing: 8) {
                Image(systemName: "basket").foregroundStyle(Color(hex: 0x3F9467))
                Text(store.pantry.isEmpty ? "Tippe hier und trag ein, was du zu Hause hast" : store.pantry.joined(separator: ", "))
                    .font(.subheadline).foregroundStyle(store.pantry.isEmpty ? .secondary : .primary).lineLimit(2).multilineTextAlignment(.leading)
                Spacer()
                Text("Bearbeiten").font(.subheadline.weight(.semibold)).foregroundStyle(OursPage.recipes.color)
            }
            .padding(12)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
    }

    private var tabPicker: some View {
        Picker("Ansicht", selection: $tab) {
            Text("Rezepte").tag("list")
            Text("Wochenplan").tag("week")
        }
        .pickerStyle(.segmented)
        .padding(.horizontal, 16)
    }

    private func chip(_ title: String, _ id: String?) -> some View {
        Button { withAnimation(.snappy) { cat = id } } label: {
            Text(title).font(.subheadline.weight(.semibold))
                .padding(.horizontal, 14).padding(.vertical, 8)
                .foregroundStyle(cat == id ? Color.white : Color.primary)
                .background(cat == id ? OursPage.recipes.color : Color(.secondarySystemGroupedBackground), in: Capsule())
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: cat)
    }
}

struct RecipeCard: View {
    let store: RecipeStore
    let recipe: Recipe
    var missing: [String]? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack {
                Color(hex: 0xF5E9DA)
                if let img = store.image(recipe.cover) {
                    Image(uiImage: img).resizable().scaledToFill()
                } else {
                    Text(DishEmoji.of(recipe)).font(.system(size: 52))
                }
            }
            .frame(height: 130)
            .clipped()
            VStack(alignment: .leading, spacing: 3) {
                Text(recipe.title).font(.subheadline.weight(.semibold)).lineLimit(2).multilineTextAlignment(.leading).foregroundStyle(.primary)
                HStack(spacing: 4) {
                    if let c = RecipeCat.of(recipe.category) { Text(c.one).font(.caption).foregroundStyle(.secondary) }
                    Spacer(minLength: 0)
                    if let s = recipe.stars { Text(String(repeating: "★", count: s)).font(.caption2).foregroundStyle(.orange) }
                }
                if let missing {
                    if missing.isEmpty {
                        Label("Alles da", systemImage: "checkmark.circle.fill").font(.caption2.weight(.semibold)).foregroundStyle(Color(hex: 0x3F9467))
                    } else {
                        Text("Fehlt: " + missing.prefix(3).joined(separator: ", ") + (missing.count > 3 ? " +\(missing.count - 3)" : ""))
                            .font(.caption2).foregroundStyle(missing.count <= 2 ? Color(hex: 0xC98B4E) : .secondary).lineLimit(2)
                    }
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, minHeight: 64, alignment: .topLeading)
        }
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

// MARK: - Rezept ansehen

struct RecipeDetailView: View {
    let store: RecipeStore
    let id: String
    @Environment(\.dismiss) private var dismiss
    @State private var servings: Int?
    @State private var edit = false
    @State private var confirmDelete = false
    @State private var doneSteps: Set<Int> = []

    var body: some View {
        if let r = store.recipes[id] {
            detail(r)
        } else {
            ContentUnavailableView("Rezept nicht gefunden", systemImage: "fork.knife")
        }
    }

    private func detail(_ r: Recipe) -> some View {
        let shown = servings ?? r.servings
        return List {
            headerSection(r)
            ingredientSection(r, shown: shown)
            nutritionSection(r, shown: shown)
            stepSection(r)
            deleteSection
        }
            .navigationTitle(r.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fertig") { dismiss() } }
                ToolbarItem(placement: .primaryAction) { Button("Bearbeiten") { edit = true } }
            }
            .sheet(isPresented: $edit) { RecipeEditView(store: store, recipe: r) }
            .confirmationDialog("Rezept löschen?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Löschen", role: .destructive) { store.delete(r); dismiss() }
            }
            .sensoryFeedback(.selection, trigger: servings)
            .tint(OursPage.recipes.color)
            .task(id: r.ingredients) { if r.nutMissing > 0 { store.estimate(id) } }
            .task(id: r.steps) { store.ensureLook(r) }
            .sensoryFeedback(.selection, trigger: doneSteps)
    }

    @ViewBuilder private func headerSection(_ r: Recipe) -> some View {
                Section {
                    ZStack {
                        Color(hex: 0xF5E9DA)
                        if let img = store.image(r.cover) { Image(uiImage: img).resizable().scaledToFill() }
                        else { Text(DishEmoji.of(r)).font(.system(size: 90)) }
                    }
                    .frame(height: 230)
                    .clipped()
                    .listRowInsets(EdgeInsets())
                    VStack(alignment: .leading, spacing: 8) {
                        Text(r.title).font(.title2.bold())
                        HStack {
                            if let c = RecipeCat.of(r.category) { Text("\(c.emoji) \(c.one)").foregroundStyle(.secondary) }
                            Spacer()
                            HStack(spacing: 2) {
                                ForEach(1...5, id: \.self) { i in
                                    Button { store.setStars(r, r.stars == i ? nil : i) } label: {
                                        Image(systemName: (r.stars ?? 0) >= i ? "star.fill" : "star").foregroundStyle(.orange)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        if let s = r.source, let url = URL(string: s) {
                            Link(destination: url) { Label("Video ansehen", systemImage: "play.rectangle") }.font(.subheadline)
                        }
                    }
                    .padding(.vertical, 4)
                }
    }

    @ViewBuilder private func ingredientSection(_ r: Recipe, shown: Int) -> some View {
        let f = Double(shown) / Double(max(1, r.servings))
                Section {
                    HStack {
                        Text("Portionen")
                        Spacer()
                        Button { servings = max(1, shown - 1) } label: { Image(systemName: "minus.circle.fill") }.buttonStyle(.plain)
                        Text("\(shown)").font(.headline.monospacedDigit()).frame(minWidth: 28)
                        Button { servings = min(50, shown + 1) } label: { Image(systemName: "plus.circle.fill") }.buttonStyle(.plain)
                    }
                    .foregroundStyle(OursPage.recipes.color)
                    ForEach(Array(r.ingredients.enumerated()), id: \.offset) { _, ing in
                        let key = RecipeStore.ingKey(ing), have = r.have.contains(key)
                        Button { store.toggleHave(r, key: key) } label: {
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: have ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(have ? OursPage.recipes.color : Color.secondary)
                                Text(RecipeStore.scale(ing, f)).foregroundStyle(have ? Color.secondary : Color.primary).strikethrough(have)
                                Spacer(minLength: 0)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    if r.ingredients.isEmpty { Text("Noch keine Zutaten.").foregroundStyle(.secondary) }
                } header: {
                    HStack {
                        Text("Zutaten")
                        Spacer()
                        if !r.have.isEmpty { Button("Haken zurücksetzen") { store.resetHave(r) }.font(.caption).textCase(nil) }
                    }
                } footer: {
                    if servings != nil && servings != r.servings { Text("Mengen für \(shown) statt \(r.servings) Portionen umgerechnet.") }
                }
    }

    @ViewBuilder private func nutritionSection(_ r: Recipe, shown: Int) -> some View {
                if let n = r.nut, n["kcal"] > 0 {
                    Section {
                        HStack(alignment: .firstTextBaseline) {
                            Text("\(Int((n["kcal"] * Double(shown)).rounded()))").font(.title.weight(.bold).monospacedDigit())
                            Text("kcal für \(shown) \(shown == 1 ? "Portion" : "Portionen")").foregroundStyle(.secondary)
                        }
                        HStack {
                            macro("Eiweiß", n["p"]); macro("Kohlenh.", n["c"]); macro("Fett", n["f"]); macro("Ballastst.", n["bs"])
                        }
                    } header: { Text("Nährwerte") } footer: {
                        Text("Pro Portion \(Int(n["kcal"])) kcal.\(r.nutMissing > 0 ? " \(r.nutMissing) \(r.nutMissing == 1 ? "Zutat wird" : "Zutaten werden") noch geschätzt." : "") Geschätzt – Richtwerte.")
                    }
                } else if r.nutMissing > 0 {
                    Section("Nährwerte") { HStack { ProgressView(); Text("Nährwerte werden geschätzt …").foregroundStyle(.secondary) } }
                }
    }

    @ViewBuilder private func stepSection(_ r: Recipe) -> some View {
                Section {
                    ForEach(Array(r.steps.enumerated()), id: \.offset) { i, step in
                        Button {
                            if doneSteps.contains(i) { doneSteps.remove(i) } else { doneSteps.insert(i) }
                        } label: {
                            StepCard(index: i, text: step, icon: store.icon(r, step: i), done: doneSteps.contains(i))
                        }
                        .buttonStyle(.plain)
                    }
                    if r.steps.isEmpty { Text("Noch keine Schritte.").foregroundStyle(.secondary) }
                } header: {
                    HStack {
                        Text("Zubereitung")
                        Spacer()
                        if !doneSteps.isEmpty { Button("Zurücksetzen") { doneSteps = [] }.font(.caption).textCase(nil) }
                    }
                } footer: {
                    if !r.steps.isEmpty { Text("Tippe einen Schritt an, wenn er erledigt ist.") }
                }
    }

    @ViewBuilder private var deleteSection: some View {
                Section {
                    Button("Rezept löschen", role: .destructive) { confirmDelete = true }.frame(maxWidth: .infinity)
                }
    }

    private func macro(_ l: String, _ v: Double) -> some View {
        VStack(spacing: 2) {
            Text("\(Gym.fmtKg(v.rounded())) g").font(.headline.monospacedDigit())
            Text(l).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Rezept anlegen / bearbeiten

struct RecipeEditView: View {
    let store: RecipeStore
    let recipe: Recipe?
    @Environment(\.dismiss) private var dismiss
    @State private var filled = false
    @State private var title = ""
    @State private var cat: String? = nil
    @State private var servings = 2
    @State private var ingredients = ""
    @State private var steps = ""
    @State private var source = ""
    @State private var photoItem: PhotosPickerItem?
    @State private var newImage: UIImage?
    @State private var busy = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Spacer()
                        PhotosPicker(selection: $photoItem, matching: .images) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 16).fill(Color(hex: 0xF5E9DA))
                                if let img = newImage ?? store.image(recipe?.cover) {
                                    Image(uiImage: img).resizable().scaledToFill().clipShape(RoundedRectangle(cornerRadius: 16))
                                } else {
                                    VStack(spacing: 6) { Image(systemName: "camera.fill").font(.title2); Text("Titelbild").font(.caption) }
                                        .foregroundStyle(OursPage.recipes.color)
                                }
                            }
                            .frame(width: 200, height: 140)
                            .clipped()
                        }
                        Spacer()
                    }
                    .listRowBackground(Color.clear)
                }
                Section("Name") { TextField("z. B. Lasagne", text: $title) }
                Section("Kategorie") {
                    Picker("Kategorie", selection: $cat) {
                        Text("Keine").tag(String?.none)
                        ForEach(RecipeCat.all) { c in Text("\(c.emoji) \(c.one)").tag(String?.some(c.id)) }
                    }
                    Stepper("Portionen: \(servings)", value: $servings, in: 1...50)
                }
                Section {
                    TextField("200 g Nudeln\n1 Zwiebel\n…", text: $ingredients, axis: .vertical).lineLimit(5...20)
                } header: { Text("Zutaten") } footer: { Text("Eine Zutat pro Zeile, Menge zuerst.") }
                Section {
                    TextField("Wasser aufkochen\nNudeln garen\n…", text: $steps, axis: .vertical).lineLimit(5...20)
                } header: { Text("Zubereitung") } footer: { Text("Ein Schritt pro Zeile.") }
                Section("Quelle (optional)") {
                    TextField("Link zum Video oder zur Seite", text: $source).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                }
            }
            .navigationTitle(recipe == nil ? "Neues Rezept" : "Rezept bearbeiten")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(recipe == nil ? "Hinzufügen" : "Fertig") { save() }.bold()
                        .disabled(busy || title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onChange(of: photoItem) {
                Task {
                    if let d = try? await photoItem?.loadTransferable(type: Data.self), let img = UIImage(data: d) { newImage = img }
                }
            }
            .onAppear {
                guard !filled else { return }
                filled = true
                if let r = recipe {
                    title = r.title; cat = r.category; servings = r.servings
                    ingredients = r.ingredients.joined(separator: "\n"); steps = r.steps.joined(separator: "\n"); source = r.source ?? ""
                }
            }
        }
        .tint(OursPage.recipes.color)
    }

    private func save() {
        busy = true
        Task {
            var cover = recipe?.cover
            if let img = newImage { cover = await store.upload(img) ?? cover }
            let lines: (String) -> [String] = { $0.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } }
            let r = Recipe(id: recipe?.id ?? RecipeStore.newID(), title: title.trimmingCharacters(in: .whitespaces), cover: cover, category: cat,
                           servings: servings, ingredients: lines(ingredients), steps: lines(steps),
                           source: source.trimmingCharacters(in: .whitespaces).isEmpty ? nil : source.trimmingCharacters(in: .whitespaces),
                           stars: recipe?.stars, have: recipe?.have ?? [], createdAt: recipe?.createdAt ?? DB.nowMs)
            store.save(r, isNew: recipe == nil)
            dismiss()
        }
    }
}

// MARK: - Import

struct LinkImportSheet: View {
    let store: RecipeStore
    let done: (Recipe) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var url = ""
    @State private var busy = false
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("https://…", text: $url).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    if let s = UIPasteboard.general.string, s.hasPrefix("http"), url.isEmpty {
                        Button("Aus der Zwischenablage einfügen") { url = s }
                    }
                } header: { Text("Link zum Video") } footer: {
                    Text(busy ? "Claude schreibt das Rezept, das dauert ein paar Sekunden …" : "TikTok, Instagram oder YouTube. Claude liest Beschreibung und Untertitel und schreibt daraus das Rezept.")
                }
                if let errorText { Section { Text(errorText).foregroundStyle(.red) } }
            }
            .navigationTitle("Rezept per Link")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if busy { ProgressView() } else {
                        Button("Erstellen") { run() }.bold().disabled(!url.hasPrefix("http"))
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }

    private func run() {
        busy = true; errorText = nil
        Task {
            do { let r = try await store.importLink(url.trimmingCharacters(in: .whitespaces)); dismiss(); done(r) }
            catch { errorText = error.localizedDescription }
            busy = false
        }
    }
}

struct PhotoImportSheet: View {
    let store: RecipeStore
    let done: (Recipe) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var items: [PhotosPickerItem] = []
    @State private var images: [UIImage] = []
    @State private var busy = false
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    PhotosPicker(selection: $items, maxSelectionCount: 4, matching: .images) {
                        Label(images.isEmpty ? "Fotos auswählen" : "Andere Fotos wählen", systemImage: "photo.on.rectangle")
                    }
                    if !images.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack { ForEach(images.indices, id: \.self) { i in Image(uiImage: images[i]).resizable().scaledToFill().frame(width: 80, height: 80).clipShape(RoundedRectangle(cornerRadius: 10)) } }
                        }
                    }
                } footer: {
                    Text(busy ? "Claude schreibt das Rezept ab, das dauert ein paar Sekunden …" : "Bis zu 4 Fotos, z. B. aus einem Kochbuch oder ein Screenshot. Ist ein Foto vom fertigen Gericht dabei, wird es das Titelbild.")
                }
                if let errorText { Section { Text(errorText).foregroundStyle(.red) } }
            }
            .navigationTitle("Rezept per Foto")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if busy { ProgressView() } else { Button("Erstellen") { run() }.bold().disabled(images.isEmpty) }
                }
            }
            .onChange(of: items) {
                Task {
                    var out: [UIImage] = []
                    for it in items { if let d = try? await it.loadTransferable(type: Data.self), let img = UIImage(data: d) { out.append(img) } }
                    images = out
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func run() {
        busy = true; errorText = nil
        Task {
            do { let r = try await store.importPhotos(images); dismiss(); done(r) }
            catch { errorText = error.localizedDescription }
            busy = false
        }
    }
}
