import SwiftUI

/// Vacanze e abbonamenti sospesi (gateway ≥ 0.2.26): periodi in cui il gateway non prenota le lezioni dei profili.
/// Le lezioni seguite in quei giorni restano ferme e ripartono da sole quando il periodo finisce o viene tolto;
/// quelle già prenotate restano, e da qui si possono disdire.
struct AbsencesView: View {
    @EnvironmentObject var engine: BookingEngine
    @State private var showAdd = false
    @State private var editing: GWAbsence?
    @State private var confirmDelete: GWAbsence?
    @State private var confirmUnbook: GWAbsence.Booked?
    @State private var unbookError: String?

    private var manyProfiles: Bool { engine.absenceProfiles.count > 1 }

    var body: some View {
        List {
            Text("Quando sei in vacanza o hai sospeso l'abbonamento il gateway non prenota le tue lezioni: restano ferme e ripartono da sole quando il periodo finisce o lo togli.")
                .font(.footnote).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading).wtCard().wtRow()
            if !engine.isServerMode {
                ContentUnavailableView("Vacanze e sospensioni", systemImage: "airplane",
                                       description: Text("Collega il gateway di casa (Altro → Server) per inserire vacanze e sospensioni dell'abbonamento.")).wtRow()
            } else if engine.absencesAvailable == false {
                ContentUnavailableView("Vacanze e sospensioni", systemImage: "airplane", description: Text("Serve il gateway 0.2.26 o successivo.")).wtRow()
            } else {
                Section {
                    if engine.absences.isEmpty && engine.absencesAvailable == true {
                        Text("Nessun periodo in programma.").foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading).wtCard().wtRow()
                    }
                    ForEach(engine.absences) { a in row(a) }
                } header: {
                    Text("In programma").font(.title3.weight(.bold)).foregroundStyle(.primary).textCase(nil)
                }
                Text("Tocca un periodo per modificarlo, scorri a sinistra per toglierlo. Con + ne aggiungi un altro.")
                    .font(.footnote).foregroundStyle(.secondary).padding(.vertical, 8).wtRow()
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color(.systemGroupedBackground))   // le schede bianche staccano dallo sfondo, come in Centro
        .navigationTitle("Vacanze e sospensioni")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if engine.isServerMode && engine.absencesAvailable != false {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showAdd = true } label: { Image(systemName: "plus") }.accessibilityLabel(Text("Aggiungi periodo"))
                }
            }
        }
        .refreshable { await engine.loadAbsences() }
        .task { await engine.loadAbsences() }
        .sheet(isPresented: $showAdd) { AbsenceEditView(absence: nil).environmentObject(engine) }
        .sheet(item: $editing) { a in AbsenceEditView(absence: a).environmentObject(engine) }
        .alert("Togliere il periodo?", isPresented: .init(get: { confirmDelete != nil }, set: { if !$0 { confirmDelete = nil } })) {
            Button("Togli", role: .destructive) { if let a = confirmDelete { Task { await engine.deleteAbsence(a) } } }
            Button("Annulla", role: .cancel) {}
        } message: { Text("Le lezioni ferme tornano in prenotazione.") }
        .alert("Disdire la prenotazione?", isPresented: .init(get: { confirmUnbook != nil }, set: { if !$0 { confirmUnbook = nil } })) {
            Button("Disdici", role: .destructive) {
                if let b = confirmUnbook { Task { unbookError = await engine.unbookAbsence(b) } }
            }
            Button("Annulla", role: .cancel) {}
        } message: { Text(confirmUnbook.map { "\($0.name) · \($0.start.itDateTime)" } ?? "") }
        .alert("Disdetta non riuscita", isPresented: .init(get: { unbookError != nil }, set: { if !$0 { unbookError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(unbookError ?? "") }
    }

    @ViewBuilder private func row(_ a: GWAbsence) -> some View {
        HStack(alignment: .top, spacing: 12) {
            if let d = a.fromDate { DateTile(date: d, tint: a.absence.tint) }
            VStack(alignment: .leading, spacing: 4) {
                Text(a.note?.isEmpty == false ? "\(a.absence.title) · \(a.note!)" : a.absence.title).font(.subheadline.weight(.bold))
                Text(when(a)).font(.caption).foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    InfoChip(text: a.absence.title, systemImage: a.absence.symbol)
                    if let n = a.affected, n > 0 {
                        InfoChip(text: n == 1 ? String(localized: "1 lezione ferma") : String(localized: "\(n) lezioni ferme"), systemImage: "pause.circle")
                    }
                }
                if manyProfiles || (a.profiles?.count ?? 0) > 1, let ps = a.profiles {
                    // HStack e non Label: dentro una riga di List il Label riserva una colonna larga all'icona
                    HStack(spacing: 4) { Image(systemName: "person.2"); Text(ps.map(\.label).joined(separator: ", ")) }
                        .font(.caption).foregroundStyle(.secondary)
                }
                if let booked = a.booked, !booked.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Già prenotate in questo periodo: il gateway non le disdice da solo.").font(.caption.weight(.semibold))
                        ForEach(booked) { b in
                            HStack(spacing: 8) {
                                Text((manyProfiles ? "\(b.profileLabel) · " : "") + "\(b.name) · \(b.start.itShortDay) \(b.start.itTime)")
                                    .font(.caption).lineLimit(2)
                                Spacer(minLength: 4)
                                Button("Disdici") { confirmUnbook = b }
                                    .buttonStyle(.borderless).font(.caption.weight(.bold)).foregroundStyle(.red)
                            }
                        }
                    }
                    .foregroundStyle(.orange)
                    .padding(10)
                    .background(Color.orange.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }
            Spacer(minLength: 0)
        }
        .wtCard(padding: 10)
        .contentShape(Rectangle())
        .onTapGesture { editing = a }
        .wtRow()
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) { confirmDelete = a } label: { Label("Togli", systemImage: "trash") }
            Button { editing = a } label: { Label("Modifica", systemImage: "pencil") }.tint(.blue)
        }
        .accessibilityElement(children: .contain)
    }

    private func when(_ a: GWAbsence) -> String {
        var s = a.fromDate?.itLongDay ?? a.from
        if let t = a.toDate, t != a.fromDate { s += " → " + t.itLongDay }
        return s + " · " + (a.days == 1 ? String(localized: "1 giorno") : String(localized: "\(a.days) giorni"))
    }
}

