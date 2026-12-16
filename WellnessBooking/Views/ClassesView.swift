import SwiftUI

/// Le lezioni del centro come schede (stile app Technogym), un giorno alla volta: in alto i filtri (Orario di inizio,
/// Trainer, Stanza) e la striscia dei giorni, come nell'app del centro. PRENOTA su una lezione, oppure Seleziona per
/// aggiungerne più di una insieme (anche di giorni diversi).
struct ClassesView: View {
    @EnvironmentObject var engine: BookingEngine
    @State private var filter: String = ""
    @State private var filters = ClassFilters()
    @State private var day: Date = DateParsing.calendar.startOfDay(for: Date())
    @State private var filterSheet: FilterSheet?
    @State private var selecting = false
    @State private var selected: Set<String> = []
    @State private var showAddSheet = false
    @State private var single: ClassEvent?
    @State private var didInit = false
    @State private var detail: ClassEvent?
    /// Filtri e giorni disegnati sopra l'elenco: `bar.y` è quanto sono saliti (0 = tutti visibili, -barHeight = nascosti).
    /// Sta in un oggetto a parte che legge solo la barra: scorrendo si ridisegna lei e non tutta la pagina.
    @State private var bar = QuickReturnState()
    @State private var barHeight: CGFloat = 0

    private var accent: Color { AppIconColor.tint(for: engine.settings.accent) }
    private var appColor: AppIconColor { AppIconColor.color(for: engine.settings.accent) }
    private var today: Date { DateParsing.calendar.startOfDay(for: Date()) }

    /// Lezioni da oggi in poi (quelle di oggi restano fino a mezzanotte).
    private var upcoming: [ClassEvent] { engine.classes.filter { $0.start >= today } }

    /// Tutte le lezioni che passano filtri e ricerca, di qualunque giorno.
    private var matching: [ClassEvent] {
        let f = filter.trimmingCharacters(in: .whitespaces)
        return upcoming.filter { e in
            guard filters.matches(e) else { return false }
            return f.isEmpty || e.name.localizedCaseInsensitiveContains(f)
                || (e.assignedTo ?? "").localizedCaseInsensitiveContains(f)
                || (e.room ?? "").localizedCaseInsensitiveContains(f)
        }
    }

    /// Lezioni del giorno scelto.
    private var dayEvents: [ClassEvent] {
        matching.filter { DateParsing.calendar.isDate($0.start, inSameDayAs: day) }.sorted { $0.start < $1.start }
    }

