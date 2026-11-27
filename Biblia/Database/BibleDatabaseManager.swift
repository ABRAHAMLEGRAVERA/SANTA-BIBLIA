import Compression
import Foundation
import SQLite3

final class BibleDatabaseManager {
    private var coreConn: SQLiteConnection?
    private var importedConn: SQLiteConnection?

    private(set) var books: [BibleBook] = []
    private(set) var versions: [BibleVersion] = []

    private let coreDBURL: URL
    private let importedDBURL: URL

    init(customSupportDirectory: URL? = nil) throws {
        let supportDir: URL
        if let custom = customSupportDirectory {
            supportDir = custom
        } else {
            let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            supportDir = base.appendingPathComponent("SANTA-BIBLIA", isDirectory: true)
        }
        try FileManager.default.createDirectory(at: supportDir, withIntermediateDirectories: true)

        self.coreDBURL = supportDir.appendingPathComponent("biblia_core.sqlite")
        self.importedDBURL = supportDir.appendingPathComponent("biblia_imported.sqlite")

        try ensureCoreDatabaseReady()
        self.coreConn = try SQLiteConnection(path: coreDBURL.path, readOnly: true, queueLabel: "com.biblia.core.sqlite")
        try ensureImportedDatabaseReady()
        self.importedConn = try SQLiteConnection(path: importedDBURL.path, readOnly: false, queueLabel: "com.biblia.imported.sqlite")

        try reloadMetadata()
    }

    // MARK: - Bootstrap & Decompression (64 KB streaming for iPad Air 2)

    private func ensureCoreDatabaseReady() throws {
        let fm = FileManager.default
        if fm.fileExists(atPath: coreDBURL.path) {
            if let attrs = try? fm.attributesOfItem(atPath: coreDBURL.path),
               let sz = attrs[.size] as? NSNumber,
               sz.int64Value > 1_000_000 {
                return
            }
            try? fm.removeItem(at: coreDBURL)
        }

        let bundle = Bundle.main
        if let rawURL = bundle.url(forResource: "biblia_core", withExtension: "sqlite") {
            try fm.copyItem(at: rawURL, to: coreDBURL)
            excludeFromBackup(coreDBURL)
            return
        }

        guard let deflateURL = bundle.url(forResource: "biblia_core.sqlite", withExtension: "deflate")
            ?? bundle.url(forResource: "biblia_core", withExtension: "sqlite.deflate")
        else {
            throw SQLiteError.openFailed("No se encontró biblia_core.sqlite.deflate en los recursos del paquete.")
        }

        let tempURL = coreDBURL.appendingPathExtension("tmp")
        if fm.fileExists(atPath: tempURL.path) {
            try? fm.removeItem(at: tempURL)
        }
        try Self.streamDecompressDeflate(from: deflateURL, to: tempURL)
        try fm.moveItem(at: tempURL, to: coreDBURL)
        excludeFromBackup(coreDBURL)
    }

    private func excludeFromBackup(_ url: URL) {
        var mutableURL = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? mutableURL.setResourceValues(values)
    }

