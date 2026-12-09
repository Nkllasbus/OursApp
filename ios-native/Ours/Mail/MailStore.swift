import SwiftUI
import FirebaseDatabase
import FirebaseAuth

/// Eine Mail in der Liste (Kopfdaten)
struct MailItem: Identifiable, Hashable, Codable {
    let id: String
    var acct: String = ""
    var thread: String
    var fromName: String
    var fromEmail: String
    var subject: String
    var snippet: String
    var date: Double          // ms
    var labels: [String]
    var unread: Bool { labels.contains("UNREAD") }

    static func parse(_ d: [String: Any], acct: String) -> MailItem? {
        guard let id = d["id"] as? String else { return nil }
        let headers = ((d["payload"] as? [String: Any])?["headers"] as? [[String: Any]]) ?? []
        func h(_ n: String) -> String { headers.first { ($0["name"] as? String)?.lowercased() == n.lowercased() }?["value"] as? String ?? "" }
        let (name, mail) = Self.splitFrom(h("From"))
        return MailItem(id: id, acct: acct, thread: d["threadId"] as? String ?? id, fromName: name, fromEmail: mail,
                        subject: h("Subject").isEmpty ? "(ohne Betreff)" : h("Subject"),
                        snippet: Self.unescape(d["snippet"] as? String ?? ""), date: DB.num(d["internalDate"]),
                        labels: (d["labelIds"] as? [String]) ?? [])
    }

    /// „Max Muster <max@x.de>“ → (Max Muster, max@x.de)
    static func splitFrom(_ s: String) -> (String, String) {
        if let lt = s.lastIndex(of: "<"), let gt = s.lastIndex(of: ">"), lt < gt {
            let mail = String(s[s.index(after: lt)..<gt]).trimmingCharacters(in: .whitespaces).lowercased()
            var name = String(s[..<lt]).trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            if name.isEmpty { name = mail }
            return (name, mail)
        }
        let m = s.trimmingCharacters(in: .whitespaces).lowercased()
        return (m, m)
    }

    static func unescape(_ s: String) -> String {
        s.replacingOccurrences(of: "&#39;", with: "'").replacingOccurrences(of: "&quot;", with: "\"").replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<").replacingOccurrences(of: "&gt;", with: ">").replacingOccurrences(of: "&nbsp;", with: " ")
    }
}

/// Gruppe links (users/<uid>/mail/groups/<id>) = Gmail-Label „Ours/<Name>“
struct MailGroup: Identifiable, Hashable {
    let id: String
    var name: String
    var color: String
    var symbol: String
    var hint: String          // Stichwörter / Beschreibung fürs automatische Sortieren
    var labels: [String: String] = [:]   // Konto → Gmail-Label-ID (in jedem Konto „Ours/<Name>“ bzw. „Ours/<Oberordner>/<Name>“)
    var order: Double
    var parent: String? = nil            // Unterordner einer Gruppe
    func label(_ acct: String) -> String? { labels[acct] }

    static let symbols = ["tray.full.fill", "briefcase.fill", "cart.fill", "creditcard.fill", "house.fill", "airplane", "person.2.fill",
                          "heart.fill", "graduationcap.fill", "doc.text.fill", "shippingbox.fill", "newspaper.fill", "gift.fill", "star.fill"]
    var tint: Color { Color(hexString: color) }
}

/// Postfach in der Übersicht
enum MailBox: Hashable, Identifiable {
    case inbox, group(String), ablage, all
    var id: String { switch self { case .inbox: "inbox"; case .group(let g): "g-" + g; case .ablage: "ablage"; case .all: "all" } }
}

@MainActor
@Observable
final class MailStore {
    var accounts: [String] = Gmail.accounts
    var email: String? { accounts.first }
    /// nur ein Konto zeigen (nil = alle)
    var accountFilter: String? = UserDefaults.standard.string(forKey: "mail.acct") {
        didSet { UserDefaults.standard.set(accountFilter, forKey: "mail.acct") }
    }
    var shownAccounts: [String] { accountFilter.map { a in accounts.filter { $0 == a } } ?? accounts }
    var groups: [MailGroup] = []
    var auto = false
    var useAI = false
    var ablageDays = 30
    /// iOS-Client-ID aus der Google Cloud (Projekt „Ours“) – kein Geheimnis, nur die Kennung der App bei Google
    static let defaultClientID = "906139618830-nho0mtjq2aa8f890ntvjm76sqdri72j5.apps.googleusercontent.com"
    var clientID = UserDefaults.standard.string(forKey: "mail.clientID").flatMap { $0.isEmpty ? nil : $0 } ?? MailStore.defaultClientID
    var ablageLabels: [String: String] = [:]   // Konto → Label „Ours/Ablage“
    var senders: [String: String] = [:]      // Absender → Gruppe (gelernt beim Sortieren)
    var ablageSince: [String: Double] = [:]  // Mail-ID → in die Ablage gelegt am
    var ablageAcct: [String: String] = [:]   // Mail-ID → Konto
    var lists: [String: [MailItem]] = [:] { didSet { saveCache() } }   // MailBox.id → Mails
    var next: [String: String] = [:]
    var unreadCount: [String: Int] = [:]
    var loading: Set<String> = []
    var error: String?
    var info: String?
    var loaded = false
    private(set) var uid = ""
    @ObservationIgnored private var handle: DatabaseHandle?
    private var ref: DatabaseReference { DB.root.child("users/\(uid)/mail") }

