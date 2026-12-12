import AuthenticationServices
import SwiftUI

/// Sezione "Server" (gateway di casa) per la schermata Altro e il walkthrough. Con un gateway ≥ 0.2.25 che ha Pocket ID,
/// all'indirizzo pubblico si entra solo con Pocket ID e i campi utente/password spariscono; in casa (o in VPN) restano.
struct ServerLoginFields: View {
    @EnvironmentObject var engine: BookingEngine
    @Environment(\.webAuthenticationSession) private var webAuth
    @Binding var url: String
    @Binding var username: String
    @Binding var password: String
    @Binding var busy: Bool
    var onSuccess: () -> Void = {}
    @State private var headers: [CustomHeader] = []
    @State private var loaded = false
    @State private var setup: GatewayClient.SetupInfo?
    @State private var pocketError: String?

    /// Da internet con Pocket ID attivo: niente password.
    private var pocketOnly: Bool { setup?.oidc == true && setup?.passwordLogin == false }
    private var headerValues: [String: String] {
        var out: [String: String] = [:]
        for h in headers where h.isSendable { out[h.trimmedName] = h.trimmedValue }
        return out
    }
    private var probeKey: String { url + "|" + headerValues.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: "&") }

    var body: some View {
        TextField("https://booking.manieridimambro.it", text: $url)
            .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled().textContentType(.URL)
            // Caricati dal primo campo, che è sempre visibile: nel walkthrough il modulo sta in un riquadro basso e le righe
            // in fondo (pulsante compreso) nascono solo scorrendo, quindi un onAppear lì non partiva e le righe restavano vuote.
            .onAppear { guard !loaded else { return }; loaded = true; headers = HeadersView.initial(engine) }
            // Cosa offre il gateway a quell'indirizzo (Pocket ID o password), con gli header del modulo.
            .task(id: probeKey) {
                try? await Task.sleep(nanoseconds: 600_000_000)
                guard !Task.isCancelled else { return }
                let info = await engine.probeGateway(url: url, headers: headerValues)
                if !Task.isCancelled { setup = info }
            }
        if !pocketOnly {
            TextField("Nome utente del gateway", text: $username).textInputAutocapitalization(.never).autocorrectionDisabled().textContentType(.username)
            PasswordField(title: "Password del gateway", text: $password)
        }
        HeaderRows(headers: $headers)
        if let p = headers.saveProblem { Label(p, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange) }
        Text("Se l'indirizzo è protetto da Cloudflare Access, scrivi in CF-Access-Client-Id e CF-Access-Client-Secret il Client Id e il Client Secret del service token (Zero Trust → Access → Service Auth). Con + aggiungi altri header. Partono su ogni richiesta solo quelli con un valore.")
            .font(.caption).foregroundStyle(.secondary)
        if pocketOnly {
            Text("Da internet si entra con Pocket ID (passkey): utente e password valgono solo in casa o con la VPN. La prima volta collega Pocket ID dalla web UI in casa o da Altro › Pocket ID.")
                .font(.caption).foregroundStyle(.secondary)
            Button { pocketLogin() } label: {
                HStack { Label("Accedi con Pocket ID", systemImage: "person.badge.key"); Spacer(); if busy { ProgressView() } }
            }
            .disabled(url.isEmpty || busy || headers.saveProblem != nil)
            if let e = pocketError { Label(e, systemImage: "exclamationmark.triangle").foregroundStyle(.orange).font(.footnote) }
        } else {
            Button {
                busy = true
                Task {
                    await engine.saveGatewayHeaders(headers)
                    if await engine.serverLogin(url: url, username: username, password: password) { onSuccess() }
                    busy = false
                }
            } label: {
                HStack { Label("Collega al gateway", systemImage: "server.rack"); Spacer(); if busy { ProgressView() } }
            }
            .disabled(url.isEmpty || username.isEmpty || password.isEmpty || busy || headers.saveProblem != nil)
        }
    }

    private func pocketLogin() {
        busy = true; pocketError = nil
        Task {
            defer { busy = false }
            await engine.saveGatewayHeaders(headers)
            guard let start = await engine.pocketLoginStart(url: url) else { pocketError = engine.lastError; return }
            do {
                let back = try await webAuth.gatewayAuthenticate(start.url, headers: engine.activeGatewayHeaders)
                if await engine.pocketLoginFinish(base: start.base, callback: back, verifier: start.verifier) { onSuccess() }
                else { pocketError = engine.lastError }
            } catch {
                if !error.isWebAuthCancel { pocketError = error.localizedDescription }
            }
        }
    }
}

