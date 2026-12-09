import SwiftUI
import WebKit
import AuthenticationServices

private let mailBlue = Color(hex: 0x2F72C4)

/// Mail: Übersicht mit Gruppen (iPad: Gruppen links), Listen, Lesen, Sortieren
struct MailView: View {
    @Environment(Session.self) private var session
    @Environment(\.horizontalSizeClass) private var size
    @Environment(\.scenePhase) private var phase
    @State private var store = MailStore()
    @State private var selected: MailBox? = .inbox
    @State private var editGroup: MailGroup?
    @State private var newGroup = false
    @State private var showSettings = false

    var body: some View {
        Group {
            if store.accounts.isEmpty {
                MailConnectView(store: store)
            } else if size == .regular {
                // iPad: Gruppen links, Mails rechts
                HStack(spacing: 0) {
                    MailSidebar(store: store, selected: $selected, editGroup: $editGroup)
                        .frame(width: 320)
                    Divider()
                    if let b = selected { MailListView(store: store, box: b).id(b.id) } else { Color(.systemGroupedBackground) }
                }
            } else {
                MailOverview(store: store, editGroup: $editGroup)
            }
        }
        .navigationTitle("Mail")
        .tint(mailBlue)
        .toolbar {
            if !store.accounts.isEmpty {
                if store.accounts.count > 1 {
                    ToolbarItem(placement: .topBarLeading) { AccountMenu(store: store) }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button { newGroup = true } label: { Image(systemName: "folder.badge.plus") }
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }
                }
            }
        }
        .navigationDestination(for: MailBox.self) { b in MailListView(store: store, box: b) }
        .navigationDestination(for: MailItem.self) { m in MailDetailView(store: store, mail: m) }
        .sheet(item: $editGroup) { g in MailGroupSheet(store: store, group: g) }
        .sheet(isPresented: $newGroup) { MailGroupSheet(store: store, group: nil) }
        .sheet(isPresented: $showSettings) { MailSettingsSheet(store: store) }
        .overlay(alignment: .bottom) { MailToast(store: store) }
        .alert("Mail", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) {
            Button("OK") {}
        } message: { Text(store.error ?? "") }
        .task {
            if let uid = session.uid { store.start(uid: uid) }
            await store.refreshAll()
            // solange die Mailseite offen ist: alle 90 Sekunden nach neuen Mails schauen und sortieren
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 90_000_000_000)
                if Task.isCancelled { break }
                await store.refreshAll()
            }
        }
        .onChange(of: phase) { _, p in if p == .active { Task { await store.refreshAll() } } }
    }
}

struct MailToast: View {
    let store: MailStore
    var body: some View {
        VStack {
            if let t = store.info {
                Text(t).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(Color.black.opacity(0.78), in: Capsule())
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .task(id: t) { try? await Task.sleep(nanoseconds: 2_600_000_000); store.info = nil }
            }
        }
        .padding(.bottom, 16)
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: store.info)
        .sensoryFeedback(.success, trigger: store.info) { _, n in n != nil }
    }
}

// MARK: - Übersicht (iPhone)

struct MailOverview: View {
    let store: MailStore
    @Binding var editGroup: MailGroup?
    @State private var query = ""
    private let cols = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if !query.isEmpty {
                    MailSearchResults(store: store, query: query)
                } else {
                    LazyVGrid(columns: cols, spacing: 12) {
                        NavigationLink(value: MailBox.inbox) {
                            BoxTile(title: "Eingang", symbol: "tray.fill", color: mailBlue, unread: store.unreadCount["inbox"] ?? 0,
                                    line: store.items(.inbox).first.map { "\($0.fromName): \($0.subject)" })
                        }
                        ForEach(store.topGroups) { g in
                            let subs = store.children(of: g)
                            NavigationLink(value: MailBox.group(g.id)) {
                                BoxTile(title: g.name, symbol: g.symbol, color: g.tint, unread: store.unreadTotal(g),
                                        line: subs.isEmpty ? store.items(.group(g.id)).first.map { "\($0.fromName): \($0.subject)" }
                                                           : subs.map(\.name).joined(separator: " · "))
                            }
                            .contextMenu { Button("Gruppe bearbeiten", systemImage: "pencil") { editGroup = g } }
                        }
                        NavigationLink(value: MailBox.all) {
                            BoxTile(title: "Alle Mails", symbol: "tray.2.fill", color: Color(hex: 0x5A5BB8), unread: 0,
                                    line: "Eingang, Gruppen, Ablage und Archiv – nur ohne Gelöschte")
                        }
                        NavigationLink(value: MailBox.ablage) {
                            BoxTile(title: "Ablage", symbol: "clock.arrow.circlepath", color: Color(.systemGray), unread: 0,
                                    line: "löscht nach \(store.ablageDays) Tagen" + ((store.unreadCount["ablageTotal"] ?? 0) > 0 ? " · \(store.unreadCount["ablageTotal"]!) drin" : ""))
                        }
                    }
                    .buttonStyle(PressStyle())

                    if store.groups.isEmpty {
                        Label("Leg oben mit dem Ordner-Knopf Gruppen an, z. B. Arbeit, Rechnungen, Bestellungen. Dann sortierst du Mails dort hinein – oder lässt sie automatisch sortieren.", systemImage: "lightbulb")
                            .font(.subheadline).foregroundStyle(.secondary)
                            .padding(14).background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }

                    // die neuesten unsortierten Mails gleich hier
                    let inbox = store.items(.inbox)
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Unsortiert").font(.title3.bold())
                            Spacer()
                            if inbox.count > 6 { NavigationLink("Alle", value: MailBox.inbox).font(.subheadline.weight(.semibold)) }
                        }
                        if inbox.isEmpty && !store.loading.contains("inbox") {
                            Label("Alles sortiert", systemImage: "checkmark.circle.fill").foregroundStyle(Color(hex: 0x3F9467)).padding(.vertical, 6)
                        }
                        VStack(spacing: 0) {
                            ForEach(inbox.prefix(6)) { m in
                                NavigationLink(value: m) { MailRow(store: store, mail: m, box: .inbox) }.buttonStyle(.plain)
                                if m.id != inbox.prefix(6).last?.id { Divider().padding(.leading, 16) }
                            }
                        }
                        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                }
            }
            .padding(.horizontal, 16).padding(.bottom, 30)
        }
        .background(Color(.systemGroupedBackground))
        .searchable(text: $query, prompt: "In allen Mails suchen")
        .refreshable { await store.refreshAll() }
    }
}

