import SwiftUI
import FirebaseDatabase
import FirebaseAuth

/// Eine Mail in der Liste (Kopfdaten)
struct MailItem: Identifiable, Hashable, Codable {
    let id: String
    var thread: String
    var fromName: String
    var fromEmail: String
    var subject: String
    var snippet: String
    var date: Double          // ms
    var labels: [String]
    var unread: Bool { labels.contains("UNREAD") }

    static func parse(_ d: [String: Any]) -> MailItem? {
        guard let id = d["id"] as? String else { return nil }
        let headers = ((d["payload"] as? [String: Any])?["headers"] as? [[String: Any]]) ?? []
        func h(_ n: String) -> String { headers.first { ($0["name"] as? String)?.lowercased() == n.lowercased() }?["value"] as? String ?? "" }
        let (name, mail) = Self.splitFrom(h("From"))
        return MailItem(id: id, thread: d["threadId"] as? String ?? id, fromName: name, fromEmail: mail,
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
    var label: String?        // Gmail-Label-ID
    var order: Double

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
    var email: String? = Gmail.connectedEmail
    var groups: [MailGroup] = []
    var auto = false
    var useAI = false
    var ablageDays = 30
    var clientID = UserDefaults.standard.string(forKey: "mail.clientID") ?? ""
    var ablageLabel: String?
    var senders: [String: String] = [:]      // Absender → Gruppe (gelernt beim Sortieren)
    var ablageSince: [String: Double] = [:]  // Mail-ID → in die Ablage gelegt am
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

    var sortedGroups: [MailGroup] { groups.sorted { ($0.order, $0.name) < ($1.order, $1.name) } }
    func group(_ id: String) -> MailGroup? { groups.first { $0.id == id } }
    func group(forLabel l: String) -> MailGroup? { groups.first { $0.label == l } }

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
        ablageLabel = s["ablageLabel"] as? String
        groups = DB.dict(v["groups"]).compactMap { id, raw in
            let g = DB.dict(raw)
            guard let n = g["name"] as? String else { return nil }
            return MailGroup(id: id, name: n, color: g["color"] as? String ?? "#2F72C4", symbol: g["symbol"] as? String ?? "tray.full.fill",
                             hint: g["hint"] as? String ?? "", label: g["label"] as? String, order: DB.num(g["order"]))
        }
        senders = DB.dict(v["senders"]).compactMapValues { $0 as? String }.reduce(into: [:]) { $0[Self.unkey($1.key)] = $1.value }
        ablageSince = DB.dict(v["temp"]).mapValues { DB.num($0) }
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
        email = mail
        Task { await refreshAll() }
    }

    func signOut() async {
        await Gmail.shared.signOut()
        email = nil; lists = [:]; unreadCount = [:]
    }

    // MARK: Gruppen

    func saveGroup(_ g: MailGroup, isNew: Bool) async {
        var g = g
        do {
            let all = try await Gmail.shared.labels()
            let name = "Ours/" + g.name
            if let l = g.label, all.contains(where: { $0["id"] as? String == l }) {
                if let old = all.first(where: { $0["id"] as? String == l }), old["name"] as? String != name { _ = try await Gmail.shared.patch("/labels/\(l)", ["name": name]) }
            } else if let ex = all.first(where: { $0["name"] as? String == name }) {
                g.label = ex["id"] as? String
            } else {
                g.label = try await Gmail.shared.createLabel(name)
            }
        } catch { self.error = error.localizedDescription }
        var v: [String: Any] = ["name": g.name, "color": g.color, "symbol": g.symbol, "hint": g.hint, "order": isNew ? Double(groups.count) : g.order]
        if let l = g.label { v["label"] = l }
        ref.child("groups/\(g.id)").put(v)
        if let i = groups.firstIndex(where: { $0.id == g.id }) { groups[i] = g } else { groups.append(g) }
    }

    /// Gruppe löschen: ihre Mails kommen zurück in den Eingang, das Label verschwindet aus Gmail
    func deleteGroup(_ g: MailGroup) async {
        if let l = g.label {
            do {
                var token: String? = nil, ids: [String] = []
                repeat { let r = try await Gmail.shared.list(label: l, q: nil, pageToken: token, max: 500); ids += r.0; token = r.1 } while token != nil && ids.count < 2000
                try await Gmail.shared.modify(ids, add: ["INBOX"], remove: [l])
                try await Gmail.shared.delete("/labels/\(l)")
            } catch { self.error = error.localizedDescription }
        }
        ref.child("groups/\(g.id)").drop()
        for (s, gid) in senders where gid == g.id { ref.child("senders/\(Self.key(s))").drop() }
        groups.removeAll { $0.id == g.id }
        lists["g-" + g.id] = nil
    }

    func moveGroup(from: IndexSet, to: Int) {
        var l = sortedGroups; l.move(fromOffsets: from, toOffset: to)
        for (i, g) in l.enumerated() { ref.child("groups/\(g.id)/order").put(Double(i)) }
        groups = l.enumerated().map { var g = $0.element; g.order = Double($0.offset); return g }
    }

    func forgetSender(_ s: String) { senders[s] = nil; ref.child("senders/\(Self.key(s))").drop() }

    // MARK: Listen laden

    private func target(_ box: MailBox) -> (String?, String?) {
        switch box {
        case .inbox: return ("INBOX", nil)
        case .group(let id): return (group(id)?.label, nil)
        case .ablage: return (ablageLabel, nil)
        case .all: return (nil, "-in:spam -in:trash")
        }
    }

    func items(_ box: MailBox) -> [MailItem] { lists[box.id] ?? [] }

    func load(_ box: MailBox, more: Bool = false, search: String? = nil) async {
        guard email != nil else { return }
        let key = search.map { "q-" + $0 } ?? box.id
        guard !loading.contains(key) else { return }
        let (label, q0) = target(box)
        if label == nil && q0 == nil && search == nil { lists[key] = []; return }
        loading.insert(key); defer { loading.remove(key) }
        do {
            let (ids, tok) = try await Gmail.shared.list(label: search == nil ? label : nil, q: search ?? q0, pageToken: more ? next[key] : nil)
            let known = Dictionary(uniqueKeysWithValues: lists.values.flatMap { $0 }.map { ($0.id, $0) })
            let fetched = await withTaskGroup(of: MailItem?.self) { tg -> [MailItem] in
                var out: [MailItem] = [], running = 0, it = ids.makeIterator()
                func add(_ id: String) { tg.addTask { (try? await Gmail.shared.metadata(id)).flatMap(MailItem.parse) } }
                while running < 8, let id = it.next() { add(id); running += 1 }
                while let r = await tg.next() {
                    if let r { out.append(r) }
                    if let id = it.next() { add(id) }
                }
                return out
            }
            var map = Dictionary(uniqueKeysWithValues: fetched.map { ($0.id, $0) })
            for id in ids where map[id] == nil { map[id] = known[id] }
            let list = ids.compactMap { map[$0] }
            lists[key] = more ? (lists[key] ?? []) + list : list
            next[key] = tok
            error = nil
        } catch { self.error = error.localizedDescription }
    }

    func refreshCounts() async {
        var ls: [(String, String)] = [("inbox", "INBOX")]
        for g in groups { if let l = g.label { ls.append(("g-" + g.id, l)) } }
        if let a = ablageLabel { ls.append(("ablage", a)) }
        for (k, l) in ls {
            if let d = try? await Gmail.shared.label(l) {
                unreadCount[k] = Int(DB.num(d["messagesUnread"]))
                if k == "ablage" { unreadCount["ablageTotal"] = Int(DB.num(d["messagesTotal"])) }
            }
        }
    }

    /// Eingang laden, automatisch sortieren, alte Ablage löschen, Zähler holen
    func refreshAll() async {
        guard email != nil else { return }
        await load(.inbox)
        if auto { await autoSort() }
        await cleanAblage()
        await refreshCounts()
    }

    // MARK: Sortieren

    /// Mails in eine Gruppe legen (aus dem Eingang heraus). learn: künftige Mails dieses Absenders auch dorthin
    func move(_ mails: [MailItem], to g: MailGroup, learn: Bool) async {
        guard let l = g.label else { error = "Diese Gruppe hat noch kein Gmail-Label. Öffne sie einmal und sichere sie neu."; return }
        let removable = ["INBOX"] + groups.compactMap(\.label).filter { $0 != l } + (ablageLabel.map { [$0] } ?? [])
        do {
            try await Gmail.shared.modify(mails.map(\.id), add: [l], remove: removable)
            for m in mails { ablageSince[m.id] = nil; ref.child("temp/\(m.id)").drop() }
            if learn { for m in mails where !m.fromEmail.isEmpty { senders[m.fromEmail] = g.id; ref.child("senders/\(Self.key(m.fromEmail))").put(g.id) } }
            removeLocal(mails)
            var moved = mails; for i in moved.indices { moved[i].labels = moved[i].labels.filter { !removable.contains($0) } + [l] }
            lists["g-" + g.id] = (moved + (lists["g-" + g.id] ?? [])).sorted { $0.date > $1.date }
            info = mails.count == 1 ? "In „\(g.name)“ verschoben" : "\(mails.count) Mails in „\(g.name)“ verschoben"
        } catch { self.error = error.localizedDescription }
    }

    /// In die Ablage (nur von Hand): wird nach X Tagen gelöscht
    func toAblage(_ mails: [MailItem]) async {
        do {
            if ablageLabel == nil {
                let all = try await Gmail.shared.labels()
                let l = all.first(where: { $0["name"] as? String == "Ours/Ablage" })?["id"] as? String ?? (try await Gmail.shared.createLabel("Ours/Ablage"))
                ablageLabel = l; ref.child("settings/ablageLabel").put(l)
            }
            guard let a = ablageLabel else { return }
            try await Gmail.shared.modify(mails.map(\.id), add: [a], remove: ["INBOX"] + groups.compactMap(\.label))
            for m in mails { ablageSince[m.id] = DB.nowMs; ref.child("temp/\(m.id)").put(DB.nowMs) }
            removeLocal(mails)
            lists["ablage"] = (mails + (lists["ablage"] ?? [])).sorted { $0.date > $1.date }
            info = "In die Ablage gelegt – wird nach \(ablageDays) Tagen gelöscht"
        } catch { self.error = error.localizedDescription }
    }

    /// zurück in den Eingang
    func toInbox(_ mails: [MailItem]) async {
        do {
            try await Gmail.shared.modify(mails.map(\.id), add: ["INBOX"], remove: groups.compactMap(\.label) + (ablageLabel.map { [$0] } ?? []))
            for m in mails { ablageSince[m.id] = nil; ref.child("temp/\(m.id)").drop() }
            removeLocal(mails)
            lists["inbox"] = (mails + (lists["inbox"] ?? [])).sorted { $0.date > $1.date }
        } catch { self.error = error.localizedDescription }
    }

    func archive(_ mails: [MailItem]) async {
        do {
            try await Gmail.shared.modify(mails.map(\.id), remove: ["INBOX"])
            lists["inbox"]?.removeAll { m in mails.contains { $0.id == m.id } }
            info = "Archiviert"
        } catch { self.error = error.localizedDescription }
    }

    func trash(_ mails: [MailItem]) async {
        do {
            for m in mails { try await Gmail.shared.trash(m.id); ref.child("temp/\(m.id)").drop() }
            removeLocal(mails)
            info = "In den Papierkorb gelegt"
        } catch { self.error = error.localizedDescription }
    }

    func setRead(_ m: MailItem, _ read: Bool) async {
        do {
            try await Gmail.shared.modify([m.id], add: read ? [] : ["UNREAD"], remove: read ? ["UNREAD"] : [])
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
            do { try await Gmail.shared.trash(id); n += 1 } catch {}
            ablageSince[id] = nil; ref.child("temp/\(id)").drop()
        }
        lists["ablage"]?.removeAll { old.contains($0.id) }
        if n > 0 { info = "\(n) alte \(n == 1 ? "Mail" : "Mails") aus der Ablage gelöscht" }
    }

    func daysLeft(_ m: MailItem) -> Int? {
        guard let since = ablageSince[m.id] else { return nil }
        return max(0, Int(ceil((since + Double(ablageDays) * 864e5 - DB.nowMs) / 864e5)))
    }

    /// Automatisch sortieren: gelernte Absender → Stichwörter → (optional) Claude. Nie in die Ablage.
    func autoSort() async {
        let sortable = groups.filter { $0.label != nil }
        guard !sortable.isEmpty else { return }
        var done = Set(UserDefaults.standard.stringArray(forKey: "mail.sorted.\(uid)") ?? [])
        let fresh = items(.inbox).filter { !done.contains($0.id) }
        guard !fresh.isEmpty else { return }
        var plan: [String: [MailItem]] = [:], unknown: [MailItem] = []
        for m in fresh {
            if let gid = senders[m.fromEmail], sortable.contains(where: { $0.id == gid }) { plan[gid, default: []].append(m); continue }
            let text = (m.subject + " " + m.fromName + " " + m.fromEmail).lowercased()
            if let g = sortable.first(where: { g in g.hint.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
                .contains { $0.count >= 3 && text.contains($0) } }) { plan[g.id, default: []].append(m); continue }
            unknown.append(m)
        }
        if useAI && !unknown.isEmpty {
            if let res = try? await aiSort(unknown, sortable) {
                for (m, gid) in zip(unknown, res) { if let gid { plan[gid, default: []].append(m) } }
            }
        }
        var n = 0
        for (gid, mails) in plan { if let g = group(gid) { await move(mails, to: g, learn: false); n += mails.count } }
        for m in fresh { done.insert(m.id) }
        UserDefaults.standard.set(Array(done.suffix(3000)), forKey: "mail.sorted.\(uid)")
        if n > 0 { info = "\(n) \(n == 1 ? "Mail" : "Mails") automatisch sortiert" }
    }

    private func aiSort(_ mails: [MailItem], _ gs: [MailGroup]) async throws -> [String?] {
        guard let user = Auth.auth().currentUser else { return [] }
        let token = try await user.getIDToken()
        let d = try await Helper.post(["mode": "mail-sort", "token": token,
                                       "groups": gs.map { ["id": $0.id, "name": $0.name, "hint": $0.hint] },
                                       "items": mails.prefix(50).map { ["from": "\($0.fromName) <\($0.fromEmail)>", "subject": $0.subject, "snippet": String($0.snippet.prefix(160))] }])
        let out = (d["groups"] as? [Any]) ?? []
        return mails.indices.map { i in i < out.count ? (out[i] as? String).flatMap { id in gs.contains { $0.id == id } ? id : nil } : nil }
    }

    // MARK: Mail lesen

    struct Body { let html: String; let to: String; let attachments: [String] }

    func body(_ m: MailItem) async throws -> Body {
        let d = try await Gmail.shared.full(m.id)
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
