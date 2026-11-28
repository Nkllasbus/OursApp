import SwiftUI
import FirebaseDatabase

/// Verbindung zu Firebase: ohne Internet speichert die App alles auf dem iPhone und gleicht es später ab
@MainActor
@Observable
final class Connectivity {
    static let shared = Connectivity()
    var online = true
    var since: Date?
    private var started = false

    func start() {
        guard !started else { return }
        started = true
        Database.database().reference(withPath: ".info/connected").observe(.value) { snap in
            let on = (snap.value as? Bool) ?? false
            Task { @MainActor in
                let c = Connectivity.shared
                // kurz nach dem Start ist Firebase noch nicht verbunden: erst nach 3 Sekunden „offline“ zeigen
                if on { c.online = true; c.since = nil }
                else {
                    c.since = Date()
                    try? await Task.sleep(nanoseconds: 3_000_000_000)
                    if c.since != nil { c.online = false }
                }
            }
        }
    }
}

/// kleine Kapsel oben: „Offline – wird später synchronisiert“
struct OfflineBanner: View {
    let conn = Connectivity.shared
    @State private var justBack = false

    var body: some View {
        VStack {
            if !conn.online || justBack {
                HStack(spacing: 6) {
                    Image(systemName: conn.online ? "checkmark.icloud.fill" : "icloud.slash.fill")
                    Text(conn.online ? "Wieder online – alles abgeglichen" : "Offline – Änderungen werden später synchronisiert")
                }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background((conn.online ? Color(hex: 0x3F9467) : Color(.darkGray)).opacity(0.95), in: Capsule())
                .shadow(color: .black.opacity(0.15), radius: 8, y: 3)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
            Spacer()
        }
        .padding(.top, 4)
        .allowsHitTesting(false)
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: conn.online)
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: justBack)
        .onChange(of: conn.online) { _, on in
            guard on else { return }
            justBack = true
            Task { try? await Task.sleep(nanoseconds: 2_500_000_000); justBack = false }
        }
        .sensoryFeedback(.warning, trigger: conn.online) { _, new in !new }
    }
}

/// Beim Start die wichtigsten Daten auf dem iPhone aktuell halten, damit jede Seite auch offline sofort geht
enum OfflineWarmup {
    @MainActor static func start(uid: String) async {
        let db = DB.root
        for p in ["users/\(uid)/spaces", "users/\(uid)/meals", "users/\(uid)/foods", "users/\(uid)/body", "users/\(uid)/settings"] {
            db.child(p).keepSynced(true)
        }
        let ptr = DB.dict((await db.child("users/\(uid)/spaces").cached())?.value)
        for type in ["gym", "recipes", "calendar", "chores", "trips"] {
            if let sid = ptr[type] as? String, !sid.isEmpty { db.child("spaces/\(sid)").keepSynced(true) }
        }
        db.child("users/\(uid)/fin").keepSynced(true)
    }
}