    /// Gruppen ohne Oberordner (Kacheln, Seitenleiste)
    var topGroups: [MailGroup] { groups.filter { $0.parent == nil || group($0.parent!) == nil }.sorted { ($0.order, $0.name) < ($1.order, $1.name) } }
    func children(of g: MailGroup) -> [MailGroup] { groups.filter { $0.parent == g.id }.sorted { ($0.order, $0.name) < ($1.order, $1.name) } }
    /// alle Gruppen, jeder Oberordner gefolgt von seinen Unterordnern (für Auswahllisten)
    var sortedGroups: [MailGroup] { topGroups.flatMap { [$0] + children(of: $0) } }
    func isSub(_ g: MailGroup) -> Bool { g.parent.flatMap { group($0) } != nil }
    /// „Rechnungen › Strom“
    func displayName(_ g: MailGroup) -> String { g.parent.flatMap { group($0) }.map { "\($0.name) › \(g.name)" } ?? g.name }
    func labelName(_ g: MailGroup) -> String { "Ours/" + (g.parent.flatMap { group($0) }.map { $0.name + "/" } ?? "") + g.name }
    /// ungelesen inkl. Unterordner
    func unreadTotal(_ g: MailGroup) -> Int { (unreadCount["g-" + g.id] ?? 0) + children(of: g).reduce(0) { $0 + (unreadCount["g-" + $1.id] ?? 0) } }
    func group(_ id: String) -> MailGroup? { groups.first { $0.id == id } }
    func group(forLabel l: String) -> MailGroup? { groups.first { $0.labels.values.contains(l) } }
    func group(of m: MailItem) -> MailGroup? { m.labels.lazy.compactMap { l in self.groups.first { $0.labels[m.acct] == l } }.first }
    static func ak(_ a: String) -> String { key(a) }

    // MARK: Laden

    func start(uid: String) {
        guard self.uid != uid else { return }
        self.uid = uid
        loadCache()
        ref.keepSynced(true)
        handle = ref.observe(.value) { [weak self] snap in
            let v = DB.dict(snap.value)
            Task { @MainActor in self?.apply(v) }
        }
    }

    private func apply(_ v: [String: Any]) {
        let s = DB.dict(v["settings"])
        auto = (s["auto"] as? Bool) ?? false
        useAI = (s["ai"] as? Bool) ?? false
        let d = Int(DB.num(s["days"])); ablageDays = d > 0 ? d : 30
        if let c = s["clientId"] as? String, !c.isEmpty { clientID = c; UserDefaults.standard.set(c, forKey: "mail.clientID") }
        useFilters = (s["filters"] as? Bool) ?? true
        filterIDs = DB.dict(v["filters"]).reduce(into: [:]) { out, kv in
            out[Self.unkey(kv.key)] = DB.dict(kv.value).reduce(into: [String: String]()) { $0[Self.unkey($1.key)] = $1.value as? String }
        }
        ablageLabels = DB.dict(s["ablage"]).reduce(into: [:]) { $0[Self.unkey($1.key)] = $1.value as? String }
        groups = DB.dict(v["groups"]).compactMap { id, raw in
            let g = DB.dict(raw)
            guard let n = g["name"] as? String else { return nil }
            let ls = DB.dict(g["labels"]).reduce(into: [String: String]()) { $0[Self.unkey($1.key)] = $1.value as? String }
            return MailGroup(id: id, name: n, color: g["color"] as? String ?? "#2F72C4", symbol: g["symbol"] as? String ?? "tray.full.fill",
                             hint: g["hint"] as? String ?? "", labels: ls, order: DB.num(g["order"]), parent: g["parent"] as? String)
        }
        senders = DB.dict(v["senders"]).compactMapValues { $0 as? String }.reduce(into: [:]) { $0[Self.unkey($1.key)] = $1.value }
        var since: [String: Double] = [:], accs: [String: String] = [:]
        for (id, x) in DB.dict(v["temp"]) {
            if let d = x as? [String: Any] { since[id] = DB.num(d["at"]); accs[id] = d["a"] as? String } else { since[id] = DB.num(x) }
        }
        ablageSince = since; ablageAcct = accs
        loaded = true
    }

    static func key(_ mail: String) -> String {
        mail.lowercased().replacingOccurrences(of: ".", with: ",").replacingOccurrences(of: "#", with: "_").replacingOccurrences(of: "$", with: "_")
            .replacingOccurrences(of: "[", with: "_").replacingOccurrences(of: "]", with: "_").replacingOccurrences(of: "/", with: "_")
    }
    static func unkey(_ k: String) -> String { k.replacingOccurrences(of: ",", with: ".") }

    // MARK: Zwischenspeicher (offline zuletzt geladene Listen zeigen)