struct BoxTile: View {
    let title: String, symbol: String, color: Color, unread: Int
    var line: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: symbol).font(.system(size: 16, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 34, height: 34).background(color.gradient, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                Spacer()
                if unread > 0 {
                    Text("\(unread)").font(.headline.monospacedDigit()).foregroundStyle(color)
                }
            }
            Text(title).font(.headline).foregroundStyle(.primary).lineLimit(1)
            Text(line ?? " ").font(.caption).foregroundStyle(.secondary).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                .multilineTextAlignment(.leading)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 118, alignment: .topLeading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

// MARK: - Seitenleiste (iPad)

struct MailSidebar: View {
    let store: MailStore
    @Binding var selected: MailBox?
    @Binding var editGroup: MailGroup?

    var body: some View {
        List(selection: $selected) {
            Section {
                row("Eingang", "tray.fill", mailBlue, store.unreadCount["inbox"] ?? 0).tag(MailBox.inbox)
                row("Alle Mails", "envelope.open.fill", Color(.systemGray2), 0).tag(MailBox.all)
            }
            Section("Gruppen") {
                ForEach(store.topGroups) { g in
                    row(g.name, g.symbol, g.tint, store.unreadTotal(g)).tag(MailBox.group(g.id))
                        .contextMenu { Button("Bearbeiten", systemImage: "pencil") { editGroup = g } }
                    ForEach(store.children(of: g)) { k in
                        row(k.name, k.symbol, k.tint, store.unreadCount["g-" + k.id] ?? 0).padding(.leading, 22).tag(MailBox.group(k.id))
                            .contextMenu { Button("Bearbeiten", systemImage: "pencil") { editGroup = k } }
                    }
                }
                if store.groups.isEmpty { Text("Noch keine Gruppen – oben mit dem Ordner-Knopf anlegen.").font(.caption).foregroundStyle(.secondary) }
            }
            Section {
                row("Ablage", "clock.arrow.circlepath", Color(.systemGray), store.unreadCount["ablageTotal"] ?? 0, muted: true).tag(MailBox.ablage)
            } footer: { Text("Nur von Hand. Wird nach \(store.ablageDays) Tagen gelöscht.") }
        }
        .listStyle(.sidebar)
        .refreshable { await store.refreshAll() }
    }

    private func row(_ t: String, _ s: String, _ c: Color, _ n: Int, muted: Bool = false) -> some View {
        HStack {
            Label { Text(t) } icon: { Image(systemName: s).foregroundStyle(c) }
            Spacer()
            if n > 0 { Text("\(n)").foregroundStyle(.secondary).monospacedDigit() }
        }
    }
}

// MARK: - Liste

struct MailListView: View {
    let store: MailStore
    let box: MailBox
    @State private var sorting: [MailItem]?
    @State private var editGroup: MailGroup?
    @State private var selecting = false
    @State private var picked: Set<String> = []
    @State private var cleanup = false
    @State private var newSub: MailGroup?

    private var pickedMails: [MailItem] { store.items(box).filter { picked.contains($0.id) } }
    private var currentGroup: MailGroup? { if case .group(let id) = box { return store.group(id) }; return nil }

    private var title: String {
        switch box {
        case .inbox: return "Eingang"
        case .all: return "Alle Mails"
        case .ablage: return "Ablage"
        case .group(let id): return store.group(id).map { store.displayName($0) } ?? "Gruppe"
        }
    }

    var body: some View {
        let items = store.items(box)
        List(selection: selecting ? $picked : .constant(Set<String>())) {
            bulkSection
            cleanupSection
            subfolderSection
            infoSection(items)
            mailSections(items)
            moreRow
        }
        .listStyle(.insetGrouped)
        .environment(\.editMode, .constant(selecting ? .active : .inactive))
        .navigationTitle(selecting ? (picked.isEmpty ? "Auswählen" : "\(picked.count) ausgewählt") : title)
        .navigationBarBackButtonHidden(selecting)
        .toolbar { toolbarItems }
        .overlay { if items.isEmpty && store.loading.contains(box.id) { ProgressView() } }
        .refreshable {
            await store.load(box)
            if box == .inbox && store.auto { await store.autoSort() }
            await store.refreshCounts()
        }
        .task { if items.isEmpty || box != .inbox { await store.load(box) } }
        .sheet(item: Binding(get: { sorting.map { SortRef(mails: $0) } }, set: { sorting = $0?.mails })) { r in MailSortSheet(store: store, mails: r.mails, from: box) }
        .sheet(item: $editGroup) { g in MailGroupSheet(store: store, group: g) }
        .sheet(isPresented: $cleanup) { NavigationStack { MailCleanupView(store: store, box: box) } }
        .sheet(item: $newSub) { p in MailGroupSheet(store: store, group: nil, parent: p.id) }
        .sensoryFeedback(.selection, trigger: picked)
        .onChange(of: sorting == nil) { _, closed in if closed && selecting { done() } }
    }

    @ViewBuilder private var bulkSection: some View {
        if let b = store.bulk, box == .inbox {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Sortiere den ganzen Eingang …").font(.subheadline.weight(.semibold))
                    ProgressView(value: Double(b.0), total: Double(max(1, b.1)))
                    Text("\(b.0) von \(b.1) geprüft · \(b.2) einsortiert").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    @ViewBuilder private var cleanupSection: some View {
            if box == .inbox && !selecting && store.items(.inbox).count > 3 {
                Section {
                    Button { cleanup = true } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "rectangle.stack.badge.person.crop").font(.title3).foregroundStyle(.white)
                                .frame(width: 40, height: 40).background(mailBlue.gradient, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            VStack(alignment: .leading, spacing: 1) {
                                Text("Eingang aufräumen").font(.headline).foregroundStyle(.primary)
                                Text("Nach Absender gebündelt – ein Tipp sortiert alle Mails eines Absenders").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
    }

    @ViewBuilder private var subfolderSection: some View {
            if let g = currentGroup, !store.isSub(g), !selecting {
                Section {
                    ForEach(store.children(of: g)) { k in
                        NavigationLink(value: MailBox.group(k.id)) {
                            HStack {
                                Label { Text(k.name) } icon: { Image(systemName: k.symbol).foregroundStyle(k.tint) }
                                Spacer()
                                if let n = store.unreadCount["g-" + k.id], n > 0 { Text("\(n)").foregroundStyle(.secondary).monospacedDigit() }
                            }
                        }
                    }
                    Button { newSub = g } label: { Label("Unterordner anlegen", systemImage: "folder.badge.plus") }
                } header: { Text("Unterordner") } footer: {
                    if !store.children(of: g).isEmpty { Text("Darunter: Mails direkt in „\(g.name)“.") }
                }
            }
    }

    @ViewBuilder private func infoSection(_ items: [MailItem]) -> some View {
            if box == .ablage {
                Section { Label("Hier liegt nur, was du selbst hineinlegst. Nach \(store.ablageDays) Tagen kommt es in den Papierkorb.", systemImage: "clock.arrow.circlepath").font(.footnote).foregroundStyle(.secondary) }
            }
            if items.isEmpty && !store.loading.contains(box.id) {
                Text(box == .inbox ? "Dein Eingang ist leer. 🎉" : "Hier sind noch keine Mails.").foregroundStyle(.secondary)
            }
    }

    @ViewBuilder private func mailSections(_ items: [MailItem]) -> some View {
        let days = Dictionary(grouping: items) { Calendar.current.startOfDay(for: Date(timeIntervalSince1970: $0.date / 1000)) }.sorted { $0.key > $1.key }
            ForEach(days, id: \.key) { day, list in
                Section(dayText(day)) {
                    ForEach(list) { m in
                        row(m)
                    }
                }
            }
    }

    @ViewBuilder private var moreRow: some View {
            if store.hasMore(box) {
                HStack { Spacer(); ProgressView(); Spacer() }
                    .task { await store.load(box, more: true) }
            }
            }

    @ViewBuilder private func row(_ m: MailItem) -> some View {
                        Group {
                            if selecting { MailRow(store: store, mail: m, box: box) }
                            else { NavigationLink(value: m) { MailRow(store: store, mail: m, box: box) } }
                        }
                        .tag(m.id)
                            .swipeActions(edge: .leading) {
                                Button { Task { await store.setRead(m, m.unread) } } label: {
                                    Label(m.unread ? "Gelesen" : "Ungelesen", systemImage: m.unread ? "envelope.open" : "envelope.badge")
                                }.tint(mailBlue)
                            }
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) { Task { await store.trash([m]) } } label: { Label("Löschen", systemImage: "trash") }
                                Button { sorting = [m] } label: { Label("Sortieren", systemImage: "folder") }.tint(.indigo)
                                if box != .ablage { Button { Task { await store.toAblage([m]) } } label: { Label("Ablage", systemImage: "clock.arrow.circlepath") }.tint(.gray) }
                            }
                            .contextMenu { MailMenu(store: store, mail: m, box: box, sort: { sorting = [m] }) }
    }

    @ToolbarContentBuilder private var toolbarItems: some ToolbarContent {
            ToolbarItem(placement: selecting ? .topBarLeading : .topBarTrailing) {
                Button(selecting ? "Fertig" : "Auswählen") {
                    withAnimation { selecting.toggle(); picked = [] }
                }
                .fontWeight(selecting ? .semibold : .regular)
            }
            if selecting {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(picked.count == store.items(box).count ? "Keine" : "Alle") {
                        picked = picked.count == store.items(box).count ? [] : Set(store.items(box).map(\.id))
                    }
                }
                ToolbarItemGroup(placement: .bottomBar) {
                    Menu {
                        ForEach(store.sortedGroups) { g in
                            Button(store.displayName(g), systemImage: g.symbol) { let ms = pickedMails; done(); Task { await store.move(ms, to: g, learn: false) } }
                        }
                        Divider()
                        Button("Mehr …", systemImage: "folder.badge.gearshape") { sorting = pickedMails }
                    } label: { Label("In Gruppe", systemImage: "folder") }
                    .disabled(picked.isEmpty)
                    Spacer()
                    if box != .ablage {
                        Button { let ms = pickedMails; done(); Task { await store.toAblage(ms) } } label: { Image(systemName: "clock.arrow.circlepath") }
                            .disabled(picked.isEmpty)
                        Spacer()
                    }
                    Button { let ms = pickedMails; done(); Task { for m in ms where m.unread { await store.setRead(m, true) } } } label: { Image(systemName: "envelope.open") }
                        .disabled(picked.isEmpty)
                    Spacer()
                    Button(role: .destructive) { let ms = pickedMails; done(); Task { await store.trash(ms) } } label: { Image(systemName: "trash") }
                        .disabled(picked.isEmpty)
                }
            }
            if box == .inbox && !selecting && !store.groups.isEmpty && !store.items(.inbox).isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Neue Mails sortieren", systemImage: "wand.and.stars") { Task { await store.autoSort() } }
                        Button("Ganzen Eingang sortieren", systemImage: "tray.full") { Task { await store.sortWholeInbox() } }
                    } label: { Image(systemName: "wand.and.stars") }
                    .disabled(store.bulk != nil)
                }
            }
            if !selecting, let g = currentGroup {
                ToolbarItem(placement: .topBarTrailing) { Button { editGroup = g } label: { Image(systemName: "slider.horizontal.3") } }
            }
            }

    private func done() { withAnimation { selecting = false; picked = [] } }

    private func dayText(_ d: Date) -> String {
        if Calendar.current.isDateInToday(d) { return "Heute" }
        if Calendar.current.isDateInYesterday(d) { return "Gestern" }
        return d.formatted(.dateTime.weekday(.wide).day().month(.wide))
    }
}

