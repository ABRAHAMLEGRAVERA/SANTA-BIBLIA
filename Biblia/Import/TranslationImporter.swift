import Foundation
import SQLite3

enum TranslationImportError: Error, LocalizedError {
    case unreadableFile
    case unsupportedFormat(String)
    case emptyContent
    case cancelled
    case validationFailed(String)
    case integrityCheckFailed(String)
    case alreadyInstalled(String)
    case reservedCode(String)

    var errorDescription: String? {
        switch self {
        case .unreadableFile:
            return "No se pudo leer el archivo seleccionado."
        case .unsupportedFormat(let detail):
            return "Formato no compatible: \(detail)"
        case .emptyContent:
            return "El archivo no contiene versículos bíblicos válidos."
        case .cancelled:
            return "Importación cancelada. No se modificó ningún dato."
        case .validationFailed(let detail):
            return "El módulo no pasó la validación: \(detail)"
        case .integrityCheckFailed(let detail):
            return "La verificación de integridad falló y se revirtió la importación: \(detail)"
        case .alreadyInstalled(let code):
            return "\(code) ya está instalada. Confirma el reemplazo para actualizarla."
        case .reservedCode(let code):
            return "Las siglas \(code) pertenecen a una Biblia incluida en la app. Usa otras siglas."
        }
    }
}

// MARK: - Progreso y cancelación

/// Token de cancelación seguro entre hilos. La cancelación se atiende entre fases y durante la escritura;
/// la escritura vive en una sola transacción, así que cancelar nunca deja datos a medias.
final class ImportCancellationToken {
    private let lock = NSLock()
    private var cancelled = false

    func cancel() {
        lock.lock()
        cancelled = true
        lock.unlock()
    }

    var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }

    func throwIfCancelled() throws {
        if isCancelled { throw TranslationImportError.cancelled }
    }
}

enum ImportPhase: String {
    case reading
    case validating
    case writing
    case indexing
    case verifying

    var title: String {
        switch self {
        case .reading: return "Leyendo archivo…"
        case .validating: return "Validando 66 libros, capítulos y versículos…"
        case .writing: return "Guardando versículos…"
        case .indexing: return "Creando índice de búsqueda…"
        case .verifying: return "Verificando integridad…"
        }
    }

    private var range: ClosedRange<Double> {
        switch self {
        case .reading: return 0.00...0.15
        case .validating: return 0.15...0.25
        case .writing: return 0.25...0.75
        case .indexing: return 0.75...0.90
        case .verifying: return 0.90...1.00
        }
    }

    /// Convierte el avance dentro de la fase (0...1) en avance global (0...1).
    func global(_ local: Double) -> Double {
        let clamped = max(0, min(1, local))
        return range.lowerBound + (range.upperBound - range.lowerBound) * clamped
    }
}

struct ImportProgress {
    let phase: ImportPhase
    let fraction: Double   // global, 0...1
}

typealias ImportProgressHandler = (ImportProgress) -> Void

// MARK: - Resultado

struct ParsedBibleModule {
    let version: BibleVersion
    let verses: [(vid: Int, book: Int, chapter: Int, verse: Int, text: String)]
}

/// Módulo leído y validado, listo para confirmar. Todavía no se escribió nada en la base de datos.
struct PreparedImport {
    let version: BibleVersion
    let verses: [ImportVerseTuple]
    let report: ImportValidationReport
    let installed: BibleDatabaseManager.InstalledVersionInfo?

    var isIdenticalToInstalled: Bool {
        guard let installed = installed, let hash = installed.contentHash else { return false }
        return !report.contentHash.isEmpty && hash == report.contentHash
    }

    var isPartial: Bool {
        !report.missingBooks.isEmpty || (report.totals["missing_chapter"] ?? 0) > 0
    }
}

struct ImportOutcome {
    let version: BibleVersion
    let report: ImportValidationReport
    let wasUnchanged: Bool
}

