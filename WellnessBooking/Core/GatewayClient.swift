import Foundation

// MARK: - Modelli del server wellness-gateway

struct GWUser: Codable, Equatable {
    var id: String
    var username: String
    var displayName: String
    var isAdmin: Bool
    var oidcLinked: Bool? = nil   // Pocket ID collegato (gateway ≥ 0.2.25)
}

/// Trainer del centro con profilo pubblico (`GET /profiles/{id}/staff`, gateway ≥ 0.2.25): foto e nome per il filtro.
struct GWStaff: Codable, Hashable, Identifiable {
    var id: String
    var firstName: String
    var lastName: String
    var pictureUrl: String?
}

/// Livello di sicurezza del gateway (`GET /api/v1/security`). I testi dei controlli arrivano in italiano dal gateway,
/// come gli altri messaggi del server.
struct GWSecurity: Decodable, Equatable {
    var punteggio: Int
    /// "alto", "medio" o "basso".
    var livello: String
    var controlli: [Check]
    var aree: [String: Int]?
    var conteggi: [String: Int]?
    var versione: String?
    var elencoAree: [String]?

    struct Check: Decodable, Equatable {
        var area: String
        var id: String
        var titolo: String
        /// "ok", "attenzione" o "rischio".
        var stato: String
        var peso: Int?
        var dettaglio: String?
        var rimedio: String?
        /// Il rimedio è già pianificato in una versione successiva del gateway.
        var inArrivo: Bool?
        var uid: String { area + "/" + id }
    }

    /// Aree nell'ordine del gateway (Gateway, Container, App iPhone), poi le eventuali altre.
    var areas: [String] {
        var seen = elencoAree ?? []
        for c in controlli where !seen.contains(c.area) { seen.append(c.area) }
        return seen.filter { a in controlli.contains { $0.area == a } }
    }
}

struct GWProfile: Codable, Identifiable, Equatable {
    var id: String
    var label: String
    var username: String
    var displayName: String?
    var firstName: String?
    var lastName: String?
    var nickName: String?
    var email: String?
    var pictureUrl: String?
    var thumbUrl: String?
    var facilityUrl: String
    var facilityId: String
    var facilityName: String
    var maxBookings: Int
    var userId: String?
    var ownerUserIds: [String]?
    var limits: [GWLimit]?
    var lastLoginAt: Date?
    var lastLoginError: String?
    var activeBookings: Int
    var identity: [String: JSONValue]?   // userContext mywellness completo (senza token/password)
    var card: GWIdentityCard?            // dati mywellness normalizzati dal gateway (per la scheda profilo)
}

/// Dati del profilo mywellness normalizzati dal gateway; l'app li formatta nella lingua dell'utente.
struct GWIdentityCard: Codable, Equatable {
    var fullName: String
    var nickName: String?
    var email: String?
    var gender: String?
    var birthDate: String?          // YYYY-MM-DD
    var culture: String?            // es. it-IT
    var measurementSystem: String?  // Metric / Imperial
    var memberSince: Date?
    var timeZoneWindowsId: String?
    var userId: String?
    var extra: [String: String]?
}

/// Valore JSON generico (per i campi del profilo mywellness che il gateway inoltra così come sono).
enum JSONValue: Codable, Equatable, Hashable {
    case string(String), number(Double), bool(Bool), null
    case array([JSONValue]), object([String: JSONValue])
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let b = try? c.decode(Bool.self) { self = .bool(b) }
        else if let n = try? c.decode(Double.self) { self = .number(n) }
        else if let s = try? c.decode(String.self) { self = .string(s) }
        else if let a = try? c.decode([JSONValue].self) { self = .array(a) }
        else if let o = try? c.decode([String: JSONValue].self) { self = .object(o) }
        else { throw DecodingError.dataCorruptedError(in: c, debugDescription: "JSON non riconosciuto") }
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .string(let s): try c.encode(s)
        case .number(let n): try c.encode(n)
        case .bool(let b): try c.encode(b)
        case .null: try c.encodeNil()
        case .array(let a): try c.encode(a)
        case .object(let o): try c.encode(o)
        }
    }
    /// Testo leggibile del valore (vuoto per null/collezioni vuote).
    var display: String {
        switch self {
        case .string(let s): return s
        case .number(let n): return n == n.rounded() && abs(n) < 1e15 ? String(Int(n)) : String(n)
        case .bool(let b): return b ? String(localized: "Sì") : String(localized: "No")
        case .null: return ""
        case .array(let a): return a.map(\.display).filter { !$0.isEmpty }.joined(separator: ", ")
        case .object(let o): return o.keys.sorted().compactMap { k in let v = o[k]!.display; return v.isEmpty ? nil : "\(k): \(v)" }.joined(separator: " · ")
        }
    }
}