struct SortRef: Identifiable { let mails: [MailItem]; var id: String { mails.map(\.id).joined() } }

struct MailSearchResults: View {
    let store: MailStore
    let query: String
    var body: some View {
        let items = store.lists["q-" + query] ?? []
        VStack(spacing: 0) {
            if items.isEmpty { Text(store.loading.contains("q-" + query) ? "Suche …" : "Nichts gefunden.").foregroundStyle(.secondary).padding() }
            ForEach(items) { m in
                NavigationLink(value: m) { MailRow(store: store, mail: m, box: .all) }.buttonStyle(.plain)
                Divider().padding(.leading, 16)
            }
        }
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .task(id: query) {
            try? await Task.sleep(nanoseconds: 450_000_000)
            if !Task.isCancelled { await store.load(.all, search: query) }
        }
    }
}

struct MailMenu: View {
    let store: MailStore
    let mail: MailItem
    let box: MailBox
    let sort: () -> Void
    var body: some View {
        Button(mail.unread ? "Als gelesen markieren" : "Als ungelesen markieren", systemImage: mail.unread ? "envelope.open" : "envelope.badge") {
            Task { await store.setRead(mail, mail.unread) }
        }
        Menu {
            ForEach(store.sortedGroups) { g in
                Button(store.displayName(g), systemImage: g.symbol) { Task { await store.move([mail], to: g, learn: false) } }
            }
        } label: { Label("In Gruppe", systemImage: "folder") }
        Button("Sortieren …", systemImage: "folder.badge.gearshape", action: sort)
        if let all = Optional(store.items(box).filter { $0.fromEmail == mail.fromEmail }), all.count > 1 {
            Menu {
                ForEach(store.sortedGroups) { g in
                    Button(store.displayName(g), systemImage: g.symbol) { Task { await store.move(all, to: g, learn: true) } }
                }
                if box != .ablage { Button("In die Ablage", systemImage: "clock.arrow.circlepath") { Task { await store.toAblage(all) } } }
            } label: { Label("Alle \(all.count) von \(mail.fromName)", systemImage: "person.crop.rectangle.stack") }
        }
        if box != .ablage { Button("In die Ablage", systemImage: "clock.arrow.circlepath") { Task { await store.toAblage([mail]) } } }
        if box != .inbox { Button("Zurück in den Eingang", systemImage: "tray") { Task { await store.toInbox([mail]) } } }
        if box == .inbox { Button("Archivieren", systemImage: "archivebox") { Task { await store.archive([mail]) } } }
        Button("Löschen", systemImage: "trash", role: .destructive) { Task { await store.trash([mail]) } }
    }
}

