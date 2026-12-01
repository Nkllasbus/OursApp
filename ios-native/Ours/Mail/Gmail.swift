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

/// Gmail-API mit Anmeldung über Google (OAuth mit PKCE, iOS-Client ohne Geheimnis)
actor Gmail {
    static let shared = Gmail()
    static let scope = "https://www.googleapis.com/auth/gmail.modify"
    private let api = "https://gmail.googleapis.com/gmail/v1/users/me"
    private var access: String?
    private var accessExp = Date.distantPast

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
            throw MailError(text: e == "access_denied" ? "Du hast den Zugriff nicht erlaubt." : "Google-Anmeldung fehlgeschlagen (\(e)).")
        }
        guard let code = items.first(where: { $0.name == "code" })?.value else { throw MailError(text: "Google hat keinen Code zurückgegeben.") }
        let d = try await token(["client_id": clientID, "code": code, "code_verifier": start.verifier, "grant_type": "authorization_code", "redirect_uri": start.redirect])
        guard let refresh = d["refresh_token"] as? String else { throw MailError(text: "Google hat keinen dauerhaften Zugang gegeben. Bitte noch einmal verbinden.") }
        Keychain.set("gmail.refresh", refresh)
        Keychain.set("gmail.client", clientID)
        access = d["access_token"] as? String
        accessExp = Date().addingTimeInterval(DB.num(d["expires_in"]) - 60)
        let p = try await get("/profile")
        let mail = p["emailAddress"] as? String ?? ""
        Keychain.set("gmail.email", mail)
        return mail
    }

    func signOut() {
        if let r = Keychain.get("gmail.refresh") {
            var req = URLRequest(url: URL(string: "https://oauth2.googleapis.com/revoke?token=\(r)")!); req.httpMethod = "POST"
            URLSession.shared.dataTask(with: req).resume()
        }
        Keychain.set("gmail.refresh", nil); Keychain.set("gmail.email", nil)
        access = nil; accessExp = .distantPast
    }

    nonisolated static var connectedEmail: String? { Keychain.get("gmail.refresh") == nil ? nil : Keychain.get("gmail.email") }

    private func token(_ form: [String: String]) async throws -> [String: Any] {
        var req = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var c = URLComponents(); c.queryItems = form.map { URLQueryItem(name: $0.key, value: $0.value) }
        req.httpBody = c.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B").data(using: .utf8)
        let (data, resp) = try await URLSession.shared.data(for: req)
        let d = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        if (resp as? HTTPURLResponse)?.statusCode != 200 {
            if d["error"] as? String == "invalid_grant" {
                Keychain.set("gmail.refresh", nil)
                throw MailError(text: "Die Gmail-Anmeldung ist abgelaufen. Bitte unter Einstellungen neu verbinden.")
            }
            throw MailError(text: "Google-Anmeldung: \(d["error_description"] as? String ?? d["error"] as? String ?? "Fehler")")
        }
        return d
    }

    private func bearer() async throws -> String {
        if let a = access, accessExp > Date() { return a }
        guard let r = Keychain.get("gmail.refresh"), let cid = Keychain.get("gmail.client") else { throw MailError.notConnected }
        let d = try await token(["client_id": cid, "refresh_token": r, "grant_type": "refresh_token"])
        guard let a = d["access_token"] as? String else { throw MailError(text: "Kein Zugang von Google erhalten.") }
        access = a; accessExp = Date().addingTimeInterval(DB.num(d["expires_in"]) - 60)
        return a
    }

    // MARK: Anfragen

    private func call(_ method: String, _ path: String, query: [URLQueryItem] = [], body: Any? = nil) async throws -> [String: Any] {
        var c = URLComponents(string: api + path)!
        if !query.isEmpty { c.queryItems = query }
        var req = URLRequest(url: c.url!)
        req.httpMethod = method
        req.setValue("Bearer " + (try await bearer()), forHTTPHeaderField: "Authorization")
        if let body { req.httpBody = try JSONSerialization.data(withJSONObject: body); req.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        req.timeoutInterval = 30
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        let d = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        if code == 401 { access = nil }
        if code >= 400 {
            let msg = (d["error"] as? [String: Any])?["message"] as? String ?? "Fehler \(code)"
            throw MailError(text: code == 403 ? "Gmail verweigert den Zugriff: \(msg)" : "Gmail: \(msg)")
        }
        return d
    }
    func get(_ path: String, _ query: [URLQueryItem] = []) async throws -> [String: Any] { try await call("GET", path, query: query) }
    func post(_ path: String, _ body: Any) async throws -> [String: Any] { try await call("POST", path, body: body) }
    func patch(_ path: String, _ body: Any) async throws -> [String: Any] { try await call("PATCH", path, body: body) }
    func delete(_ path: String) async throws { _ = try await call("DELETE", path) }

    /// Nachrichten-IDs einer Liste (Label oder Suche)
    func list(label: String?, q: String?, pageToken: String?, max: Int = 40) async throws -> ([String], String?) {
        var items: [URLQueryItem] = [.init(name: "maxResults", value: String(max))]
        if let label { items.append(.init(name: "labelIds", value: label)) }
        if let q, !q.isEmpty { items.append(.init(name: "q", value: q)) }
        if let pageToken { items.append(.init(name: "pageToken", value: pageToken)) }
        let d = try await get("/messages", items)
        let ids = ((d["messages"] as? [[String: Any]]) ?? []).compactMap { $0["id"] as? String }
        return (ids, d["nextPageToken"] as? String)
    }

    func metadata(_ id: String) async throws -> [String: Any] {
        try await get("/messages/\(id)", [.init(name: "format", value: "metadata"), .init(name: "metadataHeaders", value: "From"),
                                         .init(name: "metadataHeaders", value: "Subject"), .init(name: "metadataHeaders", value: "Date"),
                                         .init(name: "metadataHeaders", value: "To")])
    }

    func full(_ id: String) async throws -> [String: Any] { try await get("/messages/\(id)", [.init(name: "format", value: "full")]) }

    func modify(_ ids: [String], add: [String] = [], remove: [String] = []) async throws {
        guard !ids.isEmpty else { return }
        for chunk in stride(from: 0, to: ids.count, by: 900).map({ Array(ids[$0..<min($0 + 900, ids.count)]) }) {
            _ = try await post("/messages/batchModify", ["ids": chunk, "addLabelIds": add, "removeLabelIds": remove])
        }
    }

    func trash(_ id: String) async throws { _ = try await post("/messages/\(id)/trash", [String: Any]()) }

    func labels() async throws -> [[String: Any]] { (try await get("/labels"))["labels"] as? [[String: Any]] ?? [] }
    func label(_ id: String) async throws -> [String: Any] { try await get("/labels/\(id)") }
    func createLabel(_ name: String) async throws -> String {
        let d = try await post("/labels", ["name": name, "labelListVisibility": "labelShow", "messageListVisibility": "show"])
        guard let id = d["id"] as? String else { throw MailError(text: "Label konnte nicht angelegt werden.") }
        return id
    }
}
