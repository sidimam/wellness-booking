import SwiftUI

// Filtri e striscia dei giorni di Lezioni, come nell'app del centro (Simone, 12/12/2026: «deve poter selezionare i giorni
// come da app ufficiale (che ha anche i filtri ed il resto)» e poi «integra anche un miglioramento dei filtri con le
// schermate allegate»): pulsante dei filtri con il numero di quelli attivi, poi «Orario di inizio» (cursore Da/A),
// «Trainer» (griglia di foto) e «Stanza» (elenco con le caselle), ognuno in un foglio con Cancella e Applica. Sotto, i
// giorni della settimana da toccare: si vede un giorno alla volta.

/// Filtri scelti in Lezioni.
struct ClassFilters: Equatable {
    static let dayStart = 0
    static let dayEnd = 23 * 60 + 50          // 23:50, come nell'app ufficiale
    static let step = 10                      // il cursore va a passi di 10 minuti

    var fromMinutes = ClassFilters.dayStart
    var toMinutes = ClassFilters.dayEnd
    var trainers: Set<String> = []            // chiavi di trainerKey
    var rooms: Set<String> = []
    var onlyBookable = false

    var timeActive: Bool { fromMinutes > Self.dayStart || toMinutes < Self.dayEnd }
    var activeCount: Int { [timeActive, !trainers.isEmpty, !rooms.isEmpty, onlyBookable].filter { $0 }.count }
    var isActive: Bool { activeCount > 0 }

    func matches(_ e: ClassEvent) -> Bool {
        if onlyBookable && (e.bookingInfo?.bookingAvailable == false || e.closure != nil) { return false }
        if timeActive {
            let m = Self.minutes(e.start)
            if m < fromMinutes || m > toMinutes { return false }
        }
        if !trainers.isEmpty && !trainers.contains(Self.trainerKey(e)) { return false }
        if !rooms.isEmpty && !rooms.contains(Self.roomName(e)) { return false }
        return true
    }

    /// Il trainer si riconosce dall'id dell'elenco del centro (gateway ≥ 0.2.25), altrimenti dal nome senza maiuscole
    /// (mywellness lo scrive a volte tutto maiuscolo).
    static func trainerKey(_ e: ClassEvent) -> String {
        if let s = e.staffId, !s.isEmpty { return "id:" + s }
        return "nome:" + key(e.assignedTo)
    }
    static func key(_ s: String?) -> String { (s ?? "").trimmingCharacters(in: .whitespaces).lowercased() }
    static func roomName(_ e: ClassEvent) -> String { (e.room ?? "").trimmingCharacters(in: .whitespaces) }
    static func minutes(_ d: Date) -> Int {
        let c = DateParsing.calendar.dateComponents([.hour, .minute], from: d)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }
    static func hhmm(_ m: Int) -> String { String(format: "%02d:%02d", m / 60, m % 60) }
}

/// Un trainer del filtro: nome come nell'app ufficiale (il nome di battesimo) e foto, se il centro la pubblica.
struct TrainerOption: Identifiable, Hashable {
    let id: String          // chiave di ClassFilters.trainerKey
    let name: String
    let pictureUrl: String?
}

/// Quale foglio dei filtri è aperto.
enum FilterSheet: String, Identifiable {
    case all, time, trainer, room
    var id: String { rawValue }
}

/// Riga dei filtri: pulsante con tutti i filtri e le tre capsule.
struct ClassFilterBar: View {
    @Binding var filters: ClassFilters
    let trainers: [TrainerOption]
    let rooms: [String]
    var onOpen: (FilterSheet) -> Void

