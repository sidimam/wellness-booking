import SwiftUI

/// Lezioni seguite + prenotazioni attive (gateway e mywellness), con disdetta.
struct WatchListView: View {
    @EnvironmentObject var engine: BookingEngine
    @State private var confirmCancel: (name: String, classId: String, partitionDate: Int, profileId: String?)?
    @State private var confirmLeave: WatchItem?
    @State private var confirmRemove: (item: WatchItem, rule: Bool)?
    /// Scheda della lezione aperta toccando una riga: in basso c'è DISDICI (build 42).
    @State private var detail: ClassEvent?

    private var accent: Color { AppIconColor.tint(for: engine.settings.accent) }
    private var appColor: AppIconColor { AppIconColor.color(for: engine.settings.accent) }
    private var active: [WatchItem] { engine.items.filter { !$0.state.isTerminal && $0.state != .closed } }
    private var closedItems: [WatchItem] { engine.items.filter { $0.state == .closed } }
    private func bookedByGateway(_ e: ClassEvent) -> Bool {
        let pid = engine.selectedProfile?.id
        return engine.items.contains { $0.classId == e.id && $0.partitionDate == e.partitionDate && $0.profileId == pid }
    }
    private var done: [WatchItem] { engine.items.filter { $0.state.isTerminal } }
    /// La lezione di una riga seguita, per aprirne la scheda: solo per il profilo selezionato, perché la scheda legge e
    /// disdice con quello.
    private func event(for item: WatchItem) -> ClassEvent? {
        if engine.isServerMode, item.profileId != nil, item.profileId != engine.selectedProfile?.id { return nil }
        let match = { (e: ClassEvent) in e.id == item.classId && e.partitionDate == item.partitionDate }
        return engine.bookings.first(where: match) ?? engine.classes.first(where: match)
    }
    /// Titolo e nota delle lezioni ferme: centro chiuso, vacanza o abbonamento sospeso (o un misto).
    private var closedKinds: Set<String> { Set(closedItems.map { $0.absence?.rawValue ?? "closed" }) }
    private var closedTitle: String {
        guard closedKinds.count == 1, let k = closedKinds.first else { return String(localized: "Lezioni ferme") }
        return AbsenceKind(rawValue: k)?.title ?? String(localized: "Centro chiuso")
    }
    private var closedNote: String {
        if closedKinds == ["closed"] {
            return String(localized: "In questi giorni il centro è chiuso: il gateway non prova a prenotare. Se la chiusura viene tolta, la lezione torna in attesa da sola.")
        }
        if !closedKinds.contains("closed") {
            return String(localized: "Sei in vacanza o hai l'abbonamento sospeso: il gateway non prova a prenotare. Finito o tolto il periodo (Altro → Vacanze e sospensioni), la lezione torna in attesa da sola.")
        }
        return String(localized: "In questi giorni il centro è chiuso o sei in vacanza o con l'abbonamento sospeso: il gateway non prova a prenotare. Finito o tolto il periodo, la lezione torna in attesa da sola.")
    }