/// Nuovo periodo di vacanza o di abbonamento sospeso, o modifica di uno esistente.
struct AbsenceEditView: View {
    @EnvironmentObject var engine: BookingEngine
    @Environment(\.dismiss) private var dismiss
    let absence: GWAbsence?
    @State private var kind: AbsenceKind
    @State private var from: Date
    @State private var multiDay: Bool
    @State private var to: Date
    @State private var note: String
    @State private var selected: Set<String>
    @State private var error: String?
    @State private var saving = false
    @State private var bookedWarning: Int?
    @State private var confirmDelete = false

    init(absence: GWAbsence?) {
        self.absence = absence
        let today = Calendar.current.startOfDay(for: Date())
        let f = absence?.fromDate ?? today
        let t = absence?.toDate
        _kind = State(initialValue: absence?.absence ?? .vacation)
        _from = State(initialValue: f)
        _multiDay = State(initialValue: absence == nil || t != nil)
        _to = State(initialValue: t ?? Calendar.current.date(byAdding: .day, value: 6, to: f) ?? f)
        _note = State(initialValue: absence?.note ?? "")
        _selected = State(initialValue: Set(absence?.profileIds ?? []))
    }

    private var today: Date { Calendar.current.startOfDay(for: Date()) }
    private var profiles: [GWAbsence.Profile] { engine.absenceProfiles }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Tipo", selection: $kind) {
                        ForEach(AbsenceKind.allCases) { k in Text(k.title).tag(k) }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }
                Section {
                    DatePicker("Dal", selection: $from, in: min(from, today)..., displayedComponents: .date)
                    Toggle("Più giorni", isOn: $multiDay)
                    if multiDay { DatePicker("Al", selection: $to, in: max(from, today)..., displayedComponents: .date) }
                } footer: {
                    if multiDay, let n = Calendar.current.dateComponents([.day], from: from, to: max(from, to)).day {
                        Text(n == 0 ? String(localized: "1 giorno") : String(localized: "\(n + 1) giorni"))
                    }
                }
                Section {
                    TextField("es. Vacanze di Natale", text: $note)
                } header: { Text("Nota") }
                if profiles.count > 1 {
                    Section {
                        ForEach(profiles) { p in
                            Toggle(p.label, isOn: .init(get: { selected.contains(p.id) },
                                                        set: { on in if on { selected.insert(p.id) } else { selected.remove(p.id) } }))
                        }
                    } header: { Text("Per chi") }
                }
                Section {
                    EmptyView()
                } footer: {
                    Text(kind == .suspension
                         ? "Con l'abbonamento sospeso il gateway non prenota le lezioni di questi giorni. Le lezioni già prenotate restano: disdicile se non ci vai."
                         : "In vacanza il gateway non prenota le lezioni di questi giorni. Le lezioni già prenotate restano: disdicile se non ci vai.")
                }
                if let e = error { Section { Label(e, systemImage: "exclamationmark.triangle").foregroundStyle(.red) } }
                if absence != nil {
                    Section { Button("Togli il periodo", role: .destructive) { confirmDelete = true } }
                }
            }
            .navigationTitle(absence == nil ? "Aggiungi periodo" : "Modifica periodo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annulla") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salva") { save() }.disabled(saving || (profiles.count > 1 && selected.isEmpty))
                }
            }
            .onAppear { if absence == nil && selected.isEmpty { selected = Set(profiles.map(\.id)) } }   // nuovo: per tutti i profili che vedi
            .alert("Lezioni già prenotate", isPresented: .init(get: { bookedWarning != nil }, set: { if !$0 { bookedWarning = nil; dismiss() } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(bookedWarning == 1
                     ? "In questo periodo c'è 1 lezione già prenotata: il gateway non la disdice da solo. La trovi sotto il periodo, con Disdici."
                     : "In questo periodo ci sono \(bookedWarning ?? 0) lezioni già prenotate: il gateway non le disdice da solo. Le trovi sotto il periodo, con Disdici.")
            }
            .alert("Togliere il periodo?", isPresented: $confirmDelete) {
                Button("Togli", role: .destructive) {
                    if let a = absence { Task { await engine.deleteAbsence(a); dismiss() } }
                }
                Button("Annulla", role: .cancel) {}
            } message: { Text("Le lezioni ferme tornano in prenotazione.") }
        }
    }

    private func save() {
        // con un solo profilo visibile la lista resta vuota: il gateway usa quello
        let ids = profiles.count > 1 ? Array(selected).sorted() : []
        saving = true
        Task {
            let r = await engine.saveAbsence(id: absence?.id, profileIds: ids,
                                             from: from, to: multiDay && to > from ? to : nil, kind: kind, note: note)
            saving = false
            switch r {
            case .success(let a):
                if let n = a.booked?.count, n > 0 { bookedWarning = n } else { dismiss() }
            case .failure(let e):
                error = e.localizedDescription
            }
        }
    }
}