    private var timeTitle: String {
        filters.timeActive ? "\(ClassFilters.hhmm(filters.fromMinutes))–\(ClassFilters.hhmm(filters.toMinutes))" : String(localized: "Orario di inizio")
    }
    private var trainerTitle: String {
        let n = filters.trainers.count
        if n == 1, let t = trainers.first(where: { filters.trainers.contains($0.id) }) { return t.name }
        return n == 0 ? String(localized: "Trainer") : String(localized: "\(n) Trainer")
    }
    private var roomTitle: String {
        switch filters.rooms.count {
        case 0: return String(localized: "Stanza")
        case 1: return String(localized: "1 Stanza")
        default: return String(localized: "\(filters.rooms.count) Stanze")
        }
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Button { onOpen(.all) } label: {
                    Image(systemName: "slider.horizontal.3").font(.body.weight(.semibold))
                        .frame(width: 40, height: 36)
                        .background(filters.isActive ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.secondary.opacity(0.16)), in: Capsule())
                        .foregroundStyle(filters.isActive ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                        .overlay(alignment: .topTrailing) {
                            if filters.activeCount > 0 {
                                Text("\(filters.activeCount)").font(.caption2.weight(.bold)).foregroundStyle(.white)
                                    .frame(minWidth: 16, minHeight: 16).background(.red, in: Circle()).offset(x: 4, y: -4)
                            }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Filtri"))
                .accessibilityValue(filters.activeCount > 0 ? Text("\(filters.activeCount) attivi") : Text(""))

                Button { onOpen(.time) } label: { FilterChip(title: timeTitle, active: filters.timeActive) }
                    .buttonStyle(.plain)
                Button { onOpen(.trainer) } label: { FilterChip(title: trainerTitle, active: !filters.trainers.isEmpty) }
                    .buttonStyle(.plain).disabled(trainers.isEmpty)
                Button { onOpen(.room) } label: { FilterChip(title: roomTitle, active: !filters.rooms.isEmpty) }
                    .buttonStyle(.plain).disabled(rooms.isEmpty)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 2)
        }
    }
}

/// Capsula di un filtro, piena del colore dell'app quando il filtro è attivo.
struct FilterChip: View {
    let title: String
    let active: Bool
    var body: some View {
        HStack(spacing: 6) {
            Text(title).lineLimit(1)
            Image(systemName: "chevron.down").font(.caption.weight(.bold))
        }
        .font(.subheadline.weight(.semibold))
        .padding(.horizontal, 14).frame(height: 36)
        .foregroundStyle(active ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
        .background(active ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.secondary.opacity(0.16)), in: Capsule())
    }
}

// MARK: - Fogli dei singoli filtri (come nell'app ufficiale: titolo, X, contenuto, CANCELLA e APPLICA)

/// Cornice comune dei fogli: si lavora su una copia e i filtri cambiano solo con Applica; Cancella svuota la scelta.
struct FilterSheetFrame<Content: View>: View {
    let title: LocalizedStringKey
    let canClear: Bool
    let onClear: () -> Void
    let onApply: () -> Void
    @ViewBuilder let content: () -> Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text(title).font(.headline.weight(.heavy)).textCase(.uppercase)
                HStack {
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.body.weight(.semibold)).foregroundStyle(.primary).frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(Text("Chiudi"))
                }
            }
            .padding(.horizontal, 8).padding(.top, 10)
            content().frame(maxHeight: .infinity, alignment: .top)
            HStack(spacing: 12) {
                Button("Cancella", action: onClear).buttonStyle(FilterActionStyle(filled: false)).disabled(!canClear)
                Button("Applica") { onApply(); dismiss() }.buttonStyle(FilterActionStyle(filled: true))
            }
            .padding(.horizontal, 20).padding(.vertical, 14)
        }
    }
}

/// CANCELLA (bordo) e APPLICA (pieno) a tutta larghezza.
struct FilterActionStyle: ButtonStyle {
    let filled: Bool
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.heavy)).textCase(.uppercase)
            .frame(maxWidth: .infinity, minHeight: 48)
            .foregroundStyle(filled ? AnyShapeStyle(.white) : AnyShapeStyle(.tint))
            .background(filled ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.clear), in: Capsule())
            .overlay { if !filled { Capsule().strokeBorder(.tint, lineWidth: 1.5) } }
            .opacity(configuration.isPressed ? 0.7 : (enabled ? 1 : 0.4))
    }
}