    private var cacheURL: URL { FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("mail-\(uid).json") }
    @ObservationIgnored private var cacheTask: Task<Void, Never>?
    private func saveCache() {
        guard !uid.isEmpty else { return }
        cacheTask?.cancel()
        let data = lists, url = cacheURL
        cacheTask = Task.detached(priority: .background) {
            try? await Task.sleep(nanoseconds: 800_000_000)
            if let d = try? JSONEncoder().encode(data) { try? d.write(to: url) }
        }
    }
    private func loadCache() {
        if let d = try? Data(contentsOf: cacheURL), let l = try? JSONDecoder().decode([String: [MailItem]].self, from: d) { lists = l }
    }

    // MARK: Einstellungen

    func setAuto(_ on: Bool) { auto = on; ref.child("settings/auto").put(on) }
    func setAI(_ on: Bool) { useAI = on; ref.child("settings/ai").put(on) }
    func setDays(_ d: Int) { ablageDays = d; ref.child("settings/days").put(d) }
    func setClientID(_ c: String) {
        let v = c.trimmingCharacters(in: .whitespacesAndNewlines)
        clientID = v; UserDefaults.standard.set(v, forKey: "mail.clientID"); ref.child("settings/clientId").put(v.isEmpty ? nil : v)
    }

    func connected(_ mail: String) {
        accounts = Gmail.accounts
        labelsChecked = false
        Task { await refreshAll() }
    }

    func signOut(_ acct: String) async {
        await Gmail.shared.signOut(acct)
        accounts = Gmail.accounts
        if accountFilter == acct { accountFilter = nil }
        for k in lists.keys { lists[k]?.removeAll { $0.acct == acct } }
        unreadCount = [:]
        await refreshCounts()
    }

    // MARK: Labels in allen Konten

    @ObservationIgnored private var labelsChecked = false
    @ObservationIgnored private var filtersSynced = false

    /// in jedem Konto die Labels der Gruppen und der Ablage sicherstellen
    func ensureLabels(force: Bool = false) async {
        guard force || !labelsChecked else { return }
        labelsChecked = true
        for a in accounts {
            for g in groups where g.labels[a] == nil {
                if let id = try? await Gmail.shared.ensureLabel(a, labelName(g)) {
                    ref.child("groups/\(g.id)/labels/\(Self.ak(a))").put(id)
                    if let i = groups.firstIndex(where: { $0.id == g.id }) { groups[i].labels[a] = id }
                }
            }
        }
    }

    private func ablageLabel(_ a: String) async throws -> String {
        if let l = ablageLabels[a] { return l }
        let l = try await Gmail.shared.ensureLabel(a, "Ours/Ablage")
        ablageLabels[a] = l; ref.child("settings/ablage/\(Self.ak(a))").put(l)
        return l
    }

    // MARK: Gruppen

    func saveGroup(_ g: MailGroup, isNew: Bool) async {
        var g = g
        let old = group(g.id)
        let oldLabel = old.map { labelName($0) }
        let kids = old.map { children(of: $0) } ?? []
        let oldKidLabels = kids.map { labelName($0) }
        // neuen Stand eintragen, damit labelName den neuen Oberordner/Namen kennt
        if let i = groups.firstIndex(where: { $0.id == g.id }) { groups[i] = g } else { groups.append(g) }
        for a in accounts {
            do {
                // Label umbenennen statt neu anlegen, damit die Mails darin bleiben
                if let l = g.labels[a], let oldLabel, oldLabel != labelName(g) {
                    _ = try await Gmail.shared.patch(a, "/labels/\(l)", ["name": labelName(g)])
                } else {
                    g.labels[a] = try await Gmail.shared.ensureLabel(a, labelName(g), rename: oldLabel)
                }
                // Unterordner mitziehen, wenn der Oberordner umbenannt wurde
                for (k, oldK) in zip(kids, oldKidLabels) where oldK != labelName(k) {
                    if let kl = k.labels[a] { _ = try? await Gmail.shared.patch(a, "/labels/\(kl)", ["name": labelName(k)]) }
                }
            } catch { self.error = error.localizedDescription }
        }
        let siblings = groups.filter { $0.parent == g.parent && $0.id != g.id }.count
        var v: [String: Any] = ["name": g.name, "color": g.color, "symbol": g.symbol, "hint": g.hint, "order": isNew ? Double(siblings) : g.order]
        if let p = g.parent { v["parent"] = p }
        v["labels"] = g.labels.reduce(into: [String: String]()) { $0[Self.ak($1.key)] = $1.value }
        ref.child("groups/\(g.id)").put(v)
        if let i = groups.firstIndex(where: { $0.id == g.id }) { groups[i] = g }
    }