    static func streamDecompressDeflate(from sourceURL: URL, to destURL: URL) throws {
        let inputHandle = try FileHandle(forReadingFrom: sourceURL)
        defer { try? inputHandle.close() }

        FileManager.default.createFile(atPath: destURL.path, contents: nil)
        let outputHandle = try FileHandle(forWritingTo: destURL)
        defer { try? outputHandle.close() }

        let streamPtr = UnsafeMutablePointer<compression_stream>.allocate(capacity: 1)
        memset(streamPtr, 0, MemoryLayout<compression_stream>.size)
        let initStatus = compression_stream_init(streamPtr, COMPRESSION_STREAM_DECODE, COMPRESSION_ZLIB)
        guard initStatus != COMPRESSION_STATUS_ERROR else {
            streamPtr.deallocate()
            throw SQLiteError.openFailed("No se pudo inicializar el descompresor ZLIB.")
        }
        defer {
            compression_stream_destroy(streamPtr)
            streamPtr.deallocate()
        }

        let bufferSize = 65_536
        var srcBytes: [UInt8] = []
        var srcOffset = 0
        var dstBuffer = [UInt8](repeating: 0, count: bufferSize)
        var reachedEOF = false
        let sentinel = UnsafePointer<UInt8>(bitPattern: 1)!

        while true {
            if srcOffset >= srcBytes.count && !reachedEOF {
                let data = inputHandle.readData(ofLength: bufferSize)
                if data.isEmpty {
                    reachedEOF = true
                    srcBytes = []
                    srcOffset = 0
                } else {
                    srcBytes = [UInt8](data)
                    srcOffset = 0
                }
            }

            let remaining = srcBytes.count - srcOffset
            let status: compression_status = srcBytes.withUnsafeBytes { rawSrc -> compression_status in
                if remaining > 0, let base = rawSrc.baseAddress {
                    streamPtr.pointee.src_ptr = base.assumingMemoryBound(to: UInt8.self).advanced(by: srcOffset)
                    streamPtr.pointee.src_size = remaining
                } else {
                    streamPtr.pointee.src_ptr = sentinel
                    streamPtr.pointee.src_size = 0
                }

                return dstBuffer.withUnsafeMutableBytes { rawDst -> compression_status in
                    streamPtr.pointee.dst_ptr = rawDst.baseAddress!.assumingMemoryBound(to: UInt8.self)
                    streamPtr.pointee.dst_size = bufferSize

                    let flags = reachedEOF ? Int32(COMPRESSION_STREAM_FINALIZE.rawValue) : 0
                    let st = compression_stream_process(streamPtr, flags)
                    let produced = bufferSize - streamPtr.pointee.dst_size
                    if produced > 0 {
                        outputHandle.write(Data(bytes: rawDst.baseAddress!, count: produced))
                    }
                    let consumed = remaining - streamPtr.pointee.src_size
                    srcOffset += consumed
                    return st
                }
            }

            if status == COMPRESSION_STATUS_END {
                break
            }
            if status == COMPRESSION_STATUS_ERROR {
                throw SQLiteError.openFailed("Error durante la descompresión de la base de datos bíblica.")
            }
        }
    }

    private func ensureImportedDatabaseReady() throws {
        let conn = try SQLiteConnection(path: importedDBURL.path, readOnly: false, queueLabel: "com.biblia.imported.init")
        try conn.execute("""
        CREATE TABLE IF NOT EXISTS versions (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            short_name TEXT NOT NULL,
            language TEXT NOT NULL,
            license TEXT NOT NULL,
            source_info TEXT NOT NULL
        );
        CREATE TABLE IF NOT EXISTS verses (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            version_id TEXT NOT NULL,
            vid INTEGER NOT NULL,
            book INTEGER NOT NULL,
            chapter INTEGER NOT NULL,
            verse INTEGER NOT NULL,
            text TEXT NOT NULL
        );
        CREATE UNIQUE INDEX IF NOT EXISTS idx_imp_verses_unique ON verses(version_id, vid);
        CREATE INDEX IF NOT EXISTS idx_imp_verses_lookup ON verses(version_id, book, chapter, verse);
        CREATE VIRTUAL TABLE IF NOT EXISTS verses_fts USING fts5(
            text,
            content='verses',
            content_rowid='id',
            tokenize='unicode61 remove_diacritics 2'
        );
        """)
    }