/// Riga «Pocket ID» in Altro › Server di casa: stato del collegamento, Collega (passkey nella pagina di Pocket ID) e Scollega.
struct PocketIDRows: View {
    @EnvironmentObject var engine: BookingEngine
    @Environment(\.webAuthenticationSession) private var webAuth
    @State private var busy = false
    @State private var confirmUnlink = false
    @State private var error: String?

    var body: some View {
        LabeledContent {
            Text(engine.serverOIDCLinked ? "Collegato" : "Non collegato").foregroundStyle(engine.serverOIDCLinked ? .green : .orange)
        } label: { Label("Pocket ID", systemImage: "person.badge.key") }
        if engine.serverOIDCLinked {
            Button(role: .destructive) { confirmUnlink = true } label: { Label("Scollega Pocket ID", systemImage: "person.badge.minus") }
                .confirmationDialog("Scollegare Pocket ID?", isPresented: $confirmUnlink, titleVisibility: .visible) {
                    Button("Scollega Pocket ID", role: .destructive) { Task { await engine.pocketUnlink() } }
                    Button("Annulla", role: .cancel) {}
                } message: {
                    Text("Da internet non potrai più entrare finché non lo ricolleghi; in casa e con la VPN resta la password. Questo iPhone resta collegato.")
                }
        } else {
            Button { link() } label: {
                HStack { Label("Collega Pocket ID", systemImage: "link"); Spacer(); if busy { ProgressView() } }
            }
            .disabled(busy)
            Text("Da internet il gateway accetta solo Pocket ID (passkey): collegalo una volta, poi potrai rientrare anche da un iPhone nuovo.")
                .font(.caption).foregroundStyle(.secondary)
        }
        if let e = error { Label(e, systemImage: "exclamationmark.triangle").foregroundStyle(.orange).font(.footnote) }
    }

    private func link() {
        busy = true; error = nil
        Task {
            defer { busy = false }
            do {
                let u = try await engine.pocketLinkURL()
                let back = try await webAuth.gatewayAuthenticate(u, headers: engine.activeGatewayHeaders)
                await engine.pocketLinkFinish(callback: back)
                if !engine.serverOIDCLinked { error = engine.lastError }
            } catch {
                if !error.isWebAuthCancel { self.error = error.localizedDescription }
            }
        }
    }
}

extension WebAuthenticationSession {
    /// Apre una pagina del gateway in una sessione web dell'app (senza i cookie di Safari) e aspetta il ritorno su
    /// wellnessbooking://. Da iOS 17.4 la prima richiesta porta gli header della pagina «Header» (service token di
    /// Cloudflare Access); prima di 17.4 non si può, e un indirizzo protetto da Access mostra la sua pagina di accesso.
    func gatewayAuthenticate(_ url: URL, headers: [String: String]) async throws -> URL {
        if #available(iOS 17.4, *) {
            return try await authenticate(using: url, callback: .customScheme("wellnessbooking"), preferredBrowserSession: .ephemeral, additionalHeaderFields: headers)
        }
        return try await authenticate(using: url, callbackURLScheme: "wellnessbooking", preferredBrowserSession: .ephemeral)
    }
}

extension Error {
    /// L'utente ha chiuso la pagina di Pocket ID: niente messaggio d'errore.
    var isWebAuthCancel: Bool { (self as? ASWebAuthenticationSessionError)?.code == .canceledLogin }
}

/// Righe degli header (nome e valore) con «Aggiungi header» in fondo; scorri a sinistra per togliere una riga.
/// I valori dei nomi che sembrano segreti (secret, token, key…) sono nascosti, con l'occhio per vederli.
struct HeaderRows: View {
    @Binding var headers: [CustomHeader]
    @FocusState private var focused: UUID?