    /// Gruppe löschen: ihre Mails (und die ihrer Unterordner) kommen zurück in den Eingang, die Labels verschwinden aus Gmail
    func deleteGroup(_ g: MailGroup) async {
        for k in children(of: g) { await deleteGroup(k) }
        for (a, l) in g.labels where accounts.contains(a) {
            do {
                var token: String? = nil, ids: [String] = []
                repeat { let r = try await Gmail.shared.list(a, label: l, q: nil, pageToken: token, max: 500); ids += r.0; token = r.1 } while token != nil && ids.count < 2000
                try await Gmail.shared.modify(a, ids, add: ["INBOX"], remove: [l])
                try await Gmail.shared.delete(a, "/labels/\(l)")
            } catch { self.error = error.localizedDescription }
        }
        ref.child("groups/\(g.id)").drop()
        for (s, gid) in senders where gid == g.id { forgetSender(s) }
        groups.removeAll { $0.id == g.id }
        lists["g-" + g.id] = nil
    }

    func moveGroup(from: IndexSet, to: Int) {
        var l = topGroups; l.move(fromOffsets: from, toOffset: to)
        for (i, g) in l.enumerated() { ref.child("groups/\(g.id)/order").put(Double(i)) }
        for (i, g) in l.enumerated() { if let j = groups.firstIndex(where: { $0.id == g.id }) { groups[j].order = Double(i) } }
    }

    func forgetSender(_ s: String) {
        senders[s] = nil; ref.child("senders/\(Self.key(s))").drop()
        Task { await removeFilters(sender: s) }
    }

    // MARK: Filter bei Google (sortieren auch, wenn die App zu ist)

    var useFilters = true
    var filterScopeMissing: Set<String> = []   // Konten, die neu verbunden werden müssen
    var filterBusy = false
    /// Konto → Absender → Filter-ID
    var filterIDs: [String: [String: String]] = [:]

    func setFilters(_ on: Bool) {
        useFilters = on; ref.child("settings/filters").put(on)
        Task { if on { await syncFilters() } else { for s in senders.keys { await removeFilters(sender: s) } } }
    }

    /// Filter „von Absender → Label der Gruppe, nicht in den Eingang“ in allen Konten anlegen
    func ensureFilters(sender: String, group g: MailGroup) async {
        for a in accounts {
            guard let label = g.labels[a] else { continue }
            if let old = filterIDs[a]?[sender] { try? await Gmail.shared.delete(a, "/settings/filters/\(old)") }
            do {
                let d = try await Gmail.shared.post(a, "/settings/filters", ["criteria": ["from": sender], "action": ["addLabelIds": [label], "removeLabelIds": ["INBOX"]]])
                if let id = d["id"] as? String { filterIDs[a, default: [:]][sender] = id; ref.child("filters/\(Self.ak(a))/\(Self.key(sender))").put(id) }
                filterScopeMissing.remove(a)
            } catch {
                let t = error.localizedDescription
                if t.contains("verweigert") || t.lowercased().contains("scope") || t.lowercased().contains("insufficient") { filterScopeMissing.insert(a) }
                else if t.lowercased().contains("exists") {
                    // gibt es schon (z. B. von einem anderen Gerät): ID suchen
                    if let all = try? await Gmail.shared.get(a, "/settings/filters"), let list = all["filter"] as? [[String: Any]],
                       let hit = list.first(where: { DB.dict($0["criteria"])["from"] as? String == sender }), let id = hit["id"] as? String {
                        filterIDs[a, default: [:]][sender] = id; ref.child("filters/\(Self.ak(a))/\(Self.key(sender))").put(id)
                    }
                }
            }
        }
    }

    func removeFilters(sender: String) async {
        for a in accounts {
            guard let id = filterIDs[a]?[sender] else { continue }
            try? await Gmail.shared.delete(a, "/settings/filters/\(id)")
            filterIDs[a]?[sender] = nil; ref.child("filters/\(Self.ak(a))/\(Self.key(sender))").drop()
        }
    }

    /// für alle gelernten Absender fehlende Filter anlegen
    func syncFilters() async {
        guard useFilters, !filterBusy else { return }
        filterBusy = true; defer { filterBusy = false }
        for (s, gid) in senders {
            guard let g = group(gid) else { continue }
            if accounts.allSatisfy({ filterIDs[$0]?[s] != nil || g.labels[$0] == nil }) { continue }
            await ensureFilters(sender: s, group: g)
        }
    }

    // MARK: Listen laden

    /// Label bzw. Suche einer Liste in einem Konto
    private func target(_ box: MailBox, _ a: String) -> (String?, String?)? {
        switch box {
        case .inbox: return ("INBOX", nil)
        case .group(let id): return group(id)?.labels[a].map { ($0, nil) }
        case .ablage: return ablageLabels[a].map { ($0, nil) }
        case .all: return (nil, "-in:spam -in:trash -in:sent -in:drafts")
        }
    }

    func items(_ box: MailBox) -> [MailItem] {
        let l = lists[box.id] ?? []
        return accountFilter == nil ? l : l.filter { $0.acct == accountFilter }
    }
    func hasMore(_ box: MailBox) -> Bool { shownAccounts.contains { next["\(box.id)|\($0)"] != nil } }

