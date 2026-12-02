import Foundation
import Observation
import SwiftUI
import FirebaseDatabase

/// Rolle in einer Gruppe.
/// Familie: Eltern verwalten alles, Erwachsene (z. B. Oma) sehen alles außer „nur Eltern“, Kinder keine gemeinsamen Finanzen.
/// Paar, WG, Freunde: alle sind gleichberechtigte Mitglieder (gespeichert als „adult“).
enum GroupRole: String, CaseIterable, Identifiable {
    case parent, adult, child
    var id: String { rawValue }
    func label(_ kind: GroupKind) -> String {
        guard kind == .family else { return "Mitglied" }
        switch self { case .parent: return "Elternteil"; case .adult: return "Erwachsener"; case .child: return "Kind" }
    }
    var symbol: String { self == .parent ? "person.2.fill" : self == .adult ? "person.fill" : "figure.child" }
    var order: Int { self == .parent ? 0 : self == .adult ? 1 : 2 }
}

enum GroupKind: String, CaseIterable, Identifiable {
    case couple, family, flat, friends
    var id: String { rawValue }
    var label: String {
        switch self {
        case .couple: "Paar"
        case .family: "Familie"
        case .flat: "WG"
        case .friends: "Freunde"
        }
    }
    var symbol: String {
        switch self {
        case .couple: "heart.fill"
        case .family: "figure.2.and.child.holdinghands"
        case .flat: "house.fill"
        case .friends: "person.3.fill"
        }
    }
    var suggestedName: String {
        switch self {
        case .couple: "Wir zwei"
        case .family: "Familie"
        case .flat: "WG"
        case .friends: "Freunde"
        }
    }
}

/// Bereiche, die eine Gruppe teilen kann (gleiche Namen wie auf der Webseite)
enum SpaceType {
    static let label: [String: String] = [
        "calendar": "Kalender", "chores": "Haushalt", "recipes": "Rezepte", "trips": "Reisen",
        "budget": "Gemeinsame Ausgaben", "shopping": "Einkaufslisten", "pocket": "Kinder-Konto", "gym": "Gym",
    ]
    static let symbol: [String: String] = [
        "calendar": "calendar", "chores": "house.fill", "recipes": "fork.knife", "trips": "airplane",
        "budget": "eurosign.circle.fill", "shopping": "cart.fill", "pocket": "banknote.fill", "gym": "dumbbell.fill",
    ]
    /// Diese Bereiche sehen nur Erwachsene
    static let adultsOnly: Set<String> = ["budget"]
    /// Diese Bereiche kann man aus der Webseite in eine Gruppe übernehmen
    static let importable = ["calendar", "chores", "recipes", "trips", "budget"]
    /// Was eine Gruppe teilen kann (Reihenfolge in den Gruppen-Einstellungen)
    static let shareable = ["calendar", "shopping", "recipes", "chores", "budget", "trips", "gym"]
    static let shareHint: [String: String] = [
        "calendar": "Gemeinsame Termine in einem eigenen Kalender",
        "shopping": "Einkaufslisten, live für alle",
        "recipes": "Eine gemeinsame Rezeptsammlung",
        "chores": "Aufgaben im Haushalt verteilen",
        "budget": "Gemeinsame Ausgaben – eure privaten Konten bleiben privat",
        "trips": "Reisen mit Packliste und Plan",
        "gym": "Gemeinsamer Trainingsplan und Übungen",
    ]
    /// Seiten, die es in der App schon gibt (andere: „kommt bald“)
    static let inApp: Set<String> = ["calendar", "recipes", "gym", "budget"]
}

struct GroupMember: Identifiable, Hashable {
    let id: String
    var name: String
    var role: GroupRole
    var joined: Double
    var color: String? = nil
    var birth: Int? = nil
    var kid: String? = nil        // verbundenes Kinderprofil
}

/// Kinderprofil ohne eigenes Konto (groups/<gid>/kids/<id>): Eltern ordnen Termine, Aufgaben, Taschengeld zu
struct KidProfile: Identifiable, Hashable {
    let id: String
    var name: String
    var color: String?
    var birth: Int?
}