    var body: some View {
        ForEach($headers) { $h in
            VStack(alignment: .leading, spacing: 6) {
                TextField("Nome (es. X-Api-Key)", text: $h.name)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .font(.footnote.monospaced().weight(.semibold))
                    .focused($focused, equals: h.id)
                if h.looksSecret {
                    PasswordField(title: "Valore", text: $h.value, contentType: .oneTimeCode, monospaced: true)
                } else {
                    TextField("Valore", text: $h.value)
                        .textInputAutocapitalization(.never).autocorrectionDisabled().font(.footnote.monospaced())
                }
                if let w = h.warning { Label(w, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange) }
            }
            .padding(.vertical, 2)
        }
        .onDelete { headers.remove(atOffsets: $0) }
        Button {
            let h = CustomHeader(name: "", value: "")
            headers.append(h)
            focused = h.id
        } label: { Label("Aggiungi header", systemImage: "plus.circle.fill") }
    }
}

/// Pagina «Header» (Altro › Server di casa): header aggiunti a ogni richiesta al gateway. Di base CF-Access-Client-Id e
/// CF-Access-Client-Secret (Cloudflare Access); con «+» se ne aggiungono altri. Parte ogni header con nome e valore.
struct HeadersView: View {
    @EnvironmentObject var engine: BookingEngine
    @State private var headers: [CustomHeader] = []
    @State private var loaded = false
    @State private var error: String?
    @State private var saved = false

    /// Elenco da mostrare: quello salvato, o le due voci di Cloudflare Access se è vuoto.
    static func initial(_ engine: BookingEngine) -> [CustomHeader] {
        let h = engine.gatewayHeaders
        return h.isEmpty ? CustomHeader.cloudflareDefaults : h
    }

    var body: some View {
        Form {
            Section {
                HeaderRows(headers: $headers)
            } footer: {
                Text("Header HTTP che l'app aggiunge a ogni richiesta al gateway. Già pronti CF-Access-Client-Id e CF-Access-Client-Secret: Client Id e Client Secret del service token di Cloudflare Access (Zero Trust → Access → Service Auth). Con + ne aggiungi altri; scorri a sinistra per toglierne uno. Un header senza valore non parte. I valori restano nel Keychain di questo iPhone.")
            }
            if !headers.hasCloudflare {
                Section {
                    Button { restoreCloudflare() } label: { Label("Aggiungi gli header di Cloudflare Access", systemImage: "lock.shield") }
                }
            }
            Section {
                Button { Task { await save() } } label: { Label("Salva", systemImage: "checkmark.circle") }
                    .disabled(!changed)
                if let error { Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.orange).font(.callout) }
                if saved && !changed { Label("Salvato", systemImage: "checkmark").foregroundStyle(.green) }
            }
        }
        .navigationTitle("Header")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { headers.append(CustomHeader(name: "", value: "")) } label: { Image(systemName: "plus") }
                    .accessibilityLabel(Text("Aggiungi header"))
            }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            headers = HeadersView.initial(engine)
        }
    }

    /// Confronto per nome e valore con quanto è salvato (gli id non contano).
    private var changed: Bool {
        func pairs(_ h: [CustomHeader]) -> [[String]] { h.cleaned.map { [$0.name, $0.value] } }
        return pairs(headers) != pairs(engine.gatewayHeaders)
    }

    private func restoreCloudflare() {
        let names = Set(headers.map { $0.trimmedName.lowercased() })
        for d in CustomHeader.cloudflareDefaults where !names.contains(d.name.lowercased()) { headers.append(d) }
    }

    private func save() async {
        error = nil
        if let p = headers.saveProblem { error = p; return }
        await engine.saveGatewayHeaders(headers)
        headers = HeadersView.initial(engine)
        saved = true
        if engine.isServerMode { await engine.refreshServer(force: true) }
    }
}

/// Gestione profili mywellness sul gateway.
struct ServerProfilesView: View {
    @EnvironmentObject var engine: BookingEngine
    @State private var showAdd = false
    @State private var label = ""
    @State private var email = ""
    @State private var password = ""
    @State private var facility = "wellnesstown"
    @State private var maxBookings = 5
    @State private var isPrivate = false
    @State private var mine = false
    @State private var busy = false
    @State private var confirmDelete: GWProfile?

