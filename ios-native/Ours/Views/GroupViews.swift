import SwiftUI
import UIKit

/// Liste aller Gruppen (Du → Gruppen)
struct GroupsView: View {
    @Environment(GroupStore.self) private var store
    @State private var showNew = false
    @State private var showJoin = false
    @State private var showImport = false
    @State private var candidates: [ImportCandidate] = []

    var body: some View {
        List {
            if store.groups.isEmpty && !candidates.isEmpty {
                Section {
                    Button { showImport = true } label: {
                        HStack(spacing: 14) {
                            Image(systemName: "arrow.down.doc.fill")
                                .font(.title2).foregroundStyle(Color.accentColor)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Bisherige Bereiche übernehmen").font(.headline).foregroundStyle(.primary)
                                Text("Deine gemeinsamen Bereiche von der Webseite werden zu deiner ersten Gruppe.")
                                    .font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 6)
                    }
                }
            }
            if store.groups.isEmpty {
                Section {
                    VStack(spacing: 10) {
                        Image(systemName: "person.3.fill").font(.system(size: 40)).foregroundStyle(.secondary)
                        Text("Noch keine Gruppe").font(.headline)
                        Text("Leg eine Gruppe für deinen Partner, deine Familie oder deine WG an. Darin teilt ihr Kalender, Einkaufslisten, Haushalt und mehr.")
                            .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        HStack {
                            Button("Neue Gruppe") { showNew = true }.buttonStyle(.borderedProminent)
                            Button("Mit Code beitreten") { showJoin = true }.buttonStyle(.bordered)
                        }
                        .buttonBorderShape(.capsule)
                        .padding(.top, 4)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                }
            } else {
                Section {
                    ForEach(store.groups) { g in
                        NavigationLink(value: MeRoute.group(g.id)) { GroupRow(group: g) }
                    }
                } footer: {
                    Text("Du kannst in mehreren Gruppen sein, z. B. mit deinem Partner und mit deiner Familie.")
                }
            }
        }
        .navigationTitle("Gruppen")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button("Neue Gruppe", systemImage: "plus") { showNew = true }
                    Button("Mit Code beitreten", systemImage: "ticket") { showJoin = true }
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .sheet(isPresented: $showNew) { GroupEditSheet(group: nil) }
        .sheet(isPresented: $showJoin) { JoinGroupSheet(initialCode: "") }
        .sheet(isPresented: $showImport, onDismiss: reload) { ImportSheet(candidates: candidates) }
        .task(id: store.groups.count) { reload() }
    }

    private func reload() {
        Task { candidates = await store.detectImport() }
    }
}

struct GroupBadge: View {
    let group: OursGroup
    var size: CGFloat = 40

    var body: some View {
        Image(systemName: group.kind.symbol)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(group.color.gradient, in: RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
    }
}

struct GroupRow: View {
    let group: OursGroup