/// Person in einer Familie: Mitglied mit Konto oder Kinderprofil (für „Für wen?“, Farben, Bringen/Abholen)
struct GroupPerson: Identifiable, Hashable {
    let id: String                // uid oder Kinderprofil-ID
    var name: String
    var colorHex: String
    var role: GroupRole
    var birth: Int?
    var hasAccount: Bool
    var color: Color { Color(hexString: colorHex) }
    var age: Int? { birth.flatMap { $0 > 1900 ? Calendar.current.component(.year, from: Date()) - $0 : nil } }
    var initials: String { String(name.split(separator: " ").prefix(2).compactMap(\.first)).uppercased() }
}

struct GroupSpace: Identifiable, Hashable {
    var id: String { sid }
    let sid: String
    var type: String
    var adults: Bool
    var owner: String?
    var parents: Bool = false     // nur Eltern (Familie)
}

struct OursGroup: Identifiable, Hashable {
    let id: String
    var name: String
    var kind: GroupKind
    var colorHex: String
    var members: [GroupMember]
    var spaces: [GroupSpace]
    var by: String? = nil
    var kids: [KidProfile] = []
    var state: String? = nil       // Bundesland für Feiertage und Schulferien (z. B. "BY")

    var color: Color { Color(hexString: colorHex) }
    var isFamily: Bool { kind == .family }
    func role(of uid: String) -> GroupRole? { members.first { $0.id == uid }?.role }
    /// kein Kind (Eltern und Erwachsene; in Paar/WG/Freunde alle)
    func isAdult(_ uid: String) -> Bool { let r = role(of: uid); return r == .adult || r == .parent }
    /// darf verwalten: Familie nur Eltern, sonst alle Mitglieder
    func canManage(_ uid: String) -> Bool { isFamily ? role(of: uid) == .parent : isAdult(uid) }

    static func personColor(_ id: String) -> String {
        let h = id.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
        return palette[h % palette.count]
    }
    /// alle Personen der Familie: Mitglieder und Kinderprofile ohne Konto
    var persons: [GroupPerson] {
        var out = members.map { m in
            let k = m.kid.flatMap { id in kids.first { $0.id == id } }
            return GroupPerson(id: m.id, name: m.name, colorHex: m.color ?? k?.color ?? Self.personColor(m.id), role: m.role,
                               birth: m.birth ?? k?.birth, hasAccount: true)
        }
        let linked = Set(members.compactMap(\.kid))
        out += kids.filter { !linked.contains($0.id) }.map {
            GroupPerson(id: $0.id, name: $0.name, colorHex: $0.color ?? Self.personColor($0.id), role: .child, birth: $0.birth, hasAccount: false)
        }
        return out.sorted { ($0.role.order, $0.name.lowercased()) < ($1.role.order, $1.name.lowercased()) }
    }
    /// Person zu einer ID (Kinderprofil, das inzwischen ein Konto hat → das Mitglied)
    func person(_ id: String) -> GroupPerson? {
        let p = persons
        if let x = p.first(where: { $0.id == id }) { return x }
        if let m = members.first(where: { $0.kid == id }) { return p.first { $0.id == m.id } }
        return nil
    }
    /// gleiche Person? (ID des Kinderprofils und des verbundenen Kontos)
    func same(_ a: String, _ b: String) -> Bool { a == b || person(a)?.id == person(b)?.id && person(a) != nil }
    /// Kinder unter 12 dürfen in der Familie nur ansehen (keine Termine anlegen, keine Freunde hinzufügen)
    func mayEdit(_ uid: String) -> Bool {
        guard isFamily, role(of: uid) == .child else { return true }
        return (person(uid)?.age ?? 0) >= 12
    }
    func space(_ type: String, owner: String? = nil) -> GroupSpace? {
        spaces.first { $0.type == type && (owner == nil || $0.owner == owner) }
    }
    var sortedMembers: [GroupMember] {
        members.sorted { ($0.role.order, $0.name.lowercased()) < ($1.role.order, $1.name.lowercased()) }
    }
    var summary: String {
        let n = isFamily ? persons.count : members.count
        return "\(kind.label) · \(n) \(isFamily ? (n == 1 ? "Person" : "Personen") : (n == 1 ? "Mitglied" : "Mitglieder"))"
    }

