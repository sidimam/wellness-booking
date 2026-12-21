import CryptoKit
import Foundation
import SwiftUI

/// Modalità server: l'app è il telecomando del container wellness-gateway su Unraid.
extension BookingEngine {
    var serverUsername: String { Keychain.get("gw.username") ?? "" }
    /// Header aggiunti a ogni richiesta al gateway (pagina «Header»), nel Keychain come JSON in `gw.headers`.
    /// Le build fino alla 25 tenevano solo il service token di Cloudflare Access in `gw.cf-id` e `gw.cf-secret`:
    /// finché non si salva la pagina nuova, quei due valori diventano le due voci predefinite.
    var gatewayHeaders: [CustomHeader] {
        if let s = Keychain.get("gw.headers"), let list = try? JSONDecoder().decode([CustomHeader].self, from: Data(s.utf8)) { return list }
        return [CustomHeader(name: CustomHeader.cfID, value: Keychain.get("gw.cf-id") ?? ""),
                CustomHeader(name: CustomHeader.cfSecret, value: Keychain.get("gw.cf-secret") ?? "")]
    }
    /// Header che partono davvero: tutti quelli configurati, cioè con un nome valido e un valore. Nessun interruttore:
    /// le due voci di Cloudflare Access vuote non partono.
    var activeGatewayHeaders: [String: String] {
        var out: [String: String] = [:]
        for h in gatewayHeaders where h.isSendable { out[h.trimmedName] = h.trimmedValue }
        return out
    }
    /// Riga di riepilogo in Altro: «Nessuno» o quanti header partono.
    var gatewayHeadersSummary: String {
        let n = gatewayHeaders.activeCount
        return n == 0 ? String(localized: "Nessuno") : String(localized: "\(n) attivi")
    }
    /// Salva l'elenco e lo applica subito alle richieste al gateway.
    func saveGatewayHeaders(_ list: [CustomHeader]) async {
        if let d = try? JSONEncoder().encode(list.cleaned) { Keychain.set(String(decoding: d, as: UTF8.self), for: "gw.headers") }
        Keychain.delete("gw.cf-id"); Keychain.delete("gw.cf-secret")
        await gateway.setExtraHeaders(activeGatewayHeaders)
        objectWillChange.send()
    }
    var gatewayHostLabel: String {
        let host = URL(string: settings.serverURL)?.host ?? settings.serverURL
        let v = serverVersion.hasPrefix("v") ? serverVersion : "v" + serverVersion
        return "\(host) · \(serverUser?.displayName ?? serverUsername)\(serverVersion.isEmpty ? "" : " · \(v)")"
    }

    func restoreServer() async {
        await gateway.setExtraHeaders(activeGatewayHeaders)
        guard Keychain.get("gw.token") != nil else { return }
        do {
            let me = try await gateway.me()
            serverUser = me.user; serverVersion = me.version; serverPush = me.push
            serverOIDC = me.oidc ?? false; serverOIDCLinked = me.oidcLinked ?? false
            await refreshServer(force: false)
            startServerPolling()
        } catch {
            if (error as? GatewayClient.Failure)?.status == 401 {
                Keychain.delete("gw.token"); serverUser = nil
                addLog("Sessione del gateway scaduta: accedi di nuovo", .warn)
            } else {
                // offline: mantieni la modalità server con i dati in cache
                if let u = Keychain.get("gw.user"), let d = try? JSONDecoder().decode(GWUser.self, from: Data(u.utf8)) { serverUser = d }
                lastError = error.localizedDescription
                startServerPolling()   // riprova da solo ogni 20 s invece di aspettare "Verifica ora"
            }
        }
    }

    @discardableResult
    func serverLogin(url: String, username: String, password: String) async -> Bool {
        guard let base = URL(string: url.trimmingCharacters(in: .whitespaces)), base.scheme != nil else {
            lastError = String(localized: "Indirizzo del server non valido"); return false
        }
        await gateway.configure(baseURL: base, token: nil, extraHeaders: activeGatewayHeaders)
        do {
            let r = try await gateway.login(username: username, password: password, deviceName: UIDevice.current.name)
            await completeServerLogin(base: base, r, username: username, via: nil)
            return true
        } catch {
            lastError = error.localizedDescription
            addLog("Login al gateway fallito: \(error.localizedDescription)", .error)
            return false
        }
    }

