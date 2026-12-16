import SwiftUI

/// Scheda «Centro»: avvisi del club con le chiusure (festività nazionali comprese) lette dal gateway ≥ 0.2.16.
/// Nei giorni di chiusura il gateway non prova a prenotare. Gli amministratori aggiungono, tolgono e segnano aperte
/// le festività.
struct CenterView: View {
    @EnvironmentObject var engine: BookingEngine
    @State private var showAdd = false
    @State private var confirm: GWClosure?

    private var accent: Color { AppIconColor.tint(for: engine.settings.accent) }
    private var appColor: AppIconColor { AppIconColor.color(for: engine.settings.accent) }
    private var clubName: String { (engine.isServerMode ? engine.selectedProfile?.facilityName : nil) ?? engine.settings.facilityName }
    /// Chiusure inserite e festività dei prossimi 60 giorni (o con lezioni ferme); le altre festività in fondo.
    private var near: [GWClosure] {
        let horizon = Calendar.current.date(byAdding: .day, value: 60, to: Date()) ?? Date()
        return engine.closures.filter { !$0.isHoliday || ($0.fromDate ?? .distantFuture) <= horizon || ($0.affected ?? 0) > 0 }
    }
    private var later: [GWClosure] { engine.closures.filter { c in !near.contains(c) } }

