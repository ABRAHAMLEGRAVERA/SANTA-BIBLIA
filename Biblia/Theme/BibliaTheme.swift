import SwiftUI

struct BibliaPalette {
    let background: Color
    let secondaryBackground: Color
    let cardBackground: Color
    let elevatedBackground: Color
    let textPrimary: Color
    let textSecondary: Color
    let accent: Color
    let accentSoft: Color
    let divider: Color
    let selectionHighlight: Color
    let favoriteMark: Color
    let bookmarkMark: Color

    static func forTheme(_ theme: ReaderTheme) -> BibliaPalette {
        switch theme {
        case .oscuro:
            // Paleta oscura cálida optimizada para lectura prolongada sin fatiga visual en iPad
            return BibliaPalette(
                background: Color(red: 0.067, green: 0.075, blue: 0.090),          // #111317
                secondaryBackground: Color(red: 0.090, green: 0.102, blue: 0.125), // #171A20
                cardBackground: Color(red: 0.114, green: 0.129, blue: 0.161),      // #1D2129
                elevatedBackground: Color(red: 0.145, green: 0.165, blue: 0.204),  // #252A34
                textPrimary: Color(red: 0.910, green: 0.890, blue: 0.851),         // #E8E3D9 (sin deslumbramiento)
                textSecondary: Color(red: 0.608, green: 0.635, blue: 0.690),       // #9BA2B0
                accent: Color(red: 0.875, green: 0.690, blue: 0.329),              // #DFB054 (oro antiguo suave)
                accentSoft: Color(red: 0.875, green: 0.690, blue: 0.329).opacity(0.16),
                divider: Color(red: 0.176, green: 0.200, blue: 0.247),             // #2D333F
                selectionHighlight: Color(red: 0.875, green: 0.690, blue: 0.329).opacity(0.22),
                favoriteMark: Color(red: 0.918, green: 0.725, blue: 0.329),
                bookmarkMark: Color(red: 0.780, green: 0.451, blue: 0.369)
            )
        case .claro:
            return BibliaPalette(
                background: Color(red: 0.976, green: 0.969, blue: 0.953),
                secondaryBackground: Color(red: 0.941, green: 0.929, blue: 0.902),
                cardBackground: Color(red: 1.000, green: 0.996, blue: 0.988),
                elevatedBackground: Color(red: 0.961, green: 0.953, blue: 0.933),
                textPrimary: Color(red: 0.118, green: 0.106, blue: 0.098),
                textSecondary: Color(red: 0.420, green: 0.396, blue: 0.369),
                accent: Color(red: 0.561, green: 0.239, blue: 0.188),
                accentSoft: Color(red: 0.561, green: 0.239, blue: 0.188).opacity(0.11),
                divider: Color(red: 0.865, green: 0.843, blue: 0.804),
                selectionHighlight: Color(red: 0.820, green: 0.675, blue: 0.360).opacity(0.20),
                favoriteMark: Color(red: 0.722, green: 0.518, blue: 0.180),
                bookmarkMark: Color(red: 0.561, green: 0.239, blue: 0.188)
            )
        case .sepia:
            return BibliaPalette(
                background: Color(red: 0.957, green: 0.925, blue: 0.847),
                secondaryBackground: Color(red: 0.918, green: 0.875, blue: 0.780),
                cardBackground: Color(red: 0.980, green: 0.953, blue: 0.890),
                elevatedBackground: Color(red: 0.937, green: 0.898, blue: 0.812),
                textPrimary: Color(red: 0.239, green: 0.180, blue: 0.125),
                textSecondary: Color(red: 0.471, green: 0.388, blue: 0.306),
                accent: Color(red: 0.549, green: 0.325, blue: 0.137),
                accentSoft: Color(red: 0.549, green: 0.325, blue: 0.137).opacity(0.12),
                divider: Color(red: 0.835, green: 0.769, blue: 0.655),
                selectionHighlight: Color(red: 0.690, green: 0.490, blue: 0.200).opacity(0.18),
                favoriteMark: Color(red: 0.678, green: 0.451, blue: 0.145),
                bookmarkMark: Color(red: 0.549, green: 0.251, blue: 0.165)
            )
        }
    }
}

extension ReaderTheme {
    var palette: BibliaPalette {
        BibliaPalette.forTheme(self)
    }
}

extension AppSettings {
    func readerFont(sizeOverride: CGFloat? = nil) -> Font {
        let size = sizeOverride ?? CGFloat(fontSize)
        switch fontStyle {
        case .serif:
            return .system(size: size, weight: .regular, design: .serif)
        case .sansSerif:
            return .system(size: size, weight: .regular, design: .default)
        }
    }

    func uiKitReaderFont(sizeOverride: CGFloat? = nil) -> UIFont {
        let size = sizeOverride ?? CGFloat(fontSize)
        switch fontStyle {
        case .serif:
            if let desc = UIFontDescriptor.preferredFontDescriptor(withTextStyle: .body).withDesign(.serif) {
                return UIFont(descriptor: desc, size: size)
            }
            return UIFont(name: "Georgia", size: size) ?? UIFont.systemFont(ofSize: size)
        case .sansSerif:
            return UIFont.systemFont(ofSize: size, weight: .regular)
        }
    }
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b: Double
        if cleaned.count == 6 {
            r = Double((int >> 16) & 0xFF) / 255.0
            g = Double((int >> 8) & 0xFF) / 255.0
            b = Double(int & 0xFF) / 255.0
        } else {
            r = 0.87; g = 0.69; b = 0.33
        }
        self.init(.sRGB, red: r, green: g, blue: b, opacity: 1.0)
    }
}