    /// Dopo un accesso riuscito (password o Pocket ID): token nel Keychain, modalità server, primo aggiornamento.
    private func completeServerLogin(base: URL, _ r: GatewayClient.LoginResponse, username: String, via: String?) async {
        settings.serverURL = base.absoluteString
        Keychain.set(r.token, for: "gw.token"); Keychain.set(username, for: "gw.username")
        if let d = try? JSONEncoder().encode(r.user) { Keychain.set(String(decoding: d, as: UTF8.self), for: "gw.user") }
        serverUser = r.user; serverVersion = r.version ?? ""; serverPush = r.push ?? false
        settings.profileChosen = false; settings.selectedProfileID = ""
        staff = []; staffProfileID = ""
        lastError = nil
        if isRunning { stop() }
        addLog("Collegata al gateway \(base.host ?? "") come \(r.user.displayName)\(via.map { " (\($0))" } ?? "")", .success)
        Notifier.shared.requestAuthorization()
        if let me = try? await gateway.me() { serverOIDC = me.oidc ?? false; serverOIDCLinked = me.oidcLinked ?? false }
        await refreshServer(force: true)
        startServerPolling()
    }

    // MARK: - Pocket ID (gateway ≥ 0.2.25)
    // Simone, 12/12/2026: «in lan accesso utente e password e booking.manieridimambro.it con pocket id». La pagina di
    // Pocket ID si apre in una sessione web dell'app (ASWebAuthenticationSession) e torna su wellnessbooking://oidc.

    /// Cosa offre il gateway a quell'indirizzo, con gli header scritti nel modulo (anche non ancora salvati). nil se non
    /// risponde o è più vecchio della 0.2.25 (allora resta l'accesso con la password).
    func probeGateway(url: String, headers: [String: String]) async -> GatewayClient.SetupInfo? {
        guard let base = URL(string: url.trimmingCharacters(in: .whitespaces)), base.scheme?.hasPrefix("http") == true, base.host != nil else { return nil }
        let probe = GatewayClient(baseURL: base, token: nil)
        await probe.setExtraHeaders(headers)
        return try? await probe.setupInfo()
    }

    /// Indirizzo di avvio dell'accesso con Pocket ID e verificatore PKCE da tenere fino al ritorno.
    func pocketLoginStart(url: String) async -> (url: URL, verifier: String, base: URL)? {
        guard let base = URL(string: url.trimmingCharacters(in: .whitespaces)), base.scheme != nil else {
            lastError = String(localized: "Indirizzo del server non valido"); return nil
        }
        await gateway.configure(baseURL: base, token: nil, extraHeaders: activeGatewayHeaders)
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        let verifier = Data(bytes).base64URL
        let challenge = Data(SHA256.hash(data: Data(verifier.utf8))).base64URL
        var comps = URLComponents(url: base.appendingPathComponent("auth/oidc/start"), resolvingAgainstBaseURL: false)!
        comps.queryItems = [URLQueryItem(name: "client", value: "app"), URLQueryItem(name: "challenge", value: challenge)]
        return (comps.url!, verifier, base)
    }

    /// Ritorno da Pocket ID (wellnessbooking://oidc?code=… o ?error=…): scambio del codice e accesso.
    @discardableResult
    func pocketLoginFinish(base: URL, callback: URL, verifier: String) async -> Bool {
        let q = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        if let e = q.first(where: { $0.name == "error" })?.value {
            lastError = "Pocket ID: " + e
            addLog("Accesso con Pocket ID non riuscito: \(e)", .error)
            return false
        }
        guard let code = q.first(where: { $0.name == "code" })?.value else {
            lastError = String(localized: "Pocket ID non ha restituito il codice di accesso"); return false
        }
        do {
            let r = try await gateway.oidcExchange(code: code, verifier: verifier, deviceName: UIDevice.current.name)
            await completeServerLogin(base: base, r, username: r.user.username, via: "Pocket ID")
            return true
        } catch {
            lastError = error.localizedDescription
            addLog("Accesso con Pocket ID non riuscito: \(error.localizedDescription)", .error)
            return false
        }
    }