/// «Orario di inizio»: Da e A con un cursore a due maniglie, dalle 00:00 alle 23:50.
struct TimeFilterSheet: View {
    @Binding var filters: ClassFilters
    @State private var from = ClassFilters.dayStart
    @State private var to = ClassFilters.dayEnd

    var body: some View {
        FilterSheetFrame(title: "Orario di inizio", canClear: from > ClassFilters.dayStart || to < ClassFilters.dayEnd,
                         onClear: { from = ClassFilters.dayStart; to = ClassFilters.dayEnd },
                         onApply: { filters.fromMinutes = from; filters.toMinutes = to }) {
            TimeRangeEditor(from: $from, to: $to).padding(.horizontal, 24).padding(.top, 18)
        }
        .onAppear { from = filters.fromMinutes; to = filters.toMinutes }
        .presentationDetents([.height(290)])
    }
}

/// Etichette Da/A e cursore (usato nel foglio e nella pagina con tutti i filtri).
struct TimeRangeEditor: View {
    @Binding var from: Int
    @Binding var to: Int
    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Text("Da \(ClassFilters.hhmm(from))")
                Spacer()
                Text("A \(ClassFilters.hhmm(to))")
            }
            .font(.title3.weight(.semibold)).monospacedDigit()
            TimeRangeSlider(from: $from, to: $to)
        }
    }
}

/// Cursore con due maniglie a passi di 10 minuti; con VoiceOver ogni maniglia si regola di mezz'ora.
struct TimeRangeSlider: View {
    @Binding var from: Int
    @Binding var to: Int
    private let lo = ClassFilters.dayStart, hi = ClassFilters.dayEnd, step = ClassFilters.step
    private let knob: CGFloat = 28

    var body: some View {
        GeometryReader { g in
            let w = max(1, g.size.width - knob)
            let x1 = CGFloat(from - lo) / CGFloat(hi - lo) * w
            let x2 = CGFloat(to - lo) / CGFloat(hi - lo) * w
            ZStack(alignment: .leading) {
                Capsule().fill(Color.secondary.opacity(0.25)).frame(height: 4).padding(.horizontal, knob / 2)
                Capsule().fill(.tint).frame(width: max(0, x2 - x1), height: 4).offset(x: x1 + knob / 2)
                handle.offset(x: x1)
                    .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("range")).onChanged { v in
                        from = min(value(v.location.x, w), to - step)
                    })
                    .accessibilityElement()
                    .accessibilityLabel(Text("Da"))
                    .accessibilityValue(Text(ClassFilters.hhmm(from)))
                    .accessibilityAdjustableAction { d in
                        from = d == .increment ? min(from + 30, to - step) : max(lo, from - 30)
                    }
                handle.offset(x: x2)
                    .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("range")).onChanged { v in
                        to = max(value(v.location.x, w), from + step)
                    })
                    .accessibilityElement()
                    .accessibilityLabel(Text("A"))
                    .accessibilityValue(Text(ClassFilters.hhmm(to)))
                    .accessibilityAdjustableAction { d in
                        to = d == .increment ? min(hi, to + 30) : max(to - 30, from + step)
                    }
            }
            .frame(height: g.size.height)
            .coordinateSpace(name: "range")
        }
        .frame(height: 44)
    }

    private var handle: some View {
        Circle().fill(.white).frame(width: knob, height: knob)
            .shadow(color: .black.opacity(0.25), radius: 3, y: 1)
            .overlay(Circle().strokeBorder(.tint, lineWidth: 2))
            .frame(width: knob, height: 44).contentShape(Rectangle())
    }

    private func value(_ x: CGFloat, _ w: CGFloat) -> Int {
        let r = min(1, max(0, (x - knob / 2) / w))
        let raw = Double(lo) + Double(r) * Double(hi - lo)
        return min(hi, max(lo, Int((raw / Double(step)).rounded()) * step))
    }
}

/// «Trainer»: griglia di foto e nomi, se ne scelgono quanti si vuole.
struct TrainerFilterSheet: View {
    @Binding var filters: ClassFilters
    let trainers: [TrainerOption]
    @State private var picked: Set<String> = []