    static let palette = ["#2F72C4", "#CF4B42", "#3E9E60", "#D98E30", "#9A60BD", "#25A199", "#D04D66", "#5A5BB8"]

    static func parse(id: String, value: Any?) -> OursGroup? {
        let v = DB.dict(value)
        guard !v.isEmpty else { return nil }
        let members = DB.dict(v["members"]).compactMap { uid, raw -> GroupMember? in
            let m = DB.dict(raw)
            let b = Int(DB.num(m["birth"]))
            return GroupMember(id: uid, name: m["name"] as? String ?? "Mitglied",
                               role: GroupRole(rawValue: m["role"] as? String ?? "") ?? .adult,
                               joined: DB.num(m["at"]), color: m["color"] as? String, birth: b > 1900 ? b : nil, kid: m["kid"] as? String)
        }
        let spaces = DB.dict(v["spaceIds"]).map { sid, raw -> GroupSpace in
            let s = DB.dict(raw)
            return GroupSpace(sid: sid, type: s["type"] as? String ?? "", adults: (s["adults"] as? Bool) ?? false,
                              owner: s["owner"] as? String, parents: (s["parents"] as? Bool) ?? false)
        }
        let kids = DB.dict(v["kids"]).compactMap { id, raw -> KidProfile? in
            let k = DB.dict(raw)
            guard let n = k["name"] as? String else { return nil }
            let b = Int(DB.num(k["birth"]))
            return KidProfile(id: id, name: n, color: k["color"] as? String, birth: b > 1900 ? b : nil)
        }
        return OursGroup(id: id, name: v["name"] as? String ?? "Gruppe",
                         kind: GroupKind(rawValue: v["kind"] as? String ?? "") ?? .family,
                         colorHex: v["color"] as? String ?? palette[0],
                         members: members, spaces: spaces, by: v["by"] as? String, kids: kids, state: v["state"] as? String)
    }
}

/// Bereich aus der Webseite, der in eine Gruppe übernommen werden kann
struct ImportCandidate: Identifiable, Hashable {
    var id: String { sid }
    let type: String
    let sid: String
    let people: [String: String]   // uid → Name
}

enum GroupError: LocalizedError {
    case invalidCode, expired, alreadyMember, notAdult, lastAdult
    var errorDescription: String? {
        switch self {
        case .invalidCode: "Zu diesem Code gibt es keine Einladung. Prüf die Schreibweise."
        case .expired: "Diese Einladung ist abgelaufen. Lass dir einen neuen Code schicken."
        case .alreadyMember: "Du bist schon in dieser Gruppe."
        case .notAdult: "Das dürfen nur Eltern bzw. Mitglieder der Gruppe."
        case .lastAdult: "Du bist das einzige Elternteil. Mach zuerst jemand anderen zum Elternteil."
        }
    }
}

/// Alle Gruppen des Nutzers, live aus Firebase (groupIndex/<uid> → groups/<gid>)
@MainActor
@Observable
final class GroupStore {
    var groups: [OursGroup] = []
    var loaded = false
    private(set) var uid = ""
    private var myName = ""
    private var indexHandle: DatabaseHandle?
    private var handles: [String: DatabaseHandle] = [:]
    private var byID: [String: OursGroup] = [:]
    private var db: DatabaseReference { DB.root }

    /// users/<uid>/spaces: welcher Bereich auf meinen Seiten angezeigt wird
    var pointers: [String: String] = [:]
    @ObservationIgnored private var ptrHandle: DatabaseHandle?