    /// Indirizzo monouso per collegare Pocket ID all'utente di questo dispositivo.
    func pocketLinkURL() async throws -> URL {
        let path = try await gateway.oidcLinkPath()
        guard let base = URL(string: settings.serverURL), let u = URL(string: path, relativeTo: base)?.absoluteURL else {
            throw GatewayClient.Failure(message: String(localized: "Indirizzo del server non valido"), status: 0)
        }
        return u
    }

    /// Ritorno dal collegamento (wellnessbooking://oidc?linked=1 o ?error=…).
    func pocketLinkFinish(callback: URL) async {
        let q = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        if let e = q.first(where: { $0.name == "error" })?.value {
            lastError = "Pocket ID: " + e
            addLog("Collegamento di Pocket ID non riuscito: \(e)", .error)
        } else if q.contains(where: { $0.name == "linked" }) {
            lastError = nil
            addLog("Pocket ID collegato: da internet ora entri con Pocket ID", .success)
        }
        if let me = try? await gateway.me() { serverUser = me.user; serverOIDC = me.oidc ?? false; serverOIDCLinked = me.oidcLinked ?? false }
    }

    func pocketUnlink() async {
        do {
            try await gateway.oidcUnlink()
            serverOIDCLinked = false
            addLog("Pocket ID scollegato", .warn)
        } catch { lastError = error.localizedDescription }
    }

    /// Trainer del centro del profilo scelto, una volta per profilo (gateway ≥ 0.2.25; con uno più vecchio resta vuoto).
    func loadStaffIfNeeded() async {
        guard let p = selectedProfile, p.id != staffProfileID else { return }
        if let list = try? await gateway.staff(profile: p.id) {
            staff = list; staffProfileID = p.id
        }
    }

    func serverLogout() async {
        await gateway.logout()
        ["gw.token", "gw.user"].forEach(Keychain.delete)
        serverUser = nil; profiles = []; bookings = []; serverStatus = nil; serverSettings = nil
        serverOIDC = false; serverOIDCLinked = false; staff = []; staffProfileID = ""
        closures = []; openHolidays = []; closuresCanEdit = false; closuresAvailable = false
        absences = []; absenceProfiles = []; absencesAvailable = nil
        serverPollTask?.cancel(); serverPollTask = nil
        items = []
        addLog("Scollegata dal gateway")
    }

    func startServerPolling() {
        serverPollTask?.cancel()
        serverPollTask = Task { [weak self] in
            while !Task.isCancelled {
                // Un ciclo sostituito da startServerPolling() viene annullato mentre dorme: deve uscire, non fare
                // un ultimo controllo annullato che segnerebbe il gateway come non raggiungibile.
                do { try await Task.sleep(nanoseconds: 20_000_000_000) } catch { return }
                guard let self, self.isServerMode else { return }
                await self.refreshServer(force: false, quiet: true)
            }
        }
    }

    /// Scarica profili, lezioni del profilo selezionato, item, prenotazioni e stato.
    /// Verifica che il container risponda (/healthz).
    @discardableResult
    func checkServerHealth() async -> Bool {
        // Due tentativi: al rientro dallo sfondo la rete impiega qualche istante a tornare e un
        // singolo errore non deve far risultare il gateway "non raggiungibile".
        for attempt in 0..<2 {
            do {
                let h = try await gateway.health()
                serverOnline = true; serverLastSeen = Date()
                if !h.version.isEmpty { serverVersion = h.version }
                return true
            } catch {
                if attempt == 0 { try? await Task.sleep(nanoseconds: 1_500_000_000) }
            }
        }
        // Richiesta annullata (ciclo sostituito, vista chiusa): non dice niente sul gateway, lo stato resta com'era.
        if Task.isCancelled { return false }
        serverOnline = false
        return false
    }