    func load(_ box: MailBox, more: Bool = false, search: String? = nil) async {
        guard !accounts.isEmpty else { return }
        let key = search.map { "q-" + $0 } ?? box.id
        guard !loading.contains(key) else { return }
        loading.insert(key); defer { loading.remove(key) }
        let known = Dictionary(lists.values.flatMap { $0 }.map { ("\($0.acct)|\($0.id)", $0) }, uniquingKeysWith: { a, _ in a })
        var all: [MailItem] = [], failed: String?
        for a in accounts {
            let nk = "\(key)|\(a)"
            if more && next[nk] == nil { continue }
            let tgt: (String?, String?)? = search != nil ? (nil, search) : target(box, a)
            guard let tgt else { continue }
            let (label, q0) = tgt
            do {
                let (ids, tok) = try await Gmail.shared.list(a, label: label, q: q0, pageToken: more ? next[nk] : nil)
                let fetched = await withTaskGroup(of: MailItem?.self) { tg -> [MailItem] in
                    var out: [MailItem] = [], it = ids.makeIterator(), running = 0
                    func add(_ id: String) {
                        if let k = known["\(a)|\(id)"], !more { tg.addTask { k }; return }   // Kopfdaten schon bekannt (Labels kommen beim nächsten Laden neu)
                        tg.addTask { (try? await Gmail.shared.metadata(a, id)).flatMap { MailItem.parse($0, acct: a) } }
                    }
                    while running < 8, let id = it.next() { add(id); running += 1 }
                    while let r = await tg.next() { if let r { out.append(r) }; if let id = it.next() { add(id) } }
                    return out
                }
                all += fetched
                next[nk] = tok
            } catch { failed = "\(a): \(error.localizedDescription)" }
        }
        all.sort { $0.date > $1.date }
        if more { lists[key] = ((lists[key] ?? []) + all).sorted { $0.date > $1.date } } else { lists[key] = all }
        error = failed
    }

    func refreshCounts() async {
        var c: [String: Int] = [:]
        for a in shownAccounts {
            var ls: [(String, String)] = [("inbox", "INBOX")]
            for g in groups { if let l = g.labels[a] { ls.append(("g-" + g.id, l)) } }
            if let l = ablageLabels[a] { ls.append(("ablage", l)) }
            for (k, l) in ls {
                if let d = try? await Gmail.shared.label(a, l) {
                    c[k, default: 0] += Int(DB.num(d["messagesUnread"]))
                    if k == "ablage" { c["ablageTotal", default: 0] += Int(DB.num(d["messagesTotal"])) }
                }
            }
        }
        unreadCount = c
    }

    /// Eingang laden, automatisch sortieren, alte Ablage löschen, Zähler holen
    func refreshAll() async {
        accounts = Gmail.accounts
        guard !accounts.isEmpty else { return }
        await ensureLabels()
        await load(.inbox)
        if auto { await autoSort() }
        if useFilters && !filtersSynced { filtersSynced = true; await syncFilters() }
        await renewPush()
        await cleanAblage()
        await refreshCounts()
    }

    // MARK: Sortieren

    private func byAcct(_ mails: [MailItem]) -> [String: [MailItem]] { Dictionary(grouping: mails, by: \.acct) }
    private func allOurs(_ a: String) -> [String] { groups.compactMap { $0.labels[a] } + (ablageLabels[a].map { [$0] } ?? []) }

    /// Mails in eine Gruppe legen (aus dem Eingang heraus). learn: künftige Mails dieses Absenders auch dorthin
    func move(_ mails: [MailItem], to g: MailGroup, learn: Bool) async {
        var g = g, moved: [MailItem] = []
        do {
            for (a, ms) in byAcct(mails) {
                if g.labels[a] == nil {
                    let id = try await Gmail.shared.ensureLabel(a, labelName(g))
                    g.labels[a] = id; ref.child("groups/\(g.id)/labels/\(Self.ak(a))").put(id)
                    if let i = groups.firstIndex(where: { $0.id == g.id }) { groups[i].labels[a] = id }
                }
                let l = g.labels[a]!
                let removable = ["INBOX"] + allOurs(a).filter { $0 != l }
                try await Gmail.shared.modify(a, ms.map(\.id), add: [l], remove: removable)
                for var m in ms { m.labels = m.labels.filter { !removable.contains($0) } + [l]; moved.append(m) }
            }
            for m in mails { ablageSince[m.id] = nil; ref.child("temp/\(m.id)").drop() }
            if learn {
                for m in mails where !m.fromEmail.isEmpty { senders[m.fromEmail] = g.id; ref.child("senders/\(Self.key(m.fromEmail))").put(g.id) }
                if useFilters { let ss = Set(mails.map(\.fromEmail)).filter { !$0.isEmpty }; let gg = g; Task { for x in ss { await self.ensureFilters(sender: x, group: gg) } } }
            }
            removeLocal(mails)
            lists["g-" + g.id] = (moved + (lists["g-" + g.id] ?? [])).sorted { $0.date > $1.date }
            info = mails.count == 1 ? "In „\(g.name)“ verschoben" : "\(mails.count) Mails in „\(g.name)“ verschoben"
        } catch { self.error = error.localizedDescription }
    }