    /// Giorni della striscia: da oggi all'ultimo giorno del calendario, almeno una settimana.
    private var days: [Date] {
        let cal = DateParsing.calendar
        let last = upcoming.map { cal.startOfDay(for: $0.start) }.max() ?? today
        let end = max(last, cal.date(byAdding: .day, value: 6, to: today) ?? today)
        var out: [Date] = []
        var d = today
        while d <= end, out.count < 60 { out.append(d); d = cal.date(byAdding: .day, value: 1, to: d) ?? end.addingTimeInterval(86_400) }
        return out
    }
    private var counts: [Date: Int] {
        Dictionary(grouping: matching) { DateParsing.calendar.startOfDay(for: $0.start) }.mapValues(\.count)
    }
    private var trackedDays: Set<Date> {
        Set(upcoming.filter { $0.isParticipant == true || engine.trackedItem(for: $0) != nil }.map { DateParsing.calendar.startOfDay(for: $0.start) })
    }
    private var closedDays: [Date: Color] {
        let byDay = Dictionary(grouping: upcoming) { DateParsing.calendar.startOfDay(for: $0.start) }
        return byDay.compactMapValues { evs in
            evs.isEmpty || !evs.allSatisfy({ $0.closure != nil }) ? nil : evs.first?.closure?.tint
        }
    }
    /// Trainer delle lezioni del calendario, con nome di battesimo e foto dall'elenco del centro (gateway ≥ 0.2.25);
    /// senza elenco il nome scritto nella lezione e l'iniziale. Due trainer con lo stesso nome prendono l'iniziale del cognome.
    private var trainers: [TrainerOption] {
        let byID = Dictionary(engine.staff.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var seen: [String: (name: String, last: String, pic: String?)] = [:]
        for e in upcoming {
            let k = ClassFilters.trainerKey(e)
            guard seen[k] == nil else { continue }
            let written = (e.assignedTo ?? "").trimmingCharacters(in: .whitespaces)
            if let id = e.staffId, let s = byID[id] {
                let first = s.firstName.trimmingCharacters(in: .whitespaces)
                seen[k] = (first.isEmpty ? written.capitalized : first, s.lastName.trimmingCharacters(in: .whitespaces), s.pictureUrl)
            } else if !written.isEmpty {
                seen[k] = (written.capitalized, "", nil)
            }
        }
        let dup = Dictionary(grouping: seen.values.map { $0.name.lowercased() }, by: { $0 }).filter { $0.value.count > 1 }.keys
        return seen.map { k, v in
            TrainerOption(id: k, name: dup.contains(v.name.lowercased()) && !v.last.isEmpty ? "\(v.name) \(v.last.prefix(1))." : v.name,
                          pictureUrl: (v.pic ?? "").isEmpty ? nil : v.pic)
        }
        .sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
    }
    private var rooms: [String] {
        Set(upcoming.map(ClassFilters.roomName).filter { !$0.isEmpty }).sorted { $0.localizedCompare($1) == .orderedAscending }
    }

    var body: some View {
        List {
            // Posto riservato a filtri e giorni, che stanno sopra l'elenco (vedi QuickReturn).
            Color.clear.frame(height: barHeight)
                .listRowInsets(EdgeInsets()).listRowBackground(Color.clear).listRowSeparator(.hidden)
                .accessibilityHidden(true)
            if let err = engine.lastError, engine.classes.isEmpty {
                Label(err, systemImage: "exclamationmark.triangle").foregroundStyle(.orange).wtCard().wtRow()
            }
            Section {
                Text(day.itLongDay).font(.title3.weight(.bold)).foregroundStyle(.primary).wtRow()
                let events = dayEvents
                if let c = events.first(where: { $0.closure != nil && $0.end > Date() })?.closure, events.allSatisfy({ $0.closure != nil }) {
                    ClosureBanner(tag: c).wtRow()
                }
                if events.isEmpty && !engine.classes.isEmpty {
                    emptyDay.wtRow()
                }
                ForEach(events) { e in
                    ClassCard(event: e, tracked: engine.trackedItem(for: e), selecting: selecting, selected: selected.contains(e.key),
                              onBook: { single = e })
                        .contentShape(Rectangle())
                        .onTapGesture {
                            if selecting { toggle(e) } else { detail = e }
                        }
                        .wtRow()
                }
                footer.wtRow()
            }
        }
        .listStyle(.plain)
        .overlay(alignment: .top) {
            // Sopra l'elenco e non come intestazione fissa della sezione: un'intestazione fissa nascosta lasciava al suo
            // posto una fascia sbiadita (l'effetto bordo di iOS 26 sotto le intestazioni fisse).
            QuickReturnBar(state: bar, height: $barHeight) {
                VStack(spacing: 8) {
                    ClassFilterBar(filters: $filters, trainers: trainers, rooms: rooms) { filterSheet = $0 }
                    DayStrip(days: days, selected: $day, counts: counts, trackedDays: trackedDays, closedDays: closedDays)
                }
            }
        }
        .modifier(QuickReturn(state: bar, height: barHeight))
        .searchable(text: $filter, prompt: "Cerca lezione, istruttore, sala")
        .navigationTitle("Lezioni")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { Task { await engine.refreshClasses() } } label: {
                    if engine.isRefreshing { ProgressView() } else { Image(systemName: "arrow.clockwise") }
                }
                .accessibilityLabel(Text("Aggiorna"))
                .wtBarTint()
            }
            if engine.bell != nil { ToolbarItem(placement: .topBarLeading) { StatusBell() } }
            ToolbarItem(placement: .topBarTrailing) {
                HStack {
                    if engine.isServerMode && engine.profiles.count > 1 { ProfileMenu() }
                    if selecting {
                        Button { showAddSheet = true } label: { Text("Aggiungi \(selected.count)").bold() }.disabled(selected.isEmpty)
                        Button("Fine") { selecting = false; selected.removeAll() }
                    } else {
                        Button("Seleziona") { selecting = true }
                    }
                }
                .wtBarTint()
            }
        }
        .wtHeader(appColor)
        .refreshable { await engine.refreshClasses() }
        .task {
            guard !didInit else { return }
            didInit = true
            filter = engine.settings.nameFilter
            if engine.classes.isEmpty { await engine.refreshClasses() }
            jumpToFirstMatchIfEmpty()
        }
        .onChange(of: filter) { _, _ in jumpToFirstMatchIfEmpty() }
        .onChange(of: engine.lastRefresh) { _, _ in if day < today { day = today } }
        .onChange(of: filters.onlyBookable) { _, _ in Haptics.tap(enabled: engine.settings.hapticsEnabled) }
        .onChange(of: filters) { _, _ in jumpToFirstMatchIfEmpty() }
        .sheet(item: $filterSheet) { which in
            Group {
                switch which {
                case .all: ClassFiltersSheet(filters: $filters, trainers: trainers, rooms: rooms)
                case .time: TimeFilterSheet(filters: $filters)
                case .trainer: TrainerFilterSheet(filters: $filters, trainers: trainers)
                case .room: RoomFilterSheet(filters: $filters, rooms: rooms)
                }
            }
            .environmentObject(engine)
            .tint(accent)
        }
        .sheet(item: $detail) { e in ClassDetailView(event: e).environmentObject(engine) }
        .confirmationDialog(selected.count == 1 ? "Aggiungi la lezione alle prenotazioni automatiche" : "Aggiungi \(selected.count) lezioni alle prenotazioni automatiche", isPresented: $showAddSheet, titleVisibility: .visible) {
            Button("Solo queste date") { add(engine.classes.filter { selected.contains($0.key) }, recurring: false) }
            Button("Ogni settimana (stesso giorno e ora)") { add(engine.classes.filter { selected.contains($0.key) }, recurring: true) }
            Button("Annulla", role: .cancel) {}
        } message: {
            Text("L'app prenoterà all'apertura delle prenotazioni e, se la classe è piena, attiverà l'osservazione per prendere al volo i posti che si liberano.")
        }
        .confirmationDialog(single.map { "\($0.name) · \($0.start.itShortDay) \($0.start.itTime)" } ?? "", isPresented: .init(get: { single != nil }, set: { if !$0 { single = nil } }), titleVisibility: .visible) {
            if let e = single {
                Button("Solo questa lezione") { add([e], recurring: false) }
                Button("Ogni \(e.start.weekdayLong) alle \(e.start.itTime)") { add([e], recurring: true) }
            }
            Button("Annulla", role: .cancel) {}
        } message: {
            Text("L'app prenoterà all'apertura delle prenotazioni e, se la classe è piena, attiverà l'osservazione per prendere al volo i posti che si liberano.")
        }
    }

    /// Giorno senza lezioni: con i filtri attivi propone di azzerarli.
    @ViewBuilder private var emptyDay: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(filters.isActive || !filter.trimmingCharacters(in: .whitespaces).isEmpty
                 ? LocalizedStringKey("Nessuna lezione in questo giorno con i filtri scelti.")
                 : LocalizedStringKey("Nessuna lezione in questo giorno."))
                .font(.subheadline).foregroundStyle(.secondary)
            if filters.isActive {
                Button("Azzera filtri") { filters = ClassFilters() }.buttonStyle(CapsuleButtonStyle(prominent: false))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .wtCard()
    }

    @ViewBuilder private var footer: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let lr = engine.lastRefresh {
                Text("\(engine.isServerMode ? (engine.selectedProfile.map { "\($0.label) · \($0.facilityName)" } ?? "Gateway") : engine.settings.facilityName) · \(matching.count) lezioni nei prossimi \(engine.settings.daysAhead) giorni · aggiornato \(lr.itTime)\(filters.onlyBookable ? " · solo prenotabili online" : "")")
            } else { Text("Scorri verso il basso per aggiornare il calendario.") }
            Text("Tocca una lezione per i dettagli e lo scheduler, PRENOTA per la prenotazione automatica, Seleziona per aggiungerne più di una.")
        }
        .font(.footnote).foregroundStyle(.secondary).padding(.vertical, 8)
    }

    /// Con una ricerca nuova, se il giorno scelto non ha risultati va al primo giorno che ne ha.
    private func jumpToFirstMatchIfEmpty() {
        if day < today { day = today }
        guard (counts[day] ?? 0) == 0 else { return }
        // Prima il giorno con risultati più vicino dopo quello scelto, poi il primo in assoluto.
        let withMatches = counts.filter { $0.key >= today && $0.value > 0 }.keys
        if let next = withMatches.filter({ $0 > day }).min() ?? withMatches.min() { day = next }
    }

    private func toggle(_ e: ClassEvent) {
        guard !engine.isSelected(e), e.end > Date(), e.closure == nil else { return }
        if selected.contains(e.key) { selected.remove(e.key) } else { selected.insert(e.key) }
        Haptics.tap(enabled: engine.settings.hapticsEnabled)
    }

    private func add(_ events: [ClassEvent], recurring: Bool) {
        engine.add(events, recurring: recurring)
        selected.removeAll(); selecting = false; single = nil
        if !engine.isRunning { engine.start() }
        Haptics.success(enabled: engine.settings.hapticsEnabled)
    }
}