struct MailRow: View {
    let store: MailStore
    let mail: MailItem
    let box: MailBox

    var body: some View {
        let g = store.group(of: mail)
        HStack(alignment: .top, spacing: 8) {
            Circle().fill(mail.unread ? mailBlue : Color.clear).frame(width: 8, height: 8).padding(.top, 16)
            SenderLogo(name: mail.fromName, email: mail.fromEmail, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline) {
                    Text(mail.fromName).font(.body.weight(mail.unread ? .semibold : .regular)).lineLimit(1)
                    Spacer(minLength: 6)
                    Text(time).font(.caption).foregroundStyle(.secondary)
                }
                Text(mail.subject).font(.subheadline.weight(mail.unread ? .medium : .regular)).lineLimit(1)
                Text(mail.snippet).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                HStack(spacing: 6) {
                    if let g, box == .all || box == .inbox {
                        Label(g.name, systemImage: g.symbol).font(.caption2.weight(.semibold)).foregroundStyle(g.tint)
                    }
                    if let d = store.daysLeft(mail) {
                        Label(d == 0 ? "wird heute gelöscht" : "noch \(d) \(d == 1 ? "Tag" : "Tage")", systemImage: "clock").font(.caption2).foregroundStyle(.orange)
                    }
                    if store.accounts.count > 1 && store.accountFilter == nil {
                        Text(mail.acct.split(separator: "@").first.map(String.init) ?? mail.acct).font(.caption2).foregroundStyle(.secondary)
                            .padding(.horizontal, 6).padding(.vertical, 1).background(Color(.tertiarySystemFill), in: Capsule())
                    }
                }
            }
        }
        .padding(.vertical, 6).padding(.horizontal, box == .inbox ? 12 : 0)
        .contentShape(Rectangle())
    }

    private var time: String {
        let d = Date(timeIntervalSince1970: mail.date / 1000)
        return Calendar.current.isDateInToday(d) ? CalText.hm(d) : d.formatted(.dateTime.day().month(.abbreviated))
    }
}

// MARK: - Sortieren

struct MailSortSheet: View {
    let store: MailStore
    let mails: [MailItem]
    let from: MailBox
    @Environment(\.dismiss) private var dismiss
    @State private var learn = false

    var body: some View {
        let sender = mails.first?.fromEmail ?? ""
        NavigationStack {
            List {
                Section {
                    ForEach(store.sortedGroups) { g in
                        Button {
                            Task { await store.move(mails, to: g, learn: learn); dismiss() }
                        } label: {
                            HStack {
                                Label { Text(g.name).foregroundStyle(.primary) } icon: { Image(systemName: g.symbol).foregroundStyle(g.tint) }
                                    .padding(.leading, store.isSub(g) ? 24 : 0)
                                Spacer()
                                if store.senders[sender] == g.id { Text("bisher hier").font(.caption).foregroundStyle(.secondary) }
                            }
                        }
                    }
                    if store.groups.isEmpty { Text("Noch keine Gruppen. Leg zuerst eine an (Ordner-Knopf oben).").foregroundStyle(.secondary) }
                } header: { Text("In Gruppe legen") }
                if !sender.isEmpty && !store.groups.isEmpty {
                    Section {
                        Toggle("Künftige Mails von \(mails.first?.fromName ?? sender) immer hierhin", isOn: $learn)
                    } footer: { Text("Gilt beim automatischen Sortieren und bei „Jetzt sortieren“.") }
                }
                Section {
                    if from != .ablage {
                        Button { Task { await store.toAblage(mails); dismiss() } } label: {
                            Label("In die Ablage (löscht nach \(store.ablageDays) Tagen)", systemImage: "clock.arrow.circlepath")
                        }
                    }
                    if from != .inbox {
                        Button { Task { await store.toInbox(mails); dismiss() } } label: { Label("Zurück in den Eingang", systemImage: "tray") }
                    }
                }
            }
            .navigationTitle("Sortieren")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } } }
            .onAppear { learn = store.senders[sender] != nil }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Lesen