    func start(uid: String, name: String) {
        myName = name
        guard self.uid != uid else { return }
        stop()
        self.uid = uid
        ptrHandle = db.child("users/\(uid)/spaces").observe(.value) { [weak self] snap in
            let v = DB.dict(snap.value).compactMapValues { $0 as? String }
            Task { @MainActor in self?.pointers = v }
        }
        let ref = db.child("groupIndex/\(uid)")
        ref.keepSynced(true)
        indexHandle = ref.observe(.value, with: { [weak self] snap in
            let ids = Array(DB.dict(snap.value).keys)
            Task { @MainActor in self?.updateIndex(ids) }
        }, withCancel: { [weak self] _ in
            Task { @MainActor in self?.loaded = true }
        })
    }

    func stop() {
        if let h = indexHandle, !uid.isEmpty { db.child("groupIndex/\(uid)").removeObserver(withHandle: h) }
        for (gid, h) in handles { db.child("groups/\(gid)").removeObserver(withHandle: h) }
        handles = [:]; byID = [:]; groups = []; indexHandle = nil; uid = ""; loaded = false
    }

    func setName(_ name: String) { myName = name }

    private func updateIndex(_ ids: [String]) {
        for gid in handles.keys where !ids.contains(gid) {
            if let h = handles[gid] { db.child("groups/\(gid)").removeObserver(withHandle: h) }
            handles[gid] = nil; byID[gid] = nil
        }
        for gid in ids where handles[gid] == nil {
            let ref = db.child("groups/\(gid)")
            ref.keepSynced(true)
            handles[gid] = ref.observe(.value, with: { [weak self] snap in
                let g = OursGroup.parse(id: gid, value: snap.value)
                Task { @MainActor in self?.apply(gid: gid, group: g) }
            }, withCancel: { [weak self] _ in
                Task { @MainActor in self?.apply(gid: gid, group: nil) }
            })
        }
        loaded = true
        publish()
    }

    private func apply(gid: String, group: OursGroup?) {
        if let group, group.role(of: uid) != nil {
            byID[gid] = group
            // ältere Familien: wer sie angelegt hat, wird Elternteil (vorher gab es nur Erwachsene)
            if group.isFamily, group.by == uid, group.role(of: uid) == .adult, !group.members.contains(where: { $0.role == .parent }) {
                db.child("groups/\(gid)/members/\(uid)/role").put("parent")
            }
            syncAccess(group)
        } else {
            byID[gid] = nil
        }
        publish()
    }

