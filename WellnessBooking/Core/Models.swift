import Foundation

// MARK: - Modelli API mywellness (Technogym)

struct BookingInfo: Codable, Hashable {
    var bookingOpensOn: String?
    var bookingOpensOnMinutesInAdvance: Int?
    var cancellationMinutesInAdvance: Int?
    var bookingCloseMinutesInAdvance: Int?
    var bookingHasWaitingList: Bool?
    var bookingTimeInAdvanceType: String?
    var bookingTimeInAdvanceValue: Int?
    var bookingUserStatus: String?
    var bookingAvailable: Bool?
    var dayInAdvanceStartHour: Int?
    var dayInAdvanceStartMinutes: Int?
}

/// Una lezione (occorrenza) del calendario del centro.
struct ClassEvent: Codable, Identifiable, Hashable {
    let id: String
    var name: String
    var startDate: String
    var endDate: String
    var partitionDate: Int
    var room: String?
    var assignedTo: String?
    /// Trainer nell'elenco del centro (gateway ≥ 0.2.25), per il filtro «Trainer» con le foto.
    var staffId: String?
    var maxParticipants: Int?
    var numberOfParticipants: Int?
    var availablePlaces: Int?
    var isParticipant: Bool?
    var isInWaitingList: Bool?
    var waitingListCounter: Int?
    var waitingListPosition: Int?
    var hasBeenDone: Bool?
    var bookingInfo: BookingInfo?
    var facilityId: String?
    var pictureUrl: String?
    /// Chiusura del centro che copre la lezione (gateway ≥ 0.2.16): il gateway non prova a prenotarla.
    var closure: ClosureTag?

    /// Chiave univoca dell'occorrenza (stesso id per tutte le ricorrenze, cambia la data).
    var key: String { "\(id)|\(partitionDate)" }
    var start: Date { DateParsing.localDateTime(startDate) ?? .distantPast }
    var end: Date { DateParsing.localDateTime(endDate) ?? start }
    var opensOn: Date? { bookingInfo?.bookingOpensOn.flatMap(DateParsing.offsetDateTime) }
    var isFull: Bool { (availablePlaces ?? 1) <= 0 }
    var placesText: String {
        if let a = availablePlaces, let m = maxParticipants { return String(localized: "\(a) liberi su \(m)") }
        if let a = availablePlaces { return String(localized: "\(a) liberi") }
        return ""
    }
}

/// Riferimento a ciò che ferma una lezione: una chiusura del centro (festività nazionale, chiusura inserita, avviso
/// del centro) o, dal gateway 0.2.26, un periodo di assenza del profilo (kind "vacation" o "suspension").
struct ClosureTag: Codable, Hashable {
    var id: String
    var note: String?
    var kind: String? = nil

    var absence: AbsenceKind? { kind.flatMap(AbsenceKind.init(rawValue:)) }
    /// «Centro chiuso», «In vacanza» o «Abbonamento sospeso».
    var title: String { absence?.title ?? String(localized: "Centro chiuso") }
    var symbol: String { absence?.symbol ?? "door.left.hand.closed" }
}

/// Tipo di periodo di assenza (gateway ≥ 0.2.26): il gateway non prenota le lezioni del profilo in quei giorni.
enum AbsenceKind: String, Codable, CaseIterable, Identifiable {
    case vacation, suspension
    var id: String { rawValue }
    var title: String {
        switch self {
        case .vacation: return String(localized: "In vacanza")
        case .suspension: return String(localized: "Abbonamento sospeso")
        }
    }
    var symbol: String {
        switch self {
        case .vacation: return "airplane"
        case .suspension: return "pause.circle"
        }
    }
}

struct APIError: Codable, Hashable {
    var type: String?
    var errorMessage: String?
    var message: String?
    var field: String?
    var details: String?
    var text: String { errorMessage ?? message ?? details ?? field ?? type ?? "Errore" }
}

struct APIErrorEnvelope: Decodable {
    var errors: [APIError]?
}

struct LoginResponse: Decodable {
    struct UserContext: Decodable {
        var id: FlexibleString
        var firstName: String?
        var lastName: String?
        var email: String?
        var nickName: String?
    }
    struct AccountLocked: Decodable {
        var maxNumberOfAttempts: Int?
        var blockedFor: Int?
    }
    var result: String?
    var token: String?
    var refreshToken: String?
    var userContext: UserContext?
    var accountLockedInfo: AccountLocked?
    var errors: [APIError]?
}

struct BookResponse: Decodable {
    var result: String?
    var message: String?
    var errors: [APIError]?
}

struct FacilityDetail: Decodable {
    var id: String
    var name: String
    var city: String?
    var url: String?
    var logo: String?
}

/// Decodifica un valore che il server può restituire come stringa o numero.
struct FlexibleString: Codable, Hashable {
    var value: String
    init(_ v: String) { value = v }
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let s = try? c.decode(String.self) { value = s }
        else if let i = try? c.decode(Int.self) { value = String(i) }
        else if let d = try? c.decode(Double.self) { value = String(Int(d)) }
        else { throw DecodingError.typeMismatch(String.self, .init(codingPath: decoder.codingPath, debugDescription: "id non riconosciuto")) }
    }
    func encode(to encoder: Encoder) throws { var c = encoder.singleValueContainer(); try c.encode(value) }
}