    func reloadMetadata() throws {
        if let coreConn = coreConn {
            self.books = try coreConn.sync { db in
                let stmt = try coreConn.prepare(in: db, sql: "SELECT id, osis, testament, chapters, name_es, name_en, abbr_es, summary_es FROM books ORDER BY id ASC")
                var items: [BibleBook] = []
                while stmt.step() == SQLITE_ROW {
                    items.append(BibleBook(
                        id: stmt.columnInt(0),
                        osis: stmt.columnText(1),
                        testament: stmt.columnInt(2),
                        chapters: stmt.columnInt(3),
                        nameES: stmt.columnText(4),
                        nameEN: stmt.columnText(5),
                        abbrES: stmt.columnText(6),
                        summaryES: stmt.columnText(7)
                    ))
                }
                return items
            }
        }

        var loadedVersions: [BibleVersion] = []
        if let coreConn = coreConn {
            let coreVers = try coreConn.sync { db -> [BibleVersion] in
                let stmt = try coreConn.prepare(in: db, sql: "SELECT id, name, short_name, language, license, source_info FROM versions ORDER BY is_bundled DESC, id ASC")
                var list: [BibleVersion] = []
                while stmt.step() == SQLITE_ROW {
                    list.append(BibleVersion(
                        id: stmt.columnText(0),
                        name: stmt.columnText(1),
                        shortName: stmt.columnText(2),
                        language: stmt.columnText(3),
                        license: stmt.columnText(4),
                        sourceInfo: stmt.columnText(5),
                        isBundled: true
                    ))
                }
                return list
            }
            loadedVersions.append(contentsOf: coreVers)
        }

        if let importedConn = importedConn {
            let impVers = try importedConn.sync { db -> [BibleVersion] in
                let stmt = try importedConn.prepare(in: db, sql: "SELECT id, name, short_name, language, license, source_info FROM versions ORDER BY name ASC")
                var list: [BibleVersion] = []
                while stmt.step() == SQLITE_ROW {
                    list.append(BibleVersion(
                        id: stmt.columnText(0),
                        name: stmt.columnText(1),
                        shortName: stmt.columnText(2),
                        language: stmt.columnText(3),
                        license: stmt.columnText(4),
                        sourceInfo: stmt.columnText(5),
                        isBundled: false
                    ))
                }
                return list
            }
            loadedVersions.append(contentsOf: impVers)
        }
        self.versions = loadedVersions
    }

    func book(for id: Int) -> BibleBook? {
        books.first { $0.id == id }
    }

    private func isBundledVersion(_ versionId: String) -> Bool {
        versions.first(where: { $0.id == versionId })?.isBundled ?? true
    }

    // MARK: - Verses & Chapter Reading

    func fetchChapter(versionId: String, book: Int, chapter: Int) -> [BibleVerse] {
        let conn = isBundledVersion(versionId) ? coreConn : importedConn
        guard let conn = conn else { return [] }
        return (try? conn.sync { db in
            let stmt = try conn.prepare(
                in: db,
                sql: "SELECT vid, verse, text FROM verses WHERE version_id = ? AND book = ? AND chapter = ? ORDER BY verse ASC"
            )
            stmt.bindText(1, versionId)
            stmt.bindInt(2, book)
            stmt.bindInt(3, chapter)
            var result: [BibleVerse] = []
            while stmt.step() == SQLITE_ROW {
                result.append(BibleVerse(
                    id: stmt.columnInt(0),
                    versionId: versionId,
                    book: book,
                    chapter: chapter,
                    verse: stmt.columnInt(1),
                    text: stmt.columnText(2)
                ))
            }
            return result
        }) ?? []
    }

    func fetchVerse(versionId: String, vid: Int) -> BibleVerse? {
        let conn = isBundledVersion(versionId) ? coreConn : importedConn
        guard let conn = conn else { return nil }
        return try? conn.sync { db in
            let stmt = try conn.prepare(
                in: db,
                sql: "SELECT book, chapter, verse, text FROM verses WHERE version_id = ? AND vid = ? LIMIT 1"
            )
            stmt.bindText(1, versionId)
            stmt.bindInt(2, vid)
            guard stmt.step() == SQLITE_ROW else { return nil }
            return BibleVerse(
                id: vid,
                versionId: versionId,
                book: stmt.columnInt(0),
                chapter: stmt.columnInt(1),
                verse: stmt.columnInt(2),
                text: stmt.columnText(3)
            )
        }
    }

    func compareVerse(vid: Int, versionIds: [String]) -> [ComparisonRow] {
        var rows: [ComparisonRow] = []
        for versionId in versionIds {
            guard let version = versions.first(where: { $0.id == versionId }),
                  let verse = fetchVerse(versionId: versionId, vid: vid)
            else { continue }
            rows.append(ComparisonRow(version: version, vid: vid, text: verse.text))
        }
        return rows
    }

    // MARK: - Fast Offline FTS5 Search