/// Avviso in testa a un giorno in cui il centro è chiuso (viola) o il profilo è in vacanza o ha l'abbonamento
/// sospeso (blu o arancione).
struct ClosureBanner: View {
    let tag: ClosureTag
    private var note: String? { tag.note?.isEmpty == false ? tag.note : nil }
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: tag.symbol).font(.title3)
            VStack(alignment: .leading, spacing: 2) {
                Text(tag.title).font(.subheadline.weight(.bold))
                Text(note.map { "\($0) · " } ?? "").font(.caption) + Text("il gateway non prova a prenotare").font(.caption)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(tag.tint)
        .padding(12)
        .background(tag.tint.opacity(0.14), in: RoundedRectangle(cornerRadius: WTStyle.corner, style: .continuous))
    }
}

/// Scheda di una lezione: immagine con l'orario, nome, stato, istruttore · sala, durata e PRENOTA.
struct ClassCard: View {
    let event: ClassEvent
    let tracked: WatchItem?
    var selecting = false
    var selected = false
    var onBook: () -> Void = {}

    private var ended: Bool { event.end < Date() }
    private var minutes: Int { max(0, Int(event.end.timeIntervalSince(event.start) / 60)) }
    private var status: (String, Color) {
        if ended { return (String(localized: "Conclusa"), .secondary) }
        if let c = event.closure {
            if c.absence == nil { return (c.note.map { String(localized: "Centro chiuso · \($0)") } ?? String(localized: "Centro chiuso"), .purple) }
            return (c.note?.isEmpty == false ? "\(c.title) · \(c.note!)" : c.title, c.tint)
        }
        if event.isParticipant == true { return (String(localized: "Prenotata"), .green) }
        if event.isInWaitingList == true { return (String(localized: "In lista d'attesa"), .orange) }
        if event.bookingInfo?.bookingAvailable == false { return (String(localized: "Prenotazione non disponibile"), .secondary) }
        if let o = event.opensOn, o > Date() { return (String(localized: "Apre \(o.itShortDay) alle \(o.itTime)"), .blue) }
        if event.isFull { return ((event.bookingInfo?.bookingHasWaitingList ?? false) ? String(localized: "Piena · lista d'attesa") : String(localized: "Piena"), .red) }
        return (event.placesText, .green)
    }
    private var infoLine: String { [event.assignedTo?.capitalized, event.room].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ") }
    private var bookable: Bool { !ended && event.closure == nil && event.isParticipant != true && tracked == nil }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ClassImage(url: event.pictureUrl, start: event.start, dimmed: ended || event.closure != nil)
            VStack(alignment: .leading, spacing: 4) {
                Text(event.name.uppercased()).font(.subheadline.weight(.heavy)).lineLimit(2)
                Text(status.0).font(.caption.weight(.semibold)).foregroundStyle(status.1).lineLimit(2)
                if !infoLine.isEmpty { Text(infoLine).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                HStack(spacing: 6) {
                    if minutes > 0 { InfoChip(text: "\(minutes) min") }
                    Spacer(minLength: 4)
                    action
                }
                .padding(.top, 2)
            }
        }
        .wtCard(padding: 10)
        .overlay {
            if selected { RoundedRectangle(cornerRadius: WTStyle.corner, style: .continuous).strokeBorder(.tint, lineWidth: 2) }
        }
        .opacity(ended ? 0.6 : 1)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    @ViewBuilder private var action: some View {
        if let t = tracked {
            StateChip(state: t.state, absence: t.absence)
        } else if selecting {
            if bookable {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle").font(.title2).foregroundStyle(.tint)
                    .accessibilityLabel(selected ? Text("Selezionata") : Text("Non selezionata"))
            }
        } else if bookable {
            Button("Prenota", action: onBook).buttonStyle(CapsuleButtonStyle())
        } else if event.isParticipant == true {
            Image(systemName: "checkmark.seal.fill").foregroundStyle(.green)
        }
    }
}

/// Filtri e giorni «a scomparsa» di Lezioni, come nell'app del centro (Simone, 14/12/2026, con lo screenshot: «Questa
/// parte appare solo se tiro giu lo schermo. i filtri allora appaiono»). In cima all'elenco stanno al loro posto e
/// scorrono con le lezioni; scorrendo verso il basso spariscono sotto la barra colorata e tirando giù riscendono seguendo
/// il dito, ovunque ci si trovi nell'elenco. A dito fermo, se sono rimasti a metà, finiscono di aprirsi o di chiudersi.
/// Il rimbalzo in fondo all'elenco non li fa ricomparire; tirando giù in cima per aggiornare scendono con le lezioni.
/// Da iOS 18 (serve onScrollGeometryChange): su iOS 17 restano fissi in alto come prima.
///
/// La posizione sta in `QuickReturnState`, che legge solo `QuickReturnBar`: nella build 36 era uno stato di Lezioni e
/// ogni punto di scorrimento con la barra in movimento ridisegnava tutta la pagina (filtri, giorni, conteggi, elenco),
/// e l'app andava a scatti mentre i filtri comparivano (Simone, 14/12/2026: «l'applicazione va a scatti quando apre il
/// filtro»).
@Observable private final class QuickReturnState {
    /// Quanto è salita la barra: 0 = visibile, -altezza = nascosta.
    var y: CGFloat = 0
    /// Ultima posizione dell'elenco: serve solo ai calcoli, non va osservata.
    @ObservationIgnored private var last: CGFloat = 0