    var body: some View {
        List {
            if !engine.profiles.contains(where: { $0.userId == engine.serverUser?.id }) {
                Section {
                    Button { mine = true; label = engine.serverUser?.displayName ?? ""; showAdd = true } label: {
                        Label("Collega il mio account mywellness", systemImage: "person.crop.circle.badge.plus")
                    }
                } footer: {
                    Text("Non hai ancora un profilo mywellness tuo: finché manca, l'app mostra il primo profilo della famiglia.")
                }
            }
            Section {
                ForEach(engine.profiles) { p in
                    HStack(spacing: 12) {
                    ProfileAvatar(profile: p, size: 44)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(p.label).font(.body.weight(.semibold))
                            if p.userId == engine.serverUser?.id { Text("io").font(.caption2.bold()).padding(.horizontal, 6).padding(.vertical, 1).background(Color.accentColor.opacity(0.15)).clipShape(Capsule()) }
                            if p.ownerUserIds?.isEmpty == false { Image(systemName: "lock").font(.caption).foregroundStyle(.secondary) }
                            Spacer()
                            Text("\(p.activeBookings)/\(p.maxBookings)").font(.caption.monospacedDigit()).foregroundStyle(p.activeBookings >= p.maxBookings ? .orange : .secondary)
                        }
                        if let n = p.displayName, !n.isEmpty { Text(n + (p.nickName.map { " · \($0)" } ?? "")).font(.caption).foregroundStyle(.secondary) }
                        Text("\(p.username) · \(p.facilityName)").font(.caption).foregroundStyle(.secondary)
                        if let e = p.lastLoginError, !e.isEmpty { Text(e).font(.caption).foregroundStyle(.red) }
                        else if let d = p.lastLoginAt { Text("Login ok \(d.itDateTime)").font(.caption2).foregroundStyle(.green) }
                    }
                    }
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) { confirmDelete = p } label: { Label("Rimuovi", systemImage: "trash") }
                        Button { Task { await engine.serverRelogin(p) } } label: { Label("Rifai login", systemImage: "arrow.clockwise") }.tint(.blue)
                    }
                }
                Button { showAdd = true } label: { Label("Aggiungi profilo mywellness", systemImage: "person.badge.plus") }
            } footer: {
                Text("Ogni profilo è un account Technogym mywellness. Le password restano cifrate sul NAS; il gateway fa il login e rinnova la sessione da solo. I profili \"famiglia\" sono visibili a tutti gli utenti del gateway.")
            }
            if let e = engine.lastError { Section { Label(e, systemImage: "exclamationmark.triangle").foregroundStyle(.orange).font(.footnote) } }
        }
        .navigationTitle("Profili mywellness")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await engine.refreshServer(force: true) }
        .alert("Rimuovere il profilo e le sue lezioni seguite?", isPresented: .init(get: { confirmDelete != nil }, set: { if !$0 { confirmDelete = nil } })) {
            Button("Rimuovi", role: .destructive) { if let p = confirmDelete { Task { await engine.serverDeleteProfile(p) } } }
            Button("Annulla", role: .cancel) {}
        } message: { Text(confirmDelete?.label ?? "") }
        .sheet(isPresented: $showAdd) {
            NavigationStack {
                Form {
                    Section("Account Technogym mywellness") {
                        TextField("Etichetta (es. Daniela)", text: $label)
                        TextField("Email mywellness", text: $email).textContentType(.username).keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
                        PasswordField(title: "Password mywellness", text: $password)
                    }
                    Section("Centro") {
                        TextField("URL centro (es. wellnesstown)", text: $facility).textInputAutocapitalization(.never).autocorrectionDisabled()
                        Stepper("Massimo prenotazioni attive: \(maxBookings)", value: $maxBookings, in: 1...30)
                        Toggle("Visibile solo a me", isOn: $isPrivate)
                        Toggle("È il mio account mywellness", isOn: $mine)
                    }
                    if let e = engine.lastError { Text(e).font(.footnote).foregroundStyle(.red) }
                }
                .navigationTitle("Nuovo profilo")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Annulla") { showAdd = false } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button {
                            busy = true
                            Task {
                                if await engine.serverAddProfile(label: label, username: email, password: password, facilityUrl: facility, maxBookings: maxBookings, isPrivate: isPrivate, mine: mine) {
                                    showAdd = false; label = ""; email = ""; password = ""
                                }
                                busy = false
                            }
                        } label: { if busy { ProgressView() } else { Text("Aggiungi").bold() } }
                        .disabled(email.isEmpty || password.isEmpty || busy)
                    }
                }
            }
        }
    }
}