    var body: some View {
        List {
            if !clubName.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(clubName.uppercased()).font(.title2.weight(.heavy))
                    Text("Nei giorni di chiusura il gateway non prova a prenotare: le lezioni seguite restano ferme come «Centro chiuso» e ripartono da sole se la chiusura viene tolta.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading).wtCard().wtRow()
            }
            if !engine.isServerMode {
                ContentUnavailableView("Chiusure del centro", systemImage: "door.left.hand.closed",
                                       description: Text("Collega il gateway di casa (Altro → Server) per vedere le chiusure del centro e le festività.")).wtRow()
            } else if !engine.closuresAvailable {
                ContentUnavailableView("Chiusure del centro", systemImage: "door.left.hand.closed",
                                       description: Text("Serve il gateway 0.2.16 o successivo.")).wtRow()
            } else {
                Section {
                    if near.isEmpty { Text("Nessuna chiusura in programma.").foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading).wtCard().wtRow() }
                    ForEach(near) { c in row(c) }
                } header: { title("Avvisi del centro") }
                if !later.isEmpty {
                    Section {
                        DisclosureGroup {
                            ForEach(later) { c in row(c).listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0)) }
                        } label: { Text("Altre festività nazionali (\(later.count))").font(.subheadline.weight(.semibold)) }
                        .wtRow()
                    }
                }
                if !engine.openHolidays.isEmpty {
                    Section {
                        ForEach(engine.openHolidays) { h in
                            HStack(spacing: 12) {
                                if let d = DateParsing.day(h.date) { DateTile(date: d, tint: .green) }
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(h.name).font(.subheadline.weight(.bold))
                                    Text("Il centro è aperto: il gateway prenota").font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if engine.closuresCanEdit {
                                    Button("Richiudi") { Task { await engine.recloseHoliday(h) } }.buttonStyle(CapsuleButtonStyle(prominent: false))
                                }
                            }
                            .wtCard(padding: 10).wtRow()
                        }
                    } header: { title("Festività in cui il centro è aperto") }
                }
                Text(engine.closuresCanEdit ? "Le festività nazionali sono chiuse in automatico: scorri a sinistra per segnarne una aperta. Con + aggiungi un'altra chiusura."
                                            : "Le chiusure le cambia l'amministratore del gateway.")
                    .font(.footnote).foregroundStyle(.secondary).padding(.vertical, 8).wtRow()
                // le assenze personali (vacanze, abbonamento sospeso) stanno accanto alle chiusure del centro
                NavigationLink { AbsencesView() } label: {
                    Label("Le mie vacanze e sospensioni", systemImage: "airplane").font(.subheadline.weight(.semibold))
                }
                .wtCard(padding: 12).wtRow()
            }
        }
        .listStyle(.plain)
        .navigationTitle("Centro")
        .toolbar {
            if engine.isServerMode && engine.profiles.count > 1 { ToolbarItem(placement: .topBarLeading) { ProfileMenu().wtBarTint() } }
            if engine.bell != nil { ToolbarItem(placement: .topBarLeading) { StatusBell() } }
            if engine.closuresCanEdit {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showAdd = true } label: { Image(systemName: "plus") }.accessibilityLabel(Text("Aggiungi chiusura")).wtBarTint()
                }
            }
        }
        .wtHeader(appColor)
        .refreshable { await engine.loadClosures() }
        .task { await engine.loadClosures() }
        .sheet(isPresented: $showAdd) { AddClosureView().environmentObject(engine) }
        .alert(confirm?.isHoliday == true ? "Segnare il centro aperto?" : "Togliere la chiusura?", isPresented: .init(get: { confirm != nil }, set: { if !$0 { confirm = nil } })) {
            Button(confirm?.isHoliday == true ? "Segna aperto" : "Togli", role: confirm?.isHoliday == true ? nil : .destructive) { if let c = confirm { Task { await engine.deleteClosure(c) } } }
            Button("Annulla", role: .cancel) {}
        } message: {
            Text(confirm?.isHoliday == true ? "Il gateway tornerà a prenotare in questa festività." : "Le lezioni ferme tornano in prenotazione.")
        }
    }

    private func title(_ t: LocalizedStringKey) -> some View {
        Text(t).font(.title3.weight(.bold)).foregroundStyle(.primary).textCase(nil)
    }

    @ViewBuilder private func row(_ c: GWClosure) -> some View {
        HStack(alignment: .center, spacing: 12) {
            if let d = c.fromDate { DateTile(date: d, tint: c.isHoliday ? .red : .purple) }
            VStack(alignment: .leading, spacing: 3) {
                Text(c.note?.isEmpty == false ? c.note! : String(localized: "Club chiuso")).font(.subheadline.weight(.bold))
                Text(when(c)).font(.caption).foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    InfoChip(text: source(c), systemImage: c.isHoliday ? "flag" : (c.source == "technogym" ? "megaphone" : "hand.raised"))
                    if let n = c.affected, n > 0 {
                        InfoChip(text: n == 1 ? String(localized: "1 lezione ferma") : String(localized: "\(n) lezioni ferme"), systemImage: "pause.circle")
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .wtCard(padding: 10)
        .wtRow()
        .swipeActions(edge: .trailing) {
            if engine.closuresCanEdit {
                Button(role: c.isHoliday ? nil : .destructive) { confirm = c } label: {
                    if c.isHoliday { Label("Segna aperto", systemImage: "door.left.hand.open") } else { Label("Elimina", systemImage: "trash") }
                }
                .tint(c.isHoliday ? .green : .red)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func when(_ c: GWClosure) -> String {
        var s = c.fromDate?.itLongDay ?? c.from
        if let t = c.toDate, t != c.fromDate { s += " → " + t.itLongDay }
        if (c.startTime ?? "").isEmpty == false || (c.endTime ?? "").isEmpty == false {
            s += " · \(c.startTime?.isEmpty == false ? c.startTime! : "00:00")–\(c.endTime?.isEmpty == false ? c.endTime! : "24:00")"
        } else { s += " · " + String(localized: "tutto il giorno") }
        return s
    }
    private func source(_ c: GWClosure) -> String {
        switch c.source {
        case "holiday": return String(localized: "Festività nazionale")
        case "technogym": return String(localized: "Avviso del centro")
        default: return String(localized: "Inserita a mano")
        }
    }
}

/// Nuova chiusura (amministratori): un giorno o più, tutto il giorno o una fascia oraria, con il motivo.
struct AddClosureView: View {
    @EnvironmentObject var engine: BookingEngine
    @Environment(\.dismiss) private var dismiss
    @State private var from = Calendar.current.startOfDay(for: Date())
    @State private var multiDay = false
    @State private var to = Calendar.current.startOfDay(for: Date().addingTimeInterval(86400))
    @State private var timeWindow = false
    @State private var startTime = Calendar.current.date(bySettingHour: 14, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var endTime = Calendar.current.date(bySettingHour: 18, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var note = ""
    @State private var error: String?
    @State private var saving = false

    private func hm(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.hour, .minute], from: d)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Dal", selection: $from, in: Calendar.current.startOfDay(for: Date())..., displayedComponents: .date)
                    Toggle("Più giorni", isOn: $multiDay)
                    if multiDay { DatePicker("Al", selection: $to, in: from..., displayedComponents: .date) }
                    Toggle("Solo una fascia oraria", isOn: $timeWindow)
                    if timeWindow {
                        DatePicker("Dalle", selection: $startTime, displayedComponents: .hourAndMinute)
                        DatePicker("Alle", selection: $endTime, displayedComponents: .hourAndMinute)
                    }
                }
                Section {
                    TextField("es. Club chiuso per manutenzione", text: $note)
                } header: { Text("Motivo") } footer: {
                    Text("Nei giorni di chiusura il gateway non prova a prenotare; le lezioni già prenotate restano.")
                }
                if let e = error { Section { Label(e, systemImage: "exclamationmark.triangle").foregroundStyle(.red) } }
            }
            .navigationTitle("Aggiungi chiusura")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annulla") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salva") {
                        saving = true
                        Task {
                            let err = await engine.addClosure(from: from, to: multiDay ? to : nil,
                                                              startTime: timeWindow ? hm(startTime) : nil, endTime: timeWindow ? hm(endTime) : nil, note: note)
                            saving = false
                            if let err { error = err } else { dismiss() }
                        }
                    }
                    .disabled(saving)
                }
            }
        }
    }
}