// MARK: - Esito prenotazione

enum BookOutcome: Equatable {
    case booked
    case waitingList
    case full                 // PlaceNotAvailable / ToMuchParticipants
    case notOpenYet(String)   // il server rifiuta perché la prenotazione non è ancora aperta
    case tokenInvalid
    case noPermission(String)
    case failed(String)

    var text: String {
        switch self {
        case .booked: return String(localized: "Prenotata")
        case .waitingList: return String(localized: "In lista d'attesa")
        case .full: return String(localized: "Classe piena")
        case .notOpenYet(let m): return String(localized: "Non ancora aperta: \(m)")
        case .tokenInvalid: return String(localized: "Sessione scaduta")
        case .noPermission(let m): return String(localized: "Non autorizzato: \(m)")
        case .failed(let m): return String(localized: "Errore: \(m)")
        }
    }
}

// MARK: - Date

enum DateParsing {
    static let rome = TimeZone(identifier: "Europe/Rome")!

    private static let local: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = rome
        f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return f
    }()
    private static let offset: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()
    private static let apiDay: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = rome
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    /// Date già lette, per testo: `ClassEvent.start` ed `end` si calcolano dal testo a ogni accesso e Lezioni li chiede
    /// migliaia di volte a ogni disegno (filtri, giorni, conteggi). Senza questa memoria, con ~400 lezioni ogni disegno
    /// costava ~200 ms nella build Debug e l'app andava a scatti (Simone, 14/12/2026).
    private static let parseLock = NSLock()
    private static var parsed: [String: Date] = [:]

    /// "2026-10-06T17:30:00" (ora locale del centro)
    static func localDateTime(_ s: String) -> Date? {
        parseLock.lock(); defer { parseLock.unlock() }
        if let d = parsed[s] { return d }
        guard let d = local.date(from: String(s.prefix(19))) else { return nil }
        if parsed.count >= 20_000 { parsed.removeAll(keepingCapacity: true) }
        parsed[s] = d
        return d
    }
    /// "2026-10-03T05:00:00+02:00"
    static func offsetDateTime(_ s: String) -> Date? {
        offset.date(from: s) ?? localDateTime(s)
    }
    static func apiDayString(_ d: Date) -> String { apiDay.string(from: d) }
    /// "2026-12-08" → mezzanotte di quel giorno (ora del centro)
    static func day(_ s: String) -> Date? { apiDay.date(from: String(s.prefix(10))) }
    static func partitionDate(_ d: Date) -> Int {
        let c = calendar.dateComponents([.year, .month, .day], from: d)
        return (c.year ?? 0) * 10000 + (c.month ?? 0) * 100 + (c.day ?? 0)
    }
    /// Calendario del centro, creato una volta sola (prima se ne creava uno nuovo, con la sua Locale, a ogni accesso).
    static let calendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = rome
        cal.locale = Locale(identifier: "it_IT")
        return cal
    }()
}

extension Date {
    /// Formattatori già pronti per lingua e formato: crearne uno a ogni data mostrata (orario di ogni scheda, giorni della
    /// striscia) rallentava ogni disegno di Lezioni. DateFormatter si può usare da più thread per formattare.
    private static let fmtLock = NSLock()
    private static var fmtCache: [String: DateFormatter] = [:]

    private static func formatter(_ pattern: String, template: Bool) -> DateFormatter {
        let lang = AppLanguage.current
        let key = "\(lang.rawValue)|\(template ? "t" : "f")|\(pattern)"
        fmtLock.lock(); defer { fmtLock.unlock() }
        if let f = fmtCache[key] { return f }
        let f = DateFormatter(); f.locale = lang.locale; f.timeZone = DateParsing.rome
        if template { f.setLocalizedDateFormatFromTemplate(pattern) } else { f.dateFormat = pattern }
        fmtCache[key] = f
        return f
    }
    private func fmt(_ template: String) -> DateFormatter { Date.formatter(template, template: true) }
    var itShortDay: String { fmt("EEEdMMM").string(from: self) }
    /// "8" e "DIC" per il riquadro data degli avvisi del centro
    var dayNumber: String { fmt("d").string(from: self) }
    var monthShort: String { fmt("MMM").string(from: self).uppercased().replacingOccurrences(of: ".", with: "") }
    /// Nome del giorno come lo scrive la lingua (minuscolo in italiano, maiuscolo in inglese e tedesco).
    var weekdayLong: String { fmt("EEEE").string(from: self) }
    /// "SAB", "DOM"… per la striscia dei giorni di Lezioni.
    var weekdayShort: String { fmt("EEE").string(from: self).uppercased().replacingOccurrences(of: ".", with: "") }
    var itLongDay: String { fmt("EEEEdMMMM").string(from: self).capitalized }
    var itTime: String { Date.formatter("HH:mm", template: false).string(from: self) }
    var itDateTime: String { "\(itShortDay) \(itTime)" }
    var itFull: String { Date.formatter("EEE d MMM HH:mm:ss", template: false).string(from: self) }
}