    func searchVerses(
        query: String,
        versionIds: [String],
        bookFilter: Int? = nil,
        testamentFilter: Int? = nil,
        limit: Int = 80,
        offset: Int = 0
    ) -> [SearchResultItem] {
        let cleaned = sanitizeFTSQuery(query)
        guard !cleaned.isEmpty, !versionIds.isEmpty else { return [] }

        var results: [SearchResultItem] = []
        let bundledIds = versionIds.filter { isBundledVersion($0) }
        let importedIds = versionIds.filter { !isBundledVersion($0) }

        if !bundledIds.isEmpty, let coreConn = coreConn {
            results.append(contentsOf: queryFTS(
                conn: coreConn,
                ftsQuery: cleaned,
                versionIds: bundledIds,
                bookFilter: bookFilter,
                testamentFilter: testamentFilter,
                limit: limit,
                offset: offset
            ))
        }

        if !importedIds.isEmpty, let importedConn = importedConn {
            results.append(contentsOf: queryFTS(
                conn: importedConn,
                ftsQuery: cleaned,
                versionIds: importedIds,
                bookFilter: bookFilter,
                testamentFilter: testamentFilter,
                limit: limit,
                offset: offset
            ))
        }

        return results.sorted {
            if $0.vid != $1.vid { return $0.vid < $1.vid }
            return $0.versionId < $1.versionId
        }
    }

    private func queryFTS(
        conn: SQLiteConnection,
        ftsQuery: String,
        versionIds: [String],
        bookFilter: Int?,
        testamentFilter: Int?,
        limit: Int,
        offset: Int
    ) -> [SearchResultItem] {
        let placeholders = versionIds.map { _ in "?" }.joined(separator: ",")
        var sql = """
        SELECT v.version_id, v.vid, v.book, v.chapter, v.verse, v.text
        FROM verses_fts
        JOIN verses v ON v.id = verses_fts.rowid
        WHERE verses_fts MATCH ? AND v.version_id IN (\(placeholders))
        """
        if bookFilter != nil {
            sql += " AND v.book = ?"
        } else if testamentFilter == 1 {
            sql += " AND v.book <= 39"
        } else if testamentFilter == 2 {
            sql += " AND v.book >= 40"
        }
        sql += " ORDER BY v.vid ASC LIMIT ? OFFSET ?"

        return (try? conn.sync { db in
            let stmt = try conn.prepare(in: db, sql: sql)
            var idx: Int32 = 1
            stmt.bindText(idx, ftsQuery); idx += 1
            for vid in versionIds {
                stmt.bindText(idx, vid); idx += 1
            }
            if let b = bookFilter {
                stmt.bindInt(idx, b); idx += 1
            }
            stmt.bindInt(idx, limit); idx += 1
            stmt.bindInt(idx, offset)

            var items: [SearchResultItem] = []
            while stmt.step() == SQLITE_ROW {
                let bookId = stmt.columnInt(2)
                let bookName = self.book(for: bookId)?.nameES ?? "Libro \(bookId)"
                items.append(SearchResultItem(
                    versionId: stmt.columnText(0),
                    vid: stmt.columnInt(1),
                    book: bookId,
                    chapter: stmt.columnInt(3),
                    verse: stmt.columnInt(4),
                    bookNameES: bookName,
                    text: stmt.columnText(5)
                ))
            }
            return items
        }) ?? []
    }