enum TranslationImporter {
    /// Compatibilidad: lee, valida y escribe en un solo paso (reemplaza una versión existente con las mismas siglas).
    static func importFile(
        at url: URL,
        into dbManager: BibleDatabaseManager,
        customName: String? = nil,
        customCode: String? = nil,
        language: String = "es"
    ) throws -> BibleVersion {
        let prepared = try prepare(
            at: url,
            into: dbManager,
            customName: customName,
            customCode: customCode,
            language: language
        )
        let outcome = try commit(prepared, replaceExisting: true, into: dbManager)
        return outcome.version
    }

    /// Fase 1: leer + validar. No escribe nada.
    static func prepare(
        at url: URL,
        into dbManager: BibleDatabaseManager,
        customName: String? = nil,
        customCode: String? = nil,
        language: String = "es",
        cancellation: ImportCancellationToken? = nil,
        progress: ImportProgressHandler? = nil
    ) throws -> PreparedImport {
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed { url.stopAccessingSecurityScopedResource() }
        }

        progress?(ImportProgress(phase: .reading, fraction: ImportPhase.reading.global(0.05)))
        let parsed = try DiagnosticsLog.shared.measure("import.parse", detail: url.lastPathComponent) {
            try parseFile(at: url, into: dbManager, customName: customName, customCode: customCode, language: language)
        }
        try cancellation?.throwIfCancelled()

        guard !parsed.verses.isEmpty else {
            throw TranslationImportError.emptyContent
        }
        if dbManager.versions.contains(where: { $0.id == parsed.version.id && $0.isBundled }) {
            throw TranslationImportError.reservedCode(parsed.version.id)
        }

        progress?(ImportProgress(phase: .validating, fraction: ImportPhase.validating.global(0.1)))
        let report = DiagnosticsLog.shared.measure("import.validate", detail: "\(parsed.verses.count) versículos") {
            BibleModuleValidator.validate(
                verses: parsed.verses,
                books: dbManager.books,
                referenceChapterMaxVerse: dbManager.referenceChapterMaxVerse()
            )
        }
        let canonical = BibleModuleValidator.canonicalized(parsed.verses)
        try cancellation?.throwIfCancelled()

