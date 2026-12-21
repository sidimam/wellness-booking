import SwiftUI

/// Scheda lezione in stile app Technogym: immagine grande con data e titolo, iscritti, istruttore, informazioni,
/// scheduler e barra in basso con il numero massimo di partecipanti e PRENOTA.
struct ClassDetailView: View {
    @EnvironmentObject var engine: BookingEngine
    @Environment(\.dismiss) private var dismiss
    let event: ClassEvent
    @State private var askBook = false
    @State private var confirmRemove = false
    @State private var confirmCancel = false
    @State private var cancelling = false

    private var tracked: WatchItem? { engine.trackedItem(for: event) }
    /// Lezione prenotata e non ancora finita: in basso c'è DISDICI, come nell'app Technogym (Simone, 21/12/2026: «le
    /// prenotazioni prese non si possono più disdire da iphone con la nuova interfaccia»). Fino alla build 41 la scheda
    /// aveva solo RIMUOVI per le lezioni seguite e niente per quelle prenotate da mywellness: si disdiceva solo scorrendo
    /// la riga in Prenotazioni, e non si vedeva.
    private var isBooked: Bool { !ended && (event.isParticipant == true || tracked?.state == .booked) }
    private var cancelMessage: String {
        let what = "\(event.name) · \(event.start.itShortDay) \(event.start.itTime)"
        guard tracked?.recurring == true else { return what }
        return what + "\n" + String(localized: "Le prossime settimane il gateway continua a prenotarla, a meno che non fermi anche la ricorrenza.")
    }
    private var probe: WatchItem { WatchItem(event: event, recurring: false) }
    private var ended: Bool { event.end <= Date() }
    private var minutes: Int { max(0, Int(event.end.timeIntervalSince(event.start) / 60)) }
    /// In modalità gateway l'ora viene dalle regole del gateway (con data di validità), altrimenti da quelle locali.
    private var serverPlan: (date: Date, rule: GWOpenRule)? { engine.isServerMode ? engine.serverSettings?.fireAt(for: event) : nil }
    private var fireAt: Date? {
        if engine.isServerMode { return tracked?.serverFireAt ?? serverPlan?.date }
        return probe.fireAt(settings: engine.settings)
    }
    /// Tentativi dopo il primo (es. 07:01 dopo 05:01): dal gateway per le lezioni seguite, altrimenti dalle regole.
    private var laterAttempts: [Date] {
        guard engine.isServerMode else { return [] }
        if let t = tracked, !t.serverFireTimes.isEmpty { return t.laterAttempts }
        return Array((engine.serverSettings?.fireTimes(for: event)?.dates ?? []).dropFirst())
    }
    private var bookingStatus: (String, Color) {
        if ended { return (String(localized: "Conclusa"), .secondary) }
        if let c = event.closure { return (c.title, c.tint) }
        if let t = tracked { return (t.stateLabel, t.absence?.tint ?? t.state.tint) }
        if event.isParticipant == true { return (String(localized: "Prenotata"), .green) }
        if event.isInWaitingList == true { return (String(localized: "In lista d'attesa"), .orange) }
        if event.bookingInfo?.bookingAvailable == false { return (String(localized: "Prenotazione non disponibile"), .secondary) }
        if let o = event.opensOn, o > Date() { return (String(localized: "Apre \(o.itShortDay) alle \(o.itTime)"), .blue) }
        if event.isFull { return (String(localized: "Piena"), .red) }
        return (event.placesText, .green)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    hero
                    VStack(alignment: .leading, spacing: 14) {
                        banners
                        if engine.isServerMode { ParticipantsCard(event: event) }
                        if let t = event.assignedTo, !t.isEmpty { instructor(t) }
                        info
                        if !ended && event.closure == nil { scheduler }
                        if let t = tracked { trackedCard(t) }
                    }
                    .padding(16)
                }
            }
            .background(Color(.systemGroupedBackground))
            .ignoresSafeArea(edges: .top)
            .safeAreaInset(edge: .bottom) { if !ended { bottomBar } }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: { Image(systemName: "xmark").font(.subheadline.weight(.bold)) }
                        .accessibilityLabel(Text("Chiudi"))
                        .tint(.white)
                }
            }
            .toolbarBackground(.hidden, for: .navigationBar)
            .confirmationDialog("\(event.name) · \(event.start.itShortDay) \(event.start.itTime)", isPresented: $askBook, titleVisibility: .visible) {
                Button("Solo questa lezione") { subscribe(recurring: false) }
                Button("Ogni \(event.start.weekdayLong) alle \(event.start.itTime)") { subscribe(recurring: true) }
                Button("Annulla", role: .cancel) {}
            } message: {
                Text("L'app prenoterà all'apertura delle prenotazioni e, se la classe è piena, attiverà l'osservazione per prendere al volo i posti che si liberano.")
            }
            .confirmationDialog("Disdire la prenotazione?", isPresented: $confirmCancel, titleVisibility: .visible) {
                Button("Disdici su mywellness", role: .destructive) { cancel(stopRule: false) }
                if tracked?.recurring == true {
                    Button("Disdici e ferma la ricorrenza", role: .destructive) { cancel(stopRule: true) }
                }
                Button("Annulla", role: .cancel) {}
            } message: {
                Text(cancelMessage)
            }
            .alert("Rimuovere la lezione?", isPresented: $confirmRemove) {
                Button("Rimuovi", role: .destructive) { if let t = tracked { engine.remove(t); dismiss() } }
                Button("Annulla", role: .cancel) {}
            } message: {
                Text(tracked?.state == .booked ? "La prenotazione viene disdetta anche su mywellness." : (tracked?.state == .waitingList ? "La lezione esce anche dalla lista d'attesa su mywellness." : "Il gateway smette di seguire questa lezione."))
            }
        }
    }

    // MARK: - Parti della scheda

    private var hero: some View {
        ZStack(alignment: .bottomLeading) {
            Group {
                if let u = event.pictureUrl, let url = URL(string: u) {
                    AsyncImage(url: url) { img in img.resizable().scaledToFill() } placeholder: { WTStyle.headerGradient(AppIconColor.color(for: engine.settings.accent)) }
                } else {
                    WTStyle.headerGradient(AppIconColor.color(for: engine.settings.accent))
                }
            }
            .frame(height: 300).frame(maxWidth: .infinity).clipped()
            LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .center, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 4) {
                Text("\(event.start.itLongDay) · \(event.start.itTime)–\(event.end.itTime)").font(.subheadline.weight(.semibold)).opacity(0.9)
                Text(event.name.uppercased()).font(.largeTitle.weight(.heavy)).lineLimit(3).minimumScaleFactor(0.6)
            }
            .foregroundStyle(.white)
            .padding(16)
        }
        .frame(height: 300)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var banners: some View {
        if let c = event.closure, !ended { ClosureBanner(tag: c) }
        if event.isParticipant == true { Label("Sei già prenotata/o", systemImage: "checkmark.seal.fill").font(.subheadline.weight(.semibold)).foregroundStyle(.green).frame(maxWidth: .infinity, alignment: .leading).wtCard() }
        if event.isInWaitingList == true { Label("Sei in lista d'attesa", systemImage: "person.2.wave.2").font(.subheadline.weight(.semibold)).foregroundStyle(.orange).frame(maxWidth: .infinity, alignment: .leading).wtCard() }
    }

    private func instructor(_ name: String) -> some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(.tint.opacity(0.18))
                Image(systemName: "figure.strengthtraining.functional").font(.title3).foregroundStyle(.tint)
            }
            .frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text("Con").font(.caption).foregroundStyle(.secondary)
                Text(name.uppercased()).font(.headline.weight(.heavy))
            }
            Spacer()
        }
        .wtCard()
        .accessibilityElement(children: .combine)
    }

    private var info: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Informazioni").font(.title3.weight(.bold))
            VStack(spacing: 10) {
                if let r = event.room, !r.isEmpty { infoRow("Sala", r, "door.left.hand.open") }
                if minutes > 0 { infoRow("Durata", "\(minutes) min", "clock") }
                infoRow("Posti", event.isFull ? String(localized: "Piena (\(event.numberOfParticipants ?? 0)/\(event.maxParticipants ?? 0))") : event.placesText, "person.2",
                        color: event.isFull ? .red : .green)
                if let o = event.opensOn { infoRow("Apertura comunicata dal centro", "\(o.itShortDay) \(o.itTime)", "calendar.badge.clock") }
            }
            .wtCard()
        }
    }

    private func infoRow(_ title: LocalizedStringKey, _ value: String, _ icon: String, color: Color = .primary) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).foregroundStyle(.secondary).frame(width: 22)
            Text(title).foregroundStyle(.secondary)
            Spacer()
            Text(value).foregroundStyle(color).multilineTextAlignment(.trailing)
        }
        .font(.subheadline)
    }

    private var scheduler: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Scheduler").font(.title3.weight(.bold))
            VStack(alignment: .leading, spacing: 10) {
                if let f = fireAt {
                    HStack(alignment: .firstTextBaseline) {
                        Text("L'app prenoterà").foregroundStyle(.secondary)
                        Spacer()
                        Text(f > Date() ? "\(f.itShortDay) alle \(f.itTime)" + laterAttempts.map { " " + String(localized: "e alle") + " \($0.itTime)" }.joined() : String(localized: "subito (apertura già avvenuta)"))
                            .foregroundStyle(.tint).bold().multilineTextAlignment(.trailing)
                    }
                }
                HStack(alignment: .firstTextBaseline) {
                    Text("Regola").foregroundStyle(.secondary)
                    Spacer()
                    if let r = serverPlan?.rule {
                        Text("\(r.pattern) · \(r.daysBefore) gg · \(String(format: "%02d:%02d", r.hour, r.minute))" + (r.alsoHM.map { " + " + String(format: "%02d:%02d", $0.h, $0.m) } ?? "") + ((r.maxPerWeek ?? 0) > 0 ? " · max \(r.maxPerWeek!)/" + String(localized: "sett.") : ""))
                    } else {
                        let r = engine.settings.rule(for: event.name)
                        Text("\(r.isDefault ? "*" : r.pattern) · \(r.daysBefore) gg · \(String(format: "%02d:%02d", r.hour, r.minute))")
                    }
                }
                if !engine.isServerMode {
                    Toggle(isOn: .init(get: { !engine.settings.useCustomOpenTime }, set: { engine.settings.useCustomOpenTime = !$0 })) {
                        Text("Segui l'orario del centro")
                    }
                } else if let p = engine.selectedProfile {
                    HStack { Text("Profilo").foregroundStyle(.secondary); Spacer(); Text(p.label) }
                }
                if event.isFull || event.isParticipant != true {
                    Label(event.isFull ? "Classe piena: entro in lista d'attesa e l'osservazione prenota appena si libera un posto."
                                       : "Se all'apertura la classe si riempie, l'osservazione resta attiva sui posti che si liberano.",
                          systemImage: "eye").font(.footnote).foregroundStyle(.secondary)
                }
                Text(engine.isServerMode ? "Prenota il gateway di casa, sempre acceso: regole e anticipo in Altro → Scheduler." : "Ora e anticipo in millisecondi si regolano in Altro → Scheduler.")
                    .font(.caption).foregroundStyle(.tertiary)
            }
            .font(.subheadline)
            .wtCard()
        }
    }

    private func trackedCard(_ t: WatchItem) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                StateChip(state: t.state, absence: t.absence)
                if t.recurring { Label("Ogni settimana", systemImage: "repeat").font(.caption).foregroundStyle(.secondary) }
                Spacer()
            }
            if !t.lastMessage.isEmpty { Text(t.lastMessage).font(.footnote).foregroundStyle(.secondary) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .wtCard()
    }

    private var bottomBar: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                if let m = event.maxParticipants, m > 0 { Text("Massimo \(m) partecipanti").font(.caption).foregroundStyle(.secondary) }
                Text(bookingStatus.0).font(.subheadline.weight(.bold)).foregroundStyle(bookingStatus.1).lineLimit(1)
            }
            Spacer()
            if isBooked {
                if cancelling {
                    ProgressView().padding(.horizontal, 14)
                } else {
                    Button("Disdici", role: .destructive) { confirmCancel = true }.buttonStyle(CapsuleButtonStyle(destructive: true))
                }
            } else if tracked != nil {
                Button("Rimuovi", role: .destructive) { confirmRemove = true }.buttonStyle(CapsuleButtonStyle(prominent: false))
            } else if event.closure == nil && event.isParticipant != true {
                Button("Prenota") { askBook = true }.buttonStyle(CapsuleButtonStyle())
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .background(.bar)
    }

    /// Disdice la lezione (con il profilo della lezione seguita, se c'è) e chiude la scheda; con `stopRule` ferma anche la
    /// ricorrenza, che disdice questa e le lezioni future della serie.
    private func cancel(stopRule: Bool) {
        if stopRule, let t = tracked { engine.removeRule(of: t); dismiss(); return }
        let item = tracked ?? probe
        cancelling = true
        Task {
            await engine.cancelBooking(item)
            cancelling = false
            dismiss()
        }
    }

    private func subscribe(recurring: Bool) {
        engine.add([event], recurring: recurring)
        if !engine.isRunning { engine.start() }
        Haptics.success(enabled: engine.settings.hapticsEnabled)
        dismiss()
    }
}