struct GWOpenRule: Codable, Identifiable, Equatable {
    var id: String = UUID().uuidString
    var pattern: String
    var daysBefore: Int
    var hour: Int
    var minute: Int
    var maxBookings: Int = 0
    var maxPerWeek: Int? = nil     // prenotazioni massime per settimana (lun-dom); nil/0 = nessun limite
    var validFrom: String? = nil   // YYYY-MM-DD: vale per le aperture da questo giorno (nil = sempre)
    var alsoAt: String? = nil      // HH:MM: secondo primo tentativo nello stesso giorno (gateway ≥ 0.2.10), nil = nessuno
    /// Ora e minuti del secondo tentativo, se impostato.
    var alsoHM: (h: Int, m: Int)? {
        let p = (alsoAt ?? "").split(separator: ":").compactMap { Int($0) }
        return p.count == 2 && (0..<24).contains(p[0]) && (0..<60).contains(p[1]) ? (p[0], p[1]) : nil
    }

    func applies(on day: String) -> Bool { (validFrom ?? "").isEmpty || validFrom! <= day }
}

extension GWSettings {
    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "Europe/Rome"); f.dateFormat = "yyyy-MM-dd"; return f
    }()
    /// Regola del gateway valida per una lezione e un giorno di apertura (stessa logica del gateway:
    /// prima le regole con nome, poi "*"; tra le valide vince la data di validità più recente).
    func rule(for name: String, on day: Date) -> GWOpenRule? {
        let d = Self.dayFormatter.string(from: day)
        func pick(_ rs: [GWOpenRule]) -> GWOpenRule? { rs.filter { $0.applies(on: d) }.max { ($0.validFrom ?? "") < ($1.validFrom ?? "") } }
        let named = openRules.filter { let p = $0.pattern.trimmingCharacters(in: .whitespaces); return !p.isEmpty && p != "*" && name.localizedCaseInsensitiveContains(p) }
        if let r = pick(named) { return r }
        return pick(openRules.filter { $0.pattern.trimmingCharacters(in: .whitespaces) == "*" })
    }
    /// Quando il gateway proverà a prenotare una lezione non ancora seguita: tutti i tentativi di apertura,
    /// come il gateway 0.2.10 (orario della regola, secondo orario "anche alle", apertura comunicata + 1 minuto).
    func fireTimes(for e: ClassEvent) -> (dates: [Date], rule: GWOpenRule)? {
        let cal = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Europe/Rome")!; return c }()
        guard let base = rule(for: e.name, on: e.start) else { return nil }
        let day: Date
        if followServerOpenTime, let o = e.opensOn { day = cal.startOfDay(for: o) }
        else { day = cal.date(byAdding: .day, value: -base.daysBefore, to: cal.startOfDay(for: e.start)) ?? e.start }
        guard let r = rule(for: e.name, on: day), let t = cal.date(bySettingHour: r.hour, minute: r.minute, second: 0, of: day) else { return nil }
        var ts = [t]
        if let hm = r.alsoHM, let t2 = cal.date(bySettingHour: hm.h, minute: hm.m, second: 0, of: day) { ts.append(t2) }
        if followServerOpenTime, let o = e.opensOn { ts.append(o.addingTimeInterval(60)) }
        ts.sort()
        var out: [Date] = []
        for x in ts where out.last.map({ x.timeIntervalSince($0) >= 60 }) ?? true { out.append(x) }
        return (out, r)
    }
    func fireAt(for e: ClassEvent) -> (date: Date, rule: GWOpenRule)? {
        fireTimes(for: e).flatMap { t in t.dates.first.map { ($0, t.rule) } }
    }
}