    /// Rientro in primo piano: riparte il polling (iOS lo sospende in background) e aggiorna subito.
    func resumeServer() async {
        guard isServerMode else { return }
        if serverPollTask == nil || serverPollTask?.isCancelled == true { startServerPolling() }
        await refreshServer(force: false)
    }

    func refreshServer(force: Bool, quiet: Bool = false) async {
        guard isServerMode, !isRefreshing else { return }
        isRefreshing = true; defer { isRefreshing = false }
        guard await checkServerHealth() else {
            if !quiet { lastError = String(localized: "Gateway non raggiungibile: controlla rete, tunnel o container") }
            return
        }
        do {
            profiles = try await gateway.profiles()
            let mine = profiles.first { $0.userId == serverUser?.id }?.id
            if !settings.profileChosen, let mine, settings.selectedProfileID != mine {
                settings.selectedProfileID = mine          // di default ognuno vede il proprio profilo
            }
            if settings.selectedProfileID.isEmpty || !profiles.contains(where: { $0.id == settings.selectedProfileID }) {
                settings.selectedProfileID = mine ?? profiles.first?.id ?? ""
                settings.profileChosen = false
            }
            let labels = Dictionary(uniqueKeysWithValues: profiles.map { ($0.id, $0.label) })
            let gwItems = try await gateway.items(profile: settings.selectedProfileID.isEmpty ? nil : settings.selectedProfileID)
            items = gwItems.map { WatchItem(gw: $0, profileLabel: labels[$0.profileId]) }.sorted { $0.start < $1.start }
            if let p = selectedProfile {
                async let cls = gateway.classes(profile: p.id, refresh: force)
                async let bks = gateway.bookings(profile: p.id, refresh: false)
                classes = try await cls.map(\.event).sorted { $0.start < $1.start }
                bookings = try await bks.map(\.event).sorted { $0.start < $1.start }
            } else { classes = []; bookings = [] }
            serverStatus = try? await gateway.status()
            await loadStaffIfNeeded()
            if serverSettings == nil || force { serverSettings = try? await gateway.settings() }
            await loadClosures()
            await refreshLogSummary()
            lastRefresh = Date(); lastError = nil
        } catch {
            if (error as? GatewayClient.Failure)?.status == 401 {
                // conferma con /me prima di scollegare: evita logout per un 401 sporadico
                if (try? await gateway.me()) == nil { Keychain.delete("gw.token"); serverUser = nil; addLog("Sessione del gateway scaduta", .warn) }
            } else if !quiet { lastError = error.localizedDescription }
        }
    }

    // MARK: - Livello di sicurezza (gateway ≥ 0.2.14, amministratori)

    func loadSecurity() async throws -> GWSecurity { try await gateway.security() }

    // MARK: - Chiusure del centro (gateway ≥ 0.2.16)

    func loadClosures() async {
        guard isServerMode else { return }
        if let r = try? await gateway.closures() {
            closures = r.closures; openHolidays = r.openHolidays ?? []; closuresCanEdit = r.canEdit; closuresAvailable = true
        } else { closuresAvailable = false }
    }

    /// Nuova chiusura (amministratori). Restituisce l'errore del gateway, nil se è andata.
    func addClosure(from: Date, to: Date?, startTime: String?, endTime: String?, note: String) async -> String? {
        do {
            _ = try await gateway.addClosure(from: DateParsing.apiDayString(from), to: to.map(DateParsing.apiDayString),
                                             startTime: startTime, endTime: endTime, note: note.trimmingCharacters(in: .whitespaces))
            await loadClosures(); await refreshServer(force: false)
            return nil
        } catch { return error.localizedDescription }
    }

    /// Toglie una chiusura; su una festività la segna aperta (il gateway torna a prenotare quel giorno).
    func deleteClosure(_ c: GWClosure) async {
        do { try await gateway.deleteClosure(c.id); await loadClosures(); await refreshServer(force: false) }
        catch { lastError = error.localizedDescription }
    }