    private func sanitizeFTSQuery(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        // Si el usuario escribió comillas para búsqueda exacta de frase
        if trimmed.hasPrefix("\"") && trimmed.hasSuffix("\"") && trimmed.count > 2 {
            let inner = String(trimmed.dropFirst().dropLast())
                .replacingOccurrences(of: "\"", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return inner.isEmpty ? "" : "\"\(inner)\""
        }
        let tokens = trimmed
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
        if tokens.isEmpty { return "" }
        return tokens.map { "\($0)*" }.joined(separator: " AND ")
    }

    // MARK: - Interlinear, Strong's & Concordance

    func fetchInterlinearTokens(vid: Int) -> [InterlinearToken] {
        guard let coreConn = coreConn else { return [] }
        return (try? coreConn.sync { db in
            let stmt = try coreConn.prepare(
                in: db,
                sql: "SELECT seq, lang, word, strongs, morph, gloss, es_aligned FROM interlinear_tokens WHERE vid = ? ORDER BY seq ASC"
            )
            stmt.bindInt(1, vid)
            var list: [InterlinearToken] = []
            while stmt.step() == SQLITE_ROW {
                list.append(InterlinearToken(
                    vid: vid,
                    seq: stmt.columnInt(0),
                    lang: stmt.columnInt(1),
                    word: stmt.columnText(2),
                    strongs: stmt.columnText(3),
                    morph: stmt.columnText(4),
                    gloss: stmt.columnText(5),
                    esAligned: stmt.columnText(6)
                ))
            }
            return list
        }) ?? []
    }

    func fetchStrongs(code: String) -> StrongsEntry? {
        let normalized = Self.normalizeStrongsCode(code)
        guard !normalized.isEmpty, let coreConn = coreConn else { return nil }
        return try? coreConn.sync { db in
            let stmt = try coreConn.prepare(
                in: db,
                sql: "SELECT code, testament, lemma, translit, pronunciation, derivation, definition, kjv_def FROM strongs WHERE code = ? LIMIT 1"
            )
            stmt.bindText(1, normalized)
            guard stmt.step() == SQLITE_ROW else { return nil }
            return StrongsEntry(
                code: stmt.columnText(0),
                testament: stmt.columnInt(1),
                lemma: stmt.columnText(2),
                translit: stmt.columnText(3),
                pronunciation: stmt.columnText(4),
                derivation: stmt.columnText(5),
                definition: stmt.columnText(6),
                kjvDef: stmt.columnText(7)
            )
        }
    }

    func searchStrongs(query: String, limit: Int = 40) -> [StrongsEntry] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let coreConn = coreConn else { return [] }
        let normalizedCode = Self.normalizeStrongsCode(trimmed)
        let likePattern = "%\(trimmed)%"
        return (try? coreConn.sync { db in
            let stmt = try coreConn.prepare(
                in: db,
                sql: """
                SELECT code, testament, lemma, translit, pronunciation, derivation, definition, kjv_def
                FROM strongs
                WHERE code = ? OR lemma LIKE ? OR translit LIKE ? OR definition LIKE ? OR kjv_def LIKE ?
                LIMIT ?
                """
            )
            stmt.bindText(1, normalizedCode)
            stmt.bindText(2, likePattern)
            stmt.bindText(3, likePattern)
            stmt.bindText(4, likePattern)
            stmt.bindText(5, likePattern)
            stmt.bindInt(6, limit)

            var items: [StrongsEntry] = []
            while stmt.step() == SQLITE_ROW {
                items.append(StrongsEntry(
                    code: stmt.columnText(0),
                    testament: stmt.columnInt(1),
                    lemma: stmt.columnText(2),
                    translit: stmt.columnText(3),
                    pronunciation: stmt.columnText(4),
                    derivation: stmt.columnText(5),
                    definition: stmt.columnText(6),
                    kjvDef: stmt.columnText(7)
                ))
            }
            return items
        }) ?? []
    }

    func describeMorphology(code: String, isHebrew: Bool) -> String {
        guard !code.isEmpty else { return "Sin datos morfológicos" }
        if !isHebrew, let coreConn = coreConn {
            let desc: String? = try? coreConn.sync { db in
                let stmt = try coreConn.prepare(in: db, sql: "SELECT description_es FROM morph_dict WHERE code = ? LIMIT 1")
                stmt.bindText(1, code)
                guard stmt.step() == SQLITE_ROW else { return nil }
                return stmt.columnText(0)
            }
            if let desc = desc, !desc.isEmpty {
                return desc
            }
        }
        if isHebrew {
            return decodeHebrewMorphology(code)
        }
        return "Código morfológico: \(code)"
    }

    func countConcordance(strongsCode: String) -> Int {
        let normalized = Self.normalizeStrongsCode(strongsCode)
        guard !normalized.isEmpty, let coreConn = coreConn else { return 0 }
        return (try? coreConn.sync { db in
            let stmt = try coreConn.prepare(in: db, sql: "SELECT COUNT(DISTINCT vid) FROM interlinear_tokens WHERE strongs = ?")
            stmt.bindText(1, normalized)
            guard stmt.step() == SQLITE_ROW else { return 0 }
            return stmt.columnInt(0)
        }) ?? 0
    }