struct GWLimit: Codable, Equatable, Identifiable {
    var id: String { pattern }
    var pattern: String
    var active: Int
    var max: Int
    var perWeek: Int? = nil
    var thisWeek: Int? = nil
    /// Testo compatto: "Reformer 1/3 (sett. 1/2)".
    var summary: String {
        var s = max > 0 ? "\(pattern) \(active)/\(max)" : pattern
        if let w = perWeek, w > 0 { s += " (" + String(localized: "sett.") + " \(thisWeek ?? 0)/\(w))" }
        return s
    }
}

struct GWSettings: Codable, Equatable {
    var followServerOpenTime: Bool = true
    var openRules: [GWOpenRule] = []
    var leadMilliseconds: Int = 300
    var burstSeconds: Int = 120
    var pollSeconds: Int = 15
    var nearPollSeconds: Int = 3
    var nearHours: Int = 4
    var daysAhead: Int = 14
    var priorityNotifications: Bool = true
    var custom: Bool? = nil   // true = impostazioni personali diverse dalle predefinite del gateway
}

struct GWItem: Codable, Identifiable, Equatable {
    var id: String
    var profileId: String
    var classId: String
    var partitionDate: Int
    var name: String
    var start: Date
    var end: Date
    var room: String?
    var trainer: String?
    var pictureUrl: String?
    var serverOpensOn: Date?
    var fireAt: Date?
    var fireTimes: [Date]? = nil   // tutti i tentativi di apertura (gateway ≥ 0.2.10)
    var round: Int? = nil
    var recurring: Bool
    var state: String
    var lastMessage: String
    var lastCheck: Date?
    var attempts: Int
    var bookedAt: Date?
    var availablePlaces: Int?
    var maxParticipants: Int?
    var createdBy: String?
    var closureId: String? = nil   // chiusura del centro che tiene ferma la lezione (stato "closed", gateway ≥ 0.2.16)
    var closureKind: String? = nil // "vacation" | "suspension": ferma per un periodo di assenza del profilo (gateway ≥ 0.2.26)
}

/// Chiusura del centro (gateway ≥ 0.2.16): giorno o intervallo, fascia oraria facoltativa, motivo.
struct GWClosure: Codable, Identifiable, Equatable {
    var id: String
    var from: String               // AAAA-MM-GG
    var to: String? = nil
    var startTime: String? = nil   // HH:MM
    var endTime: String? = nil
    var note: String? = nil
    var source: String? = nil      // manual | holiday | technogym
    var affected: Int? = nil       // lezioni seguite ferme per questa chiusura
    var isHoliday: Bool { source == "holiday" }
    var fromDate: Date? { DateParsing.day(from) }
    var toDate: Date? { to.flatMap { $0.isEmpty ? nil : DateParsing.day($0) } }
}
/// Periodo di vacanza o di abbonamento sospeso (gateway ≥ 0.2.26): per i profili indicati il gateway non prenota.
struct GWAbsence: Codable, Identifiable, Equatable {
    struct Profile: Codable, Identifiable, Equatable { var id: String; var label: String }
    /// Lezione già prenotata nel periodo: il gateway non la disdice da solo.
    struct Booked: Codable, Identifiable, Equatable {
        var profileId: String; var profileLabel: String; var classId: String; var partitionDate: Int; var name: String; var start: Date
        var id: String { "\(profileId)|\(classId)|\(partitionDate)" }
    }
    var id: String
    var profileIds: [String]
    var from: String               // AAAA-MM-GG
    var to: String? = nil
    var kind: String
    var note: String? = nil
    var title: String? = nil
    var profiles: [Profile]? = nil
    var affected: Int? = nil
    var booked: [Booked]? = nil
    var absence: AbsenceKind { AbsenceKind(rawValue: kind) ?? .vacation }
    var fromDate: Date? { DateParsing.day(from) }
    var toDate: Date? { to.flatMap { $0.isEmpty ? nil : DateParsing.day($0) } }
    /// Giorni del periodo, estremi compresi.
    var days: Int {
        guard let f = fromDate else { return 1 }
        return (Calendar.current.dateComponents([.day], from: f, to: toDate ?? f).day ?? 0) + 1
    }
}
struct GWAbsences: Codable { var absences: [GWAbsence]; var profiles: [GWAbsence.Profile] }
struct GWHoliday: Codable, Identifiable, Equatable { var date: String; var name: String; var id: String { date } }
struct GWClosures: Codable { var closures: [GWClosure]; var openHolidays: [GWHoliday]?; var canEdit: Bool }