    /// Richiude una festività segnata aperta.
    func recloseHoliday(_ h: GWHoliday) async {
        do { _ = try await gateway.addClosure(from: h.date, to: nil, startTime: nil, endTime: nil, note: nil); await loadClosures(); await refreshServer(force: false) }
        catch { lastError = error.localizedDescription }
    }

    // MARK: - Vacanze e abbonamenti sospesi (gateway ≥ 0.2.26)

    func loadAbsences() async {
        guard isServerMode else { return }
        do {
            let r = try await gateway.absences()
            absences = r.absences; absenceProfiles = r.profiles; absencesAvailable = true
        } catch {
            if (error as? GatewayClient.Failure)?.status == 404 { absencesAvailable = false }
        }
    }

    /// Nuovo periodo o modifica di uno esistente. Restituisce il periodo salvato (con le lezioni già prenotate che
    /// ci cadono) oppure l'errore del gateway.
    func saveAbsence(id: String?, profileIds: [String], from: Date, to: Date?, kind: AbsenceKind, note: String) async -> Result<GWAbsence, Error> {
        let f = DateParsing.apiDayString(from), t = to.map(DateParsing.apiDayString)
        let n = note.trimmingCharacters(in: .whitespaces)
        do {
            let a: GWAbsence
            if let id { a = try await gateway.updateAbsence(id, profileIds: profileIds, from: f, to: t, kind: kind.rawValue, note: n) }
            else { a = try await gateway.addAbsence(profileIds: profileIds, from: f, to: t, kind: kind.rawValue, note: n) }
            addLog("\(kind.title): \(f)\(t.map { " → \($0)" } ?? "") salvato sul gateway", .info)
            await loadAbsences(); await refreshServer(force: false)
            return .success(a)
        } catch { return .failure(error) }
    }

    /// Toglie il periodo (per i profili dell'utente): le lezioni ferme tornano in prenotazione.
    func deleteAbsence(_ a: GWAbsence) async {
        do { try await gateway.deleteAbsence(a.id); await loadAbsences(); await refreshServer(force: false) }
        catch { lastError = error.localizedDescription }
    }

    /// Disdice una lezione già prenotata che cade in un periodo di assenza (anche di un profilo non selezionato).
    func unbookAbsence(_ b: GWAbsence.Booked) async -> String? {
        do {
            try await gateway.unbook(profile: b.profileId, classId: b.classId, partitionDate: b.partitionDate)
            addLog("Disdetta inviata al gateway: \(b.name) \(b.start.itDateTime) per \(b.profileLabel)", .warn)
            Haptics.success(enabled: settings.hapticsEnabled)
            await loadAbsences(); await refreshServer(force: true)
            return nil
        } catch { return error.localizedDescription }
    }

    func selectProfile(_ id: String) {
        settings.selectedProfileID = id
        settings.profileChosen = (id != profiles.first { $0.userId == serverUser?.id }?.id)
        Task { await refreshServer(force: false) }
    }

    func serverAdd(_ events: [ClassEvent], recurring: Bool) async {
        guard let p = selectedProfile else { lastError = String(localized: "Nessun profilo mywellness sul gateway"); return }
        var n = 0
        for e in events {
            do { _ = try await gateway.addItem(profile: p.id, classId: e.id, partitionDate: e.partitionDate, recurring: recurring); n += 1 }
            catch { lastError = error.localizedDescription; addLog("Aggiunta fallita (\(e.name)): \(error.localizedDescription)", .error) }
        }
        if n > 0 { addLog("Aggiunte \(n) lezioni al gateway per \(p.label)\(recurring ? " (ogni settimana)" : "")", .success); Haptics.success(enabled: settings.hapticsEnabled) }
        await refreshServer(force: false)
    }

