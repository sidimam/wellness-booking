import SwiftUI

/// «Sicurezza del gateway» (solo amministratori, gateway ≥ 0.2.14): lo stesso livello della card «Livello di sicurezza»
/// nelle Impostazioni della web UI, come in iCloud Control. Riquadro con livello e punteggio, poi i controlli per area:
/// toccando un controllo si aprono il dettaglio e cosa fare.
struct GatewaySecurityView: View {
    @EnvironmentObject var engine: BookingEngine
    var initial: GWSecurity?
    @State private var report: GWSecurity?
    @State private var error: String?
    @State private var loading = false
    @State private var open: Set<String> = []

    var body: some View {
        List {
            if let r = report {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .firstTextBaseline) {
                            SecurityLevelText(report: r).font(.title2.weight(.semibold))
                            Spacer()
                            Text(verbatim: "\(r.punteggio)/100").font(.title3.monospacedDigit()).foregroundStyle(.secondary)
                        }
                        ProgressView(value: Double(r.punteggio), total: 100)
                            .tint(SecurityLevel(r.livello).color)
                            .accessibilityLabel(Text("Livello di sicurezza"))
                        if let c = r.conteggi {
                            Text("A posto \(c["ok"] ?? 0) · attenzione \(c["attenzione"] ?? 0) · rischio \(c["rischio"] ?? 0)")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                } header: {
                    Text("Gateway, container e app iPhone")
                } footer: {
                    Text("Un punteggio da 0 a 100 calcolato ogni volta dal gateway con controlli sullo stato vero: accessi e blocco dei tentativi, header di sicurezza, cifratura di password e sessioni, permessi dei file, container (utente, immagine, privilegi, memoria) e dispositivi collegati. Ogni controllo pesa da 1 a 3: a posto vale tutto, «attenzione» metà, «rischio» niente. Alto da 90, medio da 65; un rischio grave porta sempre a basso.")
                }
                ForEach(r.areas, id: \.self) { area in
                    Section {
                        ForEach(r.controlli.filter { $0.area == area }, id: \.uid) { c in checkRow(c) }
                    } header: {
                        HStack {
                            Text(verbatim: area)
                            Spacer()
                            if let s = r.aree?[area] { Text(verbatim: "\(s)/100").monospacedDigit() }
                        }
                    }
                }
            } else if loading {
                Section { HStack { ProgressView(); Text("Controllo in corso…").foregroundStyle(.secondary) } }
            }
            if let error {
                Section { Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.orange).font(.callout) }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Sicurezza del gateway")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await load() }
        .task {
            if report == nil { report = initial }
            await load()
        }
    }

    private func checkRow(_ c: GWSecurity.Check) -> some View {
        let st = CheckState(c.stato)
        let isOpen = open.contains(c.uid)
        return VStack(alignment: .leading, spacing: 6) {
            Button {
                withAnimation(.snappy) { if isOpen { open.remove(c.uid) } else { open.insert(c.uid) } }
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: st.symbol).foregroundStyle(st.color).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: c.titolo).foregroundStyle(.primary)
                        HStack(spacing: 6) {
                            Text(st.title).foregroundStyle(st.color)
                            if c.inArrivo == true { Text("· in arrivo").foregroundStyle(.secondary) }
                        }
                        .font(.caption)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.down").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(isOpen ? 180 : 0)).accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if isOpen {
                VStack(alignment: .leading, spacing: 6) {
                    if let d = c.dettaglio, !d.isEmpty { Text(verbatim: d) }
                    if let r = c.rimedio, !r.isEmpty { Text("Cosa fare: \(r)").foregroundStyle(.secondary) }
                }
                .font(.footnote)
                .padding(.leading, 28)
                .textSelection(.enabled)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text(isOpen ? "Chiude il dettaglio" : "Apre il dettaglio e cosa fare"))
    }

    private func load() async {
        loading = true
        defer { loading = false }
        do { report = try await engine.loadSecurity(); error = nil }
        catch { self.error = error.localizedDescription }
    }
}

/// «Alto», «Medio» o «Basso» con il suo colore.
struct SecurityLevelText: View {
    let report: GWSecurity
    var body: some View {
        let l = SecurityLevel(report.livello)
        Text(l.title).foregroundStyle(l.color)
    }
}

enum SecurityLevel {
    case high, medium, low, unknown
    init(_ s: String) {
        switch s { case "alto": self = .high; case "medio": self = .medium; case "basso": self = .low; default: self = .unknown }
    }
    var title: String {
        switch self {
        case .high: String(localized: "Alto")
        case .medium: String(localized: "Medio")
        case .low: String(localized: "Basso")
        case .unknown: "—"
        }
    }
    var color: Color {
        switch self { case .high: .green; case .medium: .orange; case .low: .red; case .unknown: .secondary }
    }
}

enum CheckState {
    case ok, warning, risk
    init(_ s: String) {
        switch s { case "ok": self = .ok; case "rischio": self = .risk; default: self = .warning }
    }
    var title: String {
        switch self {
        case .ok: String(localized: "a posto")
        case .warning: String(localized: "attenzione")
        case .risk: String(localized: "rischio")
        }
    }
    var symbol: String {
        switch self { case .ok: "checkmark.circle.fill"; case .warning: "exclamationmark.circle.fill"; case .risk: "xmark.octagon.fill" }
    }
    var color: Color {
        switch self { case .ok: .green; case .warning: .orange; case .risk: .red }
    }
}