    private func publish() {
        groups = byID.values.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func group(_ id: String) -> OursGroup? { byID[id] }

    // MARK: Zugriff auf die Bereiche der Gruppe

    /// Darf ich diesen Bereich sehen? (Kinder: keine gemeinsamen Finanzen, nur das eigene Konto)
    func canSee(_ s: GroupSpace, in g: OursGroup) -> Bool {
        switch g.role(of: uid) {
        case .parent: return true
        case .adult: return !(g.isFamily && s.parents)
        default: return !s.adults && !s.parents && (s.owner == nil || s.owner == uid || g.members.first { $0.id == uid }?.kid == s.owner)
        }
    }

    /// Einmal pro Bereich: mich selbst in spaces/<sid>/access eintragen (Regel prüft die Gruppen-Mitgliedschaft)
    private func syncAccess(_ g: OursGroup) {
        let uid = self.uid, name = myName, db = self.db
        for s in g.spaces where canSee(s, in: g) {
            let key = "acc.\(uid).\(s.sid)"
            if UserDefaults.standard.bool(forKey: key) { continue }
            db.child("spaces/\(s.sid)/access/\(uid)").setValue("g:\(g.id)") { _, _ in
                // Fehler heißt meist „schon eingetragen“ – beides ist in Ordnung
                UserDefaults.standard.set(true, forKey: key)
                db.child("spaces/\(s.sid)/profiles/\(uid)").merge(["name": name])
                // Webseite: Bereich als Standard setzen, falls dort noch keiner gewählt ist
                let ptr = db.child("users/\(uid)/spaces/\(s.type)")
                ptr.getData { _, snap in
                    if snap?.value as? String == nil, s.type != "pocket", s.type != "shopping" { ptr.put(s.sid) }
                }
            }
        }
    }

    /// Bereich einer Gruppe holen oder (als Erwachsener) neu anlegen
    func ensureSpace(_ type: String, in g: OursGroup, owner: String? = nil) async throws -> String {
        if let s = g.space(type, owner: owner) { return s.sid }
        guard g.canManage(uid) else { throw GroupError.notAdult }
        let sid = DB.randomID()
        try await db.child("spaces/\(sid)/access/\(uid)").setValue("owner")
        try await db.child("spaces/\(sid)/meta").setValue([
            "type": type, "owner": uid, "createdAt": DB.nowMs, "group": g.id, "name": g.name,
        ])
        db.child("spaces/\(sid)/profiles/\(uid)").merge(["name": myName])
        var entry: [String: Any] = ["type": type]
        if SpaceType.adultsOnly.contains(type) {
            entry["adults"] = true
            if g.isFamily { entry["parents"] = true }   // Familienfinanzen: erst nur Eltern, Erwachsene per Freigabe
        }
        if let owner { entry["owner"] = owner }
        try await db.child("groups/\(g.id)/spaceIds/\(sid)").setValue(entry)
        UserDefaults.standard.set(true, forKey: "acc.\(uid).\(sid)")
        return sid
    }

    // MARK: Gruppen anlegen, bearbeiten, verlassen

    @discardableResult
    func create(name: String, kind: GroupKind, color: String) async throws -> String {
        guard let gid = db.child("groups").childByAutoId().key else { throw GroupError.invalidCode }
        let now = DB.nowMs
        try await db.child("groups/\(gid)").setValue([
            "name": String(name.prefix(40)), "kind": kind.rawValue, "color": color, "by": uid, "at": now,
            "members": [uid: ["role": kind == .family ? "parent" : "adult", "name": myName, "at": now]],
        ])
        try await db.child("groupIndex/\(uid)/\(gid)").setValue(true)
        return gid
    }

    func update(_ g: OursGroup, name: String, kind: GroupKind, color: String) {
        var upd: [String: Any] = ["name": String(name.prefix(40)), "kind": kind.rawValue, "color": color]
        // zur Familie gemacht: ich werde Elternteil · keine Familie mehr: Eltern/Kinder werden normale Mitglieder
        if kind == .family && !g.isFamily { upd["members/\(uid)/role"] = "parent" }
        if kind != .family && g.isFamily { for m in g.members where m.role != .adult { upd["members/\(m.id)/role"] = "adult" } }
        db.child("groups/\(g.id)").updateChildValues(upd)
    }

    // MARK: Familie: Personen, Kinderprofile, Freigaben

    func setMember(_ m: GroupMember, in g: OursGroup, color: String?, birth: Int?) {
        db.child("groups/\(g.id)/members/\(m.id)").merge(["color": color ?? NSNull(), "birth": birth ?? NSNull()])
    }

    @discardableResult
    func addKid(to g: OursGroup, name: String, color: String, birth: Int?) -> String {
        let id = "k" + DB.randomID(8).lowercased()
        var v: [String: Any] = ["name": String(name.prefix(30)), "color": color, "by": uid, "at": DB.nowMs]
        if let birth { v["birth"] = birth }
        db.child("groups/\(g.id)/kids/\(id)").put(v)
        return id
    }

    func updateKid(_ k: KidProfile, in g: OursGroup, name: String, color: String, birth: Int?) {
        db.child("groups/\(g.id)/kids/\(k.id)").merge(["name": String(name.prefix(30)), "color": color, "birth": birth ?? NSNull()])
    }

    // MARK: Was die Gruppe teilt

    /// Teilen einschalten: entweder meinen bisherigen Bereich (z. B. meine Rezepte) oder einen neuen, leeren
    func share(_ type: String, in g: OursGroup, useMine: Bool) async throws {
        guard g.canManage(uid) else { throw GroupError.notAdult }
        if g.space(type) != nil { return }
        if useMine, let sid = pointers[type], !groups.contains(where: { $0.space(type)?.sid == sid }) {
            var entry: [String: Any] = ["type": type]
            if SpaceType.adultsOnly.contains(type) { entry["adults"] = true; if g.isFamily { entry["parents"] = true } }
            db.child("spaces/\(sid)/meta").merge(["group": g.id, "name": g.name])
            db.child("spaces/\(sid)/profiles/\(uid)").merge(["name": myName])
            try await db.child("groups/\(g.id)/spaceIds/\(sid)").setValue(entry)
        } else {
            let sid = try await ensureSpace(type, in: g)
            if pointers[type] == nil, type != "shopping" { db.child("users/\(uid)/spaces/\(type)").put(sid) }
        }
    }

    /// Teilen ausschalten: die anderen sehen den Bereich nicht mehr, die Daten bleiben bei mir
    func unshare(_ s: GroupSpace, in g: OursGroup) {
        guard g.canManage(uid) else { return }
        for m in g.members where m.id != uid { db.child("spaces/\(s.sid)/access/\(m.id)").drop() }
        db.child("groups/\(g.id)/spaceIds/\(s.sid)").drop()
        db.child("spaces/\(s.sid)/meta/group").drop()
        db.child("spaces/\(s.sid)/access/\(uid)").put("owner")
        if pointers[s.type] == nil, s.type != "shopping" { db.child("users/\(uid)/spaces/\(s.type)").put(s.sid) }
    }

    /// geteilten Bereich auf meiner Seite anzeigen (z. B. die gemeinsamen Rezepte statt meiner eigenen)
    func usePointer(_ type: String, _ sid: String) {
        db.child("users/\(uid)/spaces/\(type)").put(sid)
        pointers[type] = sid
    }

    func setState(_ g: OursGroup, _ st: String?) { db.child("groups/\(g.id)/state").put(st) }

    func removeKid(_ k: KidProfile, from g: OursGroup) { db.child("groups/\(g.id)/kids/\(k.id)").drop() }

    /// Familienfinanzen auch für Erwachsene (z. B. Oma) freigeben oder nur für Eltern
    func setParentsOnly(_ s: GroupSpace, in g: OursGroup, _ on: Bool) {
        db.child("groups/\(g.id)/spaceIds/\(s.sid)/parents").put(on ? true : nil)
        if on { for m in g.members where m.role == .adult { db.child("spaces/\(s.sid)/access/\(m.id)").drop() } }
    }

    func setRole(_ role: GroupRole, for m: GroupMember, in g: OursGroup) {
        db.child("groups/\(g.id)/members/\(m.id)/role").put(role.rawValue)
        // Zugriff entfernen, den die neue Rolle nicht mehr hat (Kinder: Finanzen, Erwachsene: „nur Eltern“)
        for s in g.spaces {
            let lose = role == .child ? (s.adults || s.parents || (s.owner != nil && s.owner != m.id && s.owner != m.kid))
                                      : (role == .adult && g.isFamily && s.parents)
            if lose { db.child("spaces/\(s.sid)/access/\(m.id)").drop() }
        }
    }

    func remove(_ m: GroupMember, from g: OursGroup) {
        for s in g.spaces { db.child("spaces/\(s.sid)/access/\(m.id)").drop() }
        db.child("groupIndex/\(m.id)/\(g.id)").drop()
        db.child("groups/\(g.id)/members/\(m.id)").drop()
    }

    func leave(_ g: OursGroup) async throws {
        let others = g.members.filter { $0.id != uid }
        if g.canManage(uid), !others.isEmpty, !others.contains(where: { g.canManage($0.id) }) { throw GroupError.lastAdult }
        for s in g.spaces { try? await db.child("spaces/\(s.sid)/access/\(uid)").removeValue() }
        if others.isEmpty {
            try await db.child("groups/\(g.id)").removeValue()
        } else {
            try await db.child("groups/\(g.id)/members/\(uid)").removeValue()
        }
        try await db.child("groupIndex/\(uid)/\(g.id)").removeValue()
    }

    // MARK: Einladen und beitreten

    func createInvite(for g: OursGroup, role: GroupRole, kid: String? = nil) async throws -> String {
        guard g.canManage(uid) else { throw GroupError.notAdult }
        let code = DB.inviteCode()
        var v: [String: Any] = ["gid": g.id, "role": g.isFamily ? role.rawValue : "adult", "name": g.name, "by": uid, "exp": DB.nowMs + 7 * 864e5]
        if let kid { v["kid"] = kid; v["role"] = "child" }
        try await db.child("groupInvites/\(code)").setValue(v)
        return code
    }

    /// Mit Code beitreten. Gibt den Namen der Gruppe zurück.
    func join(code raw: String) async throws -> String {
        let code = raw.uppercased().filter { $0.isLetter || $0.isNumber }
        guard code.count >= 6 else { throw GroupError.invalidCode }
        let snap = try await db.child("groupInvites/\(code)").getData()
        let v = DB.dict(snap.value)
        guard let gid = v["gid"] as? String, let role = v["role"] as? String else { throw GroupError.invalidCode }
        if byID[gid] != nil { throw GroupError.alreadyMember }
        guard DB.num(v["exp"]) > DB.nowMs else { throw GroupError.expired }
        var m: [String: Any] = ["role": role, "name": myName, "code": code, "at": DB.nowMs]
        if let kid = v["kid"] as? String { m["kid"] = kid }
        try await db.child("groups/\(gid)/members/\(uid)").setValue(m)
        try await db.child("groupIndex/\(uid)/\(gid)").setValue(true)
        return v["name"] as? String ?? "Gruppe"
    }

    // MARK: Bisherige Bereiche der Webseite übernehmen

    func detectImport() async -> [ImportCandidate] {
        guard !uid.isEmpty else { return [] }
        let used = Set(groups.flatMap { $0.spaces.map(\.sid) })
        guard let ptr = await db.child("users/\(uid)/spaces").cached() else { return [] }
        let map = DB.dict(ptr.value)
        var out: [ImportCandidate] = []
        for type in SpaceType.importable {
            guard let sid = map[type] as? String, !used.contains(sid) else { continue }
            let acc = DB.dict((await db.child("spaces/\(sid)/access").cached())?.value)
            guard acc[uid] != nil else { continue }
            let prof = DB.dict((await db.child("spaces/\(sid)/profiles").cached())?.value)
            var people: [String: String] = [:]
            for id in acc.keys { people[id] = (DB.dict(prof[id])["name"] as? String) ?? (id == uid ? myName : "Mitglied") }
            out.append(ImportCandidate(type: type, sid: sid, people: people))
        }
        return out
    }

    func importGroup(name: String, kind: GroupKind, color: String, from list: [ImportCandidate]) async throws {
        var people: [String: String] = [uid: myName]
        for c in list { for (id, n) in c.people where people[id] == nil { people[id] = n } }
        guard let gid = db.child("groups").childByAutoId().key else { return }
        let now = DB.nowMs
        var members: [String: Any] = [:]
        for (id, n) in people { members[id] = ["role": kind == .family && id == uid ? "parent" : "adult", "name": n, "at": now] }
        var spaces: [String: Any] = [:]
        for c in list {
            var e: [String: Any] = ["type": c.type]
            if SpaceType.adultsOnly.contains(c.type) { e["adults"] = true }
            spaces[c.sid] = e
        }
        try await db.child("groups/\(gid)").setValue([
            "name": String(name.prefix(40)), "kind": kind.rawValue, "color": color, "by": uid, "at": now,
            "members": members, "spaceIds": spaces,
        ])
        try await db.child("groupIndex/\(uid)/\(gid)").setValue(true)
        for id in people.keys where id != uid { db.child("groupIndex/\(id)/\(gid)").put(true) }
        for c in list { db.child("spaces/\(c.sid)/meta").merge(["group": gid]) }
    }
}