    /// Rimuove la lezione (o la ricorrenza) sul gateway, che la disdice anche su mywellness.
    func serverRemove(_ item: WatchItem, rule: Bool) async {
        do {
            let r = try await gateway.deleteItem(item.id, rule: rule)
            for u in r.unbooked { addLog("Disdetta su mywellness: \(u)", .warn) }
            for l in r.leftWaitingList { addLog("Uscita dalla lista d'attesa: \(l)", .warn) }
            if r.errors.isEmpty {
                addLog(rule ? "Ricorrenza fermata: \(item.name)" : "Rimossa: \(item.name) \(item.start.itDateTime)", .info)
                Haptics.success(enabled: settings.hapticsEnabled)
            } else {
                lastError = r.errors.joined(separator: "\n")
                for e in r.errors { addLog(e, .error) }
            }
        } catch { lastError = error.localizedDescription }
        await refreshServer(force: true)
    }

    func serverRetry(_ item: WatchItem) async {
        do { _ = try await gateway.retry(item.id) } catch { lastError = error.localizedDescription }
        await refreshServer(force: false)
    }

    /// Disdice su mywellness tramite il gateway. `profileId` è quello della lezione seguita (che può essere di un profilo
    /// non selezionato, nell'elenco con tutti i profili); senza, il profilo selezionato.
    func serverUnbook(classId: String, partitionDate: Int, profileId: String? = nil) async {
        guard let p = profileId.flatMap({ id in profiles.first { $0.id == id } }) ?? selectedProfile else {
            addLog("Disdetta non inviata: nessun profilo mywellness", .error); return
        }
        do {
            try await gateway.unbook(profile: p.id, classId: classId, partitionDate: partitionDate)
            addLog("Disdetta inviata al gateway per \(p.label)", .warn)
            Haptics.success(enabled: settings.hapticsEnabled)
        } catch { lastError = error.localizedDescription; addLog("Disdetta fallita: \(error.localizedDescription)", .error) }
        await refreshServer(force: true)
    }

    func serverLeaveWaitingList(_ item: WatchItem) async {
        guard let pid = item.profileId else { return }
        do {
            try await gateway.leaveWaitingList(profile: pid, classId: item.classId, partitionDate: item.partitionDate, removeItem: true)
            addLog("Uscita dalla lista d'attesa: \(item.name) \(item.start.itDateTime)", .warn)
            Haptics.success(enabled: settings.hapticsEnabled)
        } catch { lastError = error.localizedDescription; addLog("Uscita dalla lista d'attesa fallita: \(error.localizedDescription)", .error) }
        await refreshServer(force: true)
    }

    func serverAddProfile(label: String, username: String, password: String, facilityUrl: String, maxBookings: Int, isPrivate: Bool, mine: Bool = false) async -> Bool {
        do {
            let p = try await gateway.addProfile(label: label, username: username, password: password, facilityUrl: facilityUrl, maxBookings: maxBookings, isPrivate: isPrivate, mine: mine)
            addLog("Profilo \(p.label) aggiunto al gateway", .success)
            settings.selectedProfileID = p.id
            await refreshServer(force: true)
            return true
        } catch { lastError = error.localizedDescription; return false }
    }

    /// Aggiunge un altro centro Technogym allo stesso account mywellness del profilo dato.
    func serverAddCenter(from p: GWProfile, facilityUrl: String, maxBookings: Int) async -> Bool {
        do {
            let n = try await gateway.addCenter(copyFrom: p.id, facilityUrl: facilityUrl, maxBookings: maxBookings)
            addLog("Centro \(n.facilityName) aggiunto per \(p.username)", .success)
            selectProfile(n.id)
            await refreshServer(force: true)
            return true
        } catch { lastError = error.localizedDescription; return false }
    }

    func serverDeleteProfile(_ p: GWProfile) async {
        do { try await gateway.deleteProfile(p.id); addLog("Profilo \(p.label) rimosso dal gateway", .warn) } catch { lastError = error.localizedDescription }
        await refreshServer(force: true)
    }

    func serverRelogin(_ p: GWProfile) async {
        do { _ = try await gateway.relogin(p.id); addLog("Login mywellness rifatto per \(p.label)", .success) } catch { lastError = error.localizedDescription }
        await refreshServer(force: false)
    }