extension ServerSettingsView {
    static func dayString(_ d: Date) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "Europe/Rome"); f.dateFormat = "yyyy-MM-dd"; return f.string(from: d)
    }
    static func date(_ s: String) -> Date? {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "Europe/Rome"); f.dateFormat = "yyyy-MM-dd"; return f.date(from: s)
    }
}

/// Impostazioni dello scheduler sul gateway: PERSONALI per ogni utente (amministratore o no); le predefinite
/// le decide l'amministratore dalla web UI e valgono per chi non ha salvato le proprie.
struct ServerSettingsView: View {
    @EnvironmentObject var engine: BookingEngine
    @State private var s = GWSettings()
    @State private var loaded = false
    @State private var saved = false
    @State private var confirmReset = false
    private var readOnly: Bool { false }

    var body: some View {
        Form {
            Section {
                Toggle(isOn: $s.followServerOpenTime) { Label("Segui l'orario del centro", systemImage: "building.2.crop.circle") }
                ForEach($s.openRules) { $r in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Image(systemName: r.pattern == "*" ? "asterisk.circle" : "textformat").foregroundStyle(.secondary)
                            TextField("Nome lezione (es. Reformer)", text: $r.pattern).textInputAutocapitalization(.never).autocorrectionDisabled().disabled(r.pattern == "*")
                        }
                        if r.pattern != "*" {
                            Stepper(r.maxBookings == 0 ? "Max prenotazioni: solo limite profilo" : "Max prenotazioni: \(r.maxBookings)", value: $r.maxBookings, in: 0...20)
                            Stepper((r.maxPerWeek ?? 0) == 0 ? "Max a settimana: nessun limite" : "Max a settimana: \(r.maxPerWeek ?? 0)",
                                    value: Binding(get: { r.maxPerWeek ?? 0 }, set: { r.maxPerWeek = $0 == 0 ? nil : $0 }), in: 0...14)
                        }
                        Toggle("Valida da una data", isOn: Binding(get: { !(r.validFrom ?? "").isEmpty },
                                                                    set: { r.validFrom = $0 ? ServerSettingsView.dayString(Date()) : nil }))
                        if let vf = r.validFrom, !vf.isEmpty {
                            DatePicker("Valida dal", selection: Binding(get: { ServerSettingsView.date(vf) ?? Date() }, set: { r.validFrom = ServerSettingsView.dayString($0) }),
                                       displayedComponents: .date)
                        }
                        HStack {
                            Stepper("Giorni prima: \(r.daysBefore)", value: $r.daysBefore, in: 0...30)
                            DatePicker("", selection: .init(get: { Calendar.current.date(bySettingHour: r.hour, minute: r.minute, second: 0, of: Date()) ?? Date() },
                                                            set: { let c = Calendar.current.dateComponents([.hour, .minute], from: $0); r.hour = c.hour ?? 5; r.minute = c.minute ?? 0 }),
                                       displayedComponents: .hourAndMinute).labelsHidden()
                        }
                        Toggle("Secondo tentativo nello stesso giorno", isOn: Binding(get: { r.alsoHM != nil },
                                                                                      set: { r.alsoAt = $0 ? String(format: "%02d:%02d", min(r.hour + 2, 23), r.minute) : nil }))
                        if let hm = r.alsoHM {
                            DatePicker("Anche alle", selection: .init(get: { Calendar.current.date(bySettingHour: hm.h, minute: hm.m, second: 0, of: Date()) ?? Date() },
                                                                      set: { let c = Calendar.current.dateComponents([.hour, .minute], from: $0); r.alsoAt = String(format: "%02d:%02d", c.hour ?? 7, c.minute ?? 1) }),
                                       displayedComponents: .hourAndMinute)
                        }
                    }
                }
                .onDelete { idx in s.openRules.remove(atOffsets: idx) }
                Button { s.openRules.insert(GWOpenRule(pattern: "", daysBefore: 3, hour: 5, minute: 0), at: max(0, s.openRules.count - 1)) } label: { Label("Aggiungi regola", systemImage: "plus.circle") }
                Stepper("Anticipo: \(s.leadMilliseconds) ms", value: $s.leadMilliseconds, in: 0...3000, step: 100)
                Stepper("Insisti per \(s.burstSeconds) s dopo l'apertura", value: $s.burstSeconds, in: 10...600, step: 10)
            } header: { Text("Scheduler") } footer: {
                Text("Scrivi tu il testo da cercare nel nome della lezione (es. Reformer → 3 giorni alle 05:01, massimo 3 prenotazioni attive). L'ora viene sempre dalla regola; con \"Segui l'orario del centro\" il giorno di apertura è quello comunicato da mywellness. \"Max prenotazioni\" è una quota separata per quel tipo di lezione (es. Reformer 3): quelle lezioni non contano nel limite del profilo. \"Max a settimana\" limita quel tipo di lezione nella stessa settimana (lunedì–domenica). \"Valida da una data\" fa partire la regola da un giorno di apertura (es. Reformer alle 07:01 dal 1° novembre): per lo stesso nome vale la regola con la data più recente già raggiunta.")
            }
            .disabled(readOnly)
            Section {
                Stepper("Controlla ogni \(s.pollSeconds) s", value: $s.pollSeconds, in: 5...300, step: 5)
                Stepper("Vicino alla lezione ogni \(s.nearPollSeconds) s", value: $s.nearPollSeconds, in: 2...60)
                Stepper("Vicino alla lezione = ultime \(s.nearHours) ore", value: $s.nearHours, in: 1...24)
                Stepper("Giorni di calendario: \(s.daysAhead)", value: $s.daysAhead, in: 3...30)
                Toggle(isOn: $s.priorityNotifications) { Label("Notifiche prioritarie", systemImage: "bell.badge") }
            } header: { Text("Osservazione") } footer: {
                Text("Quando una classe è piena il gateway resta in lista d'attesa e legge i posti liberi dal calendario pubblico (senza usare il tuo account) a questo ritmo, più fitto nelle ultime ore. Appena compare un posto prenota subito, con tentativi ravvicinati, e manda la notifica.")
            }
            .disabled(readOnly)
            Section {
                if s.custom == true {
                    Button(role: .destructive) { confirmReset = true } label: { Label("Torna alle predefinite", systemImage: "arrow.uturn.backward") }
                }
            } footer: {
                Text(s.custom == true ? "Queste sono le tue impostazioni personali: valgono per le tue lezioni. Le predefinite del gateway le decide l'amministratore dalla web UI." : "Stai usando le impostazioni predefinite del gateway: salvando diventano le tue impostazioni personali e valgono solo per le tue lezioni.")
            }
        }
        .alert("Tornare alle impostazioni predefinite?", isPresented: $confirmReset) {
            Button("Torna alle predefinite", role: .destructive) { Task { await engine.resetServerSettings(); if let ss = engine.serverSettings { s = ss } } }
            Button("Annulla", role: .cancel) {}
        }
        // NON .disabled sull'intera Form: disabiliterebbe anche lo scorrimento (le singole sezioni sono disabilitate sotto).
        .navigationTitle("Scheduler del gateway")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !readOnly {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salva") { Task { await engine.saveServerSettings(s); if let ss = engine.serverSettings { s = ss }; saved = true } }
                }
            }
        }
        .onAppear { if !loaded, let ss = engine.serverSettings { s = ss; loaded = true } }
        .task { if engine.serverSettings == nil { await engine.refreshServer(force: true) }; if let ss = engine.serverSettings, !loaded { s = ss; loaded = true } }
        .alert("Impostazioni personali salvate sul gateway", isPresented: $saved) { Button("OK") {} }
    }
}


