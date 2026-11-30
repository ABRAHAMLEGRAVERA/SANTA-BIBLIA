import Foundation
import CryptoKit

typealias ImportVerseTuple = (vid: Int, book: Int, chapter: Int, verse: Int, text: String)

// MARK: - Informe de validación

struct ImportIssue: Hashable, Identifiable {
    enum Severity: String {
        case error
        case warning
    }

    let severity: Severity
    let code: String
    let message: String

    var id: String { "\(severity.rawValue)-\(code)-\(message)" }
}

struct ImportValidationReport {
    var verseCount: Int = 0
    var distinctBooks: Int = 0
    var missingBooks: [Int] = []
    var contentHash: String = ""
    var referenceComparisonAvailable: Bool = false

    /// Detalle acotado por código (para no inundar la pantalla con miles de líneas).
    private(set) var issues: [ImportIssue] = []
    /// Totales reales por código, incluidos los casos no listados.
    private(set) var totals: [String: Int] = [:]
    private var listedCounts: [String: Int] = [:]
    private(set) var errorCount: Int = 0
    private(set) var warningCount: Int = 0

    var hasBlockingErrors: Bool { errorCount > 0 }
    var errors: [ImportIssue] { issues.filter { $0.severity == .error } }
    var warnings: [ImportIssue] { issues.filter { $0.severity == .warning } }

    /// Módulo completo: 66 libros, todos los capítulos, sin saltos de versículos ni errores.
    var isComplete: Bool {
        !hasBlockingErrors
            && missingBooks.isEmpty
            && (totals["missing_chapter"] ?? 0) == 0
            && (totals["gap"] ?? 0) == 0
    }

    var summary: String {
        "\(verseCount) versículos · \(distinctBooks)/66 libros · \(errorCount) errores · \(warningCount) avisos"
    }

    mutating func add(_ severity: ImportIssue.Severity, code: String, message: String, listCap: Int) {
        totals[code, default: 0] += 1
        switch severity {
        case .error: errorCount += 1
        case .warning: warningCount += 1
        }
        let listed = listedCounts[code, default: 0]
        if listed < listCap {
            issues.append(ImportIssue(severity: severity, code: code, message: message))
            listedCounts[code] = listed + 1
        } else if listed == listCap {
            issues.append(ImportIssue(severity: severity, code: code, message: "… hay más casos del mismo tipo (\(code)); solo se muestran los primeros \(listCap)."))
            listedCounts[code] = listed + 1
        }
    }
}

// MARK: - Validador

/// Valida un módulo bíblico ANTES de escribirlo en la base de datos.
/// Nunca modifica el texto: solo informa. La única normalización permitida es
/// ordenar por referencia y descartar duplicados idénticos (ver `canonicalized`).
enum BibleModuleValidator {
    private static let listCapPerCode = 12

    static func validate(
        verses: [ImportVerseTuple],
        books: [BibleBook],
        referenceChapterMaxVerse: [Int: Int]? = nil
    ) -> ImportValidationReport {
        var report = ImportValidationReport()
        report.verseCount = verses.count
        report.referenceComparisonAvailable = referenceChapterMaxVerse != nil

        guard !verses.isEmpty else {
            report.add(.error, code: "empty", message: "El módulo no contiene versículos.", listCap: listCapPerCode)
            return report
        }

        let chapterLimit: [Int: Int] = Dictionary(uniqueKeysWithValues: books.map { ($0.id, $0.chapters) })
        let nameById: [Int: String] = Dictionary(uniqueKeysWithValues: books.map { ($0.id, $0.nameES) })
        func label(_ v: ImportVerseTuple) -> String {
            "\(nameById[v.book] ?? "Libro \(v.book)") \(v.chapter):\(v.verse)"
        }

        let sorted = verses.sorted { $0.vid < $1.vid }
        var hasher = SHA256()
        var previous: ImportVerseTuple?
        var versesByChapter: [Int: [Int]] = [:]
        var chaptersByBook: [Int: Set<Int>] = [:]

        for v in sorted {
            guard (1...66).contains(v.book) else {
                report.add(.error, code: "book_range", message: "Libro fuera de rango (\(v.book)).", listCap: listCapPerCode)
                continue
            }
            if let limit = chapterLimit[v.book], v.chapter < 1 || v.chapter > limit {
                report.add(.error, code: "chapter_range", message: "Capítulo fuera de rango: \(label(v)) (el libro tiene \(limit)).", listCap: listCapPerCode)
                continue
            }
            guard v.verse >= 1, v.verse <= 999 else {
                report.add(.error, code: "verse_range", message: "Versículo fuera de rango: \(label(v)).", listCap: listCapPerCode)
                continue
            }
            if v.vid != BibleVerse.makeVID(book: v.book, chapter: v.chapter, verse: v.verse) {
                report.add(.error, code: "vid_mismatch", message: "Referencia incoherente en \(label(v)).", listCap: listCapPerCode)
                continue
            }
            if let p = previous, p.vid == v.vid {
                if p.text == v.text {
                    report.add(.warning, code: "duplicate_identical", message: "Duplicado idéntico descartado: \(label(v)).", listCap: listCapPerCode)
                } else {
                    report.add(.error, code: "duplicate_conflict", message: "Duplicado con texto distinto: \(label(v)).", listCap: listCapPerCode)
                }
                continue
            }
            previous = v

            versesByChapter[v.book * 1000 + v.chapter, default: []].append(v.verse)
            chaptersByBook[v.book, default: []].insert(v.chapter)
            hasher.update(data: Data("\(v.vid)\t\(v.text)\n".utf8))

            inspectText(v.text, label: label(v), report: &report)
        }

        // Cobertura: libros, capítulos y saltos
        var seenBooks = Set<Int>()
        for key in versesByChapter.keys { seenBooks.insert(key / 1000) }
        report.distinctBooks = seenBooks.count
        report.missingBooks = (1...66).filter { !seenBooks.contains($0) }
        if !report.missingBooks.isEmpty {
            let names = report.missingBooks.map { nameById[$0] ?? "Libro \($0)" }
            let shown = names.prefix(8).joined(separator: ", ")
            let rest = names.count > 8 ? " y \(names.count - 8) más" : ""
            report.add(.warning, code: "missing_book", message: "Módulo parcial: faltan \(names.count) libros (\(shown)\(rest)).", listCap: 1)
        }

        for book in seenBooks.sorted() {
            guard let limit = chapterLimit[book] else { continue }
            let present = chaptersByBook[book] ?? []
            let missing = (1...limit).filter { !present.contains($0) }
            if !missing.isEmpty {
                let shown = missing.prefix(10).map(String.init).joined(separator: ", ")
                let rest = missing.count > 10 ? " …" : ""
                report.add(.warning, code: "missing_chapter", message: "\(nameById[book] ?? "Libro \(book)"): faltan capítulos \(shown)\(rest).", listCap: listCapPerCode)
            }
        }

        for key in versesByChapter.keys.sorted() {
            guard let numbers = versesByChapter[key], let maxVerse = numbers.max() else { continue }
            let book = key / 1000
            let chapter = key % 1000
            let name = nameById[book] ?? "Libro \(book)"
            if numbers.count != maxVerse {
                let present = Set(numbers)
                let missing = (1...maxVerse).filter { !present.contains($0) }
                let shown = missing.prefix(8).map(String.init).joined(separator: ", ")
                report.add(.warning, code: "gap", message: "\(name) \(chapter): salto de versículos (faltan \(shown)).", listCap: listCapPerCode)
            }
            if let reference = referenceChapterMaxVerse?[key], reference != maxVerse {
                report.add(.warning, code: "verse_count_diff", message: "\(name) \(chapter): \(maxVerse) versículos; la referencia (RV1909) tiene \(reference). Puede ser una diferencia legítima de versificación.", listCap: listCapPerCode)
            }
        }

        report.contentHash = hasher.finalize().map { String(format: "%02x", $0) }.joined()
        return report
    }