/// Iscritti della lezione: "N prenotati" con le foto in griglia (tocca per lo storico del socio).
struct ParticipantsCard: View {
    @EnvironmentObject var engine: BookingEngine
    let event: ClassEvent
    @State private var result: GWParticipants?
    @State private var error: String?
    @State private var loading = false
    @State private var selected: GWMember?
    private let columns = [GridItem(.adaptive(minimum: 72), spacing: 10)]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Partecipanti").font(.title3.weight(.bold))
                Spacer()
                if let r = result { Text("\(r.participants.count) prenotati").font(.subheadline).foregroundStyle(.secondary) }
            }
            VStack(alignment: .leading, spacing: 10) {
                if loading && result == nil { HStack { ProgressView(); Text("Lettura degli iscritti da mywellness…").foregroundStyle(.secondary) } }
                if let e = error { Text(e).font(.footnote).foregroundStyle(.red) }
                if let r = result {
                    if r.participants.isEmpty { Text("Nessun iscritto visibile.").foregroundStyle(.secondary) }
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 12) {
                        ForEach(r.participants) { m in
                            Button { selected = m } label: {
                                VStack(spacing: 4) {
                                    MemberAvatar(member: m, size: 52)
                                    Text(m.displayName).font(.caption2).lineLimit(2).multilineTextAlignment(.center).foregroundStyle(.primary)
                                }
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    if let o = r.observedAt, let d = ISO8601DateFormatter.lenient(o) {
                        Text("Aggiornato \(d.itShortDay) \(d.itTime) · tocca un socio per lo storico. Chi ha il profilo privato resta anonimo.")
                            .font(.caption).foregroundStyle(.tertiary)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .wtCard()
        }
        .task { await load() }
        .sheet(item: $selected) { m in NavigationStack { MemberDetailView(memberId: m.id) }.environmentObject(engine) }
    }
    private func load() async {
        loading = true; defer { loading = false }
        do { result = try await engine.participants(for: event); error = result?.liveError.flatMap { $0.isEmpty ? nil : $0 } }
        catch { self.error = error.localizedDescription }
    }
}
