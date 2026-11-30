import Foundation

/// Header HTTP aggiunto a ogni richiesta verso il gateway (pagina «Header»): di base il service token di Cloudflare
/// Access, più quelli che l'utente aggiunge con «+». Stesso modello dell'app iCloud Control.
struct CustomHeader: Codable, Hashable, Identifiable, Sendable {
    var id = UUID()
    var name: String
    var value: String

    static let cfID = "CF-Access-Client-Id"
    static let cfSecret = "CF-Access-Client-Secret"
    /// Header che l'app imposta da sola o che URLSession non permette di cambiare.
    static let reserved: Set<String> = ["authorization", "content-type", "content-length", "host", "accept",
                                        "connection", "proxy-authorization", "www-authenticate"]

    var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    var trimmedValue: String { value.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Nome valido secondo HTTP (token: lettere, cifre e !#$%&'*+-.^_`|~).
    var hasValidName: Bool {
        let n = trimmedName
        let allowed = CharacterSet(charactersIn: "!#$%&'*+-.^_`|~").union(.alphanumerics)
        return !n.isEmpty && n.unicodeScalars.allSatisfy { $0.isASCII && allowed.contains($0) }
    }
    var isReserved: Bool { CustomHeader.reserved.contains(trimmedName.lowercased()) }
    var isSendable: Bool { hasValidName && !isReserved && !trimmedValue.isEmpty }
    /// Il valore va nascosto (segreti, token, password).
    var looksSecret: Bool {
        let n = trimmedName.lowercased()
        return ["secret", "token", "password", "key", "auth"].contains { n.contains($0) }
    }
    /// Avviso da mostrare sotto la riga, se c'è qualcosa che non va.
    var warning: String? {
        if trimmedName.isEmpty { return trimmedValue.isEmpty ? nil : String(localized: "Manca il nome.") }
        if !hasValidName { return String(localized: "Nome non valido: solo lettere, cifre e - _ . senza spazi.") }
        if isReserved { return String(localized: "Questo header lo gestisce l'app: non viene mandato.") }
        return nil
    }

    /// Le due voci di Cloudflare Access, vuote: si propongono quando l'elenco è vuoto.
    static var cloudflareDefaults: [CustomHeader] { [CustomHeader(name: cfID, value: ""), CustomHeader(name: cfSecret, value: "")] }
}

extension Array where Element == CustomHeader {
    /// Quanti header partono davvero.
    var activeCount: Int { filter(\.isSendable).count }
    /// Righe senza spazi ai bordi, senza quelle del tutto vuote.
    var cleaned: [CustomHeader] {
        map { CustomHeader(id: $0.id, name: $0.trimmedName, value: $0.trimmedValue) }.filter { !($0.name.isEmpty && $0.value.isEmpty) }
    }
    /// Primo problema che impedisce di salvare (nome doppio o non valido), altrimenti nil.
    var saveProblem: String? {
        let list = cleaned
        let names = list.map { $0.name.lowercased() }
        if Set(names).count != names.count { return String(localized: "Due header hanno lo stesso nome.") }
        if let bad = list.first(where: { !$0.hasValidName }) {
            return bad.name.isEmpty ? String(localized: "Manca il nome.") : String(localized: "Nome non valido: \(bad.name)")
        }
        return nil
    }
    /// Contiene entrambe le voci di Cloudflare Access.
    var hasCloudflare: Bool {
        let names = Set(map { $0.trimmedName.lowercased() })
        return names.contains(CustomHeader.cfID.lowercased()) && names.contains(CustomHeader.cfSecret.lowercased())
    }
}