struct MailDetailView: View {
    let store: MailStore
    let mail: MailItem
    @Environment(\.dismiss) private var dismiss
    @State private var body_: MailStore.Body?
    @State private var height: CGFloat = 200
    @State private var failed: String?
    @State private var sorting = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(mail.subject).font(.title2.bold())
                HStack(spacing: 10) {
                    SenderLogo(name: mail.fromName, email: mail.fromEmail, size: 44)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(mail.fromName).font(.headline)
                        Text(mail.fromEmail).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(Date(timeIntervalSince1970: mail.date / 1000).formatted(.dateTime.day().month().hour().minute())).font(.caption).foregroundStyle(.secondary)
                }
                if let g = store.group(of: mail) {
                    Label(g.name, systemImage: g.symbol).font(.caption.weight(.semibold)).foregroundStyle(g.tint)
                        .padding(.horizontal, 10).padding(.vertical, 5).background(g.tint.opacity(0.12), in: Capsule())
                }
                if let d = store.daysLeft(mail) {
                    Label("Liegt in der Ablage – wird in \(d) \(d == 1 ? "Tag" : "Tagen") gelöscht", systemImage: "clock").font(.caption).foregroundStyle(.orange)
                }
                Divider()
                if let b = body_ {
                    if !b.attachments.isEmpty {
                        Label(b.attachments.joined(separator: ", "), systemImage: "paperclip").font(.caption).foregroundStyle(.secondary)
                    }
                    MailWebView(html: b.html, height: $height).frame(height: height)
                } else if let failed {
                    Text(failed).foregroundStyle(.secondary)
                } else {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 30)
                }
            }
            .padding(16)
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .bottomBar) {
                Button { Task { await store.trash([mail]); dismiss() } } label: { Image(systemName: "trash") }
                Spacer()
                Button { sorting = true } label: { Image(systemName: "folder") }
                Spacer()
                Button { Task { await store.toAblage([mail]); dismiss() } } label: { Image(systemName: "clock.arrow.circlepath") }
                Spacer()
                Button { reply() } label: { Image(systemName: "arrowshape.turn.up.left") }
            }
        }
        .sheet(isPresented: $sorting) { MailSortSheet(store: store, mails: [mail], from: .all) }
        .task {
            do { body_ = try await store.body(mail) } catch { failed = error.localizedDescription }
        }
    }

    /// Antworten im Mail-Programm des iPhones
    private func reply() {
        var c = URLComponents(); c.scheme = "mailto"; c.path = mail.fromEmail
        c.queryItems = [.init(name: "subject", value: mail.subject.lowercased().hasPrefix("re:") ? mail.subject : "Re: " + mail.subject)]
        if let u = c.url { UIApplication.shared.open(u) }
    }
}

/// HTML der Mail, so hoch wie ihr Inhalt; Links öffnen in Safari
struct MailWebView: UIViewRepresentable {
    let html: String
    @Binding var height: CGFloat

    func makeCoordinator() -> Coord { Coord(self) }
    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.defaultWebpagePreferences.allowsContentJavaScript = false
        let w = WKWebView(frame: .zero, configuration: cfg)
        w.navigationDelegate = context.coordinator
        w.scrollView.isScrollEnabled = false
        w.isOpaque = false; w.backgroundColor = .clear
        let head = "<meta name=viewport content='width=device-width,initial-scale=1'><style>body{font:-apple-system-body;margin:0;color:#111;word-wrap:break-word;overflow-wrap:anywhere}img{max-width:100%!important;height:auto!important}table{max-width:100%!important}pre{white-space:pre-wrap}</style>"
        w.loadHTMLString(head + html, baseURL: nil)
        return w
    }
    func updateUIView(_ w: WKWebView, context: Context) {}

    final class Coord: NSObject, WKNavigationDelegate {
        let p: MailWebView
        init(_ p: MailWebView) { self.p = p }
        func webView(_ w: WKWebView, didFinish navigation: WKNavigation!) {
            w.evaluateJavaScript("document.documentElement.scrollHeight") { v, _ in
                if let h = v as? CGFloat { DispatchQueue.main.async { self.p.height = max(60, h) } }
            }
            // Bilder laden nach: Höhe noch einmal messen
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                w.evaluateJavaScript("document.documentElement.scrollHeight") { v, _ in
                    if let h = v as? CGFloat { self.p.height = max(60, h) }
                }
            }
        }
        func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            if a.navigationType == .linkActivated, let u = a.request.url { UIApplication.shared.open(u); decisionHandler(.cancel); return }
            decisionHandler(.allow)
        }
    }
}

// MARK: - Gruppe anlegen / bearbeiten

