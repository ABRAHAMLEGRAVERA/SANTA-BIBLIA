import UIKit

enum VerseShareCardRenderer {
    static func renderCard(
        verseText: String,
        reference: String,
        versionName: String,
        style: VerseCardStyle
    ) -> UIImage {
        let size = CGSize(width: 1080, height: 1080)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true

        let palette = colors(for: style)
        let renderer = UIGraphicsImageRenderer(size: size, format: format)

        return renderer.image { ctx in
            let rect = CGRect(origin: .zero, size: size)
            palette.background.setFill()
            ctx.fill(rect)

            // Marco editorial sutil
            let frameRect = rect.insetBy(dx: 56, dy: 56)
            let framePath = UIBezierPath(roundedRect: frameRect, cornerRadius: 28)
            palette.border.setStroke()
            framePath.lineWidth = 2.5
            framePath.stroke()

            // Línea decorativa superior
            let barRect = CGRect(x: 112, y: 120, width: 72, height: 4)
            palette.accent.setFill()
            UIBezierPath(roundedRect: barRect, cornerRadius: 2).fill()

            // Texto del versículo con ajuste dinámico para que nunca se recorte
            let maxTextRect = CGRect(x: 112, y: 170, width: size.width - 224, height: 670)
            var fontSize: CGFloat = 46
            var textAttr: NSAttributedString = NSAttributedString()

            let paragraph = NSMutableParagraphStyle()
            paragraph.lineSpacing = 12
            paragraph.alignment = .left

            while fontSize >= 24 {
                let font = UIFont(name: "Georgia", size: fontSize) ?? UIFont.systemFont(ofSize: fontSize, weight: .regular)
                textAttr = NSAttributedString(
                    string: "«\(verseText)»",
                    attributes: [
                        .font: font,
                        .foregroundColor: palette.text,
                        .paragraphStyle: paragraph
                    ]
                )
                let measured = textAttr.boundingRect(
                    with: CGSize(width: maxTextRect.width, height: .greatestFiniteMagnitude),
                    options: [.usesLineFragmentOrigin, .usesFontLeading],
                    context: nil
                )
                if measured.height <= maxTextRect.height {
                    break
                }
                fontSize -= 2
            }

            let measuredFinal = textAttr.boundingRect(
                with: CGSize(width: maxTextRect.width, height: .greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                context: nil
            )
            let verticalOffset = max(0, (maxTextRect.height - measuredFinal.height) * 0.42)
            let drawRect = CGRect(
                x: maxTextRect.minX,
                y: maxTextRect.minY + verticalOffset,
                width: maxTextRect.width,
                height: measuredFinal.height + 16
            )
            textAttr.draw(with: drawRect, options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)

            // Referencia y versión al pie
            let refFont = UIFont.systemFont(ofSize: 30, weight: .semibold)
            let refAttr = NSAttributedString(
                string: reference,
                attributes: [
                    .font: refFont,
                    .foregroundColor: palette.accent
                ]
            )
            refAttr.draw(at: CGPoint(x: 112, y: 882))

            let verFont = UIFont.systemFont(ofSize: 22, weight: .medium)
            let verAttr = NSAttributedString(
                string: "\(versionName)  ·  SANTA BIBLIA",
                attributes: [
                    .font: verFont,
                    .foregroundColor: palette.secondaryText
                ]
            )
            verAttr.draw(at: CGPoint(x: 112, y: 928))
        }
    }

    private struct CardPalette {
        let background: UIColor
        let text: UIColor
        let secondaryText: UIColor
        let accent: UIColor
        let border: UIColor
    }

    private static func colors(for style: VerseCardStyle) -> CardPalette {
        switch style {
        case .claro:
            return CardPalette(
                background: UIColor(red: 0.98, green: 0.97, blue: 0.95, alpha: 1),
                text: UIColor(red: 0.11, green: 0.10, blue: 0.09, alpha: 1),
                secondaryText: UIColor(red: 0.45, green: 0.42, blue: 0.39, alpha: 1),
                accent: UIColor(red: 0.56, green: 0.24, blue: 0.19, alpha: 1),
                border: UIColor(red: 0.87, green: 0.84, blue: 0.79, alpha: 1)
            )
        case .oscuro:
            return CardPalette(
                background: UIColor(red: 0.07, green: 0.08, blue: 0.10, alpha: 1),
                text: UIColor(red: 0.93, green: 0.91, blue: 0.87, alpha: 1),
                secondaryText: UIColor(red: 0.62, green: 0.61, blue: 0.59, alpha: 1),
                accent: UIColor(red: 0.84, green: 0.66, blue: 0.38, alpha: 1),
                border: UIColor(red: 0.22, green: 0.23, blue: 0.27, alpha: 1)
            )
        case .sepia:
            return CardPalette(
                background: UIColor(red: 0.95, green: 0.91, blue: 0.83, alpha: 1),
                text: UIColor(red: 0.24, green: 0.18, blue: 0.12, alpha: 1),
                secondaryText: UIColor(red: 0.48, green: 0.39, blue: 0.30, alpha: 1),
                accent: UIColor(red: 0.54, green: 0.33, blue: 0.14, alpha: 1),
                border: UIColor(red: 0.82, green: 0.75, blue: 0.63, alpha: 1)
            )
        case .dorado:
            return CardPalette(
                background: UIColor(red: 0.16, green: 0.10, blue: 0.11, alpha: 1),
                text: UIColor(red: 0.97, green: 0.94, blue: 0.88, alpha: 1),
                secondaryText: UIColor(red: 0.78, green: 0.70, blue: 0.58, alpha: 1),
                accent: UIColor(red: 0.86, green: 0.68, blue: 0.36, alpha: 1),
                border: UIColor(red: 0.55, green: 0.42, blue: 0.22, alpha: 1)
            )
        }
    }
}
