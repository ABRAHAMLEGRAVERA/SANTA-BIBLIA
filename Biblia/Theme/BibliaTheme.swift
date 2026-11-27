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
        case .claro:
            return BibliaPalette(
                background: Color(red: 0.980, green: 0.973, blue: 0.957),
                secondaryBackground: Color(red: 0.945, green: 0.933, blue: 0.906),
                cardBackground: Color(red: 1.000, green: 0.996, blue: 0.988),
                elevatedBackground: Color(red: 0.965, green: 0.957, blue: 0.937),
                textPrimary: Color(red: 0.110, green: 0.098, blue: 0.090),
                textSecondary: Color(red: 0.420, green: 0.396, blue: 0.369),
                accent: Color(red: 0.561, green: 0.239, blue: 0.188),
                accentSoft: Color(red: 0.561, green: 0.239, blue: 0.188).opacity(0.11),
                divider: Color(red: 0.865, green: 0.843, blue: 0.804),
                selectionHighlight: Color(red: 0.820, green: 0.675, blue: 0.360).opacity(0.19),
                favoriteMark: Color(red: 0.722, green: 0.518, blue: 0.180),
                bookmarkMark: Color(red: 0.561, green: 0.239, blue: 0.188)
            )
        case .oscuro:
            return BibliaPalette(
                background: Color(red: 0.055, green: 0.059, blue: 0.071),
                secondaryBackground: Color(red: 0.086, green: 0.094, blue: 0.114),
                cardBackground: Color(red: 0.106, green: 0.114, blue: 0.137),
                elevatedBackground: Color(red: 0.133, green: 0.141, blue: 0.169),
                textPrimary: Color(red: 0.918, green: 0.898, blue: 0.863),
                textSecondary: Color(red: 0.616, green: 0.596, blue: 0.565),
                accent: Color(red: 0.831, green: 0.659, blue: 0.341),
                accentSoft: Color(red: 0.831, green: 0.659, blue: 0.341).opacity(0.15),
                divider: Color(red: 0.200, green: 0.212, blue: 0.247),
                selectionHighlight: Color(red: 0.831, green: 0.659, blue: 0.341).opacity(0.18),
                favoriteMark: Color(red: 0.859, green: 0.686, blue: 0.357),
                bookmarkMark: Color(red: 0.780, green: 0.412, blue: 0.353)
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
            r = 0.56; g = 0.24; b = 0.19
        }
        self.init(.sRGB, red: r, green: g, blue: b, opacity: 1.0)
    }
}