struct MailGroupSheet: View {
    let store: MailStore
    let group: MailGroup?
    var parent: String? = nil
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var color = OursGroup.palette[0]
    @State private var symbol = MailGroup.symbols[0]
    @State private var hint = ""
    @State private var busy = false
    @State private var confirmDelete = false
    @State private var filled = false
    @State private var parentID: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Spacer()
                        Image(systemName: symbol).font(.system(size: 30, weight: .semibold)).foregroundStyle(.white)
                            .frame(width: 70, height: 70).background(Color(hexString: color).gradient, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        Spacer()
                    }
                    .listRowBackground(Color.clear)
                }
                Section { TextField(parentID == nil ? "Name, z. B. Rechnungen" : "Name, z. B. Strom", text: $name) }
                if group.map({ store.children(of: $0).isEmpty }) ?? true {
                    Section {
                        Picker("Liegt in", selection: $parentID) {
                            Text("Eigene Gruppe").tag(String?.none)
                            ForEach(store.topGroups.filter { $0.id != group?.id }) { g in
                                Label(g.name, systemImage: g.symbol).tag(Optional(g.id))
                            }
                        }
                    } footer: { Text("Als Unterordner erscheint sie in der Gruppe darüber, z. B. „Rechnungen › Strom“.") }
                }
                Section("Farbe") {
                    HStack(spacing: 12) {
                        ForEach(OursGroup.palette, id: \.self) { hex in
                            Circle().fill(Color(hexString: hex)).frame(width: 30, height: 30)
                                .overlay(Circle().stroke(Color.primary.opacity(color == hex ? 0.55 : 0), lineWidth: 3).padding(-4))
                                .onTapGesture { color = hex }
                        }
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                Section("Symbol") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7), spacing: 12) {
                        ForEach(MailGroup.symbols, id: \.self) { s in
                            Image(systemName: s).font(.system(size: 17)).frame(width: 38, height: 38)
                                .foregroundStyle(symbol == s ? .white : .primary)
                                .background(symbol == s ? Color(hexString: color) : Color(.tertiarySystemFill), in: Circle())
                                .onTapGesture { symbol = s }
                        }
                    }
                    .padding(.vertical, 4)
                }
                Section {
                    TextField("z. B. Rechnung, Amazon, Bestellung, Lieferung", text: $hint, axis: .vertical).lineLimit(2...4)
                } header: { Text("Woran erkennt man diese Mails?") } footer: {
                    Text("Stichwörter mit Komma getrennt. Steht eins davon im Betreff oder Absender, sortiert Ours die Mail automatisch hierher (wenn „Automatisch sortieren“ an ist). Claude nutzt den Text zusätzlich als Beschreibung.")
                }
                if let g = group {
                    let learned = store.senders.filter { $0.value == g.id }.map(\.key).sorted()
                    if !learned.isEmpty {
                        Section("Absender, die immer hierher kommen") {
                            ForEach(learned, id: \.self) { s in Text(s) }
                                .onDelete { idx in for i in idx { store.forgetSender(learned[i]) } }
                        }
                    }
                    Section {
                        Button("Gruppe löschen", role: .destructive) { confirmDelete = true }.frame(maxWidth: .infinity)
                    } footer: { Text(store.children(of: g).isEmpty ? "Die Mails der Gruppe kommen zurück in den Eingang." : "Die Gruppe und ihre Unterordner werden gelöscht, alle Mails darin kommen zurück in den Eingang.") }
                }
            }
            .navigationTitle(group == nil ? (parentID == nil ? "Neue Gruppe" : "Neuer Unterordner") : "Gruppe bearbeiten")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if busy { ProgressView() } else {
                        Button(group == nil ? "Anlegen" : "Sichern") { save() }.bold()
                            .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
            }
            .confirmationDialog("„\(group?.name ?? "")“ löschen?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Löschen", role: .destructive) {
                    busy = true
                    Task { if let g = group { await store.deleteGroup(g) }; dismiss() }
                }
            }
            .sensoryFeedback(.selection, trigger: color)
            .sensoryFeedback(.selection, trigger: symbol)
            .onAppear {
                guard !filled else { return }
                filled = true
                if let g = group { name = g.name; color = g.color; symbol = g.symbol; hint = g.hint; parentID = g.parent }
                else if let p = parent.flatMap({ store.group($0) }) { parentID = p.id; color = p.color; symbol = p.symbol }
                else { color = OursGroup.palette[store.groups.count % OursGroup.palette.count] }
            }
        }
    }

    private func save() {
        busy = true
        let n = name.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "/", with: "-")
        let g = MailGroup(id: group?.id ?? DB.randomID(12), name: n, color: color, symbol: symbol,
                          hint: hint.trimmingCharacters(in: .whitespacesAndNewlines), labels: group?.labels ?? [:], order: group?.order ?? 0, parent: parentID)
        Task { await store.saveGroup(g, isNew: group == nil); dismiss() }
    }
}

// MARK: - Einstellungen