    /// In die Ablage (nur von Hand): wird nach X Tagen gelöscht
    func toAblage(_ mails: [MailItem]) async {
        do {
            for (a, ms) in byAcct(mails) {
                let l = try await ablageLabel(a)
                try await Gmail.shared.modify(a, ms.map(\.id), add: [l], remove: ["INBOX"] + groups.compactMap { $0.labels[a] })
            }
            for m in mails { ablageSince[m.id] = DB.nowMs; ablageAcct[m.id] = m.acct; ref.child("temp/\(m.id)").put(["at": DB.nowMs, "a": m.acct]) }
            removeLocal(mails)
            lists["ablage"] = (mails + (lists["ablage"] ?? [])).sorted { $0.date > $1.date }
            info = "In die Ablage gelegt – wird nach \(ablageDays) Tagen gelöscht"
        } catch { self.error = error.localizedDescription }
    }

    /// zurück in den Eingang
    func toInbox(_ mails: [MailItem]) async {
        do {
            for (a, ms) in byAcct(mails) { try await Gmail.shared.modify(a, ms.map(\.id), add: ["INBOX"], remove: allOurs(a)) }
            for m in mails { ablageSince[m.id] = nil; ref.child("temp/\(m.id)").drop() }
            // selbst zurückgeholt: nicht wieder automatisch wegsortieren
            var keep = UserDefaults.standard.stringArray(forKey: "mail.keep.\(uid)") ?? []
            keep += mails.map(\.id); UserDefaults.standard.set(Array(keep.suffix(2000)), forKey: "mail.keep.\(uid)")
            removeLocal(mails)
            lists["inbox"] = (mails + (lists["inbox"] ?? [])).sorted { $0.date > $1.date }
        } catch { self.error = error.localizedDescription }
    }

    func archive(_ mails: [MailItem]) async {
        do {
            for (a, ms) in byAcct(mails) { try await Gmail.shared.modify(a, ms.map(\.id), remove: ["INBOX"]) }
            lists["inbox"]?.removeAll { m in mails.contains { $0.id == m.id } }
            info = "Archiviert"
        } catch { self.error = error.localizedDescription }
    }

    func trash(_ mails: [MailItem]) async {
        do {
            for m in mails { try await Gmail.shared.trash(m.acct, m.id); ref.child("temp/\(m.id)").drop() }
            removeLocal(mails)
            info = "In den Papierkorb gelegt"
        } catch { self.error = error.localizedDescription }
    }

    func setRead(_ m: MailItem, _ read: Bool) async {
        do {
            try await Gmail.shared.modify(m.acct, [m.id], add: read ? [] : ["UNREAD"], remove: read ? ["UNREAD"] : [])
            for k in lists.keys { if let i = lists[k]?.firstIndex(where: { $0.id == m.id }) {
                if read { lists[k]?[i].labels.removeAll { $0 == "UNREAD" } } else if !(lists[k]?[i].unread ?? true) { lists[k]?[i].labels.append("UNREAD") }
            } }
        } catch { self.error = error.localizedDescription }
        await refreshCounts()
    }

    private func removeLocal(_ mails: [MailItem]) {
        let ids = Set(mails.map(\.id))
        for k in lists.keys { lists[k]?.removeAll { ids.contains($0.id) } }
    }

    /// Ablage: abgelaufene Mails in den Papierkorb
    func cleanAblage() async {
        let limit = DB.nowMs - Double(ablageDays) * 864e5
        let old = ablageSince.filter { $0.value > 0 && $0.value < limit }.map(\.key)
        guard !old.isEmpty else { return }
        var n = 0
        for id in old {
            // Konto bekannt, sonst alle probieren
            let tries = ablageAcct[id].map { [$0] } ?? accounts
            for a in tries where accounts.contains(a) {
                if (try? await Gmail.shared.trash(a, id)) != nil { n += 1; break }
            }
            ablageSince[id] = nil; ref.child("temp/\(id)").drop()
        }
        lists["ablage"]?.removeAll { old.contains($0.id) }
        if n > 0 { info = "\(n) alte \(n == 1 ? "Mail" : "Mails") aus der Ablage gelöscht" }
    }

    func daysLeft(_ m: MailItem) -> Int? {
        guard let since = ablageSince[m.id] else { return nil }
        return max(0, Int(ceil((since + Double(ablageDays) * 864e5 - DB.nowMs) / 864e5)))
    }

    /// Fortschritt beim Sortieren des ganzen Eingangs (geprüft, gesamt, verschoben)
    var bulk: (Int, Int, Int)?

