import Foundation

/// Feiertage (lokal berechnet) und Schulferien (openholidaysapi.org, zwischengespeichert) je Bundesland
enum Holidays {
    static let states: [(String, String)] = [
        ("BW", "Baden-Württemberg"), ("BY", "Bayern"), ("BE", "Berlin"), ("BB", "Brandenburg"), ("HB", "Bremen"), ("HH", "Hamburg"),
        ("HE", "Hessen"), ("MV", "Mecklenburg-Vorpommern"), ("NI", "Niedersachsen"), ("NW", "Nordrhein-Westfalen"), ("RP", "Rheinland-Pfalz"),
        ("SL", "Saarland"), ("SN", "Sachsen"), ("ST", "Sachsen-Anhalt"), ("SH", "Schleswig-Holstein"), ("TH", "Thüringen")]
    static func name(_ st: String) -> String { states.first { $0.0 == st }?.1 ?? st }

    private static func easter(_ y: Int) -> Date {
        let a = y % 19, b = y / 100, c = y % 100, d = b / 4, e = b % 4, f = (b + 8) / 25, g = (b - f + 1) / 3
        let h = (19 * a + b - d - g + 15) % 30, i = c / 4, k = c % 4, l = (32 + 2 * e + 2 * i - h - k) % 7
        let m = (a + 11 * h + 22 * l) / 451, month = (h + l - 7 * m + 114) / 31, day = (h + l - 7 * m + 114) % 31 + 1
        return Calendar(identifier: .gregorian).date(from: DateComponents(year: y, month: month, day: day, hour: 12))!
    }

    private static var pubCache: [String: [String: String]] = [:]

    /// Datum → Name des Feiertags
    static func publicHolidays(_ y: Int, _ st: String) -> [String: String] {
        if let c = pubCache["\(st)\(y)"] { return c }
        let cal = Calendar(identifier: .gregorian), e = easter(y)
        let off: (Int) -> String = { Gym.iso(cal.date(byAdding: .day, value: $0, to: e)!) }
        let fix: (Int, Int) -> String = { String(format: "%04d-%02d-%02d", y, $0, $1) }
        var h: [String: String] = [fix(1, 1): "Neujahr", off(-2): "Karfreitag", off(1): "Ostermontag", fix(5, 1): "Tag der Arbeit",
                                   off(39): "Christi Himmelfahrt", off(50): "Pfingstmontag", fix(10, 3): "Tag der Deutschen Einheit",
                                   fix(12, 25): "1. Weihnachtstag", fix(12, 26): "2. Weihnachtstag"]
        if ["BW", "BY", "ST"].contains(st) { h[fix(1, 6)] = "Heilige Drei Könige" }
        if ["BE", "MV"].contains(st) { h[fix(3, 8)] = "Internationaler Frauentag" }
        if ["BW", "BY", "HE", "NW", "RP", "SL"].contains(st) { h[off(60)] = "Fronleichnam" }
        if st == "SL" { h[fix(8, 15)] = "Mariä Himmelfahrt" }
        if st == "TH" { h[fix(9, 20)] = "Weltkindertag" }
        if ["BB", "HB", "HH", "MV", "NI", "SN", "ST", "SH", "TH"].contains(st) { h[fix(10, 31)] = "Reformationstag" }
        if ["BW", "BY", "NW", "RP", "SL"].contains(st) { h[fix(11, 1)] = "Allerheiligen" }
        if st == "SN" {
            // Buß- und Bettag: Mittwoch vor dem 23. November
            var d = cal.date(from: DateComponents(year: y, month: 11, day: 22, hour: 12))!
            while cal.component(.weekday, from: d) != 4 { d = cal.date(byAdding: .day, value: -1, to: d)! }
            h[Gym.iso(d)] = "Buß- und Bettag"
        }
        pubCache["\(st)\(y)"] = h
        return h
    }

    struct Break: Codable, Hashable { let name: String; let start: String; let end: String }

    static func schoolBreaks(_ st: String, _ y: Int) -> [Break] {
        guard let d = UserDefaults.standard.data(forKey: "ferien.\(st).\(y)"), let l = try? JSONDecoder().decode([Break].self, from: d) else { return [] }
        return l
    }

    /// Schulferien laden (einmal pro Bundesland und Jahr; danach offline aus dem Speicher)
    static func loadSchool(_ st: String, _ y: Int) async -> Bool {
        let key = "ferien.\(st).\(y)"
        if UserDefaults.standard.data(forKey: key) != nil { return false }
        var c = URLComponents(string: "https://openholidaysapi.org/SchoolHolidays")!
        c.queryItems = [.init(name: "countryIsoCode", value: "DE"), .init(name: "subdivisionCode", value: "DE-\(st)"),
                        .init(name: "languageIsoCode", value: "DE"), .init(name: "validFrom", value: "\(y)-01-01"), .init(name: "validTo", value: "\(y)-12-31")]
        var req = URLRequest(url: c.url!); req.setValue("application/json", forHTTPHeaderField: "Accept"); req.timeoutInterval = 20
        guard let (data, resp) = try? await URLSession.shared.data(for: req), (resp as? HTTPURLResponse)?.statusCode == 200,
              let arr = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else { return false }
        let list = arr.compactMap { x -> Break? in
            guard let s = x["startDate"] as? String, let e = x["endDate"] as? String else { return nil }
            let names = (x["name"] as? [[String: Any]]) ?? []
            let n = (names.first { ($0["language"] as? String) == "DE" } ?? names.first)?["text"] as? String ?? "Schulferien"
            return Break(name: n, start: String(s.prefix(10)), end: String(e.prefix(10)))
        }
        guard !list.isEmpty, let d = try? JSONEncoder().encode(list) else { return false }
        UserDefaults.standard.set(d, forKey: key)
        return true
    }

    /// Einträge für einen Tag: (Titel, ist Feiertag)
    static func on(_ di: String, _ st: String) -> [(String, Bool)] {
        let y = Int(di.prefix(4)) ?? 2026
        var out: [(String, Bool)] = []
        if let p = publicHolidays(y, st)[di] { out.append((p, true)) }
        for b in schoolBreaks(st, y) where di >= b.start && di <= b.end { out.append((b.name, false)); break }
        return out
    }
}
