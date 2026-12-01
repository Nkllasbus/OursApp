import SwiftUI
import UIKit

/// Logo des Absenders (z. B. DHL, Amazon, PayPal) aus der Domain der E-Mail-Adresse – wie bei Gmail.
/// Private Adressen (gmail.com, web.de …) bekommen einen farbigen Kreis mit Anfangsbuchstaben.
enum SenderLogos {
    static let personal: Set<String> = ["gmail.com", "googlemail.com", "web.de", "gmx.de", "gmx.net", "gmx.at", "gmx.ch", "outlook.com", "outlook.de",
        "hotmail.com", "hotmail.de", "live.com", "live.de", "msn.com", "icloud.com", "me.com", "mac.com", "yahoo.com", "yahoo.de", "t-online.de",
        "freenet.de", "posteo.de", "mailbox.org", "proton.me", "protonmail.com", "aol.com", "aol.de", "arcor.de", "vodafone.de", "online.de", "gmx.com", "mail.de"]

    /// Hauptdomain: mail.dhl.de → dhl.de, news.amazon.co.uk → amazon.co.uk
    static func domain(_ email: String) -> String? {
        guard let at = email.lastIndex(of: "@") else { return nil }
        let host = email[email.index(after: at)...].lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "> "))
        let parts = host.split(separator: ".").map(String.init)
        guard parts.count >= 2 else { return nil }
        let second = ["co", "com", "org", "net", "gv", "ac", "or"]
        let d = parts.count >= 3 && second.contains(parts[parts.count - 2]) ? parts.suffix(3).joined(separator: ".") : parts.suffix(2).joined(separator: ".")
        return personal.contains(d) ? nil : d
    }

    // Zwischenspeicher: im Speicher und als Datei (offline, schnell beim Scrollen)
    private static let mem = NSCache<NSString, UIImage>()
    @MainActor private static var missing = Set<String>()
    @MainActor private static var running: [String: Task<UIImage?, Never>] = [:]
    private static var dir: URL {
        let d = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("logos", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    static func cached(_ d: String) -> UIImage? {
        if let i = mem.object(forKey: d as NSString) { return i }
        if let data = try? Data(contentsOf: dir.appendingPathComponent(d + ".png")), let i = UIImage(data: data) { mem.setObject(i, forKey: d as NSString); return i }
        return nil
    }

    @MainActor static func load(_ d: String) async -> UIImage? {
        if let i = cached(d) { return i }
        if missing.contains(d) || UserDefaults.standard.bool(forKey: "logo.none." + d) { return nil }
        if let t = running[d] { return await t.value }
        let t = Task<UIImage?, Never> {
            guard let u = URL(string: "https://www.google.com/s2/favicons?sz=128&domain=\(d)"),
                  let (data, resp) = try? await URLSession.shared.data(from: u), (resp as? HTTPURLResponse)?.statusCode == 200,
                  let img = UIImage(data: data) else { return nil }
            // ohne eigenes Logo liefert Google eine winzige Weltkugel → dann lieber Buchstaben
            if img.size.width * img.scale < 40 { return nil }
            return img
        }
        running[d] = t
        let img = await t.value
        running[d] = nil
        if let img {
            mem.setObject(img, forKey: d as NSString)
            if let png = img.pngData() { try? png.write(to: dir.appendingPathComponent(d + ".png")) }
        } else {
            missing.insert(d)
            UserDefaults.standard.set(true, forKey: "logo.none." + d)   // nicht jedes Mal neu fragen
        }
        return img
    }
}

struct SenderLogo: View {
    let name: String
    let email: String
    var size: CGFloat = 40
    @State private var img: UIImage?

    private var domain: String? { SenderLogos.domain(email) }

    var body: some View {
        ZStack {
            if let img {
                Circle().fill(Color.white)
                Image(uiImage: img).resizable().interpolation(.high).scaledToFit().padding(size * 0.16)
            } else {
                Text(initials).font(.system(size: size * 0.4, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: size, height: size).background(color.gradient, in: Circle())
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().stroke(Color.black.opacity(img == nil ? 0 : 0.08), lineWidth: 0.5))
        .task(id: email) {
            guard let d = domain else { img = nil; return }
            img = SenderLogos.cached(d)
            if img == nil { img = await SenderLogos.load(d) }
        }
    }

    private var initials: String {
        let parts = name.split(whereSeparator: { $0 == " " || $0 == "." || $0 == "_" }).filter { $0.first?.isLetter == true }
        return String(parts.prefix(2).compactMap(\.first)).uppercased().ifEmpty(String(email.prefix(1)).uppercased())
    }
    private var color: Color {
        let h = email.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
        return Color(hexString: OursGroup.palette[h % OursGroup.palette.count])
    }
}

private extension String {
    func ifEmpty(_ s: String) -> String { isEmpty ? s : self }
}