/// Lezione come restituita dal gateway: campi mywellness + start/end/opensOn/tracked.
struct GWClass: Decodable {
    var event: ClassEvent
    var tracked: GWItem?
    init(from decoder: Decoder) throws {
        event = try ClassEvent(from: decoder)
        let c = try decoder.container(keyedBy: Extra.self)
        tracked = try c.decodeIfPresent(GWItem.self, forKey: .tracked)
    }
    enum Extra: String, CodingKey { case tracked }
}

struct GWLogLine: Codable, Identifiable {
    var id: String { "\(time.timeIntervalSince1970)-\(text.hashValue)" }
    var time: Date
    var level: String
    var profileId: String?
    var text: String
}

/// Stato della campanella accanto al Registro (gateway ≥ 0.2.24, `GET /log/summary`): il livello peggiore delle righe
/// del registro dopo `since` (l'ultima apertura del Registro su questo dispositivo), al più 24 ore. `level` = info, warn o
/// error; `latest` = l'avviso o l'errore più recente.
struct GWLogSummary: Codable {
    var level: String
    var warnings: Int
    var errors: Int
    var latest: GWLogLine?
}

struct GWStatus: Codable {
    var version: String
    var startedAt: Date
    var nextWake: Date
    var profiles: Int
    var items: Int
    var activeItems: Int
    var push: Bool
    var publicUrl: String?
}

// MARK: - Client