struct MailSettingsSheet: View {
    let store: MailStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.webAuthenticationSession) private var webAuth
    @State private var removing: String?
    @State private var adding = false
    @State private var addErr: String?

    private func reconnect() { add() }

    private func add() {
        adding = true; addErr = nil
        Task {
            do { if let m = try await GmailConnect.run(webAuth, clientID: store.clientID) { store.connected(m) } }
            catch { addErr = error.localizedDescription }
            adding = false
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Automatisch sortieren", isOn: Binding(get: { store.auto }, set: { store.setAuto($0); if $0 { Task { await store.autoSort() } } }))
                    if store.auto {
                        Toggle("Mit Claude sortieren", isOn: Binding(get: { store.useAI }, set: { store.setAI($0) }))
                    }
                    Button {
                        Task { await store.sortWholeInbox() }
                    } label: {
                        HStack {
                            Label("Ganzen Eingang jetzt sortieren", systemImage: "tray.full")
                            if let b = store.bulk { Spacer(); Text("\(b.0)/\(b.1)").font(.caption.monospacedDigit()).foregroundStyle(.secondary) }
                        }
                    }
                    .disabled(store.bulk != nil || store.groups.isEmpty)
                    if let l = store.lastSort {
                        LabeledContent("Zuletzt sortiert", value: l.formatted(.dateTime.hour().minute()))
                    }
                    if let e = store.aiError, store.useAI {
                        Text("Claude konnte nicht sortieren: \(e)").font(.footnote).foregroundStyle(.red)
                    }
                } header: { Text("Sortieren") } footer: {
                    Text(store.auto
                         ? "Neue Mails im Eingang landen in deinen Gruppen: zuerst nach Absendern, die du schon einmal einsortiert hast, dann nach den Stichwörtern der Gruppe\(store.useAI ? ", sonst entscheidet Claude anhand von Absender, Betreff und Vorschau (nur bei klaren Fällen)" : ""). In die Ablage kommt nie etwas automatisch."
                         : "Aus: Du sortierst selbst – Mail nach links wischen oder gedrückt halten. Mit „Jetzt sortieren“ im Eingang kannst du die Regeln auch einmalig anwenden.")
                }
                Section {
                    Toggle("Auch bei Google sortieren", isOn: Binding(get: { store.useFilters }, set: { store.setFilters($0) }))
                    if store.useFilters {
                        Button { Task { await store.syncFilters() } } label: {
                            HStack { Label("Filter jetzt anlegen", systemImage: "line.3.horizontal.decrease.circle"); if store.filterBusy { Spacer(); ProgressView() } }
                        }
                        .disabled(store.filterBusy || store.senders.isEmpty)
                        ForEach(Array(store.filterScopeMissing).sorted(), id: \.self) { a in
                            Button { reconnect() } label: {
                                Label("\(a): bitte neu verbinden, damit Google sortieren darf", systemImage: "exclamationmark.triangle.fill")
                                    .foregroundStyle(.orange)
                            }
                        }
                    }
                } header: { Text("Auch wenn die App zu ist") } footer: {
                    Text("Für jeden Absender, den du dir merken lässt, legt Ours in Gmail einen Filter an. Dann sortiert Google neue Mails dieses Absenders sofort in die Gruppe – auch wenn Ours geschlossen ist. Stichwörter und Claude wirken nur, wenn du Ours öffnest (bei offener Mailseite alle 90 Sekunden).")
                }
                MailPushSection(store: store)
                Section {
                    Stepper("Nach \(store.ablageDays) Tagen löschen", value: Binding(get: { store.ablageDays }, set: { store.setDays($0) }), in: 1...365,
                            step: store.ablageDays < 14 ? 1 : 7)
                } header: { Text("Ablage") } footer: {
                    Text("Was du in die Ablage legst, kommt nach dieser Zeit in den Gmail-Papierkorb (dort noch 30 Tage wiederherstellbar).")
                }
                Section {
                    ForEach(store.accounts, id: \.self) { a in
                        Label(a, systemImage: "envelope.circle.fill")
                            .swipeActions { Button("Trennen", role: .destructive) { removing = a } }
                            .contextMenu { Button("Trennen", systemImage: "xmark.circle", role: .destructive) { removing = a } }
                    }
                    Button { add() } label: {
                        HStack { Label("Konto hinzufügen", systemImage: "plus.circle.fill"); if adding { Spacer(); ProgressView() } }
                    }
                    .disabled(adding)
                    if let addErr { Text(addErr).font(.footnote).foregroundStyle(.red) }
                } header: { Text("Gmail-Konten") } footer: {
                    Text("Wisch ein Konto nach links, um es zu trennen. Der Zugang bleibt nur auf diesem Gerät gespeichert. Gruppen und Einstellungen gelten für alle Konten und auf allen deinen Geräten.")
                }
            }
            .navigationTitle("Mail-Einstellungen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
            .confirmationDialog("\(removing ?? "") trennen?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible) {
                Button("Trennen", role: .destructive) {
                    if let a = removing { Task { await store.signOut(a); if store.accounts.isEmpty { dismiss() } } }
                }
            }
        }
    }
}

// MARK: - Verbinden

struct MailConnectView: View {
    let store: MailStore
    @Environment(\.webAuthenticationSession) private var webAuth
    @State private var cid = ""
    @State private var busy = false
    @State private var err: String?

    var body: some View {
        Form {
            Section {
                VStack(spacing: 10) {
                    Image(systemName: "envelope.fill").font(.system(size: 42)).foregroundStyle(.white)
                        .frame(width: 84, height: 84).background(mailBlue.gradient, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    Text("Gmail verbinden").font(.title2.bold())
                    Text("Ours zeigt deine Mails übersichtlich in Gruppen. Sortieren kannst du von Hand oder automatisch.")
                        .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity).padding(.vertical, 8)
                .listRowBackground(Color.clear)
            }
            Section {
                TextField("…apps.googleusercontent.com", text: $cid).textInputAutocapitalization(.never).autocorrectionDisabled().font(.footnote.monospaced())
            } header: { Text("Client-ID aus der Google Cloud") } footer: {
                Text("Einmalig nötig: eine iOS-Client-ID mit der Bundle-ID de.nkllasbus.ours. Sie ist kein Geheimnis und gilt für alle deine Geräte.")
            }
            Section {
                Button {
                    connect()
                } label: {
                    HStack { Spacer(); if busy { ProgressView() } else { Text("Mit Google anmelden").bold() }; Spacer() }
                }
                .disabled(busy || !cid.hasSuffix(".apps.googleusercontent.com"))
                if let err { Text(err).font(.footnote).foregroundStyle(.red) }
            }
        }
        .onAppear { if cid.isEmpty { cid = store.clientID } }
        .onChange(of: store.clientID) { if cid.isEmpty { cid = store.clientID } }
    }

    private func connect() {
        let c = cid.trimmingCharacters(in: .whitespacesAndNewlines)
        store.setClientID(c)
        busy = true; err = nil
        Task {
            do { if let m = try await GmailConnect.run(webAuth, clientID: c) { store.connected(m) } }
            catch { err = error.localizedDescription }
            busy = false
        }
    }
}

/// Anmeldung bei Google über das Anmelde-Fenster von iOS (nil = abgebrochen)
enum GmailConnect {
    @MainActor static func run(_ webAuth: WebAuthenticationSession, clientID: String) async throws -> String? {
        let start = Gmail.authStart(clientID: clientID)
        do {
            let back = try await webAuth.authenticate(using: start.url, callbackURLScheme: start.scheme, preferredBrowserSession: .shared)
            return try await Gmail.shared.finish(callback: back, start: start, clientID: clientID)
        } catch {
            let ns = error as NSError
            if ns.domain == "com.apple.AuthenticationServices.WebAuthenticationSession" && ns.code == 1 { return nil }
            throw error
        }
    }
}

/// Konto oben links wählen: alle oder eins
struct AccountMenu: View {
    let store: MailStore
    var body: some View {
        Menu {
            Picker("Konto", selection: Binding(get: { store.accountFilter }, set: { v in store.accountFilter = v; Task { await store.refreshCounts() } })) {
                Label("Alle Konten", systemImage: "tray.2").tag(String?.none)
                ForEach(store.accounts, id: \.self) { a in Text(a).tag(Optional(a)) }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: store.accountFilter == nil ? "tray.2" : "envelope")
                Text(store.accountFilter.map { $0.split(separator: "@").first.map(String.init) ?? $0 } ?? "Alle").lineLimit(1)
            }
        }
    }
}

