import Foundation
import WatchConnectivity

/// Snapshot leggero inviato ad Apple Watch.
struct WatchSnapshot: Codable {
    struct Entry: Codable, Identifiable {
        var id: String
        var name: String
        var start: Date
        var state: String
        var symbol: String
        var message: String
        var places: Int?
    }
    var running: Bool
    var updated: Date
    var entries: [Entry]
    /// Col server di casa (build 35): è il gateway a prenotare, il motore dell'iPhone resta spento.
    /// Facoltativi: un Watch di una build precedente li ignora e mostra `running`.
    var server: Bool? = nil
    /// Gateway raggiungibile all'ultimo controllo; nil finché non è stato verificato.
    var serverOnline: Bool? = nil
}

/// Ponte iPhone ⇄ Apple Watch (WatchConnectivity): stato lezioni e comandi Avvia/Ferma/Prenota ora.
final class WatchBridge: NSObject, WCSessionDelegate {
    static let shared = WatchBridge()
    private var session: WCSession? { WCSession.isSupported() ? WCSession.default : nil }

    func activate() {
        guard let s = session else { return }
        s.delegate = self
        s.activate()
    }

    /// Invia lo stato del motore: col server di casa quello del gateway, senza quello dell'iPhone.
    @MainActor func push(_ e: BookingEngine) {
        push(items: e.items, running: e.isRunning, server: e.isServerMode, serverOnline: e.serverOnline)
    }

    private func push(items: [WatchItem], running: Bool, server: Bool, serverOnline: Bool?) {
        guard let s = session, s.activationState == .activated else { return }
        let snap = WatchSnapshot(running: running, updated: Date(), entries: items
            .filter { !$0.state.isTerminal || $0.start > Date().addingTimeInterval(-3600) }
            .prefix(12)
            .map { .init(id: $0.id, name: $0.name, start: $0.start, state: $0.state.label, symbol: $0.state.symbol,
                         message: $0.lastMessage, places: $0.availablePlaces) },
                                 server: server ? true : nil, serverOnline: server ? serverOnline : nil)
        guard let data = try? JSONEncoder().encode(snap) else { return }
        try? s.updateApplicationContext(["snapshot": data])
    }

    // MARK: WCSessionDelegate
    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        Task { @MainActor in self.push(BookingEngine.shared) }
    }
    #if os(iOS)
    func sessionDidBecomeInactive(_ session: WCSession) {}
    func sessionDidDeactivate(_ session: WCSession) { session.activate() }
    #endif

    func session(_ session: WCSession, didReceiveMessage message: [String: Any], replyHandler: @escaping ([String: Any]) -> Void) {
        Task { @MainActor in
            let e = BookingEngine.shared
            switch message["cmd"] as? String {
            // Col server di casa il Watch non mostra Avvia/Ferma; un Watch di una build precedente può ancora mandarli.
            case "start": e.start()
            case "stop": if !e.isServerMode { e.stop() }
            case "refresh": await e.refreshClasses()
            case "retry":
                if let id = message["id"] as? String, let it = e.items.first(where: { $0.id == id }) { e.retry(it) }
            default: break
            }
            self.push(e)
            replyHandler(["ok": true, "running": e.isRunning])
        }
    }
}
