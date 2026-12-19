import SwiftUI
import UserNotifications

/// Scheda «Altro» come le Impostazioni di iOS (build 41, 19/12/2026). Simone: «su iOS per iPhone deve essere come le
/// impostazioni di iOS in un iPhone. Argomenti e poi si entra dentro dove ci sono le selezioni e le opzioni in una sorta
/// di drill-down menu. Per iOS per iPad invece si inizia come le impostazioni di iPad cioè a colonne e poi anche lì segue
/// il ragionamento drill-down menu».
/// iPhone (e iPad in una finestra stretta): elenco di argomenti con icone colorate, ognuno apre la sua pagina. iPad: due
/// colonne, argomenti a sinistra e pagina a destra, che scende di livello dentro la colonna di destra.
enum MoreTopic: String, Hashable, Identifiable {
    case server                                                      // scheda in alto: utente e server di casa
    case myProfile, people, profiles, scheduler, absences, security  // con il gateway
    case account, center, localScheduler                             // senza gateway (l'app prenota da sola)
    case notifications, appearance, language, icloud                 // app
    case log, about                                                  // supporto
    var id: String { rawValue }
}

extension BookingEngine {
    /// Il profilo mywellness dell'utente collegato al gateway: quello scelto, se è suo, altrimenti il primo suo.
    var myGatewayProfile: GWProfile? {
        profiles.first { $0.id == selectedProfile?.id && $0.userId == serverUser?.id } ?? profiles.first { $0.userId == serverUser?.id }
    }
}

struct MoreView: View {
    @EnvironmentObject var engine: BookingEngine
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var selection: MoreTopic?
    @State private var columns = NavigationSplitViewVisibility.all
    @State private var security: GWSecurity?
    @State private var securityError: String?

    private var isAdmin: Bool { engine.isServerMode && engine.serverUser?.isAdmin == true }

    var body: some View {
        Group {
            if sizeClass == .regular { split } else { stack }
        }
        .task(id: isAdmin) {
            guard isAdmin else { security = nil; securityError = nil; return }
            do { security = try await engine.loadSecurity(); securityError = nil }
            catch { securityError = error.localizedDescription }
        }
    }

    /// iPhone: una pila di navigazione, come Impostazioni.
    private var stack: some View {
        NavigationStack {
            List { rows }
                .modifier(MoreListChrome())
                .navigationDestination(for: MoreTopic.self) { MoreTopicPage(topic: $0, security: security) }
        }
    }

    /// iPad: argomenti a sinistra e la pagina scelta a destra, con la sua pila (si scende di livello nella colonna).
    private var split: some View {
        NavigationSplitView(columnVisibility: $columns) {
            List(selection: $selection) { rows }
                .modifier(MoreListChrome())
                .toolbar(removing: .sidebarToggle)
                .navigationSplitViewColumnWidth(min: 320, ideal: 370, max: 420)
        } detail: {
            NavigationStack { MoreTopicPage(topic: selection ?? .server, security: security) }
                .id(selection)
        }
        .navigationSplitViewStyle(.balanced)
        .onAppear { if selection == nil { selection = .server } }
        // Un argomento che sparisce (Scollega, non più amministratore): si torna alla scheda in alto.
        .onChange(of: groups) { _, g in
            if let s = selection, s != .server, !g.joined().contains(s) { selection = .server }
        }
    }

    @ViewBuilder private var rows: some View {
        Section { NavigationLink(value: MoreTopic.server) { MoreAccountCard() } }
        ForEach(groups, id: \.self) { g in
            Section {
                ForEach(g) { t in
                    NavigationLink(value: t) { MoreTopicRow(topic: t, security: security, securityError: securityError, short: sizeClass == .regular) }
                }
            }
        }
    }