    func fetchConcordanceHits(strongsCode: String, versionId: String, limit: Int = 50, offset: Int = 0) -> [ConcordanceHit] {
        let normalized = Self.normalizeStrongsCode(strongsCode)
        guard !normalized.isEmpty, let coreConn = coreConn else { return [] }

        let vidsAndWords: [(Int, String)] = (try? coreConn.sync { db in
            let stmt = try coreConn.prepare(
                in: db,
                sql: "SELECT vid, MIN(word) FROM interlinear_tokens WHERE strongs = ? GROUP BY vid ORDER BY vid ASC LIMIT ? OFFSET ?"
            )
            stmt.bindText(1, normalized)
            stmt.bindInt(2, limit)
            stmt.bindInt(3, offset)
            var list: [(Int, String)] = []
            while stmt.step() == SQLITE_ROW {
                list.append((stmt.columnInt(0), stmt.columnText(1)))
            }
            return list
        }) ?? []

        return vidsAndWords.compactMap { (vid, word) in
            let parsed = BibleVerse.parseVID(vid)
            let verse = fetchVerse(versionId: versionId, vid: vid) ?? fetchVerse(versionId: "RV1909", vid: vid)
            guard let v = verse else { return nil }
            let bName = book(for: parsed.book)?.nameES ?? "Libro \(parsed.book)"
            return ConcordanceHit(
                vid: vid,
                book: parsed.book,
                chapter: parsed.chapter,
                verse: parsed.verse,
                bookNameES: bName,
                text: v.text,
                matchedWord: word
            )
        }
    }

    // MARK: - Cross References

    func fetchCrossReferences(forVID vid: Int, versionId: String, limit: Int = 25) -> [CrossReferenceItem] {
        guard let coreConn = coreConn else { return [] }
        let rawRefs: [(Int, Int, Int)] = (try? coreConn.sync { db in
            let stmt = try coreConn.prepare(
                in: db,
                sql: "SELECT to_vid, to_end_vid, votes FROM cross_refs WHERE from_vid = ? ORDER BY votes DESC LIMIT ?"
            )
            stmt.bindInt(1, vid)
            stmt.bindInt(2, limit)
            var list: [(Int, Int, Int)] = []
            while stmt.step() == SQLITE_ROW {
                list.append((stmt.columnInt(0), stmt.columnInt(1), stmt.columnInt(2)))
            }
            return list
        }) ?? []

        return rawRefs.compactMap { (toVID, toEndVID, votes) in
            let start = BibleVerse.parseVID(toVID)
            let end = BibleVerse.parseVID(toEndVID)
            let bookName = book(for: start.book)?.nameES ?? "Libro \(start.book)"
            let preview = fetchVerse(versionId: versionId, vid: toVID)?.text
                ?? fetchVerse(versionId: "RV1909", vid: toVID)?.text
                ?? ""
            return CrossReferenceItem(
                fromVID: vid,
                toVID: toVID,
                toEndVID: toEndVID,
                votes: votes,
                targetBookNameES: bookName,
                targetBook: start.book,
                targetChapter: start.chapter,
                targetVerse: start.verse,
                targetEndVerse: end.verse,
                previewText: preview
            )
        }
    }

    // MARK: - Imported Translations Management

    func saveImportedVersion(version: BibleVersion, verses: [(vid: Int, book: Int, chapter: Int, verse: Int, text: String)]) throws {
        guard let importedConn = importedConn else {
            throw SQLiteError.openFailed("Base de datos de importación no disponible.")
        }

        try importedConn.transaction { db in
            let delVerses = try importedConn.prepare(in: db, sql: "DELETE FROM verses WHERE version_id = ?")
            delVerses.bindText(1, version.id)
            _ = delVerses.step()

            let insVer = try importedConn.prepare(
                in: db,
                sql: "INSERT OR REPLACE INTO versions (id, name, short_name, language, license, source_info) VALUES (?,?,?,?,?,?)"
            )
            insVer.bindText(1, version.id)
            insVer.bindText(2, version.name)
            insVer.bindText(3, version.shortName)
            insVer.bindText(4, version.language)
            insVer.bindText(5, version.license)
            insVer.bindText(6, version.sourceInfo)
            _ = insVer.step()

            let insVerse = try importedConn.prepare(
                in: db,
                sql: "INSERT OR REPLACE INTO verses (version_id, vid, book, chapter, verse, text) VALUES (?,?,?,?,?,?)"
            )
            for v in verses {
                insVerse.reset()
                insVerse.bindText(1, version.id)
                insVerse.bindInt(2, v.vid)
                insVerse.bindInt(3, v.book)
                insVerse.bindInt(4, v.chapter)
                insVerse.bindInt(5, v.verse)
                insVerse.bindText(6, v.text)
                _ = insVerse.step()
            }

            let rebuild = try importedConn.prepare(in: db, sql: "INSERT INTO verses_fts(verses_fts) VALUES('rebuild')")
            _ = rebuild.step()
        }

        try reloadMetadata()
    }

