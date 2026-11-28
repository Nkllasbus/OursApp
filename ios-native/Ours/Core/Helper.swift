import Foundation

/// Cloudflare-Helfer (Rezept-Import, Nährwerte schätzen, Etiketten lesen)
enum Helper {
    static func post(_ body: [String: Any], timeout: TimeInterval = 90) async throws -> [String: Any] {
        var req = URLRequest(url: BudgetStore.worker)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("https://nkllasbus.github.io", forHTTPHeaderField: "Origin")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        req.timeoutInterval = timeout
        let (data, resp) = try await URLSession.shared.data(for: req)
        let d = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        if let h = resp as? HTTPURLResponse, h.statusCode >= 400 {
            throw NSError(domain: "Ours", code: h.statusCode, userInfo: [NSLocalizedDescriptionKey: d["error"] as? String ?? "Der Helfer hat nicht geantwortet."])
        }
        return d
    }
}