/// Scheda del profilo mywellness dell'utente collegato: dati Technogym in forma leggibile (date e lingua formattate,
/// nome e cognome insieme, ID e campi tecnici in una sezione a scomparsa).
struct ProfileDetailView: View {
    @EnvironmentObject var engine: BookingEngine
    let profile: GWProfile
    @State private var showAddCenter = false
    @State private var newCenter = ""
    @State private var newCenterMax = 5
    @State private var busy = false
    @State private var confirmRemove: GWProfile?
    @State private var showTechnical = false

    /// Tutti i centri dello stesso account mywellness (un profilo per centro).
    private var centers: [GWProfile] { engine.profiles.filter { $0.username == profile.username }.sorted { $0.facilityName < $1.facilityName } }

    private static let windowsTZ: [String: String] = [
        "W. Europe Standard Time": "Europe/Rome", "Central Europe Standard Time": "Europe/Budapest", "Central European Standard Time": "Europe/Warsaw",
        "Romance Standard Time": "Europe/Paris", "GMT Standard Time": "Europe/London", "UTC": "UTC", "E. Europe Standard Time": "Europe/Bucharest",
        "GTB Standard Time": "Europe/Athens", "Eastern Standard Time": "America/New_York", "Pacific Standard Time": "America/Los_Angeles"
    ]
    private static func date(fromISODay s: String) -> Date? {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "Europe/Rome"); f.dateFormat = "yyyy-MM-dd"
        return f.date(from: s)
    }
    private func longDate(_ d: Date) -> String { d.formatted(.dateTime.day().month(.wide).year().locale(AppLanguage.current.locale)) }
    private func language(_ code: String) -> String {
        let loc = AppLanguage.current.locale
        if let n = loc.localizedString(forIdentifier: code) { return n.prefix(1).uppercased() + n.dropFirst() }
        return code
    }
    private func timeZoneName(_ id: String) -> String {
        guard let iana = Self.windowsTZ[id], let tz = TimeZone(identifier: iana) else { return id }
        return (tz.localizedName(for: .standard, locale: AppLanguage.current.locale) ?? iana) + " (\(iana))"
    }
    private func gender(_ g: String) -> String { g == "M" ? String(localized: "Uomo") : (g == "F" ? String(localized: "Donna") : g) }
    private func units(_ u: String) -> String { u.lowercased().contains("metric") ? String(localized: "Metrico") : (u.lowercased().contains("imperial") ? String(localized: "Imperiale") : u) }
    private func birth(_ s: String) -> String {
        guard let d = Self.date(fromISODay: s) else { return s }
        let years = Calendar.current.dateComponents([.year], from: d, to: Date()).year ?? 0
        return longDate(d) + " (\(years) " + String(localized: "anni") + ")"
    }

    /// Righe leggibili della scheda, nell'ordine deciso con l'utente.
    private var readableRows: [(label: String, value: String)] {
        guard let c = profile.card else { return [] }
        var r: [(String, String)] = []
        if !c.fullName.isEmpty { r.append((String(localized: "Nome e cognome"), c.fullName)) }
        if let n = c.nickName, !n.isEmpty { r.append((String(localized: "Nickname"), n)) }
        if let e = c.email, !e.isEmpty { r.append((String(localized: "Email"), e)) }
        if let g = c.gender, !g.isEmpty { r.append((String(localized: "Genere"), gender(g))) }
        if let b = c.birthDate, !b.isEmpty { r.append((String(localized: "Data di nascita"), birth(b))) }
        if let l = c.culture, !l.isEmpty { r.append((String(localized: "Lingua"), language(l))) }
        if let u = c.measurementSystem, !u.isEmpty { r.append((String(localized: "Unità di misura"), units(u))) }
        if let m = c.memberSince { r.append((String(localized: "Iscritto dal"), longDate(m))) }
        if let t = c.timeZoneWindowsId, !t.isEmpty { r.append((String(localized: "Fuso orario"), timeZoneName(t))) }
        return r
    }
    private var technicalRows: [(label: String, value: String)] {
        var r: [(String, String)] = []
        if let id = profile.card?.userId, !id.isEmpty { r.append((String(localized: "ID utente"), id)) }
        for (k, v) in (profile.card?.extra ?? [:]).sorted(by: { $0.key < $1.key }) { r.append((k, v)) }
        return r
    }

    var body: some View {
        List {
            Section {
                VStack(spacing: 10) {
                    ProfileAvatar(profile: profile, size: 96)
                    Text(profile.displayName ?? profile.label).font(.title2.weight(.semibold))
                    if let n = profile.nickName, !n.isEmpty { Text(n).font(.subheadline).foregroundStyle(.secondary) }
                    Text(profile.email ?? profile.username).font(.footnote).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .listRowBackground(Color.clear)
            }
            Section {
                ForEach(centers) { c in
                    Button { engine.selectProfile(c.id) } label: {
                        HStack(spacing: 10) {
                            Image(systemName: c.id == engine.selectedProfile?.id ? "checkmark.circle.fill" : "building.2").foregroundStyle(c.id == engine.selectedProfile?.id ? Color.accentColor : .secondary)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(c.facilityName).foregroundStyle(.primary)
                                Text("Prenotazioni attive \(c.activeBookings)/\(c.maxBookings)" + (c.limits ?? []).map { " · " + $0.summary }.joined()).font(.caption).foregroundStyle(.secondary)
                                if let e = c.lastLoginError, !e.isEmpty { Text(e).font(.caption).foregroundStyle(.red) }
                                else if let d = c.lastLoginAt { Text("Ultimo login mywellness \(d.itDateTime)").font(.caption2).foregroundStyle(.secondary) }
                            }
                        }
                    }
                    .swipeActions(edge: .trailing) {
                        if centers.count > 1 { Button(role: .destructive) { confirmRemove = c } label: { Label("Rimuovi centro", systemImage: "trash") } }
                    }
                }
                Button { newCenterMax = profile.maxBookings; showAddCenter = true } label: { Label("Aggiungi centro Technogym", systemImage: "plus.circle") }
            } header: { Text(centers.count > 1 ? "Centri (\(centers.count))" : "Centro") } footer: {
                Text("Lo stesso account mywellness può essere iscritto a più centri: ogni centro ha il suo calendario, le sue lezioni seguite e il suo limite. Tocca un centro per renderlo attivo in Lezioni e Prenotazioni.")
            }
            Section {
                if readableRows.isEmpty {
                    Text("Il gateway non ha ancora salvato i dettagli del profilo: rifai il login mywellness (aggiornamento alla v0.1.15 o successiva).").font(.footnote).foregroundStyle(.secondary)
                } else {
                    ForEach(readableRows, id: \.label) { r in
                        LabeledContent(r.label) { Text(r.value).multilineTextAlignment(.trailing).textSelection(.enabled) }
                    }
                    if !technicalRows.isEmpty {
                        DisclosureGroup(isExpanded: $showTechnical) {
                            ForEach(technicalRows, id: \.label) { r in
                                LabeledContent(r.label) { Text(r.value).font(.caption.monospaced()).multilineTextAlignment(.trailing).textSelection(.enabled) }
                            }
                        } label: { Label("Dati tecnici", systemImage: "info.circle").foregroundStyle(.secondary) }
                    }
                }
            } header: { Text("Dati Technogym mywellness") } footer: {
                Text("Sono i dati che mywellness restituisce al login del tuo account; il gateway li conserva senza token né password.")
            }
            Section {
                Button { Task { await engine.serverRelogin(profile) } } label: { Label("Aggiorna dal mywellness (nuovo login)", systemImage: "arrow.clockwise") }
            }
        }
        .navigationTitle("Il mio profilo")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await engine.refreshServer(force: true) }
        .alert("Rimuovere questo centro e le sue lezioni seguite?", isPresented: .init(get: { confirmRemove != nil }, set: { if !$0 { confirmRemove = nil } })) {
            Button("Rimuovi", role: .destructive) { if let c = confirmRemove { Task { await engine.serverDeleteProfile(c) } } }
            Button("Annulla", role: .cancel) {}
        } message: { Text(confirmRemove?.facilityName ?? "") }
        .sheet(isPresented: $showAddCenter) {
            NavigationStack {
                Form {
                    Section {
                        TextField("URL centro (es. wellnesstown)", text: $newCenter).textInputAutocapitalization(.never).autocorrectionDisabled()
                        Stepper("Massimo prenotazioni attive: \(newCenterMax)", value: $newCenterMax, in: 1...30)
                    } footer: {
                        Text("È la parte finale dell'indirizzo del widget mywellness del centro (widgets.mywellness.com/facility/<URL>/…). Il gateway usa le stesse credenziali mywellness di questo profilo.")
                    }
                    if let e = engine.lastError { Text(e).font(.footnote).foregroundStyle(.red) }
                }
                .navigationTitle("Nuovo centro")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Annulla") { showAddCenter = false } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button {
                            busy = true
                            Task { if await engine.serverAddCenter(from: profile, facilityUrl: newCenter, maxBookings: newCenterMax) { showAddCenter = false; newCenter = "" }; busy = false }
                        } label: { if busy { ProgressView() } else { Text("Aggiungi").bold() } }
                        .disabled(newCenter.trimmingCharacters(in: .whitespaces).isEmpty || busy)
                    }
                }
            }
        }
    }
}