    /// Gruppi di argomenti, come le sezioni di Impostazioni.
    private var groups: [[MoreTopic]] {
        var out: [[MoreTopic]] = []
        if engine.isServerMode {
            var gw: [MoreTopic] = []
            if engine.myGatewayProfile != nil { gw.append(.myProfile) }
            gw.append(.people)
            if isAdmin || engine.myGatewayProfile == nil { gw.append(.profiles) }
            gw += [.scheduler, .absences]
            if isAdmin { gw.append(.security) }
            out.append(gw)
        } else {
            out.append([.account, .center, .localScheduler])
        }
        out.append([.notifications, .appearance, .language, .icloud])
        out.append([.log, .about])
        return out
    }
}

/// Titolo, campanella e intestazione colorata dell'elenco degli argomenti (anche nella colonna di sinistra su iPad).
private struct MoreListChrome: ViewModifier {
    @EnvironmentObject var engine: BookingEngine
    func body(content: Content) -> some View {
        content
            .listStyle(.insetGrouped)
            .listSectionSpacing(.compact)   // gruppi vicini come in Impostazioni
            .navigationTitle("Altro")
            .toolbar { if engine.bell != nil { ToolbarItem(placement: .topBarLeading) { StatusBell() } } }
            .wtHeader(AppIconColor.color(for: engine.settings.accent))
    }
}

/// Icona bianca in un quadrato arrotondato colorato, come in Impostazioni.
struct MoreIcon: View {
    let systemName: String
    let color: Color
    @ScaledMetric(relativeTo: .body) private var side: CGFloat = 29
    var scale: CGFloat = 1

