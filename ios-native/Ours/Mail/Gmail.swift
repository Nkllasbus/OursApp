import Foundation
import CryptoKit
import Security

/// Schlüsselbund: Gmail-Zugang bleibt nur auf diesem Gerät (nie in Firebase oder auf GitHub)
enum Keychain {
    static func set(_ key: String, _ value: String?) {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "de.nkllasbus.ours", kSecAttrAccount as String: key]
        SecItemDelete(q as CFDictionary)
        guard let value, let d = value.data(using: .utf8) else { return }
        var add = q; add[kSecValueData as String] = d; add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(add as CFDictionary, nil)
    }
    static func get(_ key: String) -> String? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "de.nkllasbus.ours", kSecAttrAccount as String: key,
                                kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }
}

struct MailError: LocalizedError {
    let text: String
    var errorDescription: String? { text }
    static let notConnected = MailError(text: "Gmail ist nicht verbunden.")
}

/// Gmail-API mit Anmeldung über Google (OAuth mit PKCE, iOS-Client ohne Geheimnis) – mehrere Konten
actor Gmail {
    static let shared = Gmail()
    static let scope = "https://www.googleapis.com/auth/gmail.modify https://www.googleapis.com/auth/gmail.settings.basic"
    private let api = "https://gmail.googleapis.com/gmail/v1/users/me"
    private var access: [String: (String, Date)] = [:]

    // MARK: Konten (nur im Schlüsselbund dieses Geräts)

    nonisolated static var accounts: [String] {
        migrate()
        guard let s = Keychain.get("gmail.accounts"), let d = s.data(using: .utf8), let l = try? JSONDecoder().decode([String].self, from: d) else { return [] }
        return l.filter { Keychain.get("gmail.refresh." + $0) != nil }
    }
    nonisolated private static func saveAccounts(_ l: [String]) {
        let d = (try? JSONEncoder().encode(l)).flatMap { String(data: $0, encoding: .utf8) }
        Keychain.set("gmail.accounts", d)
    }
    /// ältere Version mit nur einem Konto übernehmen
    nonisolated private static func migrate() {
        guard let r = Keychain.get("gmail.refresh"), let e = Keychain.get("gmail.email"), !e.isEmpty else { return }
        Keychain.set("gmail.refresh." + e, r)
        Keychain.set("gmail.refresh", nil); Keychain.set("gmail.email", nil)
        var l: [String] = []
        if let s = Keychain.get("gmail.accounts"), let d = s.data(using: .utf8), let x = try? JSONDecoder().decode([String].self, from: d) { l = x }
        if !l.contains(e) { l.append(e) }
        saveAccounts(l)
    }

    // MARK: Anmeldung

    /// Umgedrehte Client-ID als Rücksprung-Schema (so verlangt es Google für iOS-Apps)
    static func scheme(_ clientID: String) -> String {
        clientID.split(separator: ".").reversed().joined(separator: ".")
    }

    struct AuthStart { let url: URL; let verifier: String; let scheme: String; let redirect: String }

    static func authStart(clientID: String) -> AuthStart {
        let verifier = (0..<64).map { _ in "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~".randomElement()! }.map(String.init).joined()
        let challenge = Data(SHA256.hash(data: Data(verifier.utf8))).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
        let sch = scheme(clientID), redirect = sch + ":/oauth2redirect"
        var c = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        c.queryItems = [.init(name: "client_id", value: clientID), .init(name: "redirect_uri", value: redirect), .init(name: "response_type", value: "code"),
                        .init(name: "scope", value: scope), .init(name: "code_challenge", value: challenge), .init(name: "code_challenge_method", value: "S256"),
                        .init(name: "prompt", value: "consent select_account")]
        return AuthStart(url: c.url!, verifier: verifier, scheme: sch, redirect: redirect)
    }

    /// Code aus dem Rücksprung gegen Schlüssel tauschen; gibt die E-Mail-Adresse zurück
    func finish(callback: URL, start: AuthStart, clientID: String) async throws -> String {
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        if let e = items.first(where: { $0.name == "error" })?.value {
            throw MailError(text: e == "access_denied" ? "Du hast den Zugriff nicht erlaubt (oder das Konto steht nicht als Testnutzer in der Google Cloud)." : "Google-Anmeldung fehlgeschlagen (\(e)).")
        }
        guard let code = items.first(where: { $0.name == "code" })?.value else { throw MailError(text: "Google hat keinen Code zurückgegeben.") }
        let d = try await token(["client_id": clientID, "code": code, "code_verifier": start.verifier, "grant_type": "authorization_code", "redirect_uri": start.redirect], acct: nil)
        guard let refresh = d["refresh_token"] as? String, let at = d["access_token"] as? String else { throw MailError(text: "Google hat keinen dauerhaften Zugang gegeben. Bitte noch einmal verbinden.") }
        // E-Mail-Adresse des Kontos holen
        var req = URLRequest(url: URL(string: api + "/profile")!)
        req.setValue("Bearer " + at, forHTTPHeaderField: "Authorization")
        let (pd, _) = try await URLSession.shared.data(for: req)
        let mail = ((try? JSONSerialization.jsonObject(with: pd)) as? [String: Any])?["emailAddress"] as? String ?? ""
        guard !mail.isEmpty else { throw MailError(text: "Das Gmail-Konto konnte nicht gelesen werden.") }
        Keychain.set("gmail.refresh." + mail, refresh)
        Keychain.set("gmail.client", clientID)
        access[mail] = (at, Date().addingTimeInterval(DB.num(d["expires_in"]) - 60))
        var l = Self.accounts; if !l.contains(mail) { l.append(mail) }; Self.saveAccounts(l)
        return mail
    }

    /// Zugang für den Helfer (Sofort-Mitteilungen); bleibt sonst nur im Schlüsselbund
    nonisolated static func refreshToken(_ acct: String) -> String? { Keychain.get("gmail.refresh." + acct) }
    nonisolated static var clientID: String? { Keychain.get("gmail.client") }

    /// Gmail soll neue Mails an Google Pub/Sub melden (gilt 7 Tage, dann erneuern)
    func watch(_ a: String, topic: String) async throws -> (String, Double) {
        let d = try await post(a, "/watch", ["topicName": topic, "labelFilterBehavior": "exclude", "labelIds": ["SPAM", "TRASH", "SENT", "DRAFT"]])
        return (String(describing: d["historyId"] ?? ""), DB.num(d["expiration"]))
    }

    func signOut(_ acct: String) {
        if let r = Keychain.get("gmail.refresh." + acct) {
            var req = URLRequest(url: URL(string: "https://oauth2.googleapis.com/revoke?token=\(r)")!); req.httpMethod = "POST"
            URLSession.shared.dataTask(with: req).resume()
        }
        Keychain.set("gmail.refresh." + acct, nil)
        Self.saveAccounts(Self.accounts.filter { $0 != acct })
        access[acct] = nil
    }

    private func token(_ form: [String: String], acct: String?) async throws -> [String: Any] {
        var req = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var c = URLComponents(); c.queryItems = form.map { URLQueryItem(name: $0.key, value: $0.value) }
        req.httpBody = c.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B").data(using: .utf8)
        let (data, resp) = try await URLSession.shared.data(for: req)
        let d = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        if (resp as? HTTPURLResponse)?.statusCode != 200 {
            if d["error"] as? String == "invalid_grant", let acct {
                Keychain.set("gmail.refresh." + acct, nil)
                throw MailError(text: "Die Anmeldung für \(acct) ist abgelaufen. Bitte unter Mail-Einstellungen neu verbinden.")
            }
            throw MailError(text: "Google-Anmeldung: \(d["error_description"] as? String ?? d["error"] as? String ?? "Fehler")")
        }
        return d
    }

    private func bearer(_ acct: String) async throws -> String {
        if let t = access[acct], t.1 > Date() { return t.0 }
        guard let r = Keychain.get("gmail.refresh." + acct), let cid = Keychain.get("gmail.client") else { throw MailError.notConnected }
        let d = try await token(["client_id": cid, "refresh_token": r, "grant_type": "refresh_token"], acct: acct)
        guard let a = d["access_token"] as? String else { throw MailError(text: "Kein Zugang von Google erhalten.") }
        access[acct] = (a, Date().addingTimeInterval(DB.num(d["expires_in"]) - 60))
        return a
    }

    // MARK: Anfragen

    private func call(_ acct: String, _ method: String, _ path: String, query: [URLQueryItem] = [], body: Any? = nil) async throws -> [String: Any] {
        var c = URLComponents(string: api + path)!
        if !query.isEmpty { c.queryItems = query }
        var req = URLRequest(url: c.url!)
        req.httpMethod = method
        req.setValue("Bearer " + (try await bearer(acct)), forHTTPHeaderField: "Authorization")
        if let body { req.httpBody = try JSONSerialization.data(withJSONObject: body); req.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        req.timeoutInterval = 30
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        let d = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        if code == 401 { access[acct] = nil }
        if code >= 400 {
            let msg = (d["error"] as? [String: Any])?["message"] as? String ?? "Fehler \(code)"
            throw MailError(text: code == 403 ? "Gmail verweigert den Zugriff: \(msg)" : "Gmail: \(msg)")
        }
        return d
    }
    func get(_ a: String, _ path: String, _ query: [URLQueryItem] = []) async throws -> [String: Any] { try await call(a, "GET", path, query: query) }
    func post(_ a: String, _ path: String, _ body: Any) async throws -> [String: Any] { try await call(a, "POST", path, body: body) }
    func patch(_ a: String, _ path: String, _ body: Any) async throws -> [String: Any] { try await call(a, "PATCH", path, body: body) }
    func delete(_ a: String, _ path: String) async throws { _ = try await call(a, "DELETE", path) }

    /// Nachrichten-IDs einer Liste (Label oder Suche)
    func list(_ a: String, label: String?, q: String?, pageToken: String?, max: Int = 30) async throws -> ([String], String?) {
        var items: [URLQueryItem] = [.init(name: "maxResults", value: String(max))]
        if let label { items.append(.init(name: "labelIds", value: label)) }
        if let q, !q.isEmpty { items.append(.init(name: "q", value: q)) }
        if let pageToken { items.append(.init(name: "pageToken", value: pageToken)) }
        let d = try await get(a, "/messages", items)
        let ids = ((d["messages"] as? [[String: Any]]) ?? []).compactMap { $0["id"] as? String }
        return (ids, d["nextPageToken"] as? String)
    }

    func metadata(_ a: String, _ id: String) async throws -> [String: Any] {
        try await get(a, "/messages/\(id)", [.init(name: "format", value: "metadata"), .init(name: "metadataHeaders", value: "From"),
                                            .init(name: "metadataHeaders", value: "Subject"), .init(name: "metadataHeaders", value: "Date")])
    }

    func full(_ a: String, _ id: String) async throws -> [String: Any] { try await get(a, "/messages/\(id)", [.init(name: "format", value: "full")]) }

    func modify(_ a: String, _ ids: [String], add: [String] = [], remove: [String] = []) async throws {
        guard !ids.isEmpty else { return }
        for chunk in stride(from: 0, to: ids.count, by: 900).map({ Array(ids[$0..<min($0 + 900, ids.count)]) }) {
            _ = try await post(a, "/messages/batchModify", ["ids": chunk, "addLabelIds": add, "removeLabelIds": remove])
        }
    }

    func trash(_ a: String, _ id: String) async throws { _ = try await post(a, "/messages/\(id)/trash", [String: Any]()) }

    func labels(_ a: String) async throws -> [[String: Any]] { (try await get(a, "/labels"))["labels"] as? [[String: Any]] ?? [] }
    func label(_ a: String, _ id: String) async throws -> [String: Any] { try await get(a, "/labels/\(id)") }
    /// Label „name“ holen oder anlegen
    func ensureLabel(_ a: String, _ name: String, rename from: String? = nil) async throws -> String {
        let all = try await labels(a)
        if let ex = all.first(where: { $0["name"] as? String == name }), let id = ex["id"] as? String { return id }
        if let from, let old = all.first(where: { $0["name"] as? String == from }), let id = old["id"] as? String {
            _ = try await patch(a, "/labels/\(id)", ["name": name]); return id
        }
        let d = try await post(a, "/labels", ["name": name, "labelListVisibility": "labelShow", "messageListVisibility": "show"])
        guard let id = d["id"] as? String else { throw MailError(text: "Label konnte nicht angelegt werden.") }
        return id
    }
}