    var body: some View {
        HStack(spacing: 12) {
            GroupBadge(group: group)
            VStack(alignment: .leading, spacing: 2) {
                Text(group.name).font(.body.weight(.semibold))
                Text(group.summary).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}

/// Eine Gruppe: Mitglieder, Rollen, Bereiche
struct GroupDetailView: View {
    let gid: String
    @Environment(GroupStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var showInvite = false
    @State private var showEdit = false
    @State private var confirmLeave = false
    @State private var removing: GroupMember?
    @State private var errorText: String?
    @State private var editMember: GroupMember?
    @State private var editKid: KidProfile?
    @State private var newKid = false

    var body: some View {
        if let g = store.group(gid) {
            let adult = g.canManage(store.uid)
            List {
                Section {
                    VStack(spacing: 8) {
                        GroupBadge(group: g, size: 76)
                        Text(g.name).font(.title2.bold())
                        Text(g.summary).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .listRowBackground(Color.clear)
                }

                Section {
                    ForEach(g.sortedMembers) { m in
                        Button { if adult || m.id == store.uid { editMember = m } } label: {
                            MemberRow(member: m, group: g, isMe: m.id == store.uid)
                        }
                        .buttonStyle(.plain)
                            .swipeActions(edge: .trailing) {
                                if adult && m.id != store.uid {
                                    Button("Entfernen", role: .destructive) { removing = m }
                                }
                            }
                            .contextMenu {
                                if adult && m.id != store.uid {
                                    if g.isFamily {
                                        ForEach(GroupRole.allCases.filter { $0 != m.role }) { r in
                                            Button("Zu \(r == .parent ? "Elternteil" : r == .adult ? "Erwachsenem" : "Kind") machen", systemImage: r.symbol) { store.setRole(r, for: m, in: g) }
                                        }
                                    }
                                    Button("Aus Gruppe entfernen", systemImage: "person.fill.xmark", role: .destructive) { removing = m }
                                }
                            }
                    }
                    if g.isFamily {
                        let linked = Set(g.members.compactMap(\.kid))
                        ForEach(g.kids.filter { !linked.contains($0.id) }) { k in
                            Button { if adult { editKid = k } } label: { KidRow(kid: k) }
                                .buttonStyle(.plain)
                                .swipeActions(edge: .trailing) {
                                    if adult { Button("Löschen", role: .destructive) { store.removeKid(k, from: g) } }
                                }
                        }
                    }
                    if adult {
                        Button { showInvite = true } label: {
                            Label(g.isFamily ? "Jemanden einladen" : "Mitglied einladen", systemImage: "person.badge.plus")
                        }
                        if g.isFamily {
                            Button { newKid = true } label: { Label("Kind ohne eigenes Handy hinzufügen", systemImage: "figure.child") }
                        }
                    }
                } header: {
                    Text(g.isFamily ? "Familie" : "Mitglieder")
                } footer: {
                    if g.isFamily {
                        Text(adult ? "Tippe auf eine Person für Farbe und Geburtsjahr, halte gedrückt für die Rolle. Kinder sehen keine Familienfinanzen; unter 12 Jahren können sie nur ansehen. Ein Kind ohne Handy bekommt später per Code ein eigenes Konto – alles bleibt erhalten." : "Die Familie verwalten können nur Eltern.")
                    } else {
                        Text("In \(g.kind == .couple ? "eurem Paar" : g.kind == .flat ? "eurer WG" : "eurer Freundesgruppe") sind alle gleichberechtigt.")
                    }
                }

                GroupSharingSection(group: g)
                SharedBudgetsSection(group: g)

                Section {
                    if adult {
                        Button("Gruppe bearbeiten") { showEdit = true }
                    }
                    Button("Gruppe verlassen", role: .destructive) { confirmLeave = true }
                }
            }
            .navigationTitle(g.name)
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showInvite) { InviteSheet(group: g) }
            .sheet(isPresented: $showEdit) { GroupEditSheet(group: g) }
            .sheet(item: $editMember) { m in PersonSheet(group: g, member: m, kid: nil) }
            .sheet(item: $editKid) { k in PersonSheet(group: g, member: nil, kid: k) }
            .sheet(isPresented: $newKid) { PersonSheet(group: g, member: nil, kid: nil) }
            .confirmationDialog("„\(g.name)“ verlassen?", isPresented: $confirmLeave, titleVisibility: .visible) {
                Button("Verlassen", role: .destructive) {
                    Task {
                        do { try await store.leave(g); dismiss() } catch { errorText = error.localizedDescription }
                    }
                }
            } message: {
                Text("Du siehst die gemeinsamen Termine, Listen und Bereiche dieser Gruppe dann nicht mehr.")
            }
            .confirmationDialog("\(removing?.name ?? "") entfernen?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible) {
                Button("Entfernen", role: .destructive) {
                    if let m = removing { store.remove(m, from: g) }
                    removing = nil
                }
            }
            .alert("Hinweis", isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
                Button("OK") {}
            } message: {
                Text(errorText ?? "")
            }
        } else {
            ContentUnavailableView("Gruppe nicht gefunden", systemImage: "person.3",
                                   description: Text("Vielleicht wurdest du entfernt oder die Gruppe wurde gelöscht."))
        }
    }

    private func spaceTitle(_ s: GroupSpace, in g: OursGroup) -> String {
        let base = SpaceType.label[s.type] ?? s.type
        if let o = s.owner, let m = g.members.first(where: { $0.id == o }) { return "\(base) von \(m.name)" }
        return base
    }
}

struct MemberRow: View {
    let member: GroupMember
    let group: OursGroup
    let isMe: Bool

    var body: some View {
        let p = group.person(member.id)
        HStack(spacing: 12) {
            PersonDot(name: member.name, color: group.isFamily ? (p?.color ?? .gray) : nil, size: 38)
            VStack(alignment: .leading, spacing: 1) {
                Text(member.name + (isMe ? " (du)" : "")).foregroundStyle(.primary)
                if group.isFamily, let a = p?.age { Text("\(a) Jahre").font(.caption).foregroundStyle(.secondary) }
            }
            Spacer()
            if group.isFamily {
                let c: Color = member.role == .parent ? .accentColor : member.role == .adult ? .teal : .orange
                Text(member.role.label(group.kind))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(c)
                    .padding(.horizontal, 9).padding(.vertical, 4)
                    .background(c.opacity(0.12), in: Capsule())
            }
        }
        .contentShape(Rectangle())
    }
}

struct KidRow: View {
    let kid: KidProfile
    var body: some View {
        HStack(spacing: 12) {
            PersonDot(name: kid.name, color: Color(hexString: kid.color ?? OursGroup.personColor(kid.id)), size: 38)
            VStack(alignment: .leading, spacing: 1) {
                Text(kid.name).foregroundStyle(.primary)
                Text((kid.birth.map { "\(Calendar.current.component(.year, from: Date()) - $0) Jahre · " } ?? "") + "ohne eigenes Handy").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text("Kind").font(.caption.weight(.semibold)).foregroundStyle(.orange)
                .padding(.horizontal, 9).padding(.vertical, 4).background(Color.orange.opacity(0.12), in: Capsule())
        }
        .contentShape(Rectangle())
    }
}

/// runder Kreis mit Initialen in der Farbe der Person
struct PersonDot: View {
    let name: String
    let color: Color?
    var size: CGFloat = 30
    var body: some View {
        if let color {
            Text(String(name.split(separator: " ").prefix(2).compactMap(\.first)).uppercased())
                .font(.system(size: size * 0.4, weight: .semibold)).foregroundStyle(.white)
                .frame(width: size, height: size).background(color.gradient, in: Circle())
        } else {
            Avatar(name: name, size: size)
        }
    }
}

/// Person bearbeiten: Farbe, Geburtsjahr; Kinderprofil anlegen und per Code mit einem Konto verbinden
struct PersonSheet: View {
    let group: OursGroup
    let member: GroupMember?
    let kid: KidProfile?
    @Environment(GroupStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var color = OursGroup.palette[0]
    @State private var birth = ""
    @State private var filled = false
    @State private var code: String?
    @State private var busy = false

    private var isNew: Bool { member == nil && kid == nil }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack { Spacer(); PersonDot(name: name.isEmpty ? "?" : name, color: Color(hexString: color), size: 76); Spacer() }
                        .listRowBackground(Color.clear)
                }
                Section {
                    if member == nil { TextField("Name", text: $name) } else { LabeledContent("Name", value: name) }
                    HStack {
                        Text("Geburtsjahr")
                        Spacer()
                        TextField("z. B. 2016", text: $birth).keyboardType(.numberPad).multilineTextAlignment(.trailing).frame(maxWidth: 100)
                    }
                } footer: {
                    Text("Das Geburtsjahr brauchen wir für Kinder: unter 12 Jahren können sie in Ours nur ansehen, nichts anlegen.")
                }
                Section("Farbe im Kalender") {
                    HStack(spacing: 12) {
                        ForEach(OursGroup.palette, id: \.self) { hex in
                            Circle().fill(Color(hexString: hex)).frame(width: 30, height: 30)
                                .overlay(Circle().stroke(Color.primary.opacity(color == hex ? 0.55 : 0), lineWidth: 3).padding(-4))
                                .onTapGesture { color = hex }
                        }
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                if let kid {
                    Section {
                        if let code {
                            VStack(spacing: 8) {
                                Text(code).font(.system(size: 30, weight: .bold, design: .monospaced)).tracking(3).textSelection(.enabled)
                                ShareLink(item: "Dein Ours-Konto für „\(group.name)“: Öffne Ours, melde dich an und gib unter „Du → Gruppen → Mit Code beitreten“ diesen Code ein: \(code)\n\nOder tippe hier: ours://join/\(code)") {
                                    Label("Teilen", systemImage: "square.and.arrow.up")
                                }
                                .buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
                            }
                            .frame(maxWidth: .infinity).padding(.vertical, 6)
                        } else {
                            Button {
                                busy = true
                                Task { code = try? await store.createInvite(for: group, role: .child, kid: kid.id); busy = false }
                            } label: { Label("\(kid.name) bekommt ein eigenes Handy", systemImage: "iphone.gen3") }
                            .disabled(busy)
                        }
                    } footer: {
                        Text("Mit dem Code meldet sich \(kid.name) mit einem eigenen Konto an. Termine, Aufgaben und Taschengeld bleiben erhalten.")
                    }
                }
            }
            .navigationTitle(isNew ? "Kind hinzufügen" : name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isNew ? "Hinzufügen" : "Sichern") { save() }.bold()
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .sensoryFeedback(.selection, trigger: color)
            .onAppear {
                guard !filled else { return }
                filled = true
                if let m = member {
                    let p = group.person(m.id)
                    name = m.name; color = p?.colorHex ?? OursGroup.personColor(m.id); birth = p?.birth.map(String.init) ?? ""
                } else if let k = kid {
                    name = k.name; color = k.color ?? OursGroup.personColor(k.id); birth = k.birth.map(String.init) ?? ""
                } else {
                    let used = Set(group.persons.map(\.colorHex))
                    color = OursGroup.palette.first { !used.contains($0) } ?? OursGroup.palette[group.persons.count % OursGroup.palette.count]
                }
            }
        }
        .presentationDetents([.large])
    }

    private func save() {
        let b = Int(birth).flatMap { $0 > 1900 && $0 <= Calendar.current.component(.year, from: Date()) ? $0 : nil }
        let n = name.trimmingCharacters(in: .whitespaces)
        if let m = member { store.setMember(m, in: group, color: color, birth: b) }
        else if let k = kid { store.updateKid(k, in: group, name: n, color: color, birth: b) }
        else { store.addKid(to: group, name: n, color: color, birth: b) }
        dismiss()
    }
}

/// Neue Gruppe anlegen oder bestehende bearbeiten
struct GroupEditSheet: View {
    let group: OursGroup?
    @Environment(GroupStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var kind: GroupKind = .family
    @State private var color = OursGroup.palette[0]
    @State private var busy = false
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Spacer()
                        GroupBadge(group: OursGroup(id: "", name: name, kind: kind, colorHex: color, members: [], spaces: []), size: 76)
                        Spacer()
                    }
                    .listRowBackground(Color.clear)
                }
                Section("Art") {
                    Picker("Art", selection: $kind) {
                        ForEach(GroupKind.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: kind) {
                        if group == nil && (name.isEmpty || GroupKind.allCases.map(\.suggestedName).contains(name)) { name = kind.suggestedName }
                    }
                }
                Section("Name") {
                    TextField("z. B. Familie Müller", text: $name)
                }
                Section("Farbe") {
                    HStack(spacing: 12) {
                        ForEach(OursGroup.palette, id: \.self) { hex in
                            Circle()
                                .fill(Color(hexString: hex))
                                .frame(width: 30, height: 30)
                                .overlay(Circle().stroke(Color.primary.opacity(color == hex ? 0.55 : 0), lineWidth: 3).padding(-4))
                                .onTapGesture { color = hex }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                }
                if let errorText {
                    Section { Text(errorText).foregroundStyle(.red) }
                }
            }
            .navigationTitle(group == nil ? "Neue Gruppe" : "Gruppe bearbeiten")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(group == nil ? "Erstellen" : "Sichern") { save() }
                        .disabled(busy || name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .sensoryFeedback(.selection, trigger: color)
            .onAppear {
                if let g = group { name = g.name; kind = g.kind; color = g.colorHex }
                else { name = kind.suggestedName; color = OursGroup.palette[store.groups.count % OursGroup.palette.count] }
            }
        }
    }

    private func save() {
        let n = name.trimmingCharacters(in: .whitespaces)
        if let g = group { store.update(g, name: n, kind: kind, color: color); dismiss(); return }
        busy = true
        Task {
            do { try await store.create(name: n, kind: kind, color: color); dismiss() }
            catch { errorText = "Das hat nicht geklappt. Prüf die Internetverbindung."; busy = false }
        }
    }
}

/// Einladungscode erstellen und teilen
struct InviteSheet: View {
    let group: OursGroup
    @Environment(GroupStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var role: GroupRole = .parent
    @State private var code: String?
    @State private var busy = false
    @State private var errorText: String?
    @State private var copied = false

    private var shareText: String {
        guard let code else { return "" }
        return "Komm in meine Gruppe „\(group.name)“ bei Ours! Öffne in der App „Du → Gruppen → Mit Code beitreten“ und gib diesen Code ein: \(code)\n\nOder tippe hier: ours://join/\(code)"
    }

    var body: some View {
        NavigationStack {
            Form {
                if group.isFamily {
                    Section {
                        Picker("Rolle", selection: $role) {
                            ForEach(GroupRole.allCases) { Text($0.label(.family)).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .onChange(of: role) { code = nil }
                    } header: {
                        Text("Als was einladen?")
                    } footer: {
                        Text(role == .parent ? "Eltern sehen und verwalten alles in der Familie, auch Finanzen und Taschengeld."
                             : role == .adult ? "Erwachsene (z. B. Oma, große Geschwister) sehen Kalender, Listen und Aufgaben. Familienfinanzen nur, wenn ihr sie freigebt."
                             : "Kinder sehen Kalender, Einkaufslisten und Aufgaben, aber keine Familienfinanzen. Hat dein Kind schon ein Profil ohne Handy, tippe lieber dort auf „bekommt ein eigenes Handy“.")
                    }
                } else {
                    Section {
                        Text("Wer mit dem Code beitritt, ist gleichberechtigtes Mitglied von „\(group.name)“.").foregroundStyle(.secondary)
                    }
                }

                if let code {
                    Section {
                        VStack(spacing: 12) {
                            Text(code)
                                .font(.system(size: 34, weight: .bold, design: .monospaced))
                                .tracking(4)
                                .textSelection(.enabled)
                            Text("7 Tage gültig").font(.footnote).foregroundStyle(.secondary)
                            HStack {
                                ShareLink(item: shareText) {
                                    Label("Teilen", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.borderedProminent)
                                Button {
                                    UIPasteboard.general.string = code
                                    copied = true
                                } label: {
                                    Label(copied ? "Kopiert" : "Kopieren", systemImage: copied ? "checkmark" : "doc.on.doc").frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.bordered)
                            }
                            .buttonBorderShape(.capsule)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                    }
                } else {
                    Section {
                        Button {
                            make()
                        } label: {
                            HStack { Spacer(); if busy { ProgressView() } else { Text("Einladungscode erstellen").bold() }; Spacer() }
                        }
                        .disabled(busy)
                    }
                }
                if let errorText { Section { Text(errorText).foregroundStyle(.red) } }
            }
            .navigationTitle("Einladen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
            .sensoryFeedback(.success, trigger: code)
        }
        .presentationDetents([.medium, .large])
    }

    private func make() {
        busy = true; errorText = nil
        Task {
            do { code = try await store.createInvite(for: group, role: group.isFamily ? role : .adult) }
            catch { errorText = error.localizedDescription }
            busy = false
        }
    }
}

/// Mit Code beitreten (auch über den Link ours://join/CODE)
struct JoinGroupSheet: View {
    let initialCode: String
    @Environment(GroupStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var code = ""
    @State private var busy = false
    @State private var errorText: String?
    @State private var joined: String?

    var body: some View {
        NavigationStack {
            Form {
                if let joined {
                    Section {
                        VStack(spacing: 10) {
                            Image(systemName: "checkmark.circle.fill").font(.system(size: 52)).foregroundStyle(.green)
                            Text("Willkommen in „\(joined)“!").font(.headline)
                            Text("Die gemeinsamen Bereiche erscheinen gleich in der App.").font(.subheadline).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                    }
                } else {
                    Section {
                        TextField("Code, z. B. K7M2QX9A", text: $code)
                            .font(.system(.title3, design: .monospaced))
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                            .onSubmit(join)
                    } footer: {
                        Text("Den Code bekommst du von jemandem aus der Gruppe.")
                    }
                    if let errorText { Section { Text(errorText).foregroundStyle(.red) } }
                }
            }
            .navigationTitle("Gruppe beitreten")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if joined == nil {
                    ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Beitreten", action: join).disabled(busy || code.count < 6)
                    }
                } else {
                    ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } }
                }
            }
            .sensoryFeedback(.success, trigger: joined)
            .onAppear { if code.isEmpty { code = initialCode } }
        }
        .presentationDetents([.medium])
    }

    private func join() {
        busy = true; errorText = nil
        Task {
            do { joined = try await store.join(code: code) }
            catch let e as GroupError { errorText = e.errorDescription }
            catch { errorText = "Beitreten hat nicht geklappt. Prüf die Internetverbindung." }
            busy = false
        }
    }
}

/// Bisherige gemeinsame Bereiche der Webseite als erste Gruppe übernehmen
struct ImportSheet: View {
    let candidates: [ImportCandidate]
    @Environment(GroupStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var picked: Set<String> = []
    @State private var name = GroupKind.couple.suggestedName
    @State private var kind: GroupKind = .couple
    @State private var busy = false
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(candidates) { c in
                        Toggle(isOn: Binding(get: { picked.contains(c.sid) }, set: { on in if on { picked.insert(c.sid) } else { picked.remove(c.sid) } })) {
                            VStack(alignment: .leading, spacing: 2) {
                                Label(SpaceType.label[c.type] ?? c.type, systemImage: SpaceType.symbol[c.type] ?? "square")
                                Text(c.people.values.sorted().joined(separator: ", "))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                } header: {
                    Text("Diese Bereiche übernehmen")
                } footer: {
                    Text("Alle Personen, mit denen du diese Bereiche schon teilst, kommen in die Gruppe. Eure Daten bleiben, wie sie sind.")
                }
                Section("Gruppe") {
                    Picker("Art", selection: $kind) {
                        ForEach(GroupKind.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: kind) { name = kind.suggestedName }
                    TextField("Name", text: $name)
                }
                if let errorText { Section { Text(errorText).foregroundStyle(.red) } }
            }
            .navigationTitle("Übernehmen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Übernehmen") { run() }.disabled(busy || picked.isEmpty || name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear { picked = Set(candidates.filter { $0.people.count > 1 }.map(\.sid)); if picked.isEmpty { picked = Set(candidates.map(\.sid)) } }
        }
    }

    private func run() {
        busy = true
        Task {
            do {
                try await store.importGroup(name: name.trimmingCharacters(in: .whitespaces), kind: kind,
                                            color: OursGroup.palette[0], from: candidates.filter { picked.contains($0.sid) })
                dismiss()
            } catch {
                errorText = "Das hat nicht geklappt. Sind die neuen Firebase-Regeln schon eingefügt?"
                busy = false
            }
        }
    }
}


/// Je Gruppe einstellen, was geteilt wird: Kalender, Einkauf, Rezepte, Haushalt, Ausgaben, Reisen, Gym
struct GroupSharingSection: View {
    let group: OursGroup
    @Environment(GroupStore.self) private var store
    @State private var asking: String?
    @State private var removing: GroupSpace?
    @State private var busy: String?
    @State private var errorText: String?

    var body: some View {
        let g = group, manage = g.canManage(store.uid)
        Section {
            ForEach(SpaceType.shareable, id: \.self) { type in
                let sp = g.space(type)
                let visible = sp.map { store.canSee($0, in: g) } ?? true
                if visible && (manage || sp != nil) {
                    row(type, sp, manage)
                }
            }
        } header: {
            Text("Was teilt ihr?")
        } footer: {
            Text(manage ? "Schalte ein, was \(g.isFamily ? "eure Familie" : "ihr") gemeinsam nutzt. Ausschalten nimmt den Zugriff der anderen weg – die Daten bleiben bei dir." :
                 "Was geteilt wird, legen \(g.isFamily ? "die Eltern" : "die Mitglieder") fest.")
        }
        .confirmationDialog("\(SpaceType.label[asking ?? ""] ?? "") teilen", isPresented: Binding(get: { asking != nil }, set: { if !$0 { asking = nil } }), titleVisibility: .visible) {
            if let t = asking {
                Button("Meine bisherigen Einträge teilen") { run(t, mine: true) }
                Button("Neu und leer anfangen") { run(t, mine: false) }
            }
        } message: {
            Text("Sollen die anderen deine vorhandenen Einträge sehen, oder fangt ihr gemeinsam neu an?")
        }
        .confirmationDialog("Nicht mehr teilen?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible) {
            Button("Nicht mehr teilen", role: .destructive) { if let s = removing { store.unshare(s, in: group) }; removing = nil }
        } message: {
            Text("Die anderen in „\(group.name)“ sehen \(SpaceType.label[removing?.type ?? ""] ?? "das") dann nicht mehr. Die Einträge bleiben bei dir.")
        }
        .alert("Hinweis", isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) { Button("OK") {} } message: { Text(errorText ?? "") }
        .sensoryFeedback(.selection, trigger: group.spaces.count)
    }

    @ViewBuilder private func row(_ type: String, _ sp: GroupSpace?, _ manage: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                Image(systemName: SpaceType.symbol[type] ?? "square.grid.2x2")
                    .font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 30, height: 30)
                    .background(color(type), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                VStack(alignment: .leading, spacing: 1) {
                    Text(SpaceType.label[type] ?? type)
                    Text(SpaceType.inApp.contains(type) ? (SpaceType.shareHint[type] ?? "") : "Kommt bald in der App")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if busy == type { ProgressView() }
                else if manage {
                    Toggle("", isOn: Binding(get: { sp != nil }, set: { on in
                        if on { if store.pointers[type] != nil && type != "shopping" && !store.groups.contains(where: { $0.space(type)?.sid == store.pointers[type] }) { asking = type } else { run(type, mine: false) } }
                        else if let sp { removing = sp }
                    }))
                    .labelsHidden()
                } else if sp != nil {
                    Image(systemName: "checkmark").foregroundStyle(.tint)
                }
            }
            if let sp {
                // Familie: Ausgaben auch für Erwachsene freigeben
                if group.isFamily && sp.adults && group.canManage(store.uid) {
                    Toggle("Auch für Erwachsene (nicht nur Eltern)", isOn: Binding(get: { !sp.parents }, set: { store.setParentsOnly(sp, in: group, !$0) }))
                        .font(.subheadline).padding(.leading, 42)
                }
                // geteilt, aber auf meiner Seite steht noch mein eigener Bereich
                if ["recipes", "gym", "budget", "chores", "trips"].contains(type), let mine = store.pointers[type], mine != sp.sid {
                    Button { store.usePointer(type, sp.sid) } label: {
                        Label("Auf meiner Seite die von „\(group.name)“ zeigen", systemImage: "arrow.left.arrow.right")
                    }
                    .font(.subheadline).padding(.leading, 42)
                }
            }
        }
        .padding(.vertical, 2)
    }

    private func color(_ t: String) -> Color {
        switch t {
        case "calendar": return OursPage.calendar.color
        case "recipes": return OursPage.recipes.color
        case "chores": return OursPage.chores.color
        case "budget": return OursPage.budget.color
        case "trips": return OursPage.trips.color
        case "gym": return OursPage.gym.color
        default: return Color(hex: 0xD98E30)
        }
    }

    private func run(_ type: String, mine: Bool) {
        busy = type
        Task {
            do { try await store.share(type, in: group, useMine: mine) } catch { errorText = error.localizedDescription }
            busy = nil
        }
    }
}