    var body: some View {
        List {
            header
            if engine.isServerMode {
                Section {
                    if engine.bookings.isEmpty {
                        Text("Nessuna prenotazione attiva").foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading).wtCard().wtRow()
                    }
                    ForEach(engine.bookings) { e in
                        HStack(alignment: .top, spacing: 12) {
                            ClassImage(url: e.pictureUrl, start: e.start, size: 72)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(e.name.uppercased()).font(.subheadline.weight(.heavy)).lineLimit(2)
                                Text("\(e.start.itLongDay) · \(e.start.itTime)–\(e.end.itTime)").font(.caption.weight(.semibold))
                                Text(bookedByGateway(e) ? "Prenotata dal gateway" : "Prenotata da mywellness (app o web)")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "checkmark.seal.fill").foregroundStyle(.green)
                        }
                        .wtCard(padding: 10)
                        .contentShape(Rectangle())
                        .onTapGesture { detail = e }
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(.isButton)
                        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: WTStyle.corner, style: .continuous))
                        .contextMenu {
                            Button(role: .destructive) { confirmCancel = (e.name, e.id, e.partitionDate, nil) } label: { Label("Disdici", systemImage: "xmark.circle") }
                        }
                        .wtRow()
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) { confirmCancel = (e.name, e.id, e.partitionDate, nil) } label: { Label("Disdici", systemImage: "xmark.circle") }
                                .tint(.red)
                        }
                    }
                    // Note come righe e non come footer: nell'elenco semplice il footer ha uno sfondo bianco a tutta larghezza.
                    VStack(alignment: .leading, spacing: 2) {
                        if let p = engine.selectedProfile {
                            Text("Prenotazioni attive \(p.activeBookings)/\(p.maxBookings)" + (p.limits ?? []).map { " · " + $0.summary }.joined())
                                .foregroundStyle(p.activeBookings >= p.maxBookings ? .orange : .secondary)
                        }
                        Text("Tutte le prenotazioni attive del profilo, fatte dal gateway o dall'app/sito Technogym. Tocca una lezione e poi Disdici, oppure scorri a sinistra.")
                    }
                    .noteRow()
                } header: { sectionTitle("Prenotate su mywellness · \(engine.selectedProfile?.label ?? "")") }
            }
            if active.isEmpty && done.isEmpty {
                Section { ContentUnavailableView("Nessuna lezione selezionata", systemImage: "calendar.badge.plus",
                                                 description: Text("Vai in Lezioni e tocca PRENOTA sulle classi che ti interessano.")).wtRow() }
            }
            if !active.isEmpty { Section { ForEach(active) { item in row(item) } } header: { sectionTitle("In corso") } }
            if !closedItems.isEmpty {
                Section {
                    ForEach(closedItems) { item in row(item) }
                    Text(closedNote).noteRow()
                } header: { sectionTitle(LocalizedStringKey(closedTitle)) }
            }
            if !done.isEmpty { Section { ForEach(done) { item in row(item) } } header: { sectionTitle("Concluse") } }
        }
        .listStyle(.plain)
        .navigationTitle("Prenotazioni")
        .toolbar {
            if engine.bell != nil { ToolbarItem(placement: .topBarLeading) { StatusBell() } }
            ToolbarItem(placement: .topBarTrailing) {
                HStack {
                    if engine.isServerMode && engine.profiles.count > 1 { ProfileMenu() }
                    Button { Task { await engine.refreshClasses() } } label: { Image(systemName: "arrow.clockwise") }
                }
                .wtBarTint()
            }
        }
        .wtHeader(appColor)
        .refreshable { await engine.refreshClasses() }
        .sheet(item: $detail) { e in ClassDetailView(event: e).environmentObject(engine) }
        .alert("Disdire la prenotazione?", isPresented: .init(get: { confirmCancel != nil }, set: { if !$0 { confirmCancel = nil } })) {
            Button("Disdici su mywellness", role: .destructive) {
                if let c = confirmCancel {
                    Task {
                        if engine.isServerMode { await engine.serverUnbook(classId: c.classId, partitionDate: c.partitionDate, profileId: c.profileId) }
                        else if let it = engine.items.first(where: { $0.classId == c.classId && $0.partitionDate == c.partitionDate }) { await engine.cancelBooking(it) }
                    }
                }
            }
            Button("Annulla", role: .cancel) {}
        } message: { Text(confirmCancel?.name ?? "") }
        .alert(confirmRemove?.rule == true ? "Fermare la ricorrenza?" : "Rimuovere la lezione?", isPresented: .init(get: { confirmRemove != nil }, set: { if !$0 { confirmRemove = nil } })) {
            Button(confirmRemove?.rule == true ? "Ferma e disdici" : "Rimuovi e disdici", role: .destructive) {
                if let c = confirmRemove { if c.rule { engine.removeRule(of: c.item) } else { engine.remove(c.item) } }
            }
            Button("Annulla", role: .cancel) {}
        } message: {
            Text(confirmRemove?.rule == true
                 ? "Tutte le lezioni future di questa serie vengono rimosse e, se prenotate o in lista d'attesa, disdette su mywellness."
                 : (confirmRemove?.item.state == .waitingList ? "La lezione esce anche dalla lista d'attesa su mywellness." : "La prenotazione viene disdetta anche su mywellness."))
        }
        .alert("Uscire dalla lista d'attesa?", isPresented: .init(get: { confirmLeave != nil }, set: { if !$0 { confirmLeave = nil } })) {
            Button("Esci dalla lista d'attesa", role: .destructive) { if let it = confirmLeave { Task { await engine.serverLeaveWaitingList(it) } } }
            Button("Annulla", role: .cancel) {}
        } message: { Text("Il gateway ti toglie dalla lista d'attesa su mywellness e smette di seguire la lezione. \"Rimuovi\" invece lascia la lista d'attesa com'è e toglie solo il monitoraggio.") }
    }

    @ViewBuilder private var header: some View {
        if engine.isServerMode {
            if engine.serverOnline == false || engine.lastError != nil || engine.selectedProfile == nil {
                VStack(alignment: .leading, spacing: 6) {
                    if engine.serverOnline == false { Label("Gateway non raggiungibile", systemImage: "wifi.exclamationmark").foregroundStyle(.red) }
                    if let e = engine.lastError { Label(e, systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(.orange) }
                    if engine.selectedProfile == nil { Text("Nessun profilo mywellness: collega il tuo account in Altro → Profili mywellness.").font(.footnote).foregroundStyle(.orange) }
                }
                .frame(maxWidth: .infinity, alignment: .leading).wtCard().wtRow()
            }
        } else {
            Section {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(engine.isRunning ? "Motore attivo" : "Motore fermo").font(.headline)
                        Text(engine.isLoggedIn ? "Connessa come \(engine.userName ?? engine.username)" : "Non connessa a mywellness")
                            .font(.caption).foregroundStyle(.secondary)
                        Text("Prenotazioni attive: \(engine.activeBookingsCount)/\(engine.settings.maxActiveBookings)")
                            .font(.caption).foregroundStyle(engine.bookingLimitReached ? .orange : .secondary)
                    }
                    Spacer()
                    Button(engine.isRunning ? "Ferma" : "Avvia") { engine.isRunning ? engine.stop() : engine.start() }
                        .buttonStyle(.borderedProminent)
                        .tint(engine.isRunning ? .red : .accentColor)
                }
                .wtCard().wtRow()
                Text(engine.settings.keepScreenAwake
                     ? "Con il motore attivo lo schermo resta acceso: tieni l'iPhone in carica e l'app in primo piano all'orario di apertura."
                     : "In background iOS risveglia l'app solo quando decide lui: per la massima precisione all'apertura tieni l'app in primo piano, altrimenti riceverai un promemoria 3 minuti prima. Collega il gateway di casa (Altro → Server) per prenotare 24 ore su 24.")
                    .noteRow()
            }
        }
    }

    private func sectionTitle(_ t: LocalizedStringKey) -> some View {
        Text(t).font(.title3.weight(.bold)).foregroundStyle(.primary).textCase(nil)
    }

    @ViewBuilder
    private func row(_ item: WatchItem) -> some View {
        let canCancel = item.state == .booked && item.start > Date()
        WatchItemRow(item: item, settings: engine.settings, showProfile: engine.isServerMode && engine.profiles.count > 1)
            .contentShape(Rectangle())
            .onTapGesture { if let e = event(for: item) { detail = e } }
            .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: WTStyle.corner, style: .continuous))
            .contextMenu {
                if canCancel {
                    Button(role: .destructive) { confirmCancel = (item.name, item.classId, item.partitionDate, item.profileId) } label: { Label("Disdici", systemImage: "xmark.circle") }
                }
                Button(role: .destructive) {
                    if engine.isServerMode && (item.state == .booked || item.state == .waitingList) { confirmRemove = (item, false) } else { engine.remove(item) }
                } label: {
                    Label(item.state == .booked ? "Rimuovi e disdici" : (item.state == .waitingList ? "Rimuovi ed esci dalla lista" : "Rimuovi"), systemImage: "trash")
                }
            }
            .wtRow()
            .swipeActions(edge: .trailing) {
                // Rimuovere = anche disdire su mywellness (prenotazione o lista d'attesa), lato gateway.
                Button(role: .destructive) {
                    if engine.isServerMode && (item.state == .booked || item.state == .waitingList) { confirmRemove = (item, false) } else { engine.remove(item) }
                } label: {
                    Label(item.state == .booked ? "Rimuovi e disdici" : (item.state == .waitingList ? "Rimuovi ed esci dalla lista" : "Rimuovi"), systemImage: "trash")
                }
                if item.recurring {
                    Button { if engine.isServerMode { confirmRemove = (item, true) } else { engine.removeRule(of: item) } } label: { Label("Stop ricorrenza", systemImage: "repeat.circle") }.tint(.orange)
                }
            }
            .swipeActions(edge: .leading) {
                if case .failed = item.state { Button { engine.retry(item) } label: { Label("Riprova", systemImage: "arrow.clockwise") }.tint(.blue) }
                if canCancel {
                    Button { confirmCancel = (item.name, item.classId, item.partitionDate, item.profileId) } label: { Label("Disdici", systemImage: "xmark.circle") }.tint(.red)
                }
            }
    }
}