        let installed = dbManager.installedVersionInfo(id: parsed.version.id)
        progress?(ImportProgress(phase: .validating, fraction: ImportPhase.validating.global(1)))
        return PreparedImport(version: parsed.version, verses: canonical, report: report, installed: installed)
    }

    /// Fase 2: escribir de forma atómica. Si algo falla o se cancela, la base queda exactamente como estaba.
    static func commit(
        _ prepared: PreparedImport,
        replaceExisting: Bool,
        into dbManager: BibleDatabaseManager,
        cancellation: ImportCancellationToken? = nil,
        progress: ImportProgressHandler? = nil
    ) throws -> ImportOutcome {
        guard !prepared.report.hasBlockingErrors else {
            throw TranslationImportError.validationFailed(prepared.report.summary)
        }
        if prepared.isIdenticalToInstalled {
            progress?(ImportProgress(phase: .verifying, fraction: 1))
            return ImportOutcome(version: prepared.version, report: prepared.report, wasUnchanged: true)
        }
        if prepared.installed != nil && !replaceExisting {
            throw TranslationImportError.alreadyInstalled(prepared.version.shortName)
        }

        try DiagnosticsLog.shared.measure("import.commit", detail: "\(prepared.verses.count) versículos") {
            try dbManager.commitImportedVersion(
                version: prepared.version,
                verses: prepared.verses,
                contentHash: prepared.report.contentHash,
                isPartial: prepared.isPartial,
                cancellation: cancellation,
                progress: progress
            )
        }
        return ImportOutcome(version: prepared.version, report: prepared.report, wasUnchanged: false)
    }

    private static func parseFile(
        at url: URL,
        into dbManager: BibleDatabaseManager,
        customName: String?,
        customCode: String?,
        language: String
    ) throws -> ParsedBibleModule {
        let ext = url.pathExtension.lowercased()
        let fallbackName = customName ?? url.deletingPathExtension().lastPathComponent

        switch ext {
        case "json":
            let data = try Data(contentsOf: url)
            return try parseJSONModule(
                data: data,
                fallbackName: fallbackName,
                customCode: customCode,
                language: language
            )
        case "xml", "zefania", "osis":
            let data = try Data(contentsOf: url)
            return try parseXMLModule(
                data: data,
                fallbackName: fallbackName,
                customCode: customCode,
                language: language,
                books: dbManager.books
            )
        case "sqlite", "sqlite3", "db", "mybible":
            return try parseSQLiteModule(
                at: url,
                fallbackName: fallbackName,
                customCode: customCode,
                language: language
            )
        case "pdf":
            throw TranslationImportError.unsupportedFormat(
                "los PDF no se importan. En un PDF tipografiado los números de versículo van en el margen y un versículo puede empezar a mitad de línea, así que el texto no se puede separar con exactitud sin adivinar. Usa una fuente autorizada en .json, .xml (Zefania/OSIS) o .sqlite/.mybible."
            )
        default:
            throw TranslationImportError.unsupportedFormat("Usa archivos .json, .xml (Zefania/OSIS) o .sqlite/.db/.mybible")
        }
    }

    // MARK: - JSON Formats (Scrollmapper & Standard Nested Format)

    static func parseJSONModule(
        data: Data,
        fallbackName: String,
        customCode: String?,
        language: String
    ) throws -> ParsedBibleModule {
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            // También soportar arreglo plano de objetos [{book, chapter, verse, text}]
            if let flatArray = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
                return try parseFlatVerseArray(flatArray, fallbackName: fallbackName, customCode: customCode, language: language)
            }
            throw TranslationImportError.unsupportedFormat("JSON debe ser un objeto con 'books' o un arreglo de versículos.")
        }

        let rawTitle = (obj["translation"] as? String) ?? (obj["name"] as? String) ?? fallbackName
        let cleanCode = sanitizeCode(customCode ?? (obj["short_name"] as? String) ?? (obj["id"] as? String) ?? fallbackName)
        let lang = (obj["language"] as? String) ?? language
        let license = (obj["license"] as? String) ?? "Archivo importado localmente por el usuario"

        guard let booksArr = obj["books"] as? [[String: Any]] else {
            throw TranslationImportError.unsupportedFormat("Falta la clave 'books' en el JSON.")
        }

        var verses: [(Int, Int, Int, Int, String)] = []
        for (idx, bookDict) in booksArr.enumerated() {
            let bookId = (bookDict["id"] as? Int) ?? (bookDict["book"] as? Int) ?? (idx + 1)
            guard (1...66).contains(bookId), let chapters = bookDict["chapters"] as? [[String: Any]] else { continue }
            for chDict in chapters {
                let chNum = intValue(chDict["chapter"]) ?? 0
                guard chNum > 0, let vList = chDict["verses"] as? [[String: Any]] else { continue }
                for vDict in vList {
                    let vNum = intValue(vDict["verse"]) ?? 0
                    let txt = (vDict["text"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    guard vNum > 0, !txt.isEmpty else { continue }
                    let vid = BibleVerse.makeVID(book: bookId, chapter: chNum, verse: vNum)
                    verses.append((vid, bookId, chNum, vNum, txt))
                }
            }
        }

        let version = BibleVersion(
            id: cleanCode,
            name: rawTitle,
            shortName: cleanCode,
            language: lang,
            license: license,
            sourceInfo: "Importado localmente",
            isBundled: false
        )
        return ParsedBibleModule(version: version, verses: verses)
    }

    private static func parseFlatVerseArray(
        _ rows: [[String: Any]],
        fallbackName: String,
        customCode: String?,
        language: String
    ) throws -> ParsedBibleModule {
        let cleanCode = sanitizeCode(customCode ?? fallbackName)
        var verses: [(Int, Int, Int, Int, String)] = []
        for row in rows {
            guard let b = intValue(row["book"]),
                  let c = intValue(row["chapter"]),
                  let v = intValue(row["verse"]),
                  let t = (row["text"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  (1...66).contains(b), c > 0, v > 0, !t.isEmpty
            else { continue }
            verses.append((BibleVerse.makeVID(book: b, chapter: c, verse: v), b, c, v, t))
        }
        let version = BibleVersion(
            id: cleanCode,
            name: fallbackName,
            shortName: cleanCode,
            language: language,
            license: "Importado localmente",
            sourceInfo: "Archivo JSON local",
            isBundled: false
        )
        return ParsedBibleModule(version: version, verses: verses)
    }

    // MARK: - XML (Zefania XML & OSIS)

    static func parseXMLModule(
        data: Data,
        fallbackName: String,
        customCode: String?,
        language: String,
        books: [BibleBook]
    ) throws -> ParsedBibleModule {
        let delegate = BibleXMLImportParser(books: books)
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        guard parser.parse() else {
            throw TranslationImportError.unsupportedFormat("No se pudo analizar el documento XML.")
        }
        let title = delegate.detectedTitle ?? fallbackName
        let code = sanitizeCode(customCode ?? title)
        let version = BibleVersion(
            id: code,
            name: title,
            shortName: code,
            language: language,
            license: "Archivo XML importado localmente",
            sourceInfo: "Zefania / OSIS XML",
            isBundled: false
        )
        return ParsedBibleModule(version: version, verses: delegate.verses)
    }

    // MARK: - SQLite Bible Module (MySword / Scrollmapper / Standard)

    static func parseSQLiteModule(
        at url: URL,
        fallbackName: String,
        customCode: String?,
        language: String
    ) throws -> ParsedBibleModule {
        let conn = try SQLiteConnection(path: url.path, readOnly: true, queueLabel: "com.biblia.import.sqlite")
        let cleanCode = sanitizeCode(customCode ?? fallbackName)

        let verses: [(Int, Int, Int, Int, String)] = try conn.sync { db in
            // Detectar esquema compatible (verses / Bible)
            let tableCheck = try conn.prepare(
                in: db,
                sql: "SELECT name FROM sqlite_master WHERE type='table'"
            )
            var tableNames: Set<String> = []
            while tableCheck.step() == SQLITE_ROW {
                tableNames.insert(tableCheck.columnText(0).lowercased())
            }

            var rows: [(Int, Int, Int, Int, String)] = []
            if tableNames.contains("verses") {
                let stmt = try conn.prepare(in: db, sql: "SELECT book, chapter, verse, text FROM verses ORDER BY book, chapter, verse")
                while stmt.step() == SQLITE_ROW {
                    let b = stmt.columnInt(0)
                    let c = stmt.columnInt(1)
                    let v = stmt.columnInt(2)
                    let t = stmt.columnText(3).trimmingCharacters(in: .whitespacesAndNewlines)
                    if (1...66).contains(b), c > 0, v > 0, !t.isEmpty {
                        rows.append((BibleVerse.makeVID(book: b, chapter: c, verse: v), b, c, v, t))
                    }
                }
            } else if tableNames.contains("bible") {
                let stmt = try conn.prepare(in: db, sql: "SELECT Book, Chapter, Verse, Scripture FROM Bible ORDER BY Book, Chapter, Verse")
                while stmt.step() == SQLITE_ROW {
                    let b = stmt.columnInt(0)
                    let c = stmt.columnInt(1)
                    let v = stmt.columnInt(2)
                    let t = stmt.columnText(3).trimmingCharacters(in: .whitespacesAndNewlines)
                    if (1...66).contains(b), c > 0, v > 0, !t.isEmpty {
                        rows.append((BibleVerse.makeVID(book: b, chapter: c, verse: v), b, c, v, t))
                    }
                }
            } else {
                throw TranslationImportError.unsupportedFormat("La base SQLite debe incluir una tabla 'verses' o 'Bible'.")
            }
            return rows
        }

        let version = BibleVersion(
            id: cleanCode,
            name: fallbackName,
            shortName: cleanCode,
            language: language,
            license: "Base de datos SQLite importada localmente",
            sourceInfo: "Archivo SQLite local",
            isBundled: false
        )
        return ParsedBibleModule(version: version, verses: verses)
    }

    // MARK: - Helpers

    private static func sanitizeCode(_ raw: String) -> String {
        let cleaned = raw.uppercased()
            .replacingOccurrences(of: "[^A-Z0-9]", with: "", options: .regularExpression)
        if cleaned.isEmpty { return "IMP\(Int(Date().timeIntervalSince1970) % 1000)" }
        return String(cleaned.prefix(12))
    }

    private static func intValue(_ any: Any?) -> Int? {
        if let i = any as? Int { return i }
        if let s = any as? String { return Int(s) }
        return nil
    }
}

private final class BibleXMLImportParser: NSObject, XMLParserDelegate {
    private let books: [BibleBook]
    var detectedTitle: String?
    var verses: [(Int, Int, Int, Int, String)] = []

    private var currentBook: Int = 0
    private var currentChapter: Int = 0
    private var currentVerse: Int = 0
    private var capturingVerse = false
    private var currentBuffer = ""
    private var capturingTitle = false

    init(books: [BibleBook]) {
        self.books = books
    }

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        let tag = elementName.uppercased()
        switch tag {
        case "XMLBIBLE":
            if let bibName = attributeDict["biblename"], !bibName.isEmpty {
                detectedTitle = bibName
            }
        case "TITLE":
            if detectedTitle == nil {
                capturingTitle = true
                currentBuffer = ""
            }
        case "BIBLEBOOK":
            if let bStr = attributeDict["bnumber"], let bNum = Int(bStr) {
                currentBook = bNum
            } else if let bName = attributeDict["bname"] {
                currentBook = BibleReferenceParser.findBook(matching: bName, in: books)?.id ?? 0
            }
        case "CHAPTER":
            if let cStr = attributeDict["cnumber"], let cNum = Int(cStr) {
                currentChapter = cNum
            } else if let osisID = attributeDict["osisID"],
                      let last = osisID.split(separator: ".").last,
                      let cNum = Int(last) {
                currentChapter = cNum
            }
        case "VERS":
            if let vStr = attributeDict["vnumber"], let vNum = Int(vStr) {
                currentVerse = vNum
                capturingVerse = true
                currentBuffer = ""
            }
        case "VERSE":
            if let osisID = attributeDict["osisID"] {
                let parts = osisID.split(separator: ".")
                if parts.count == 3 {
                    let bName = String(parts[0])
                    currentBook = BibleReferenceParser.findBook(matching: bName, in: books)?.id ?? currentBook
                    currentChapter = Int(parts[1]) ?? currentChapter
                    currentVerse = Int(parts[2]) ?? 0
                    if currentVerse > 0 {
                        capturingVerse = true
                        currentBuffer = ""
                    }
                }
            }
        case "DIV":
            if attributeDict["type"] == "book", let osisID = attributeDict["osisID"] {
                currentBook = BibleReferenceParser.findBook(matching: osisID, in: books)?.id ?? currentBook
            }
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if capturingVerse || capturingTitle {
            currentBuffer.append(string)
        }
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        let tag = elementName.uppercased()
        if tag == "TITLE" && capturingTitle {
            capturingTitle = false
            let t = currentBuffer.trimmingCharacters(in: .whitespacesAndNewlines)
            if !t.isEmpty { detectedTitle = t }
            currentBuffer = ""
        } else if (tag == "VERS" || tag == "VERSE") && capturingVerse {
            capturingVerse = false
            let txt = currentBuffer.trimmingCharacters(in: .whitespacesAndNewlines)
            if (1...66).contains(currentBook), currentChapter > 0, currentVerse > 0, !txt.isEmpty {
                let vid = BibleVerse.makeVID(book: currentBook, chapter: currentChapter, verse: currentVerse)
                verses.append((vid, currentBook, currentChapter, currentVerse, txt))
            }
            currentBuffer = ""
        }
    }
}