// MARK: - Aufräumen: nach Absender gebündelt, ein Tipp pro Absender

struct MailCleanupView: View {
    let store: MailStore
    let box: MailBox
    @Environment(\.dismiss) private var dismiss
    @AppStorage("mail.cleanLearn") private var learn = true
    @State private var loadingMore = false
    @State private var sortedN = 0

    var body: some View {
        let batches = store.senderBatches(box)
        List {
            Section {
                Toggle("Absender merken", isOn: $learn)
            } footer: {
                Text(learn ? "Künftige Mails dieser Absender landen beim automatischen Sortieren und bei „Jetzt sortieren“ gleich in derselben Gruppe." : "Nur diese Mails werden verschoben.")
            }
            if batches.isEmpty {
                Label("Alles aufgeräumt", systemImage: "checkmark.circle.fill").foregroundStyle(Color(hex: 0x3F9467))
            }
            ForEach(batches) { b in
                SenderBatchRow(store: store, batch: b, box: box, learn: learn) { sortedN += b.mails.count }
            }
            if loadingMore { HStack { Spacer(); ProgressView(); Text("Lade weitere Mails …").foregroundStyle(.secondary); Spacer() } }
        }
        .navigationTitle("Aufräumen")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } }
        }
        .animation(.snappy, value: batches.map(\.id))
        .sensoryFeedback(.success, trigger: sortedN)
        .task {
            loadingMore = true
            await store.loadMore(box, upTo: 150)
            loadingMore = false
        }
    }
}

struct SenderBatchRow: View {
    let store: MailStore
    let batch: MailStore.SenderBatch
    let box: MailBox
    let learn: Bool
    let didSort: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                SenderLogo(name: batch.name, email: batch.email, size: 42)
                VStack(alignment: .leading, spacing: 1) {
                    HStack {
                        Text(batch.name).font(.headline).lineLimit(1)
                        Text("\(batch.mails.count)").font(.caption.weight(.bold)).foregroundStyle(.white)
                            .padding(.horizontal, 7).padding(.vertical, 2).background(Color(.systemGray), in: Capsule())
                    }
                    Text(batch.mails.first?.subject ?? "").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            // ein Tipp: alle Mails dieses Absenders in die Gruppe (Vorschlag zuerst)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    let gs = store.sortedGroups.filter { $0.id == batch.suggested?.id } + store.sortedGroups.filter { $0.id != batch.suggested?.id }
                    ForEach(gs) { g in
                        let sug = g.id == batch.suggested?.id
                        Button {
                            didSort()
                            Task { await store.move(batch.mails, to: g, learn: learn) }
                        } label: {
                            Label(store.displayName(g), systemImage: sug ? "sparkles" : g.symbol)
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 12).padding(.vertical, 7)
                                .foregroundStyle(sug ? Color.white : g.tint)
                                .background(sug ? AnyShapeStyle(g.tint.gradient) : AnyShapeStyle(g.tint.opacity(0.13)), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    if box != .ablage {
                        Button {
                            didSort()
                            Task { await store.toAblage(batch.mails) }
                        } label: {
                            Label("Ablage", systemImage: "clock.arrow.circlepath").font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 12).padding(.vertical, 7).foregroundStyle(.secondary)
                                .background(Color(.tertiarySystemFill), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            if store.groups.isEmpty { Text("Leg zuerst Gruppen an (Ordner-Knopf in der Mail-Übersicht).").font(.caption).foregroundStyle(.secondary) }
        }
        .padding(.vertical, 4)
        .swipeActions {
            Button(role: .destructive) { didSort(); Task { await store.trash(batch.mails) } } label: { Label("Alle löschen", systemImage: "trash") }
            if box == .inbox { Button { didSort(); Task { await store.archive(batch.mails) } } label: { Label("Archivieren", systemImage: "archivebox") }.tint(.indigo) }
        }
    }
}


/// Neue Mails sofort als Mitteilung – über Google Pub/Sub und den Helfer
struct MailPushSection: View {
    let store: MailStore
    @State private var on = false
    @State private var busy = false
    @State private var copied = false
    @State private var topic = ""

    var body: some View {
        Section {
            Toggle(isOn: Binding(get: { on }, set: { v in on = v; busy = true; Task { await store.setPush(v); busy = false } })) {
                HStack { Label("Neue Mails sofort melden", systemImage: "bell.badge.fill"); if busy { Spacer(); ProgressView() } }
            }
            ForEach(store.accounts, id: \.self) { a in
                if let st = store.pushStatus[a] { LabeledContent(a, value: st).font(.caption) }
            }
            if on {
                TextField("Pub/Sub-Thema", text: $topic).font(.caption.monospaced()).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .onSubmit { store.setPushTopic(topic); Task { await store.renewPush(force: true) } }
                if let u = store.pushURL {
                    Button { UIPasteboard.general.string = u; copied = true } label: {
                        Label(copied ? "Adresse kopiert" : "Push-Adresse für Pub/Sub kopieren", systemImage: copied ? "checkmark" : "doc.on.doc")
                    }
                }
            }
        } header: { Text("Mitteilungen") } footer: {
            Text(on
                 ? "Gmail meldet jede neue Mail an Google Pub/Sub, der Helfer schickt sofort eine Mitteilung mit Absender und Betreff an die Ours-Webapp auf deinem Home-Bildschirm. Dafür liegt dein Gmail-Zugang verschlüsselt beim Helfer in Cloudflare. Einmalig in der Google Cloud: Pub/Sub-Thema „ours-gmail“ anlegen, „gmail-api-push@system.gserviceaccount.com“ als Publisher eintragen und ein Push-Abo mit der kopierten Adresse anlegen."
                 : "Ohne das siehst du neue Mails erst, wenn du Ours öffnest.")
        }
        .task {
            on = store.pushOn
            topic = store.pushTopic
            await store.loadPushURL()
            if on { await store.renewPush(force: false) }
        }
    }
}