    var body: some View {
        FilterSheetFrame(title: "Trainer", canClear: !picked.isEmpty, onClear: { picked = [] }, onApply: { filters.trainers = picked }) {
            ScrollView { TrainerGrid(trainers: trainers, selection: $picked).padding(.horizontal, 16).padding(.vertical, 12) }
        }
        .onAppear { picked = filters.trainers }
        .presentationDetents([.large])
    }
}

struct TrainerGrid: View {
    let trainers: [TrainerOption]
    @Binding var selection: Set<String>
    @EnvironmentObject var engine: BookingEngine

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 20) {
            ForEach(trainers) { t in
                let on = selection.contains(t.id)
                Button {
                    if on { selection.remove(t.id) } else { selection.insert(t.id) }
                    Haptics.tap(enabled: engine.settings.hapticsEnabled)
                } label: {
                    VStack(spacing: 8) {
                        TrainerPhoto(option: t, selected: on)
                        Text(t.name).font(.subheadline.weight(on ? .bold : .regular)).foregroundStyle(.primary).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(t.name))
                .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
            }
        }
    }
}

/// Foto tonda del trainer (o l'iniziale sul colore dell'app), con l'anello e la spunta quando è scelto.
struct TrainerPhoto: View {
    let option: TrainerOption
    let selected: Bool
    private let size: CGFloat = 84

    var body: some View {
        ZStack {
            if let s = option.pictureUrl, let url = URL(string: s) {
                AsyncImage(url: url) { phase in
                    if let img = phase.image { img.resizable().scaledToFill() } else { initials }
                }
            } else { initials }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay { Circle().strokeBorder(selected ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.secondary.opacity(0.2)), lineWidth: selected ? 3 : 1) }
        .overlay(alignment: .bottomTrailing) {
            if selected {
                Image(systemName: "checkmark.circle.fill").font(.title2).symbolRenderingMode(.palette)
                    .foregroundStyle(.white, .tint).background(Circle().fill(.white).padding(2))
            }
        }
    }

    private var initials: some View {
        ZStack {
            Circle().fill(.tint.opacity(0.18))
            Text(String(option.name.prefix(1)).uppercased()).font(.title.weight(.bold)).foregroundStyle(.tint)
        }
    }
}

/// «Stanza»: elenco delle sale con le caselle.
struct RoomFilterSheet: View {
    @Binding var filters: ClassFilters
    let rooms: [String]
    @State private var picked: Set<String> = []

    var body: some View {
        FilterSheetFrame(title: "Stanza", canClear: !picked.isEmpty, onClear: { picked = [] }, onApply: { filters.rooms = picked }) {
            ScrollView { RoomChecklist(rooms: rooms, selection: $picked).padding(.vertical, 8) }
        }
        .onAppear { picked = filters.rooms }
        .presentationDetents([.medium, .large])
    }
}

struct RoomChecklist: View {
    let rooms: [String]
    @Binding var selection: Set<String>