    /// Den kompletten Eingang aller Konten nach den Regeln (und optional Claude) sortieren – auch alte Mails
    func sortWholeInbox() async {
        guard bulk == nil, !groups.isEmpty else { return }
        bulk = (0, 0, 0)
        var checked = 0, moved = 0
        for a in accounts {
            var ids: [String] = [], tok: String? = nil
            repeat {
                guard let r = try? await Gmail.shared.list(a, label: "INBOX", q: nil, pageToken: tok, max: 500) else { break }
                ids += r.0; tok = r.1
                bulk = (checked, (bulk?.1 ?? 0) + r.0.count, moved)
            } while tok != nil && ids.count < 2000
            for chunk in stride(from: 0, to: ids.count, by: 50).map({ Array(ids[$0..<min($0 + 50, ids.count)]) }) {
                let mails = await withTaskGroup(of: MailItem?.self) { tg -> [MailItem] in
                    var out: [MailItem] = [], it = chunk.makeIterator(), n = 0
                    func add(_ id: String) { tg.addTask { (try? await Gmail.shared.metadata(a, id)).flatMap { MailItem.parse($0, acct: a) } } }
                    while n < 8, let id = it.next() { add(id); n += 1 }
                    while let r = await tg.next() { if let r { out.append(r) }; if let id = it.next() { add(id) } }
                    return out
                }
                var plan: [String: [MailItem]] = [:], unknown: [MailItem] = []
                for m in mails { if let g = suggestion(m) { plan[g.id, default: []].append(m) } else { unknown.append(m) } }
                if useAI && !unknown.isEmpty, let res = try? await aiSort(unknown, groups) {
                    for (m, gid) in zip(unknown, res) { if let gid { plan[gid, default: []].append(m) } }
                }
                for (gid, ms) in plan { if let g = group(gid) { await move(ms, to: g, learn: false); moved += ms.count } }
                checked += chunk.count
                bulk = (checked, bulk?.1 ?? checked, moved)
            }
        }
        bulk = nil
        info = moved > 0 ? "\(moved) von \(checked) Mails einsortiert" : "Keine passenden Mails gefunden (\(checked) geprüft)"
        await load(.inbox)
        await refreshCounts()
    }

    /// Vorschlag nach den Regeln: gelernter Absender, sonst Stichwörter der Gruppe
    func suggestion(_ m: MailItem) -> MailGroup? {
        if let gid = senders[m.fromEmail], let g = group(gid) { return g }
        let text = (m.subject + " " + m.fromName + " " + m.fromEmail).lowercased()
        return (sortedGroups.filter { isSub($0) } + topGroups).first { g in g.hint.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
            .contains { $0.count >= 3 && text.contains($0) } }
    }

    /// Mails eines Postfachs nach Absender gebündelt (die meisten zuerst) – zum schnellen Aufräumen
    struct SenderBatch: Identifiable {
        var id: String { email }
        let email: String
        let name: String
        let mails: [MailItem]
        let suggested: MailGroup?
        var unread: Int { mails.filter(\.unread).count }
    }

    func senderBatches(_ box: MailBox) -> [SenderBatch] {
        Dictionary(grouping: items(box), by: \.fromEmail).map { e, ms in
            let sorted = ms.sorted { $0.date > $1.date }
            return SenderBatch(email: e, name: sorted.first?.fromName ?? e, mails: sorted, suggested: sorted.first.flatMap { suggestion($0) })
        }
        .sorted { ($0.mails.count, $0.mails.first?.date ?? 0) > ($1.mails.count, $1.mails.first?.date ?? 0) }
    }

    /// weitere Seiten laden, bis etwa so viele Mails da sind
    func loadMore(_ box: MailBox, upTo n: Int) async {
        var guardN = 0
        while items(box).count < n && hasMore(box) && guardN < 8 { await load(box, more: true); guardN += 1 }
    }

    /// Automatisch sortieren: gelernte Absender → Stichwörter → (optional) Claude. Nie in die Ablage.
    func autoSort() async {
        let sortable = groups
        guard !sortable.isEmpty else { return }
        // Regeln (Absender, Stichwörter) prüfen jedes Mal alle Mails im Eingang – auch alte, sobald es eine passende Regel gibt.
        // Ausnahme: Mails, die du selbst zurück in den Eingang geholt hast. Claude fragt Ours pro Mail nur einmal.
        let keep = Set(UserDefaults.standard.stringArray(forKey: "mail.keep.\(uid)") ?? [])
        var aiDone = Set(UserDefaults.standard.stringArray(forKey: "mail.ai.\(uid)") ?? [])
        let fresh = (lists["inbox"] ?? []).filter { !keep.contains($0.id) }
        guard !fresh.isEmpty else { return }
        var plan: [String: [MailItem]] = [:], unknown: [MailItem] = []
        for m in fresh {
            if let g = suggestion(m) { plan[g.id, default: []].append(m) } else if !aiDone.contains(m.id) { unknown.append(m) }
        }
        if useAI && !unknown.isEmpty {
            do {
                let res = try await aiSort(Array(unknown.prefix(50)), sortable)
                for (m, gid) in zip(unknown.prefix(50), res) { if let gid { plan[gid, default: []].append(m) } }
                for m in unknown.prefix(50) { aiDone.insert(m.id) }
                UserDefaults.standard.set(Array(aiDone.suffix(4000)), forKey: "mail.ai.\(uid)")
                aiError = nil
            } catch { aiError = error.localizedDescription }
        }
        var n = 0
        for (gid, mails) in plan { if let g = group(gid) { await move(mails, to: g, learn: false); n += mails.count } }
        lastSort = Date()
        if n > 0 { info = "\(n) \(n == 1 ? "Mail" : "Mails") automatisch sortiert" }
    }

