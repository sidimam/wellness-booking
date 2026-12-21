import SwiftUI
import UIKit

// Aspetto in stile app Technogym / Wellness Town (build 28): intestazione con sfumatura del colore dell'app e titoli
// grandi, schede arrotondate con immagine, chip dell'orario e della durata, pulsante PRENOTA a capsula.

enum WTStyle {
    static let corner: CGFloat = 16
    /// Colore più scuro per la sfumatura dell'intestazione (iOS 17: niente Color.mix).
    static func darker(_ c: Color, by f: CGFloat = 0.32) -> Color {
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(c).getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        return Color(hue: h, saturation: min(1, s * 1.05), brightness: max(0, b * (1 - f)), opacity: a)
    }
    static func gradient(_ c: Color) -> LinearGradient {
        LinearGradient(colors: [c, darker(c)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    /// Altezza della fascia colorata finché non si conosce quella vera della zona del titolo (e sempre su iOS 17).
    static let bandHeight: CGFloat = 168
    /// Sfumatura dell'intestazione per il colore dell'app: il Nero va dal grigio scurissimo al nero.
    static func headerBottom(_ c: AppIconColor) -> Color { c.header != nil ? .black : darker(c.tint) }
    static func headerGradient(_ c: AppIconColor) -> LinearGradient {
        LinearGradient(colors: [c.headerColor, headerBottom(c)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

extension WatchState {
    /// Colore dello stato, uguale in elenco, scheda e widget.
    var tint: Color {
        switch self {
        case .booked: return .green
        case .watching, .waitingList: return .orange
        case .bursting: return .blue
        case .failed, .expired, .cancelled: return .red
        case .closed: return .purple
        case .pending: return .secondary
        }
    }
}

extension View {
    /// Intestazione colorata con titolo grande, come nell'app del centro. Da iOS 18 la fascia scorre insieme alla pagina
    /// (e si allunga tirando giù); su iOS 17, che non dà lo scorrimento, resta ferma dietro alla barra. Va messa dopo
    /// `.toolbar`, così i pulsanti della barra ricevono il colore giusto con `wtBarTint()`.
    func wtHeader(_ color: AppIconColor) -> some View { modifier(WTHeader(color: color)) }
    /// Colore dei pulsanti della barra: bianco, verde acqua sul Nero.
    func wtBarTint() -> some View { modifier(WTBarTint()) }
    /// Scheda arrotondata sullo sfondo raggruppato.
    func wtCard(padding: CGFloat = 12) -> some View {
        self.padding(padding)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: WTStyle.corner, style: .continuous))
    }
    /// Riga di un elenco senza separatori né sfondo, per mostrare le schede.
    func wtRow() -> some View {
        self.listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
    }
}

/// Chip bianco con l'orario sopra l'immagine della lezione.
struct TimeChip: View {
    let date: Date
    var body: some View {
        Text(date.itTime).font(.caption.weight(.bold)).monospacedDigit()
            .padding(.horizontal, 7).padding(.vertical, 3)
            .background(.white, in: Capsule()).foregroundStyle(.black)
    }
}

/// Chip grigio con un'icona e un testo (durata, posti…).
struct InfoChip: View {
    let text: String
    var systemImage: String = "clock"
    var body: some View {
        // HStack e non Label: dentro una riga di List il Label riserva una colonna larga all'icona.
        HStack(spacing: 4) { Image(systemName: systemImage); Text(text) }
            .font(.caption2.weight(.semibold)).lineLimit(1)
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(Color.secondary.opacity(0.16), in: Capsule())
    }
}

/// Chip colorato con lo stato della lezione seguita (ferma per vacanza o sospensione: il nome del periodo).
struct StateChip: View {
    let state: WatchState
    var absence: AbsenceKind? = nil
    private var tint: Color { absence?.tint ?? state.tint }
    var body: some View {
        HStack(spacing: 4) { Image(systemName: absence?.symbol ?? state.symbol); Text(absence?.title ?? state.label) }
            .font(.caption2.weight(.bold)).lineLimit(1)
            .padding(.horizontal, 8).padding(.vertical, 4)
            .foregroundStyle(tint)
            .background(tint.opacity(0.16), in: Capsule())
    }
}

extension AbsenceKind {
    /// Blu per la vacanza, arancione per l'abbonamento sospeso (come nella web UI del gateway).
    var tint: Color { self == .vacation ? .blue : .orange }
}

extension ClosureTag {
    /// Viola per il centro chiuso, il colore del periodo per le assenze.
    var tint: Color { absence?.tint ?? .purple }
}

/// Pulsante a capsula pieno (PRENOTA); `destructive` = rosso pieno (DISDICI).
struct CapsuleButtonStyle: ButtonStyle {
    var prominent = true
    var destructive = false
    private var fill: AnyShapeStyle {
        if destructive { return AnyShapeStyle(Color.red) }
        return prominent ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.secondary.opacity(0.16))
    }
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.caption.weight(.heavy)).textCase(.uppercase)
            .padding(.horizontal, 14).padding(.vertical, 7)
            .foregroundStyle(prominent || destructive ? AnyShapeStyle(.white) : AnyShapeStyle(.tint))
            .background(fill, in: Capsule())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// Riquadro data degli avvisi del centro: "8" grande e "DIC" sotto.
struct DateTile: View {
    let date: Date
    var tint: Color = .purple
    var body: some View {
        VStack(spacing: 0) {
            Text(date.monthShort).font(.caption2.weight(.heavy)).foregroundStyle(.white)
                .frame(maxWidth: .infinity).padding(.vertical, 2).background(tint)
            Text(date.dayNumber).font(.title2.weight(.bold)).monospacedDigit()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 48, height: 52)
        .background(Color(.tertiarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Immagine grande della lezione con l'orario sopra (schede di Lezioni e Prenotazioni).
struct ClassImage: View {
    let url: String?
    let start: Date
    var size: CGFloat = 92
    var dimmed = false
    var body: some View {
        ClassThumb(url: url, size: size)
            .overlay(alignment: .bottomLeading) { TimeChip(date: start).padding(6) }
            .saturation(dimmed ? 0 : 1)
            .opacity(dimmed ? 0.6 : 1)
    }
}

/// Fascia colorata dell'intestazione. Da iOS 18 legge lo scorrimento dell'elenco: `top` è il bordo in basso della barra
/// in quel momento (168 punti su iPhone con il titolo grande, 116 quando si è chiuso) e `offset` quanto è scorsa la
/// pagina oltre. La fascia finisce sempre dove comincia il contenuto, quindi sale con il testo; tirando giù si allunga.
/// Chiuso il titolo grande, la barra resta colorata sopra il contenuto: il testo le passa sotto e titolo e pulsanti
/// restano leggibili. Su iOS 17 la fascia resta ferma come nella build 28.
private struct WTHeader: ViewModifier {
    let color: AppIconColor
    /// Quanto è scorsa la pagina dopo che il titolo grande si è chiuso (negativo tirando giù).
    @State private var offset: CGFloat = 0
    @State private var top: CGFloat = WTStyle.bandHeight

    private var follows: Bool { if #available(iOS 18, *) { return true } else { return false } }

    func body(content: Content) -> some View {
        let band = max(0, top - offset)
        content
            .scrollContentBackground(.hidden)
            .background {
                ZStack(alignment: .top) {
                    Color(.systemGroupedBackground)
                    VStack(spacing: 0) {
                        WTStyle.headerGradient(color).frame(height: band)
                        LinearGradient(colors: [WTStyle.headerBottom(color), Color(.systemGroupedBackground)], startPoint: .top, endPoint: .bottom).frame(height: 16)
                    }
                }
                .ignoresSafeArea()
            }
            .overlay(alignment: .top) {
                // Solo a titolo grande chiuso: su iOS 26 il titolo grande sta nella pagina e una copertura lo nasconderebbe.
                // Appena compare è identica alla fascia (stessa altezza), poi resta ferma mentre il testo le passa sotto.
                if follows && offset > 0 {
                    WTStyle.headerGradient(color).frame(height: top)
                        .ignoresSafeArea()
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .background(TitleColors(large: UIColor(color.onHeader), inline: UIColor(color.onHeader)))
            .environment(\.wtBarTint, color.onHeader)
            .modifier(ScrollTracker(offset: $offset, top: $top))
    }
}

private struct ScrollPos: Equatable { var offset: CGFloat; var top: CGFloat }

private struct ScrollTracker: ViewModifier {
    @Binding var offset: CGFloat
    @Binding var top: CGFloat
    func body(content: Content) -> some View {
        if #available(iOS 18, *) {
            content.onScrollGeometryChange(for: ScrollPos.self) { g in
                ScrollPos(offset: (g.contentOffset.y + g.contentInsets.top).rounded(), top: g.contentInsets.top.rounded())
            } action: { _, new in
                offset = new.offset
                if new.top > 0 { top = new.top }
            }
        } else {
            content
        }
    }
}

private struct WTBarTintKey: EnvironmentKey { static let defaultValue: Color = .accentColor }
extension EnvironmentValues {
    var wtBarTint: Color {
        get { self[WTBarTintKey.self] }
        set { self[WTBarTintKey.self] = newValue }
    }
}

private struct WTBarTint: ViewModifier {
    @Environment(\.wtBarTint) private var tint
    func body(content: Content) -> some View { content.tint(tint) }
}

/// Colori dei titoli solo nella pila di navigazione di questa scheda (ogni scheda del TabView ha la sua): bianchi, verde
/// acqua sul Nero, perché stanno sempre sulla fascia o sulla barra colorata.
private struct TitleColors: UIViewControllerRepresentable {
    let large: UIColor
    let inline: UIColor
    func makeUIViewController(context: Context) -> Probe { Probe() }
    func updateUIViewController(_ vc: Probe, context: Context) { vc.large = large; vc.inline = inline; vc.apply() }
    final class Probe: UIViewController {
        var large: UIColor = .white
        var inline: UIColor = .label
        private var visible = false
        private var applied: (UIColor, UIColor)?
        override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); visible = true; applied = nil; apply() }
        /// Le pagine aperte sopra (Registro, Server…) non hanno la fascia: titoli di nuovo del colore di sistema.
        override func viewWillDisappear(_ animated: Bool) { super.viewWillDisappear(animated); visible = false; applied = nil; set(.label, .label) }
        override func didMove(toParent parent: UIViewController?) { super.didMove(toParent: parent); apply() }
        func apply() {
            guard visible || navigationController?.topViewController == parent else { return }
            if let a = applied, a.0 == large, a.1 == inline { return }
            applied = (large, inline)
            set(large, inline)
        }
        private func set(_ largeColor: UIColor, _ inlineColor: UIColor) {
            guard let bar = navigationController?.navigationBar else { return }
            bar.largeTitleTextAttributes = [.foregroundColor: largeColor]
            bar.titleTextAttributes = [.foregroundColor: inlineColor]
            for a in [bar.standardAppearance, bar.scrollEdgeAppearance, bar.compactAppearance].compactMap({ $0 }) {
                a.largeTitleTextAttributes[.foregroundColor] = largeColor
                a.titleTextAttributes[.foregroundColor] = inlineColor
            }
        }
    }
}

extension View {
    /// Nota a piè di sezione come riga trasparente (il footer dell'elenco semplice ha uno sfondo bianco).
    func noteRow() -> some View {
        self.font(.footnote).foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4).padding(.bottom, 4)
            .wtRow()
    }
}
