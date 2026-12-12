import SwiftUI

// Filtri e striscia dei giorni di Lezioni, come nell'app del centro (Simone, 12/12/2026: «deve poter selezionare i giorni
// come da app ufficiale (che ha anche i filtri ed il resto)»): pulsante dei filtri, menu Orario di inizio, Trainer e
// Stanza, poi i giorni della settimana da toccare. Si vede un giorno alla volta.

/// Fascia dell'orario di inizio.
enum StartSlot: String, CaseIterable, Identifiable {
    case morning, afternoon, evening
    var id: String { rawValue }

    var title: String {
        switch self {
        case .morning: return String(localized: "Mattina")
        case .afternoon: return String(localized: "Pomeriggio")
        case .evening: return String(localized: "Sera")
        }
    }
    /// Voce del menu, con l'intervallo.
    var menuTitle: String {
        switch self {
        case .morning: return String(localized: "Mattina (prima delle 12)")
        case .afternoon: return String(localized: "Pomeriggio (dalle 12 alle 18)")
        case .evening: return String(localized: "Sera (dalle 18)")
        }
    }
    func contains(_ d: Date) -> Bool {
        let h = DateParsing.calendar.component(.hour, from: d)
        switch self {
        case .morning: return h < 12
        case .afternoon: return h >= 12 && h < 18
        case .evening: return h >= 18
        }
    }
}

/// Filtri scelti in Lezioni. Il trainer si confronta senza maiuscole (mywellness lo scrive a volte tutto maiuscolo).
struct ClassFilters: Equatable {
    var slot: StartSlot?
    var trainer: String?
    var room: String?
    var onlyBookable = false

    var activeCount: Int { [slot != nil, trainer != nil, room != nil, onlyBookable].filter { $0 }.count }
    var isActive: Bool { activeCount > 0 }

    func matches(_ e: ClassEvent) -> Bool {
        if onlyBookable && (e.bookingInfo?.bookingAvailable == false || e.closure != nil) { return false }
        if let s = slot, !s.contains(e.start) { return false }
        if let t = trainer, ClassFilters.key(e.assignedTo) != t { return false }
        if let r = room, (e.room ?? "") != r { return false }
        return true
    }
    static func key(_ s: String?) -> String { (s ?? "").trimmingCharacters(in: .whitespaces).lowercased() }
}

/// Riga dei filtri: pulsante con tutti i filtri e i tre menu.
struct ClassFilterBar: View {
    @Binding var filters: ClassFilters
    /// (chiave, nome da mostrare)
    let trainers: [(String, String)]
    let rooms: [String]
    var onShowAll: () -> Void

    private var trainerTitle: String {
        filters.trainer.flatMap { t in trainers.first { $0.0 == t }?.1 } ?? String(localized: "Trainer")
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Button(action: onShowAll) {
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

                Menu {
                    Picker("Orario di inizio", selection: $filters.slot) {
                        Text("Tutti gli orari").tag(StartSlot?.none)
                        ForEach(StartSlot.allCases) { s in Text(s.menuTitle).tag(StartSlot?.some(s)) }
                    }
                } label: {
                    FilterChip(title: filters.slot?.title ?? String(localized: "Orario di inizio"), active: filters.slot != nil)
                }

                Menu {
                    Picker("Trainer", selection: $filters.trainer) {
                        Text("Tutti i trainer").tag(String?.none)
                        ForEach(trainers, id: \.0) { t in Text(t.1).tag(String?.some(t.0)) }
                    }
                } label: {
                    FilterChip(title: trainerTitle, active: filters.trainer != nil)
                }
                .disabled(trainers.isEmpty)

                Menu {
                    Picker("Stanza", selection: $filters.room) {
                        Text("Tutte le stanze").tag(String?.none)
                        ForEach(rooms, id: \.self) { r in Text(r).tag(String?.some(r)) }
                    }
                } label: {
                    FilterChip(title: filters.room ?? String(localized: "Stanza"), active: filters.room != nil)
                }
                .disabled(rooms.isEmpty)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 2)
        }
    }
}

/// Capsula di un menu dei filtri, piena del colore dell'app quando il filtro è attivo.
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

/// Giorni da toccare: sigla del giorno, numero, e un punto se quel giorno hai lezioni seguite (viola se il centro è chiuso).
/// I giorni senza lezioni con i filtri scelti restano grigi.
struct DayStrip: View {
    let days: [Date]
    @Binding var selected: Date
    let counts: [Date: Int]
    let trackedDays: Set<Date>
    let closedDays: Set<Date>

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
        let isSel = DateParsing.calendar.isDate(d, inSameDayAs: selected)
        let n = counts[d] ?? 0
        let weekend = DateParsing.calendar.isDateInWeekend(d)
        return VStack(spacing: 3) {
            Text(d.weekdayShort).font(.caption2.weight(.semibold))
                .foregroundStyle(weekend ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
            Text(d.dayNumber).font(.title3.weight(.bold)).monospacedDigit()
                .foregroundStyle(n == 0 && !isSel ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.primary))
            Circle().frame(width: 5, height: 5)
                .foregroundStyle(closedDays.contains(d) ? AnyShapeStyle(Color.purple) : trackedDays.contains(d) ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.clear))
        }
        .frame(width: 52, height: 64)
        .background(isSel ? Color.secondary.opacity(0.2) : .clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(d.itLongDay))
        .accessibilityValue(Text("Lezioni: \(n)"))
        .accessibilityAddTraits(isSel ? [.isButton, .isSelected] : .isButton)
    }
}

/// Tutti i filtri in un foglio (pulsante a sinistra della riga dei filtri), con «Solo prenotabili online».
struct ClassFiltersSheet: View {
    @Binding var filters: ClassFilters
    let trainers: [(String, String)]
    let rooms: [String]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Solo prenotabili online", isOn: $filters.onlyBookable)
                }
                Section("Orario di inizio") {
                    Picker("Orario di inizio", selection: $filters.slot) {
                        Text("Tutti gli orari").tag(StartSlot?.none)
                        ForEach(StartSlot.allCases) { s in Text(s.menuTitle).tag(StartSlot?.some(s)) }
                    }
                    .pickerStyle(.inline).labelsHidden()
                }
                Section {
                    Picker("Trainer", selection: $filters.trainer) {
                        Text("Tutti i trainer").tag(String?.none)
                        ForEach(trainers, id: \.0) { t in Text(t.1).tag(String?.some(t.0)) }
                    }
                    Picker("Stanza", selection: $filters.room) {
                        Text("Tutte le stanze").tag(String?.none)
                        ForEach(rooms, id: \.self) { r in Text(r).tag(String?.some(r)) }
                    }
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