/// Client REST per wellness-gateway (il container su Unraid). Token per dispositivo nel Keychain.
actor GatewayClient {
    struct Failure: LocalizedError {
        var message: String
        var status: Int
        var errorDescription: String? { message }
    }

    private(set) var baseURL: URL
    private(set) var token: String?
    private(set) var extraHeaders: [String: String] = [:]
    private let session: URLSession
    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        let iso = ISO8601DateFormatter(); iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let iso2 = ISO8601DateFormatter(); iso2.formatOptions = [.withInternetDateTime]
        d.dateDecodingStrategy = .custom { dec in
            let s = try dec.singleValueContainer().decode(String.self)
            if let t = iso.date(from: s) ?? iso2.date(from: s) { return t }
            throw DecodingError.dataCorrupted(.init(codingPath: dec.codingPath, debugDescription: "data non valida: \(s)"))
        }
        return d
    }()
    private let encoder: JSONEncoder = {
        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; return e
    }()

    init(baseURL: URL, token: String?) {
        self.baseURL = baseURL
        self.token = token
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 25
        cfg.waitsForConnectivity = true
        cfg.timeoutIntervalForResource = 40
        session = URLSession(configuration: cfg, delegate: NoRedirect(), delegateQueue: nil)
    }

    /// I redirect non si seguono: URLSession ripeterebbe la richiesta verso il nuovo host con gli header di Altro › Header
    /// e il Bearer del dispositivo. Cloudflare Access (302 verso la pagina di login) e un indirizzo sbagliato diventano errori.
    private final class NoRedirect: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest) async -> URLRequest? { nil }
    }

    private static let cloudflareAccessMessage = String(localized: "Bloccato da Cloudflare Access: in Altro › Header scrivi in CF-Access-Client-Id e CF-Access-Client-Secret il Client Id e il Client Secret del service token.")

    func configure(baseURL: URL, token: String?, extraHeaders: [String: String] = [:]) { self.baseURL = baseURL; self.token = token; self.extraHeaders = extraHeaders }
    func setExtraHeaders(_ h: [String: String]) { extraHeaders = h }
    var isLoggedIn: Bool { token != nil }

    private func request<T: Decodable>(_ method: String, _ path: String, query: [String: String] = [:], body: (any Encodable)? = nil, auth: Bool = true, as type: T.Type) async throws -> T {
        var comps = URLComponents(url: baseURL.appendingPathComponent("api/v1" + path), resolvingAgainstBaseURL: false)!
        if !query.isEmpty { comps.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) } }
        var req = URLRequest(url: comps.url!)
        req.httpMethod = method
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        for (k, v) in extraHeaders where !v.isEmpty { req.setValue(v, forHTTPHeaderField: k) }
        if auth, let token { req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        if let body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try encoder.encode(AnyEncodable(body))
        }
        let (data, resp) = try await session.data(for: req)
        guard let http = resp as? HTTPURLResponse else { throw Failure(message: "Risposta non valida", status: 0) }
        guard (200..<300).contains(http.statusCode) else {
            if (300..<400).contains(http.statusCode) {
                let to = http.value(forHTTPHeaderField: "Location").flatMap { URL(string: $0)?.host } ?? ""
                throw Failure(message: to.hasSuffix("cloudflareaccess.com") ? Self.cloudflareAccessMessage
                              : String(localized: "Il server rimanda a un altro indirizzo: controlla l'indirizzo del gateway (https://…)."),
                              status: http.statusCode)
            }
            if let ct = http.value(forHTTPHeaderField: "Content-Type"), ct.contains("text/html") {
                let host = http.url?.host ?? ""
                let msg = host.hasSuffix("cloudflareaccess.com") || http.statusCode == 302 || http.statusCode == 403
                    ? Self.cloudflareAccessMessage
                    : String(localized: "Il server ha risposto con una pagina web (proxy o Cloudflare Access?)")
                throw Failure(message: msg, status: http.statusCode)
            }
            let msg = (try? decoder.decode(ErrorBody.self, from: data))?.error ?? "HTTP \(http.statusCode)"
            throw Failure(message: msg, status: http.statusCode)
        }
        if T.self == Empty.self { return Empty() as! T }
        return try decoder.decode(T.self, from: data)
    }
    struct Empty: Decodable {}
    struct ErrorBody: Decodable { var error: String? }

    // MARK: Health
    struct Health: Decodable { var status: String; var version: String }
    /// GET /healthz (senza autenticazione): il container è su?
    func health() async throws -> Health {
        var req = URLRequest(url: baseURL.appendingPathComponent("healthz"))
        req.timeoutInterval = 12
        for (k, v) in extraHeaders where !v.isEmpty { req.setValue(v, forHTTPHeaderField: k) }
        let (data, resp) = try await session.data(for: req)
        guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw Failure(message: String(localized: "Gateway non raggiungibile"), status: (resp as? HTTPURLResponse)?.statusCode ?? 0)
        }
        return try decoder.decode(Health.self, from: data)
    }

    // MARK: Auth
    struct LoginResponse: Decodable { var token: String; var user: GWUser; var version: String?; var push: Bool? }
    func login(username: String, password: String, deviceName: String) async throws -> LoginResponse {
        struct B: Encodable { let username, password, deviceName: String; let selfOnly: Bool }
        let r = try await request("POST", "/auth/login", body: B(username: username, password: password, deviceName: deviceName, selfOnly: true), auth: false, as: LoginResponse.self)
        token = r.token
        return r
    }
    // MARK: Pocket ID (gateway ≥ 0.2.25): da internet si entra solo con Pocket ID, in casa con utente e password
    /// Cosa mostrare nella pagina di accesso (`GET /setup`, senza autenticazione).
    struct SetupInfo: Decodable { var version: String?; var oidc: Bool?; var passwordLogin: Bool?; var fromInternet: Bool? }
    func setupInfo() async throws -> SetupInfo { try await request("GET", "/setup", auth: false, as: SetupInfo.self) }
    /// Scambia il codice monouso del ritorno da Pocket ID col token del dispositivo (verificatore PKCE dell'app).
    func oidcExchange(code: String, verifier: String, deviceName: String) async throws -> LoginResponse {
        struct B: Encodable { let code, verifier, deviceName: String }
        let r = try await request("POST", "/auth/oidc/exchange", body: B(code: code, verifier: verifier, deviceName: deviceName), auth: false, as: LoginResponse.self)
        token = r.token
        return r
    }
    /// Percorso monouso per collegare Pocket ID all'utente di questo dispositivo.
    func oidcLinkPath() async throws -> String {
        struct B: Encodable { let client = "app" }; struct R: Decodable { var path: String }
        return try await request("POST", "/me/oidc/link", body: B(), as: R.self).path
    }
    func oidcUnlink() async throws { _ = try await request("DELETE", "/me/oidc", as: Empty.self) }
    func staff(profile: String) async throws -> [GWStaff] { try await request("GET", "/profiles/\(profile)/staff", as: [GWStaff].self) }

    func logout() async { _ = try? await request("POST", "/auth/logout", as: Empty.self); token = nil }
    struct Me: Decodable { var user: GWUser; var version: String; var push: Bool; var myProfileId: String?; var oidc: Bool?; var oidcLinked: Bool? }
    func me() async throws -> Me { try await request("GET", "/me", as: Me.self) }
    func registerAPNS(token t: String) async throws { struct B: Encodable { let token: String }; _ = try await request("POST", "/devices/apns", body: B(token: t), as: Empty.self) }
    func testNotification() async throws -> Int { struct R: Decodable { var sent: Int }; return try await request("POST", "/devices/test-notification", as: R.self).sent }
    func status() async throws -> GWStatus { try await request("GET", "/status", as: GWStatus.self) }

    // MARK: Profili
    func profiles() async throws -> [GWProfile] { try await request("GET", "/profiles", as: [GWProfile].self) }
    func addProfile(label: String, username: String, password: String, facilityUrl: String, maxBookings: Int, isPrivate: Bool, mine: Bool) async throws -> GWProfile {
        struct B: Encodable { let label, username, password, facilityUrl: String; let maxBookings: Int; let `private`: Bool; let mine: Bool }
        return try await request("POST", "/profiles", body: B(label: label, username: username, password: password, facilityUrl: facilityUrl, maxBookings: maxBookings, private: isPrivate, mine: mine), as: GWProfile.self)
    }
    /// Altro centro per lo stesso account mywellness: il gateway copia credenziali e proprietario dal profilo sorgente.
    func addCenter(copyFrom profileId: String, facilityUrl: String, maxBookings: Int) async throws -> GWProfile {
        struct B: Encodable { let facilityUrl: String; let maxBookings: Int; let copyFromProfileId: String }
        return try await request("POST", "/profiles", body: B(facilityUrl: facilityUrl, maxBookings: maxBookings, copyFromProfileId: profileId), as: GWProfile.self)
    }
    func deleteProfile(_ id: String) async throws { _ = try await request("DELETE", "/profiles/\(id)", as: Empty.self) }
    func relogin(_ id: String) async throws -> GWProfile { try await request("POST", "/profiles/\(id)/relogin", as: GWProfile.self) }
    func classes(profile: String, refresh: Bool) async throws -> [GWClass] {
        try await request("GET", "/profiles/\(profile)/classes", query: refresh ? ["refresh": "1"] : [:], as: [GWClass].self)
    }
    func bookings(profile: String, refresh: Bool) async throws -> [GWClass] {
        try await request("GET", "/profiles/\(profile)/bookings", query: refresh ? ["refresh": "1"] : [:], as: [GWClass].self)
    }
    func unbook(profile: String, classId: String, partitionDate: Int) async throws {
        struct B: Encodable { let classId: String; let partitionDate: Int }
        _ = try await request("POST", "/profiles/\(profile)/unbook", body: B(classId: classId, partitionDate: partitionDate), as: Empty.self)
    }

    func leaveWaitingList(profile: String, classId: String, partitionDate: Int, removeItem: Bool) async throws {
        struct B: Encodable { let classId: String; let partitionDate: Int; let removeItem: Bool }
        _ = try await request("POST", "/profiles/\(profile)/leave-waiting-list", body: B(classId: classId, partitionDate: partitionDate, removeItem: removeItem), as: Empty.self)
    }

    // MARK: Items
    func items(profile: String? = nil) async throws -> [GWItem] {
        try await request("GET", "/items", query: profile.map { ["profile": $0] } ?? [:], as: [GWItem].self)
    }
    func addItem(profile: String, classId: String, partitionDate: Int, recurring: Bool) async throws -> GWItem {
        struct B: Encodable { let profileId, classId: String; let partitionDate: Int; let recurring: Bool }
        return try await request("POST", "/items", body: B(profileId: profile, classId: classId, partitionDate: partitionDate, recurring: recurring), as: GWItem.self)
    }
    /// Esito della rimozione: il gateway disdice anche su mywellness (prenotazione o lista d'attesa).
    struct RemoveResult: Decodable { var ok: Bool; var removed: Int; var unbooked: [String]; var leftWaitingList: [String]; var errors: [String] }
    func deleteItem(_ id: String, rule: Bool) async throws -> RemoveResult {
        try await request("DELETE", "/items/\(id)", query: rule ? ["rule": "1"] : [:], as: RemoveResult.self)
    }
    func retry(_ id: String) async throws -> GWItem {
        try await request("POST", "/items/\(id)/retry", as: GWItem.self)
    }

    // MARK: Impostazioni e registro
    func settings() async throws -> GWSettings { try await request("GET", "/settings", as: GWSettings.self) }
    func putSettings(_ s: GWSettings) async throws -> GWSettings { try await request("PUT", "/settings", body: s, as: GWSettings.self) }
    /// Torna alle impostazioni predefinite del gateway (elimina quelle personali).
    func resetSettings() async throws -> GWSettings { try await request("DELETE", "/settings", as: GWSettings.self) }
    /// Livello di sicurezza (gateway ≥ 0.2.14, solo amministratori): lo stesso della card nelle Impostazioni della web UI.
    func security() async throws -> GWSecurity { try await request("GET", "/security", as: GWSecurity.self) }
    // Chiusure del centro (gateway ≥ 0.2.16; i più vecchi rispondono 404)
    func closures() async throws -> GWClosures { try await request("GET", "/closures", as: GWClosures.self) }
    func addClosure(from: String, to: String?, startTime: String?, endTime: String?, note: String?) async throws -> GWClosure {
        struct B: Encodable { let from: String; let to: String?; let startTime: String?; let endTime: String?; let note: String? }
        return try await request("POST", "/closures", body: B(from: from, to: to, startTime: startTime, endTime: endTime, note: note), as: GWClosure.self)
    }
    func deleteClosure(_ id: String) async throws { _ = try await request("DELETE", "/closures/\(id)", as: Empty.self) }
    // Vacanze e abbonamenti sospesi (gateway ≥ 0.2.26; i più vecchi rispondono 404)
    func absences() async throws -> GWAbsences { try await request("GET", "/absences", as: GWAbsences.self) }
    private struct AbsenceBody: Encodable { let profileIds: [String]; let from: String; let to: String?; let kind: String; let note: String }
    func addAbsence(profileIds: [String], from: String, to: String?, kind: String, note: String) async throws -> GWAbsence {
        try await request("POST", "/absences", body: AbsenceBody(profileIds: profileIds, from: from, to: to, kind: kind, note: note), as: GWAbsence.self)
    }
    func updateAbsence(_ id: String, profileIds: [String], from: String, to: String?, kind: String, note: String) async throws -> GWAbsence {
        try await request("PUT", "/absences/\(id)", body: AbsenceBody(profileIds: profileIds, from: from, to: to, kind: kind, note: note), as: GWAbsence.self)
    }
    func deleteAbsence(_ id: String) async throws { _ = try await request("DELETE", "/absences/\(id)", as: Empty.self) }
    func log(limit: Int = 200) async throws -> [GWLogLine] { try await request("GET", "/log", query: ["limit": String(limit)], as: [GWLogLine].self) }
    /// Riepilogo per la campanella (gateway ≥ 0.2.24; i più vecchi rispondono 404 e la campanella non compare).
    func logSummary(since: Date?) async throws -> GWLogSummary {
        var q: [String: String] = [:]
        if let since { q["since"] = ISO8601DateFormatter().string(from: since) }
        return try await request("GET", "/log/summary", query: q, as: GWLogSummary.self)
    }
}