    func deleteImportedVersion(id: String) throws {
        guard !isBundledVersion(id), let importedConn = importedConn else { return }
        try importedConn.transaction { db in
            let d1 = try importedConn.prepare(in: db, sql: "DELETE FROM verses WHERE version_id = ?")
            d1.bindText(1, id)
            _ = d1.step()

            let d2 = try importedConn.prepare(in: db, sql: "DELETE FROM versions WHERE id = ?")
            d2.bindText(1, id)
            _ = d2.step()

            let rebuild = try importedConn.prepare(in: db, sql: "INSERT INTO verses_fts(verses_fts) VALUES('rebuild')")
            _ = rebuild.step()
        }
        try reloadMetadata()
    }

    // MARK: - Helpers

    static func normalizeStrongsCode(_ raw: String) -> String {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !s.isEmpty else { return "" }
        if s.hasPrefix("G") || s.hasPrefix("H") {
            let prefix = String(s.prefix(1))
            let rest = String(s.dropFirst())
            let digits = rest.prefix(while: { $0.isNumber })
            let suffix = String(rest.dropFirst(digits.count))
            if let num = Int(digits) {
                return "\(prefix)\(num)\(suffix.lowercased())"
            }
            return s
        }
        return s
    }

    private func decodeHebrewMorphology(_ code: String) -> String {
        // Decodificador estándar ETCBC/OSHB (código morfológico compacto)
        let chars = Array(code)
        guard let first = chars.first else { return code }
        switch first {
        case "N":
            var parts = ["Sustantivo"]
            if chars.count > 1 {
                switch chars[1] {
                case "c": parts.append("Común")
                case "p": parts.append("Propio")
                case "g": parts.append("Gentilicio")
                default: break
                }
            }
            if chars.count > 2 {
                switch chars[2] {
                case "m": parts.append("Masculino")
                case "f": parts.append("Femenino")
                case "b": parts.append("Ambos géneros")
                default: break
                }
            }
            if chars.count > 3 {
                switch chars[3] {
                case "s": parts.append("Singular")
                case "p": parts.append("Plural")
                case "d": parts.append("Dual")
                default: break
                }
            }
            if chars.count > 4 {
                switch chars[4] {
                case "a": parts.append("Estado Absoluto")
                case "c": parts.append("Estado Constructo")
                default: break
                }
            }
            return parts.joined(separator: ", ")
        case "V":
            var parts = ["Verbo"]
            if chars.count > 1 {
                let stemMap: [Character: String] = [
                    "q": "Qal", "N": "Nifal", "p": "Piel", "P": "Pual",
                    "h": "Hifil", "H": "Hofal", "t": "Hitpael"
                ]
                if let stem = stemMap[chars[1]] { parts.append("Tema \(stem)") }
            }
            if chars.count > 2 {
                let conjMap: [Character: String] = [
                    "p": "Perfecto", "i": "Imperfecto", "w": "Waw Consecutivo",
                    "v": "Imperativo", "r": "Participio Activo", "s": "Participio Pasivo",
                    "a": "Infinitivo Absoluto", "c": "Infinitivo Constructo"
                ]
                if let conj = conjMap[chars[2]] { parts.append(conj) }
            }
            return parts.joined(separator: ", ")
        case "A": return "Adjetivo (\(code))"
        case "C": return "Conjunción (\(code))"
        case "D": return "Adverbio (\(code))"
        case "P": return "Pronombre (\(code))"
        case "R": return "Preposición (\(code))"
        case "T": return "Partícula / Artículo (\(code))"
        default: return "Morfología hebrea (\(code))"
        }
    }
}
