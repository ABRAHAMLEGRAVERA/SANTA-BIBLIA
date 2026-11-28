import Foundation
import SQLite3

enum TranslationImportError: Error, LocalizedError {
    case unreadableFile
    case unsupportedFormat(String)
    case emptyContent

    var errorDescription: String? {
        switch self {
        case .unreadableFile:
            return "No se pudo leer el archivo seleccionado."
        case .unsupportedFormat(let detail):
            return "Formato no compatible: \(detail)"
        case .emptyContent:
            return "El archivo no contiene versículos bíblicos válidos."
        }
    }
}

struct ParsedBibleModule {
    let version: BibleVersion
    let verses: [(vid: Int, book: Int, chapter: Int, verse: Int, text: String)]
}

enum TranslationImporter {
    static func importFile(
        at url: URL,
        into dbManager: BibleDatabaseManager,
        customName: String? = nil,
        customCode: String? = nil,
        language: String = "es"
    ) throws -> BibleVersion {
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed { url.stopAccessingSecurityScopedResource() }
        }

        let ext = url.pathExtension.lowercased()
        let parsed: ParsedBibleModule

        switch ext {
        case "json":
            let data = try Data(contentsOf: url)
            parsed = try parseJSONModule(
                data: data,
                fallbackName: customName ?? url.deletingPathExtension().lastPathComponent,
                customCode: customCode,
                language: language
            )
        case "xml", "zefania", "osis":
            let data = try Data(contentsOf: url)
            parsed = try parseXMLModule(
                data: data,
                fallbackName: customName ?? url.deletingPathExtension().lastPathComponent,
                customCode: customCode,
                language: language,
                books: dbManager.books
            )
        case "sqlite", "sqlite3", "db", "mybible":
            parsed = try parseSQLiteModule(
                at: url,
                fallbackName: customName ?? url.deletingPathExtension().lastPathComponent,
                customCode: customCode,
                language: language
            )
        default:
            throw TranslationImportError.unsupportedFormat("Usa archivos .json, .xml (Zefania/OSIS) o .sqlite/.db/.mybible")
        }

        guard !parsed.verses.isEmpty else {
            throw TranslationImportError.emptyContent
        }

        try dbManager.saveImportedVersion(version: parsed.version, verses: parsed.verses)
        return parsed.version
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