// MARK: Persone (soci visti nelle lezioni; dati pubblici raccolti dal gateway in people.db)
struct GWMember: Codable, Identifiable, Equatable {
    var id: String
    var nickName: String
    var firstName: String? = nil   // dal profilo pubblico mywellness (gateway ≥ 0.2.8; vuoto se privato)
    var lastName: String? = nil
    var pictureUrl: String?
    var `private`: Bool
    var firstSeen: String
    var lastSeen: String
    var seenCount: Int
    var classes: [String]?
    var joinedOn: String?
    var station: String?
    var equipment: String?
    var extra: [String: JSONValue]?
    /// Nome e cognome del profilo pubblico, se il gateway li ha letti.
    var fullName: String? {
        let n = [firstName, lastName].compactMap { $0?.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: " ")
        return `private` || n.isEmpty ? nil : n
    }
    var displayName: String { `private` ? String(localized: "Profilo privato") : (fullName ?? (nickName.isEmpty ? "—" : nickName)) }
    /// Il nickname come riga secondaria quando il titolo è nome e cognome.
    var secondaryNick: String? { fullName != nil && !nickName.isEmpty ? nickName : nil }
}
struct GWParticipants: Decodable { var participants: [GWMember]; var observedAt: String?; var liveError: String? }
struct GWAttendance: Decodable, Identifiable, Hashable {
    var classId: String; var partitionDate: Int; var name: String; var start: Date; var room: String?; var trainer: String?; var joinedOn: String?; var station: String?
    var id: String { "\(classId)|\(partitionDate)" }
}
/// Il gateway manda anche `leaderboard` (posizioni in classifica): dal 7/12/2026 l'app non la mostra e non la decodifica.
struct GWMemberDetail: Decodable { var member: GWMember; var attendance: [GWAttendance] }
struct GWPeopleStats: Decodable { var members: Int; var classes: Int; var attendance: Int; var lastUpdate: String? }

extension GatewayClient {
    func participants(profile: String, classId: String, partitionDate: Int, live: Bool = true) async throws -> GWParticipants {
        try await request("GET", "/profiles/\(profile)/classes/\(classId)/\(partitionDate)/participants", query: live ? [:] : ["live": "0"], as: GWParticipants.self)
    }
    func members(facility: String?, query: String) async throws -> [GWMember] {
        var q: [String: String] = ["limit": "300"]
        if let f = facility { q["facility"] = f }
        if !query.isEmpty { q["q"] = query }
        return try await request("GET", "/people/members", query: q, as: [GWMember].self)
    }
    func member(_ id: String) async throws -> GWMemberDetail { try await request("GET", "/people/members/\(id)", as: GWMemberDetail.self) }
    func peopleStats() async throws -> GWPeopleStats { try await request("GET", "/people/stats", as: GWPeopleStats.self) }
}