    var body: some View {
        let s = side * scale
        Image(systemName: systemName)
            .font(.system(size: s * 0.55, weight: .medium))
            .foregroundStyle(.white)
            .frame(width: s, height: s)
            .background(color.gradient, in: RoundedRectangle(cornerRadius: s * 0.23, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// Scheda in alto (come l'account Apple in Impostazioni): chi è collegato e a quale gateway, o l'invito a collegarlo.
struct MoreAccountCard: View {
    @EnvironmentObject var engine: BookingEngine
    var body: some View {
        HStack(spacing: 14) {
            if engine.isServerMode {
                let mine = engine.profiles.first { $0.userId == engine.serverUser?.id }
                ProfileAvatar(profile: mine, size: 58)
                VStack(alignment: .leading, spacing: 2) {
                    Text(engine.serverUser?.displayName ?? "").font(.title3.weight(.semibold))
                    if let p = mine { Text(p.email ?? p.username).font(.subheadline).foregroundStyle(.secondary) }
                    HStack(spacing: 5) {
                        Circle().fill(engine.serverOnline == true ? Color.green : (engine.serverOnline == false ? Color.red : Color.secondary)).frame(width: 8, height: 8)
                        Text(engine.gatewayHostLabel)
                    }
                    .font(.caption).foregroundStyle(.secondary)
                }
            } else {
                MoreIcon(systemName: "server.rack", color: .gray, scale: 2)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Server di casa").font(.title3.weight(.semibold))
                    Text("Collega il container wellness-gateway").font(.subheadline).foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 4)
    }
}

/// Riga di un argomento: icona, titolo e, a destra, il valore attuale quando serve (come «Wi‑Fi  Casa»).
struct MoreTopicRow: View {
    @EnvironmentObject var engine: BookingEngine
    @AppStorage("themeMode") private var themeMode = ThemeMode.system.rawValue
    @AppStorage(AppLanguage.storageKey) private var appLanguage = AppLanguage.system.rawValue
    let topic: MoreTopic
    var security: GWSecurity?
    var securityError: String?
    /// Colonna di sinistra dell'iPad: valori più corti. (Lì dentro horizontalSizeClass vale compact, quindi lo dice MoreView.)
    var short = false

    var body: some View {
        LabeledContent {
            trailing
        } label: {
            Label { Text(title) } icon: { MoreIcon(systemName: icon, color: color) }
        }
    }

    private var isAdmin: Bool { engine.serverUser?.isAdmin == true }

    private var title: LocalizedStringKey {
        switch topic {
        case .server: "Server di casa"
        case .myProfile: "Il mio profilo mywellness"
        case .people: "Persone del centro"
        case .profiles: isAdmin ? "Profili mywellness" : "Collega il mio account mywellness"
        case .scheduler, .localScheduler: "Scheduler e osservazione"
        case .absences: "Vacanze e sospensioni"
        case .security: "Sicurezza del gateway"
        case .account: "Account mywellness"
        case .center: "Centro"
        case .notifications: "Notifiche"
        case .appearance: "Aspetto"
        case .language: "Lingua"
        case .icloud: "iCloud"
        case .log: "Registro attività"
        case .about: "Informazioni"
        }
    }

    private var icon: String {
        switch topic {
        case .server: "server.rack"
        case .myProfile: "person.text.rectangle.fill"
        case .people: "person.3.fill"
        case .profiles: isAdmin ? "person.2.fill" : "person.crop.circle.badge.plus"
        case .scheduler, .localScheduler: "clock.fill"
        case .absences: "airplane"
        case .security: "checkmark.shield.fill"
        case .account: "person.badge.key.fill"
        case .center: "building.2.fill"
        case .notifications: "bell.badge.fill"
        case .appearance: "circle.lefthalf.filled"
        case .language: "globe"
        case .icloud: "icloud.fill"
        case .log: "doc.text.magnifyingglass"
        case .about: "info.circle.fill"
        }
    }

    private var color: Color {
        switch topic {
        case .server, .language, .log, .about: .gray
        case .myProfile, .account, .appearance: .blue
        case .people, .center: .green
        case .profiles: .indigo
        case .scheduler, .localScheduler: .purple
        case .absences: .orange
        case .security: .teal
        case .notifications: .red
        case .icloud: .cyan
        }
    }

    @ViewBuilder private var trailing: some View {
        switch topic {
        case .profiles where isAdmin:
            Text(verbatim: "\(engine.profiles.count)").foregroundStyle(.secondary)
        case .absences where !engine.absences.isEmpty:
            Text(verbatim: "\(engine.absences.count)").foregroundStyle(.secondary)
        case .security:
            if let s = security {
                HStack(spacing: 6) {
                    SecurityLevelText(report: s)
                    // Nella colonna stretta dell'iPad basta il livello: con il punteggio la riga andrebbe a capo.
                    if !short { Text(verbatim: "\(s.punteggio)/100").monospacedDigit().foregroundStyle(.secondary) }
                }
            } else if securityError != nil { Text("non disponibile").foregroundStyle(.secondary) }
            else { ProgressView() }
        case .center:
            Text(engine.settings.facilityName).foregroundStyle(.secondary).lineLimit(1)
        case .account where engine.isLoggedIn:
            Text(engine.userName ?? "").foregroundStyle(.secondary).lineLimit(1)
        case .appearance:
            Text((ThemeMode(rawValue: themeMode) ?? .system).label).foregroundStyle(.secondary)
        case .language:
            Text((AppLanguage(rawValue: appLanguage) ?? .system).label).foregroundStyle(.secondary)
        case .icloud:
            Text(engine.settings.iCloudSync ? "Sì" : "No").foregroundStyle(.secondary)
        default:
            EmptyView()
        }
    }
}

/// Pagina di un argomento (a destra su iPad, aperta sopra l'elenco su iPhone).
struct MoreTopicPage: View {
    @EnvironmentObject var engine: BookingEngine
    let topic: MoreTopic
    var security: GWSecurity?

    var body: some View {
        switch topic {
        case .server: ServerPage()
        case .myProfile:
            if let p = engine.myGatewayProfile { ProfileDetailView(profile: p) }
            else { ContentUnavailableView("Nessun profilo mywellness", systemImage: "person.text.rectangle") }
        case .people: PeopleView()
        case .profiles: ServerProfilesView()
        case .scheduler: ServerSettingsView()
        case .absences: AbsencesView()
        case .security: GatewaySecurityView(initial: security)
        case .account: LocalAccountPage()
        case .center: LocalCenterPage()
        case .localScheduler: LocalSchedulerPage()
        case .notifications: NotificationsPage()
        case .appearance: AppearancePage()
        case .language: LanguagePage()
        case .icloud: ICloudPage()
        case .log: LogView()
        case .about: AboutPage()
        }
    }
}

/// Server di casa: stato del container, accesso (Header, Pocket ID), push e Scollega; senza gateway i campi per collegarlo.
struct ServerPage: View {
    @EnvironmentObject var engine: BookingEngine
    @State private var gwURL = ""
    @State private var gwUser = ""
    @State private var gwPass = ""
    @State private var gwBusy = false
    @State private var loaded = false

    var body: some View {
        Form {
            if engine.isServerMode {
                Section { MoreAccountCard() }
                Section {
                    LabeledContent {
                        HStack(spacing: 6) {
                            Circle().fill(engine.serverOnline == true ? Color.green : (engine.serverOnline == false ? Color.red : Color.secondary)).frame(width: 9, height: 9)
                            Text(engine.serverOnline == true ? "Online" : (engine.serverOnline == false ? "Non raggiungibile" : "…"))
                                .foregroundStyle(engine.serverOnline == false ? .red : .secondary)
                        }
                    } label: { Label("Container", systemImage: "shippingbox") }
                    if let p = engine.selectedProfile {
                        LabeledContent { Text("\(p.activeBookings)/\(p.maxBookings)" + (p.limits ?? []).map { " · " + $0.summary }.joined()).foregroundStyle(.secondary) } label: { Label("Prenotazioni attive", systemImage: "checkmark.circle") }
                    }
                    if let d = engine.serverLastSeen { LabeledContent { Text(d.itTime).foregroundStyle(.secondary) } label: { Label("Ultimo contatto", systemImage: "clock") } }
                    if let s = engine.serverStatus {
                        LabeledContent { Text("avviato \(s.startedAt.itDateTime) · prossimo controllo \(s.nextWake.itTime)").font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.trailing) } label: { Label("Motore", systemImage: "bolt") }
                    }
                    Button { Task { await engine.refreshServer(force: true) } } label: { Label("Verifica ora", systemImage: "arrow.clockwise") }
                } header: { Text("Stato") }
                Section {
                    NavigationLink { HeadersView() } label: {
                        LabeledContent { Text(engine.gatewayHeadersSummary).foregroundStyle(.secondary) } label: { Label("Header", systemImage: "list.bullet.rectangle") }
                    }
                    if engine.serverOIDC { PocketIDRows() }
                    if let s = engine.serverStatus {
                        LabeledContent { Text(s.push ? "attivo" : "non configurato").foregroundStyle(s.push ? .green : .orange) } label: { Label("Push dal gateway", systemImage: "bell.and.waves.left.and.right") }
                    }
                } header: { Text("Accesso") }
                Section {
                    Button(role: .destructive) { Task { await engine.serverLogout() } } label: { Label("Scollega", systemImage: "power") }
                } footer: {
                    Text("Il container su Unraid prenota e osserva 24 ore su 24 per tutti i profili e manda le notifiche push. Da qui scegli le lezioni e disdici.")
                }
            } else {
                Section {
                    ServerLoginFields(url: $gwURL, username: $gwUser, password: $gwPass, busy: $gwBusy)
                    if let e = engine.lastError, !gwUser.isEmpty { Label(e, systemImage: "exclamationmark.triangle").foregroundStyle(.orange).font(.footnote) }
                } header: { Text("Server di casa (wellness-gateway)") } footer: {
                    Text("Collega il container wellness-gateway del tuo NAS: prenota lui, sempre acceso, anche con l'iPhone spento. Senza server l'app lavora da sola ma solo in primo piano.")
                }
            }
        }
        .navigationTitle("Server di casa")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            guard !loaded else { return }
            loaded = true
            gwURL = UserDefaults.standard.string(forKey: "serverURLOverride") ?? engine.settings.serverURL
            gwUser = engine.serverUsername
        }
    }
}

/// Senza gateway: account Technogym mywellness salvato nel Keychain.
struct LocalAccountPage: View {
    @EnvironmentObject var engine: BookingEngine
    @State private var email = ""
    @State private var password = ""
    @State private var testing = false

    var body: some View {
        Form {
            Section {
                TextField("Email mywellness", text: $email)
                    .textContentType(.username).keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
                PasswordField(title: "Password", text: $password)
                Button {
                    engine.username = email.trimmingCharacters(in: .whitespaces)
                    engine.password = password
                    testing = true
                    Task { await engine.login(); await engine.refreshClasses(); testing = false }
                } label: {
                    HStack { Label("Salva e verifica login", systemImage: "person.badge.key"); Spacer(); if testing { ProgressView() } }
                }
                .disabled(email.isEmpty || password.isEmpty || testing)
                if engine.isLoggedIn {
                    LabeledContent { Text(engine.userName ?? "").foregroundStyle(.green) } label: { Label("Connessa", systemImage: "checkmark.circle") }
                    Button(role: .destructive) { Task { await engine.logout() } } label: { Label("Esci", systemImage: "power") }
                } else if let e = engine.lastError {
                    Label(e, systemImage: "exclamationmark.triangle").foregroundStyle(.orange).font(.footnote)
                }
            } header: { Text("Account Technogym mywellness") } footer: {
                Text("Le stesse credenziali della web app mywellness: tocca il campo e usa l'icona chiave della tastiera per prenderle dalle Password di iCloud. Sono salvate nel Keychain di questo iPhone.")
            }
        }
        .navigationTitle("Account mywellness")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { email = engine.username; password = engine.password }
    }
}

/// Senza gateway: centro, filtro, giorni di calendario e limite di prenotazioni.
struct LocalCenterPage: View {
    @EnvironmentObject var engine: BookingEngine
    @State private var facilityUrl = ""

    var body: some View {
        Form {
            Section {
                HStack {
                    TextField("URL centro (es. wellnesstown)", text: $facilityUrl).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button("Cerca") { engine.settings.facilityUrl = facilityUrl; Task { await engine.resolveFacility(); await engine.refreshClasses() } }
                        .buttonStyle(.bordered).disabled(facilityUrl.isEmpty)
                }
                LabeledContent { Text(engine.settings.facilityName) } label: { Label("Centro", systemImage: "building.2") }
                TextField("Filtro lezioni predefinito", text: $engine.settings.nameFilter)
                Stepper("Giorni di calendario: \(engine.settings.daysAhead)", value: $engine.settings.daysAhead, in: 3...30)
                Stepper("Massimo prenotazioni attive: \(engine.settings.maxActiveBookings)", value: $engine.settings.maxActiveBookings, in: 1...30)
            } header: { Text("Centro") } footer: {
                Text("L'URL è la parte finale dell'indirizzo del widget: widgets.mywellness.com/facility/‹url›/schedule/…\nIl limite di prenotazioni attive è quello imposto dal centro (Wellness Town: 5). Il conteggio include anche le prenotazioni fatte direttamente su mywellness (lette dal calendario con il tuo login): l'app non supera il limite e riprende appena una lezione è passata o viene disdetta.")
            }
        }
        .navigationTitle("Centro")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { facilityUrl = engine.settings.facilityUrl }
    }
}

/// Senza gateway: regole di apertura, anticipo, insistenza e osservazione dei posti liberi.
struct LocalSchedulerPage: View {
    @EnvironmentObject var engine: BookingEngine

    var body: some View {
        Form {
            Section {
                Toggle(isOn: .init(get: { !engine.settings.useCustomOpenTime }, set: { engine.settings.useCustomOpenTime = !$0 })) {
                    Label("Segui l'orario del centro", systemImage: "building.2.crop.circle")
                }
                ForEach($engine.settings.openRules) { $rule in
                    OpenRuleRow(rule: $rule)
                }
                .onDelete { idx in engine.settings.openRules.remove(atOffsets: idx) }
                Button {
                    engine.settings.openRules.insert(OpenRule(pattern: "", daysBefore: 3), at: max(0, engine.settings.openRules.count - 1))
                } label: { Label("Aggiungi regola", systemImage: "plus.circle") }
                Stepper("Anticipo: \(engine.settings.leadMilliseconds) ms", value: $engine.settings.leadMilliseconds, in: 0...3000, step: 100)
                Stepper("Insisti per \(engine.settings.burstSeconds) s dopo l'apertura", value: $engine.settings.burstSeconds, in: 10...600, step: 10)
            } header: { Text("Scheduler") } footer: {
                Text(engine.settings.useCustomOpenTime
                     ? "L'app usa le regole qui sopra: scrivi tu il testo da cercare nel nome della lezione (es. Reformer); la prima regola che corrisponde decide giorni e ora di apertura, la regola * vale per tutte le altre. Le regole senza nome sono ignorate."
                     : "Con \"Segui l'orario del centro\" attivo l'app usa l'apertura comunicata da mywellness per ogni lezione. Le regole qui sotto servono quando il centro non la comunica o se disattivi l'opzione: scrivi tu il testo da cercare nel nome della lezione (es. Reformer → 3 giorni); la prima regola che corrisponde decide giorni e ora, * vale per tutte le altre.")
            }

            Section {
                Stepper("Controlla ogni \(engine.settings.pollSeconds) s", value: $engine.settings.pollSeconds, in: 5...300, step: 5)
                Toggle(isOn: $engine.settings.keepScreenAwake) { Label("Tieni lo schermo acceso (in primo piano)", systemImage: "sun.max") }
            } header: { Text("Osservazione") } footer: {
                Text("Quando una classe è piena l'app resta in lista d'attesa e controlla i posti liberi a questo intervallo (più fitto nelle ultime ore utili). Appena si libera un posto prenota e ti avvisa.\nIn background iOS concede risvegli solo a sua discrezione (Background App Refresh): l'app li chiede vicino all'apertura e ai controlli, ma non sono garantiti al secondo. Lo schermo acceso serve solo se vuoi la precisione massima tenendo l'app in primo piano.")
            }
        }
        .navigationTitle("Scheduler e osservazione")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Notifiche: prioritarie, vibrazione, permesso di iOS e notifica di prova.
struct NotificationsPage: View {
    @EnvironmentObject var engine: BookingEngine
    @State private var notifStatus = "…"

    var body: some View {
        Form {
            Section {
                Toggle(isOn: $engine.settings.priorityNotifications) { Label("Notifiche prioritarie", systemImage: "bell.badge") }
                Toggle(isOn: $engine.settings.hapticsEnabled) { Label("Vibrazione", systemImage: "iphone.radiowaves.left.and.right") }
            } footer: {
                Text("Le notifiche prioritarie (Time Sensitive) arrivano anche con Focus o Non disturbare attivi e compaiono su Apple Watch.")
            }
            Section {
                LabeledContent { Text(notifStatus).foregroundStyle(.secondary) } label: { Label("Permesso notifiche", systemImage: "bell") }
                Button { openNotificationSettings() } label: { Label("Impostazioni notifiche di iOS", systemImage: "gear") }
                Button {
                    if engine.isServerMode { Task { _ = await engine.serverTestNotification() } }
                    else { Notifier.shared.notify(title: String(localized: "Notifica di prova"), body: String(localized: "Così ti avviso quando prenoto o si libera un posto."), priority: engine.settings.priorityNotifications) }
                } label: {
                    Label(engine.isServerMode ? "Invia notifica di prova dal gateway" : "Invia notifica di prova", systemImage: "paperplane")
                }
            }
        }
        .navigationTitle("Notifiche")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { refreshNotifStatus() }
    }

    private func refreshNotifStatus() {
        UNUserNotificationCenter.current().getNotificationSettings { s in
            let t: String
            switch s.authorizationStatus {
            case .authorized: t = s.timeSensitiveSetting == .enabled ? String(localized: "Attive (prioritarie ok)") : String(localized: "Attive")
            case .provisional: t = String(localized: "Riepilogo")
            case .denied: t = String(localized: "Disattivate")
            case .notDetermined: t = String(localized: "Non richieste")
            default: t = "—"
            }
            DispatchQueue.main.async { notifStatus = t }
        }
    }

    private func openNotificationSettings() {
        UNUserNotificationCenter.current().getNotificationSettings { s in
            DispatchQueue.main.async {
                if s.authorizationStatus == .notDetermined { Notifier.shared.requestAuthorization(); DispatchQueue.main.asyncAfter(deadline: .now() + 2) { refreshNotifStatus() } }
                else if let url = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(url) }
            }
        }
    }
}

/// Aspetto: tema chiaro/scuro e colore dell'app (che cambia anche l'icona).
struct AppearancePage: View {
    @EnvironmentObject var engine: BookingEngine
    @AppStorage("themeMode") private var themeMode = ThemeMode.system.rawValue

    var body: some View {
        Form {
            Section {
                Picker(selection: $themeMode) { ForEach(ThemeMode.allCases) { Text($0.label).tag($0.rawValue) } } label: { Text("Tema") }
                    .pickerStyle(.inline).labelsHidden()
            } header: { Text("Tema") }
            Section {
                IconColorPicker(selection: $engine.settings.accent)
            } header: { Text("Colore app") } footer: {
                Text("Il colore cambia anche l'icona.")
            }
        }
        .navigationTitle("Aspetto")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Lingua dell'app.
struct LanguagePage: View {
    @AppStorage(AppLanguage.storageKey) private var appLanguage = AppLanguage.system.rawValue

    var body: some View {
        Form {
            Section {
                Picker(selection: $appLanguage) { ForEach(AppLanguage.allCases) { Text($0.label).tag($0.rawValue) } } label: { Text("Lingua") }
                    .pickerStyle(.inline).labelsHidden()
                    .onChange(of: appLanguage) { _, new in AppLanguage(rawValue: new)?.apply() }
            } footer: {
                Text("La lingua si applica subito ai testi e completamente al riavvio dell'app.")
            }
        }
        .navigationTitle("Lingua")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Sincronizzazione con iCloud.
struct ICloudPage: View {
    @EnvironmentObject var engine: BookingEngine

    var body: some View {
        Form {
            Section {
                Toggle(isOn: $engine.settings.iCloudSync) { Label("Sincronizza con iCloud", systemImage: "icloud") }
            } footer: {
                Text("iCloud sincronizza impostazioni e lezioni selezionate tra i tuoi dispositivi (non la password).")
            }
        }
        .navigationTitle("iCloud")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Informazioni sull'app e la presentazione iniziale (come Generali › Info).
struct AboutPage: View {
    @EnvironmentObject var engine: BookingEngine
    @AppStorage("walkthroughDone") private var walkthroughDone = false

    var body: some View {
        Form {
            Section {
                LabeledContent("Versione", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?")
                LabeledContent("Build", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?")
                LabeledContent("Autore", value: "Simone Di Mambro")
            }
            Section {
                Link(destination: URL(string: "https://widgets.mywellness.com/facility/\(engine.settings.facilityUrl)/schedule/\(engine.settings.facilityUrl)")!) {
                    Label("Apri il calendario mywellness", systemImage: "arrow.up.right.square")
                }
                Button { walkthroughDone = false } label: { Label("Rivedi la presentazione", systemImage: "sparkles") }
            }
        }
        .navigationTitle("Informazioni")
        .navigationBarTitleDisplayMode(.inline)
    }
}


/// Riga di una regola di apertura: testo da cercare nel nome, giorni prima, ora.
struct OpenRuleRow: View {
    @Binding var rule: OpenRule
    @State private var time = Date()
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: rule.isDefault ? "asterisk.circle" : "textformat").foregroundStyle(.secondary)
                TextField("Nome lezione (es. Reformer)", text: $rule.pattern)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .disabled(rule.isDefault)
            }
            HStack {
                Stepper("Giorni prima: \(rule.daysBefore)", value: $rule.daysBefore, in: 0...30)
                DatePicker("", selection: $time, displayedComponents: .hourAndMinute).labelsHidden()
                    .onChange(of: time) { _, d in
                        let c = Calendar.current.dateComponents([.hour, .minute], from: d)
                        rule.hour = c.hour ?? 5; rule.minute = c.minute ?? 0
                    }
            }
        }
        .onAppear { time = Calendar.current.date(bySettingHour: rule.hour, minute: rule.minute, second: 0, of: Date()) ?? Date() }
    }
}

struct LogView: View {
    @EnvironmentObject var engine: BookingEngine
    var body: some View {
        Group {
            if engine.isServerMode { ServerLogView() } else { localLog }
        }
        .onAppear { engine.markLogSeen() }      // la campanella torna blu (build 32)
        .onDisappear { engine.markLogSeen() }
    }
    private var localLog: some View {
        List(engine.log) { l in
            HStack(alignment: .top, spacing: 8) {
                Circle().fill(color(l.level)).frame(width: 8, height: 8).padding(.top, 6)
                VStack(alignment: .leading, spacing: 2) {
                    Text(l.text).font(.subheadline)
                    Text(l.date.itFull).font(.caption2).foregroundStyle(.secondary)
                }
            }
        }
        .overlay { if engine.log.isEmpty { ContentUnavailableView("Nessuna attività", systemImage: "doc.text") } }
        .navigationTitle("Registro")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    ShareLink(item: engine.log.map { "\($0.date.itFull) [\($0.level.rawValue)] \($0.text)" }.joined(separator: "\n")) { Label("Esporta", systemImage: "square.and.arrow.up") }
                    Button(role: .destructive) { engine.clearLog() } label: { Label("Svuota", systemImage: "trash") }
                } label: { Image(systemName: "ellipsis.circle") }
            }
        }
    }
    private func color(_ l: LogLine.Level) -> Color {
        switch l { case .info: .secondary; case .success: .green; case .warn: .orange; case .error: .red }
    }
}

struct ServerLogView: View {
    @EnvironmentObject var engine: BookingEngine
    var body: some View {
        let names = Dictionary(uniqueKeysWithValues: engine.profiles.map { ($0.id, $0.label) })
        List(engine.serverLog) { l in
            HStack(alignment: .top, spacing: 8) {
                Circle().fill(color(l.level)).frame(width: 8, height: 8).padding(.top, 6)
                VStack(alignment: .leading, spacing: 2) {
                    if let p = l.profileId, let n = names[p] { Text(n).font(.caption.weight(.semibold)).foregroundStyle(Color.accentColor) }
                    Text(l.text).font(.subheadline)
                    Text(l.time.itFull).font(.caption2).foregroundStyle(.secondary)
                }
            }
        }
        .overlay { if engine.serverLog.isEmpty { ContentUnavailableView("Nessuna attività", systemImage: "doc.text") } }
        .navigationTitle("Registro del gateway")
        .navigationBarTitleDisplayMode(.inline)
        .task { await engine.loadServerLog() }
        .refreshable { await engine.loadServerLog() }
    }
    private func color(_ l: String) -> Color {
        switch l { case "success": .green; case "warn": .orange; case "error": .red; default: .secondary }
    }
}
