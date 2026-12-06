import SwiftUI
#if canImport(UIKit) && !os(watchOS)
import UIKit
#endif

/// Colore app / icona alternativa (stesso schema di aMule Remote e Unraid Drive).
struct AppIconColor: Identifiable, Equatable {
    let key: String
    let label: String
    /// Colore dei pulsanti e dei testi in evidenza.
    let tint: Color
    /// Colore dell'intestazione, se diverso da `tint` (Nero: intestazione nera, testi verde acqua).
    var header: Color? = nil
    var id: String { key }

    static let teal = Color(red: 0.05, green: 0.64, blue: 0.65)

    static let all: [AppIconColor] = [
        .init(key: "teal",      label: String(localized: "Verde acqua (originale)"), tint: teal),
        .init(key: "blu",       label: String(localized: "Blu"),       tint: Color(red: 0.18, green: 0.44, blue: 0.89)),
        .init(key: "verde",     label: String(localized: "Verde"),     tint: Color(red: 0.24, green: 0.62, blue: 0.34)),
        .init(key: "arancione", label: String(localized: "Arancione"), tint: Color(red: 0.91, green: 0.35, blue: 0.05)),
        .init(key: "viola",     label: String(localized: "Viola"),     tint: Color(red: 0.49, green: 0.30, blue: 0.88)),
        .init(key: "rosso",     label: String(localized: "Rosso"),     tint: Color(red: 0.84, green: 0.27, blue: 0.25)),
        .init(key: "grafite",   label: String(localized: "Grafite"),   tint: Color(red: 0.35, green: 0.40, blue: 0.45)),
        .init(key: "nero",      label: String(localized: "Nero"),      tint: teal, header: Color(white: 0.16)),
    ]

    static func color(for key: String) -> AppIconColor { all.first { $0.key == key } ?? all[0] }
    static func tint(for key: String) -> Color { color(for: key).tint }

    /// Colore dell'intestazione e testo sopra: bianco sui colori pieni, verde acqua sul nero.
    var headerColor: Color { header ?? tint }
    var onHeader: Color { header == nil ? .white : tint }

    static func apply(_ key: String) {
        #if os(iOS)
        DispatchQueue.main.async {
            guard UIApplication.shared.supportsAlternateIcons else { return }
            let name = key == "teal" ? nil : "AppIcon-\(key)"
            if UIApplication.shared.alternateIconName != name { UIApplication.shared.setAlternateIconName(name) }
        }
        #endif
    }
}

struct IconColorPicker: View {
    @Binding var selection: String
    var body: some View {
        // Otto colori: ogni cerchio prende la sua parte di larghezza, così ci stanno anche sugli iPhone più stretti.
        HStack(spacing: 4) {
            ForEach(AppIconColor.all) { c in
                Button { selection = c.key } label: {
                    ZStack {
                        Circle().fill(c.headerColor).frame(width: 28, height: 28)
                        // Il nero ha un anello verde acqua: si vede anche in modalità scura e dice il colore dei testi.
                        if c.header != nil { Circle().strokeBorder(c.tint, lineWidth: 2.5).frame(width: 28, height: 28) }
                        if selection == c.key {
                            Image(systemName: "checkmark").font(.footnote.weight(.bold)).foregroundStyle(c.onHeader)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(c.label))
                .accessibilityAddTraits(selection == c.key ? .isSelected : [])
            }
        }
        .padding(.vertical, 2)
    }
}

enum ThemeMode: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var label: String { switch self { case .system: String(localized: "Sistema"); case .light: String(localized: "Chiaro"); case .dark: String(localized: "Scuro") } }
    var scheme: ColorScheme? { switch self { case .system: nil; case .light: .light; case .dark: .dark } }
}

func appVersionString() -> String {
    let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
    let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
    return "\(v) (build \(b))"
}