    /// Ordena y descarta duplicados idénticos (conserva la primera aparición). No altera ningún texto.
    static func canonicalized(_ verses: [ImportVerseTuple]) -> [ImportVerseTuple] {
        var output: [ImportVerseTuple] = []
        output.reserveCapacity(verses.count)
        for v in verses.sorted(by: { $0.vid < $1.vid }) {
            if let last = output.last, last.vid == v.vid { continue }
            output.append(v)
        }
        return output
    }

    // MARK: Revisión de caracteres y artefactos de extracción

    private static func inspectText(_ text: String, label: String, report: inout ImportValidationReport) {
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            report.add(.warning, code: "empty_text", message: "Versículo vacío: \(label) (puede ser un marcador de versificación; su texto suele ir en el versículo anterior).", listCap: listCapPerCode)
            return
        }

        var hasReplacement = false
        var hasControl = false
        var hasLigature = false
        var hasSoftHyphen = false
        for scalar in text.unicodeScalars {
            switch scalar.value {
            case 0xFFFD: hasReplacement = true
            case 0x0000...0x0008, 0x000B, 0x000C, 0x000E...0x001F, 0x007F: hasControl = true
            case 0x0132, 0x0133: hasLigature = true
            case 0x00AD: hasSoftHyphen = true
            default: break
            }
        }
        if hasReplacement {
            report.add(.error, code: "replacement_char", message: "Carácter de reemplazo (�) en \(label): la codificación del archivo es incorrecta.", listCap: listCapPerCode)
        }
        if hasControl {
            report.add(.error, code: "control_char", message: "Carácter de control en \(label).", listCap: listCapPerCode)
        }
        if hasLigature {
            report.add(.warning, code: "ligature_ij", message: "Ligadura tipográfica (ĳ) en \(label): típica de PDF tipografiados; no se corrige automáticamente.", listCap: listCapPerCode)
        }
        if hasSoftHyphen {
            report.add(.warning, code: "soft_hyphen", message: "Guion suave oculto en \(label).", listCap: listCapPerCode)
        }
        if let last = text.trimmingCharacters(in: .whitespacesAndNewlines).last, last == "-" {
            report.add(.warning, code: "hyphen_end", message: "Termina en guion en \(label): posible corte de línea de una extracción de PDF.", listCap: listCapPerCode)
        }
        if let first = text.first, first.isNumber {
            report.add(.warning, code: "digit_edge", message: "Empieza con número en \(label): posible número de versículo mezclado con el texto.", listCap: listCapPerCode)
        }
        if let lt = text.firstIndex(of: "<"), text[lt...].contains(">") {
            report.add(.warning, code: "markup_remnant", message: "Restos de marcado (<…>) en \(label).", listCap: listCapPerCode)
        }
        if text.count > 2500 {
            report.add(.warning, code: "very_long", message: "Texto muy largo (\(text.count) caracteres) en \(label): ¿versículos fusionados?", listCap: listCapPerCode)
        }
    }
}
