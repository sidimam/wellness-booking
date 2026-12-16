import SwiftUI
import UIKit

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

    /// Riempimento dell'icona. Dal 16/12/2026 (build 40) verde e arancione più scuri di quelli di sistema, che sul vetro
    /// celeste della barra si leggevano poco; gli stessi valori della web UI del gateway (0.2.28).
    var uiColor: UIColor {
        switch level {
        case .info: UIColor(red: 0x1A / 255, green: 0x9E / 255, blue: 0x45 / 255, alpha: 1)
        case .warn: UIColor(red: 0xF5 / 255, green: 0x7C / 255, blue: 0x00 / 255, alpha: 1)
        case .error: UIColor(red: 0xFF / 255, green: 0x3B / 255, blue: 0x30 / 255, alpha: 1)
        }
    }
    var color: Color { Color(uiColor: uiColor) }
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
/// pulsanti. Dal 16/12/2026 verde quando è tutto a posto, come nella web UI (Simone: «Sì, anche nell'app»). Dalla build 40
/// col bordino bianco e un filo d'ombra (Simone: «sullo sfondo celestino non ha un buon contrasto… fagli un bordino
/// bianco»): vedi `BellIcon`.
struct StatusBell: View {
    @EnvironmentObject var engine: BookingEngine
    @State private var showLog = false

    var body: some View {
        if let b = engine.bell {
            Button { showLog = true } label: {
                // Un solo Text con l'immagine dentro: nella barra di iOS 26 un HStack mostrava solo l'icona.
                let art = BellIcon.make(b.level, color: b.uiColor)
                let icon = Text(Image(uiImage: art.image).renderingMode(.original)).baselineOffset(-art.descent)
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

/// Icona della campanella piena col bordino bianco e un filo d'ombra, disegnata come immagine con i suoi colori: un SF
/// Symbol dentro un Text ha un colore solo, e il pulsante nella barra deve restare un solo Text. Il bordo si ottiene
/// stampando il simbolo bianco attorno al centro; l'ombra lo stacca dal vetro chiaro. Dimensione dal testo `.body`
/// (segue la dimensione del testo di sistema), immagini tenute in memoria per livello e dimensione.
@MainActor
enum BellIcon {
    struct Art { let image: UIImage; let descent: CGFloat }
    private static var cache: [String: Art] = [:]

    static func make(_ level: BellState.Level, color: UIColor) -> Art {
        let pt = UIFontMetrics(forTextStyle: .body).scaledValue(for: 17)
        let key = "\(level.rawValue)-\(Int(pt * 10))"
        if let art = cache[key] { return art }
        let cfg = UIImage.SymbolConfiguration(pointSize: pt, weight: .semibold)
        guard let base = UIImage(systemName: "bell.fill", withConfiguration: cfg) else {
            return Art(image: UIImage(), descent: 0)
        }
        let line = max(1.6, pt / 9)     // spessore del bordo bianco
        let pad = line + 1.5            // margine per bordo e ombra
        let size = CGSize(width: base.size.width + 2 * pad, height: base.size.height + 2 * pad)
        let white = base.withTintColor(.white, renderingMode: .alwaysOriginal)
        let outline = UIGraphicsImageRenderer(size: size).image { _ in
            for i in 0..<24 {
                let a = Double(i) * .pi / 12
                white.draw(at: CGPoint(x: pad + cos(a) * line, y: pad + sin(a) * line))
            }
        }
        let image = UIGraphicsImageRenderer(size: size).image { ctx in
            ctx.cgContext.setShadow(offset: .zero, blur: 1.5, color: UIColor.black.withAlphaComponent(0.45).cgColor)
            outline.draw(at: .zero)
            ctx.cgContext.setShadow(offset: .zero, blur: 0, color: nil)
            base.withTintColor(color, renderingMode: .alwaysOriginal).draw(at: CGPoint(x: pad, y: pad))
        }.withRenderingMode(.alwaysOriginal)
        // Il simbolo scende sotto la linea del testo: l'immagine va abbassata dello stesso tratto più il margine.
        let art = Art(image: image, descent: pad + (base.baselineOffsetFromBottom ?? 0))
        cache[key] = art
        return art
    }
}