    func update(_ o: CGFloat, height: CGFloat) {
        let d = o - last
        last = o
        // Sale e scende quanto il dito, ma mai oltre il suo posto nell'elenco: in cima segue le lezioni.
        let new = max(min(0, max(-height, y - d)), -o)
        if new != y { y = new }
    }

    func settle(height: CGFloat) {
        guard height > 0, last >= height, y < 0, y > -height else { return }
        withAnimation(.easeOut(duration: 0.2)) { y = y > -height / 2 ? 0 : -height }
    }
}

private struct QuickReturn: ViewModifier {
    let state: QuickReturnState
    let height: CGFloat

    private struct Pos: Equatable { var y: CGFloat; var maxY: CGFloat }

    func body(content: Content) -> some View {
        if #available(iOS 18, *) {
            content
                .onScrollGeometryChange(for: Pos.self) { g in
                    Pos(y: (g.contentOffset.y + g.contentInsets.top).rounded(),
                        maxY: (g.contentSize.height + g.contentInsets.top + g.contentInsets.bottom - g.containerSize.height).rounded())
                } action: { _, p in state.update(min(p.y, max(0, p.maxY)), height: height) }
                .onScrollPhaseChange { _, phase in
                    if phase == .idle { state.settle(height: height) }
                }
        } else {
            content
        }
    }
}

/// La barra che sale e scende: è l'unica vista che legge `state.y`, quindi è l'unica che si ridisegna scorrendo.
private struct QuickReturnBar<Content: View>: View {
    let state: QuickReturnState
    @Binding var height: CGFloat
    let content: Content

    init(state: QuickReturnState, height: Binding<CGFloat>, @ViewBuilder content: () -> Content) {
        self.state = state
        _height = height
        self.content = content()
    }

    var body: some View {
        content
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .background(Color(.systemGroupedBackground))
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
            .offset(y: state.y)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .clipped()
    }
}
