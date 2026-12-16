import SwiftUI

/// Miniatura della lezione (immagine mywellness).
struct ClassThumb: View {
    let url: String?
    var size: CGFloat = 48
    var body: some View {
        Group {
            if let u = url, let url = URL(string: u) {
                AsyncImage(url: url) { img in img.resizable().scaledToFill() } placeholder: { Color.secondary.opacity(0.15) }
            } else {
                ZStack { Color.secondary.opacity(0.12); Image(systemName: "figure.strengthtraining.functional").foregroundStyle(.secondary) }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

/// Selettore del profilo mywellness (modalità server).
struct ProfileMenu: View {
    @EnvironmentObject var engine: BookingEngine
    var body: some View {
        Menu {
            ForEach(engine.profiles) { p in
                Button { engine.selectProfile(p.id) } label: {
                    // stesso account su più centri: mostra il centro accanto all'etichetta
                    let title = engine.profiles.filter { $0.username == p.username }.count > 1 ? "\(p.label) · \(p.facilityName)" : p.label
                    if p.id == engine.selectedProfile?.id { Label(title, systemImage: "checkmark") } else { Text(title) }
                }
            }
        } label: {
            HStack(spacing: 6) {
                ProfileAvatar(profile: engine.selectedProfile, size: 24)
                Text(engine.selectedProfile?.label ?? "Profilo")
            }
        }
    }
}


/// Campo password con occhio per mostrare/nascondere (eye / eye.slash).
struct PasswordField: View {
    let title: LocalizedStringKey
    @Binding var text: String
    var contentType: UITextContentType = .password
    var monospaced = false
    @State private var show = false
    var body: some View {
        HStack {
            Group {
                if show { TextField(title, text: $text).textInputAutocapitalization(.never).autocorrectionDisabled() }
                else { SecureField(title, text: $text) }
            }
            .textContentType(contentType)
            .font(monospaced ? .footnote.monospaced() : .body)
            Button { show.toggle() } label: {
                Image(systemName: show ? "eye.slash" : "eye").foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(show ? Text("Nascondi password") : Text("Mostra password"))
        }
    }
}


/// Avatar del profilo mywellness (foto o iniziale).
struct ProfileAvatar: View {
    let profile: GWProfile?
    var size: CGFloat = 36
    var body: some View {
        Group {
            if let u = profile?.thumbUrl ?? profile?.pictureUrl, let url = URL(string: u) {
                AsyncImage(url: url) { img in img.resizable().scaledToFill() } placeholder: { initial }
            } else { initial }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }
    private var initial: some View {
        ZStack {
            Circle().fill(Color.accentColor)
            Text(String((profile?.label ?? "?").prefix(1)).uppercased()).font(.system(size: size / 2.2, weight: .bold)).foregroundStyle(.white)
        }
    }
}

/// Stato della campanella accanto al Registro: livello peggiore, numero di righe di quel livello, testo dell'ultima.
struct BellState: Equatable {
    enum Level: String { case info, warn, error }
    var level: Level
    var count: Int
    var latest: String?

    var color: Color {
        switch level { case .info: .green; case .warn: .orange; case .error: .red }
    }
    var label: String {
        switch level {
        case .info: String(localized: "Nessun avviso né errore")
        case .warn: String(localized: "Avvisi")
        case .error: String(localized: "Errori")
        }
    }
}

/// Campanella dello stato del registro in alto nelle quattro schede (Simone, 7/12/2026: «in alto vicino a Registro
/// aggiungi la campanella dello status (info,alert,error) e relativi colori in gateway e app»): verde = info (blu fino al 16/12/2026), arancione =
/// avvisi, rosso = errori, con il numero, come nella web UI. Apre il Registro (del gateway o dell'app); aprirlo la
/// riporta al verde. Con un gateway più vecchio della 0.2.24 non compare. Dal 14/12/2026 senza capsula colorata
/// («il colore della campanello (lo sfondo) è bruttissimo. rendilo uniforme con lo sfondo. solo il colore dell'icona
/// campanella cambia»): lo sfondo è quello della barra, cambia colore solo l'icona; il numero ha il colore degli altri
/// pulsanti. Dal 16/12/2026 verde quando è tutto a posto, come nella web UI (Simone: «Sì, anche nell'app»).
struct StatusBell: View {
    @EnvironmentObject var engine: BookingEngine
    @State private var showLog = false

    var body: some View {
        if let b = engine.bell {
            Button { showLog = true } label: {
                // Un solo Text con l'immagine dentro: nella barra di iOS 26 un HStack mostrava solo l'icona.
                let icon = Text(Image(systemName: "bell.fill")).foregroundStyle(b.color)
                (b.count > 0 ? Text("\(icon) \(Text(verbatim: "\(b.count)"))") : icon)
                .monospacedDigit()
                .fixedSize()
                .fontWeight(.semibold)
                .foregroundStyle(.tint)
                .padding(.trailing, b.count > 0 ? 6 : 0)
                .frame(minWidth: 30, minHeight: 28)
            }
            .buttonStyle(.plain)
            .wtBarTint()
            .accessibilityLabel(Text("Stato del registro: \(b.label)"))
            .help(Text("Stato del registro: \(b.label)"))
            .sheet(isPresented: $showLog) {
                NavigationStack {
                    LogView()
                        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fine") { showLog = false } } }
                }
                .environmentObject(engine)
            }
        }
    }
}