    func saveServerSettings(_ s: GWSettings) async {
        do { serverSettings = try await gateway.putSettings(s); addLog("Impostazioni personali dello scheduler salvate", .success); await refreshServer(force: true) } catch { lastError = error.localizedDescription }
    }

    func resetServerSettings() async {
        do { serverSettings = try await gateway.resetSettings(); addLog("Scheduler: tornato alle impostazioni predefinite", .warn); await refreshServer(force: true) } catch { lastError = error.localizedDescription }
    }

    // MARK: Persone
    func participants(for event: ClassEvent) async throws -> GWParticipants {
        guard let p = selectedProfile else { throw GatewayClient.Failure(message: String(localized: "Nessun profilo selezionato"), status: 0) }
        return try await gateway.participants(profile: p.id, classId: event.id, partitionDate: event.partitionDate)
    }
    /// Partecipanti di una lezione qualsiasi (anche passata) per identificativo, con il profilo selezionato.
    func participants(classId: String, partitionDate: Int) async throws -> GWParticipants {
        guard let p = selectedProfile else { throw GatewayClient.Failure(message: String(localized: "Nessun profilo selezionato"), status: 0) }
        return try await gateway.participants(profile: p.id, classId: classId, partitionDate: partitionDate)
    }
    func members(query: String) async throws -> [GWMember] { try await gateway.members(facility: selectedProfile?.facilityId, query: query) }
    func member(_ id: String) async throws -> GWMemberDetail { try await gateway.member(id) }

    // MARK: - Campanella dello stato del registro (gateway ≥ 0.2.24)

    /// Ultima apertura del Registro su questo dispositivo: la campanella conta solo le righe successive (al più 24 ore).
    var logSeenAt: Date? {
        get { UserDefaults.standard.object(forKey: "logSeenAt") as? Date }
        set { UserDefaults.standard.set(newValue, forKey: "logSeenAt") }
    }

    /// Stato della campanella: dal gateway con il server di casa (nil con un gateway più vecchio della 0.2.24), dal
    /// registro dell'app senza.
    var bell: BellState? {
        if isServerMode {
            guard let s = logSummary else { return nil }
            let lv = BellState.Level(rawValue: s.level) ?? .info
            return BellState(level: lv, count: lv == .error ? s.errors : lv == .warn ? s.warnings : 0, latest: s.latest?.text)
        }
        let since = max(logSeenAt ?? .distantPast, Date().addingTimeInterval(-24 * 3600))
        let rows = log.filter { $0.date > since }
        let errs = rows.filter { $0.level == .error }, warns = rows.filter { $0.level == .warn }
        let lv: BellState.Level = !errs.isEmpty ? .error : !warns.isEmpty ? .warn : .info
        return BellState(level: lv, count: lv == .error ? errs.count : lv == .warn ? warns.count : 0,
                         latest: (errs + warns).max { $0.date < $1.date }?.text)
    }

    func refreshLogSummary() async {
        guard isServerMode else { logSummary = nil; return }
        logSummary = try? await gateway.logSummary(since: logSeenAt)
    }

    /// Registro aperto: da qui in poi la campanella torna blu finché non arriva un avviso o un errore nuovo.
    func markLogSeen() {
        logSeenAt = Date()
        objectWillChange.send()
        Task { await refreshLogSummary() }
    }

    func loadServerLog() async {
        serverLog = (try? await gateway.log(limit: 300)) ?? []
    }

    func registerAPNS(token: String) async {
        Keychain.set(token, for: "apns.token")
        guard isServerMode else { return }
        do { try await gateway.registerAPNS(token: token); addLog("Token push registrato sul gateway") } catch { addLog("Registrazione push sul gateway fallita: \(error.localizedDescription)", .warn) }
    }

    func serverTestNotification() async -> Int {
        (try? await gateway.testNotification()) ?? 0
    }
}

extension Data {
    /// base64url senza «=» (PKCE).
    var base64URL: String {
        base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }
}