struct WatchItemRow: View {
    let item: WatchItem
    let settings: AppSettings
    var showProfile = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ClassImage(url: item.pictureUrl, start: item.start, size: 72, dimmed: item.state == .closed || item.state == .expired || item.state == .cancelled)
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline) {
                    Text(item.name.uppercased()).font(.subheadline.weight(.heavy)).lineLimit(2)
                    if item.recurring { Image(systemName: "repeat").font(.caption).foregroundStyle(.secondary).accessibilityLabel(Text("Ogni settimana")) }
                }
                Text("\(item.start.itLongDay) · \(item.start.itTime)–\(item.end.itTime)").font(.caption.weight(.semibold))
                if showProfile, let p = item.profileLabel { Text(p).font(.caption).foregroundStyle(.tint) }
                if item.state == .pending, let f = item.fireAt(settings: settings) {
                    Text("Prenoto \(f.itShortDay) alle \(f.itTime)" + item.laterAttempts.map { " " + String(localized: "e alle") + " \($0.itTime)" }.joined()).font(.caption).foregroundStyle(.secondary)
                }
                if item.state == .watching, let n = item.nextServerAttempt, n > Date() {
                    Text("Nuovo tentativo alle \(n.itTime)").font(.caption).foregroundStyle(.secondary)
                }
                if case .failed(let m) = item.state {
                    Text(m).font(.caption).foregroundStyle(.red)
                } else if !item.lastMessage.isEmpty {
                    Text(item.lastMessage).font(.caption).foregroundStyle(item.state == .closed ? (item.absence?.tint ?? Color.purple) : Color.secondary)
                }
                if let c = item.lastCheck, item.state == .watching || item.state == .waitingList || item.state == .bursting {
                    Text("Ultimo controllo \(c.itTime) · tentativi \(item.attempts)").font(.caption2).foregroundStyle(.tertiary)
                }
                StateChip(state: item.state, absence: item.absence).padding(.top, 2)
            }
            Spacer(minLength: 0)
        }
        .wtCard(padding: 10)
        .accessibilityElement(children: .combine)
    }
}