    var body: some View {
        LazyVStack(spacing: 0) {
            ForEach(rooms, id: \.self) { r in
                let on = selection.contains(r)
                Button {
                    if on { selection.remove(r) } else { selection.insert(r) }
                } label: {
                    HStack(spacing: 14) {
                        Image(systemName: on ? "checkmark.square.fill" : "square").font(.title2)
                            .foregroundStyle(on ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                        Text(r).foregroundStyle(.primary)
                        Spacer()
                    }
                    .padding(.horizontal, 20).padding(.vertical, 12)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
                Divider().padding(.leading, 58)
            }
        }
    }
}

// MARK: - Striscia dei giorni

/// Giorni da toccare: sigla del giorno, numero, e un punto se quel giorno hai lezioni seguite (viola se il centro è chiuso).
/// Il giorno scelto è pieno del colore dell'app, come nell'app ufficiale; oggi, se non è scelto, ha lo sfondo grigio.
/// I giorni senza lezioni con i filtri scelti restano grigi.
struct DayStrip: View {
    let days: [Date]
    @Binding var selected: Date
    let counts: [Date: Int]
    let trackedDays: Set<Date>
    /// Giorni in cui tutte le lezioni sono ferme, col colore del motivo (centro chiuso, vacanza, abbonamento sospeso).
    let closedDays: [Date: Color]

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 2) {
                    ForEach(days, id: \.self) { d in
                        Button { selected = d } label: { cell(d) }
                            .buttonStyle(.plain)
                            .id(d)
                    }
                }
                .padding(.horizontal, 10)
            }
            .onAppear { proxy.scrollTo(selected, anchor: .center) }
            .onChange(of: selected) { _, d in withAnimation { proxy.scrollTo(d, anchor: .center) } }
        }
    }

    private func cell(_ d: Date) -> some View {
        let cal = DateParsing.calendar
        let isSel = cal.isDate(d, inSameDayAs: selected)
        let isToday = cal.isDateInToday(d)
        let n = counts[d] ?? 0
        let weekend = cal.isDateInWeekend(d)
        let dot: AnyShapeStyle = closedDays[d].map { AnyShapeStyle(isSel ? Color.white : $0) }
            ?? (trackedDays.contains(d) ? (isSel ? AnyShapeStyle(Color.white) : AnyShapeStyle(.tint)) : AnyShapeStyle(Color.clear))

        return VStack(spacing: 3) {
            Text(d.weekdayShort).font(.caption2.weight(.semibold))
                .foregroundStyle(isSel ? AnyShapeStyle(.white) : weekend ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
            Text(d.dayNumber).font(.title3.weight(.bold)).monospacedDigit()
                .foregroundStyle(isSel ? AnyShapeStyle(.white) : n == 0 ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.primary))
            Circle().frame(width: 5, height: 5).foregroundStyle(dot)
        }
        .frame(width: 52, height: 64)
        .background(isSel ? AnyShapeStyle(.tint) : isToday ? AnyShapeStyle(Color.secondary.opacity(0.16)) : AnyShapeStyle(Color.clear),
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(d.itLongDay))
        .accessibilityValue(Text("Lezioni: \(n)"))
        .accessibilityAddTraits(isSel ? [.isButton, .isSelected] : .isButton)
    }
}

// MARK: - Tutti i filtri

/// Tutti i filtri in un foglio (pulsante a sinistra della riga): «Solo prenotabili online», l'orario e i rimandi a
/// trainer e stanze. Qui i cambi valgono subito.
struct ClassFiltersSheet: View {
    @Binding var filters: ClassFilters
    let trainers: [TrainerOption]
    let rooms: [String]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Solo prenotabili online", isOn: $filters.onlyBookable)
                }
                Section("Orario di inizio") {
                    TimeRangeEditor(from: $filters.fromMinutes, to: $filters.toMinutes).padding(.vertical, 6)
                }
                Section {
                    NavigationLink {
                        ScrollView { TrainerGrid(trainers: trainers, selection: $filters.trainers).padding(16) }
                            .navigationTitle("Trainer").navigationBarTitleDisplayMode(.inline)
                    } label: {
                        LabeledContent("Trainer") { Text(filters.trainers.isEmpty ? String(localized: "Tutti") : "\(filters.trainers.count)") }
                    }
                    .disabled(trainers.isEmpty)
                    NavigationLink {
                        ScrollView { RoomChecklist(rooms: rooms, selection: $filters.rooms) }
                            .navigationTitle("Stanza").navigationBarTitleDisplayMode(.inline)
                    } label: {
                        LabeledContent("Stanza") { Text(filters.rooms.isEmpty ? String(localized: "Tutte") : "\(filters.rooms.count)") }
                    }
                    .disabled(rooms.isEmpty)
                }
            }
            .navigationTitle("Filtri")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Azzera filtri") { filters = ClassFilters() }.disabled(!filters.isActive)
                }
                ToolbarItem(placement: .topBarTrailing) { Button("Fine") { dismiss() }.bold() }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