    // MARK: Sofort-Mitteilungen (Gmail → Pub/Sub → Helfer → Mitteilung)

    var pushOn: Bool { UserDefaults.standard.bool(forKey: "mail.push.\(uid)") }
    var pushTopic: String { UserDefaults.standard.string(forKey: "mail.topic") ?? "projects/ours-514717/topics/ours-gmail" }
    var pushURL: String?
    var pushStatus: [String: String] = [:]     // Konto → Text

    func setPushTopic(_ t: String) { UserDefaults.standard.set(t.trimmingCharacters(in: .whitespaces), forKey: "mail.topic") }

    func loadPushURL() async {
        guard let t = try? await Auth.auth().currentUser?.getIDToken() else { return }
        pushURL = (try? await Helper.post(["mode": "mail-reg", "token": t, "info": true]))?["url"] as? String
    }

    func setPush(_ on: Bool) async {
        UserDefaults.standard.set(on, forKey: "mail.push.\(uid)")
        if on { await renewPush(force: true) } else {
            guard let t = try? await Auth.auth().currentUser?.getIDToken() else { return }
            for a in accounts {
                _ = try? await Helper.post(["mode": "mail-reg", "token": t, "acct": a, "off": true])
                pushStatus[a] = "aus"
            }
        }
    }

    /// Beobachtung bei Gmail anmelden bzw. erneuern (läuft 7 Tage) und den Helfer informieren
    func renewPush(force: Bool = false) async {
        guard pushOn, let t = try? await Auth.auth().currentUser?.getIDToken(), let cid = Gmail.clientID else { return }
        for a in accounts {
            let key = "mail.watchExp.\(a)"
            let exp = UserDefaults.standard.double(forKey: key)
            if !force && exp - DB.nowMs > 2 * 864e5 { continue }
            do {
                let (hid, until) = try await Gmail.shared.watch(a, topic: pushTopic)
                guard let r = Gmail.refreshToken(a) else { continue }
                let d = try await Helper.post(["mode": "mail-reg", "token": t, "acct": a, "refresh": r, "clientId": cid, "historyId": hid])
                if let u = d["url"] as? String { pushURL = u }
                UserDefaults.standard.set(until, forKey: key)
                pushStatus[a] = "an · bis \(Date(timeIntervalSince1970: until / 1000).formatted(.dateTime.day().month()))"
            } catch {
                let e = error.localizedDescription
                pushStatus[a] = e.contains("Unbekannte") ? "Helfer in Cloudflare noch nicht aktualisiert"
                    : (e.lowercased().contains("topic") || e.contains("not found") || e.contains("verweigert")) ? "Pub/Sub noch nicht eingerichtet (siehe unten)" : e
            }
        }
    }

    var lastSort: Date?
    var aiError: String?

    private func aiSort(_ mails: [MailItem], _ gs: [MailGroup]) async throws -> [String?] {
        guard let user = Auth.auth().currentUser else { return [] }
        let token = try await user.getIDToken()
        let d = try await Helper.post(["mode": "mail-sort", "token": token,
                                       "groups": gs.map { ["id": $0.id, "name": self.displayName($0), "hint": $0.hint] },
                                       "items": mails.prefix(50).map { ["from": "\($0.fromName) <\($0.fromEmail)>", "subject": $0.subject, "snippet": String($0.snippet.prefix(160))] }])
        let out = (d["groups"] as? [Any]) ?? []
        return mails.indices.map { i in i < out.count ? (out[i] as? String).flatMap { id in gs.contains { $0.id == id } ? id : nil } : nil }
    }

    // MARK: Mail lesen

    struct Body { let html: String; let to: String; let attachments: [String] }

    func body(_ m: MailItem) async throws -> Body {
        let d = try await Gmail.shared.full(m.acct, m.id)
        let payload = DB.dict(d["payload"])
        var html: String?, text: String?, atts: [String] = []
        func walk(_ p: [String: Any]) {
            let mime = p["mimeType"] as? String ?? ""
            if let fn = p["filename"] as? String, !fn.isEmpty { atts.append(fn) }
            if let data = DB.dict(p["body"])["data"] as? String, let s = Self.b64(data) {
                if mime == "text/html" && html == nil { html = s } else if mime == "text/plain" && text == nil { text = s }
            }
            for c in (p["parts"] as? [[String: Any]]) ?? [] { walk(c) }
        }
        walk(payload)
        let headers = (payload["headers"] as? [[String: Any]]) ?? []
        let to = headers.first { ($0["name"] as? String)?.lowercased() == "to" }?["value"] as? String ?? ""
        let shown = html ?? "<pre style=\"white-space:pre-wrap;font:inherit\">" + (text ?? m.snippet).replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;") + "</pre>"
        if m.unread { await setRead(m, true) }
        return Body(html: shown, to: to, attachments: atts)
    }

    static func b64(_ s: String) -> String? {
        var t = s.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while t.count % 4 != 0 { t += "=" }
        guard let d = Data(base64Encoded: t) else { return nil }
        return String(data: d, encoding: .utf8) ?? String(data: d, encoding: .isoLatin1)
    }
}
