import Compression
import Foundation
import SQLite3

final class BibleDatabaseManager {
    private var coreConn: SQLiteConnection?
    private var importedConn: SQLiteConnection?

    private(set) var books: [BibleBook] = []
    private(set) var versions: [BibleVersion] = []

    private let supportDir: URL
    private let coreDBURL: URL
    private let importedDBURL: URL
    private let coreVersionMarker = "es-rv1909-ognt-v2"

    private var cachedGreekDictionary: [StrongsEntry]?
    private let dictCacheLock = NSLock()

    init(customSupportDirectory: URL? = nil) throws {
        if let custom = customSupportDirectory {
            self.supportDir = custom
        } else {
            let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            self.supportDir = base.appendingPathComponent("SANTA-BIBLIA", isDirectory: true)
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
        let markerURL = supportDir.appendingPathComponent("core_schema_version.txt")
        let installedMarker = (try? String(contentsOf: markerURL, encoding: .utf8))?
            .trimmingCharacters(in: .whitespacesAndNewlines)

        if fm.fileExists(atPath: coreDBURL.path),
           installedMarker == coreVersionMarker,
           let attrs = try? fm.attributesOfItem(atPath: coreDBURL.path),
           let sz = attrs[.size] as? NSNumber,
           sz.int64Value > 1_000_000 {
            return
        }

        if fm.fileExists(atPath: coreDBURL.path) {
            try? fm.removeItem(at: coreDBURL)
        }

        let bundle = Bundle.main
        if let rawURL = bundle.url(forResource: "biblia_core", withExtension: "sqlite") {
            try fm.copyItem(at: rawURL, to: coreDBURL)
            excludeFromBackup(coreDBURL)
            try? coreVersionMarker.write(to: markerURL, atomically: true, encoding: .utf8)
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
        try? coreVersionMarker.write(to: markerURL, atomically: true, encoding: .utf8)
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
        try migrateImportedSchemaIfNeeded(conn)
    }

    /// Columnas añadidas en la iteración 1 (integridad y detección de reimportaciones).
    /// Migración aditiva: no toca datos existentes.
    private func migrateImportedSchemaIfNeeded(_ conn: SQLiteConnection) throws {
        let existing: Set<String> = try conn.sync { db -> Set<String> in
            let stmt = try conn.prepare(in: db, sql: "PRAGMA table_info(versions)")
            var names = Set<String>()
            while stmt.step() == SQLITE_ROW {
                names.insert(stmt.columnText(1))
            }
            return names
        }
        let additions: [(name: String, definition: String)] = [
            ("content_hash", "TEXT"),
            ("is_partial", "INTEGER NOT NULL DEFAULT 0"),
            ("verse_count", "INTEGER NOT NULL DEFAULT 0"),
            ("imported_at", "REAL NOT NULL DEFAULT 0")
        ]
        for column in additions where !existing.contains(column.name) {
            try conn.execute("ALTER TABLE versions ADD COLUMN \(column.name) \(column.definition);")
        }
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

    // MARK: - Unordered & Equality-Ranked Offline FTS5 Search

    func searchVerses(
        query: String,
        versionIds: [String],
        bookFilter: Int? = nil,
        testamentFilter: Int? = nil,
        limit: Int = 80,
        offset: Int = 0
    ) -> [SearchResultItem] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !versionIds.isEmpty else { return [] }

        let isQuotedPhrase = trimmed.hasPrefix("\"") && trimmed.hasSuffix("\"") && trimmed.count > 2
        if isQuotedPhrase {
            let inner = String(trimmed.dropFirst().dropLast())
                .replacingOccurrences(of: "\"", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !inner.isEmpty else { return [] }
            return runFTSSearchAcrossConnections(
                ftsQuery: "\"\(inner)\"",
                queryTokens: [inner],
                versionIds: versionIds,
                bookFilter: bookFilter,
                testamentFilter: testamentFilter,
                limit: limit,
                offset: offset
            )
        }

        let tokens = Self.extractSearchTokens(trimmed)
        guard !tokens.isEmpty else { return [] }

        // 1) Coincidencia de todas las palabras sin importar su orden en el versículo
        let andFTS = tokens.map { "\($0)*" }.joined(separator: " AND ")
        let poolWindow = offset + limit
        let fullMatches = runFTSSearchAcrossConnections(
            ftsQuery: andFTS,
            queryTokens: tokens,
            versionIds: versionIds,
            bookFilter: bookFilter,
            testamentFilter: testamentFilter,
            limit: max(poolWindow, 120),
            offset: 0
        )

        if tokens.count == 1 || fullMatches.count >= poolWindow {
            guard offset < fullMatches.count else { return [] }
            let end = min(fullMatches.count, offset + limit)
            return Array(fullMatches[offset..<end])
        }

        // 2) Búsqueda por igualdades parciales cuando faltan palabras en la frase
        // Ej: "Dios está aquí" encuentra "Dios siempre está aquí" (3/3) y versículos con "Dios" + "aquí" (2/3)
        let orFTS = tokens.map { "\($0)*" }.joined(separator: " OR ")
        let rawCandidates = runFTSSearchAcrossConnections(
            ftsQuery: orFTS,
            queryTokens: tokens,
            versionIds: versionIds,
            bookFilter: bookFilter,
            testamentFilter: testamentFilter,
            limit: 500,
            offset: 0,
            orderByBM25: true
        )

        let fullVIDs = Set(fullMatches.map { "\($0.versionId)-\($0.vid)" })
        let minMatched = tokens.count == 2 ? 1 : max(2, (tokens.count + 1) / 2)

        var partialScored: [(item: SearchResultItem, score: Int)] = []
        for candidate in rawCandidates {
            let key = "\(candidate.versionId)-\(candidate.vid)"
            if fullVIDs.contains(key) { continue }
            let matched = Self.countMatchedTerms(in: candidate.text, tokens: tokens)
            if matched >= minMatched {
                let updated = SearchResultItem(
                    versionId: candidate.versionId,
                    vid: candidate.vid,
                    book: candidate.book,
                    chapter: candidate.chapter,
                    verse: candidate.verse,
                    bookNameES: candidate.bookNameES,
                    text: candidate.text,
                    matchedTermsCount: matched,
                    totalTermsCount: tokens.count
                )
                let proximityScore = Self.phraseClosenessScore(in: candidate.text, tokens: tokens)
                partialScored.append((updated, matched * 100 + proximityScore))
            }
        }

        partialScored.sort {
            if $0.score != $1.score { return $0.score > $1.score }
            return $0.item.vid < $1.item.vid
        }

        // También ordenar las coincidencias completas por cercanía de palabras primero
        let sortedFull = fullMatches.sorted { lhs, rhs in
            let sL = Self.phraseClosenessScore(in: lhs.text, tokens: tokens)
            let sR = Self.phraseClosenessScore(in: rhs.text, tokens: tokens)
            if sL != sR { return sL > sR }
            return lhs.vid < rhs.vid
        }

        let merged = sortedFull + partialScored.map { $0.item }
        guard offset < merged.count else { return [] }
        let end = min(merged.count, offset + limit)
        return Array(merged[offset..<end])
    }

    private func runFTSSearchAcrossConnections(
        ftsQuery: String,
        queryTokens: [String],
        versionIds: [String],
        bookFilter: Int?,
        testamentFilter: Int?,
        limit: Int,
        offset: Int,
        orderByBM25: Bool = false
    ) -> [SearchResultItem] {
        var results: [SearchResultItem] = []
        let bundledIds = versionIds.filter { isBundledVersion($0) }
        let importedIds = versionIds.filter { !isBundledVersion($0) }

        if !bundledIds.isEmpty, let coreConn = coreConn {
            results.append(contentsOf: queryFTS(
                conn: coreConn,
                ftsQuery: ftsQuery,
                queryTokens: queryTokens,
                versionIds: bundledIds,
                bookFilter: bookFilter,
                testamentFilter: testamentFilter,
                limit: limit,
                offset: offset,
                orderByBM25: orderByBM25
            ))
        }

        if !importedIds.isEmpty, let importedConn = importedConn {
            results.append(contentsOf: queryFTS(
                conn: importedConn,
                ftsQuery: ftsQuery,
                queryTokens: queryTokens,
                versionIds: importedIds,
                bookFilter: bookFilter,
                testamentFilter: testamentFilter,
                limit: limit,
                offset: offset,
                orderByBM25: orderByBM25
            ))
        }

        return orderByBM25 ? results : results.sorted {
            if $0.vid != $1.vid { return $0.vid < $1.vid }
            return $0.versionId < $1.versionId
        }
    }

    private func queryFTS(
        conn: SQLiteConnection,
        ftsQuery: String,
        queryTokens: [String],
        versionIds: [String],
        bookFilter: Int?,
        testamentFilter: Int?,
        limit: Int,
        offset: Int,
        orderByBM25: Bool = false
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
        sql += orderByBM25 ? " ORDER BY bm25(verses_fts) ASC, v.vid ASC LIMIT ? OFFSET ?" : " ORDER BY v.vid ASC LIMIT ? OFFSET ?"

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
                let verseText = stmt.columnText(5)
                let matched = queryTokens.count <= 1
                    ? queryTokens.count
                    : Self.countMatchedTerms(in: verseText, tokens: queryTokens)
                items.append(SearchResultItem(
                    versionId: stmt.columnText(0),
                    vid: stmt.columnInt(1),
                    book: bookId,
                    chapter: stmt.columnInt(3),
                    verse: stmt.columnInt(4),
                    bookNameES: bookName,
                    text: verseText,
                    matchedTermsCount: max(1, matched),
                    totalTermsCount: max(1, queryTokens.count)
                ))
            }
            return items
        }) ?? []
    }

    static func extractSearchTokens(_ raw: String) -> [String] {
        let cleaned = raw
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es"))
        var unique: [String] = []
        let parts = cleaned.components(separatedBy: CharacterSet.alphanumerics.inverted)
        for p in parts where !p.isEmpty {
            if !unique.contains(p) {
                unique.append(p)
            }
        }
        return unique
    }

    private static func countMatchedTerms(in text: String, tokens: [String]) -> Int {
        let verseTokens = text
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es"))
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
        var matched = 0
        for q in tokens {
            if verseTokens.contains(where: { $0 == q || $0.hasPrefix(q) }) {
                matched += 1
            }
        }
        return matched
    }

    private static func phraseClosenessScore(in text: String, tokens: [String]) -> Int {
        guard tokens.count >= 2 else { return 0 }
        let verseTokens = text
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es"))
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }

        var positions: [Int] = []
        for q in tokens {
            if let idx = verseTokens.firstIndex(where: { $0 == q || $0.hasPrefix(q) }) {
                positions.append(idx)
            }
        }
        guard positions.count >= 2 else { return 0 }
        let span = (positions.max() ?? 0) - (positions.min() ?? 0)
        return max(0, 40 - span)
    }

    // MARK: - Interlinear (Per-Verse & Full Chapter)

    func fetchInterlinearTokens(vid: Int) -> [InterlinearToken] {
        guard let coreConn = coreConn else { return [] }
        return (try? coreConn.sync { db in
            let stmt = try coreConn.prepare(
                in: db,
                sql: "SELECT seq, lang, word, translit, strongs, morph, gloss, es_aligned FROM interlinear_tokens WHERE vid = ? ORDER BY seq ASC"
            )
            stmt.bindInt(1, vid)
            var list: [InterlinearToken] = []
            while stmt.step() == SQLITE_ROW {
                list.append(InterlinearToken(
                    vid: vid,
                    seq: stmt.columnInt(0),
                    lang: stmt.columnInt(1),
                    word: stmt.columnText(2),
                    translit: stmt.columnText(3),
                    strongs: stmt.columnText(4),
                    morph: stmt.columnText(5),
                    gloss: stmt.columnText(6),
                    esAligned: stmt.columnText(7)
                ))
            }
            return list
        }) ?? []
    }

    func fetchInterlinearChapter(book: Int, chapter: Int) -> [Int: [InterlinearToken]] {
        guard let coreConn = coreConn else { return [:] }
        let startVID = BibleVerse.makeVID(book: book, chapter: chapter, verse: 1)
        let endVID = BibleVerse.makeVID(book: book, chapter: chapter, verse: 999)

        return (try? coreConn.sync { db in
            let stmt = try coreConn.prepare(
                in: db,
                sql: """
                SELECT vid, seq, lang, word, translit, strongs, morph, gloss, es_aligned
                FROM interlinear_tokens
                WHERE vid BETWEEN ? AND ?
                ORDER BY vid ASC, seq ASC
                """
            )
            stmt.bindInt(1, startVID)
            stmt.bindInt(2, endVID)

            var grouped: [Int: [InterlinearToken]] = [:]
            while stmt.step() == SQLITE_ROW {
                let vid = stmt.columnInt(0)
                let verseNum = BibleVerse.parseVID(vid).verse
                let token = InterlinearToken(
                    vid: vid,
                    seq: stmt.columnInt(1),
                    lang: stmt.columnInt(2),
                    word: stmt.columnText(3),
                    translit: stmt.columnText(4),
                    strongs: stmt.columnText(5),
                    morph: stmt.columnText(6),
                    gloss: stmt.columnText(7),
                    esAligned: stmt.columnText(8)
                )
                grouped[verseNum, default: []].append(token)
            }
            return grouped
        }) ?? [:]
    }

    // MARK: - Greek → Spanish Dictionary & Strong's

    private func loadGreekDictionaryCache() -> [StrongsEntry] {
        dictCacheLock.lock()
        if let cached = cachedGreekDictionary {
            dictCacheLock.unlock()
            return cached
        }
        dictCacheLock.unlock()

        guard let coreConn = coreConn else { return [] }
        let loaded: [StrongsEntry] = (try? coreConn.sync { db in
            let stmt = try coreConn.prepare(
                in: db,
                sql: """
                SELECT code, testament, lemma, translit, pronunciation, derivation, definition, kjv_def
                FROM strongs
                WHERE testament = 2
                ORDER BY CAST(SUBSTR(code, 2) AS INTEGER) ASC, code ASC
                """
            )
            var list: [StrongsEntry] = []
            list.reserveCapacity(5500)
            while stmt.step() == SQLITE_ROW {
                list.append(StrongsEntry(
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
            return list
        }) ?? []

        dictCacheLock.lock()
        cachedGreekDictionary = loaded
        dictCacheLock.unlock()
        return loaded
    }

    func searchGreekDictionary(query: String, limit: Int = 80) -> [StrongsEntry] {
        let allGreek = loadGreekDictionaryCache()
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)

        if trimmed.isEmpty {
            let featuredCodes = [
                "G25", "G26", "G225", "G266", "G932", "G1411", "G1515",
                "G1680", "G2316", "G2647", "G2889", "G3056", "G3341",
                "G4102", "G4151", "G4991", "G5485", "G5547"
            ]
            var featured: [StrongsEntry] = []
            var seen = Set<String>()
            let byCode = Dictionary(uniqueKeysWithValues: allGreek.map { ($0.code, $0) })
            for c in featuredCodes {
                if let e = byCode[c] {
                    featured.append(e)
                    seen.insert(c)
                }
            }
            for e in allGreek where !seen.contains(e.code) {
                featured.append(e)
                if featured.count >= limit { break }
            }
            return Array(featured.prefix(limit))
        }

        let normQuery = Self.foldForDictionary(trimmed)
        let normCode = Self.normalizeStrongsCode(trimmed)
        let strippedGreekQuery = Self.stripGreekDiacritics(trimmed).lowercased()

        var scored: [(entry: StrongsEntry, score: Int)] = []
        for entry in allGreek {
            if entry.code == normCode {
                scored.append((entry, 1000))
                continue
            }

            let lemmaPlain = Self.stripGreekDiacritics(entry.lemma).lowercased()
            let translitFolded = Self.foldForDictionary(entry.translit)
            let defFolded = Self.foldForDictionary(entry.definition)
            let kjvFolded = Self.foldForDictionary(entry.kjvDef)

            var score = 0
            if !strippedGreekQuery.isEmpty && lemmaPlain == strippedGreekQuery {
                score = 900
            } else if translitFolded == normQuery {
                score = 850
            } else if defFolded == normQuery || kjvFolded == normQuery {
                score = 800
            } else if defFolded.hasPrefix(normQuery) || kjvFolded.hasPrefix(normQuery) {
                score = 600
            } else if lemmaPlain.hasPrefix(strippedGreekQuery) || translitFolded.hasPrefix(normQuery) {
                score = 500
            } else if defFolded.contains(" \(normQuery)") || kjvFolded.contains(" \(normQuery)") {
                score = 350
            } else if defFolded.contains(normQuery) || kjvFolded.contains(normQuery)
                || translitFolded.contains(normQuery) || lemmaPlain.contains(strippedGreekQuery)
                || entry.code.lowercased().contains(trimmed.lowercased()) {
                score = 150
            }

            if score > 0 {
                scored.append((entry, score))
            }
        }

        scored.sort {
            if $0.score != $1.score { return $0.score > $1.score }
            return $0.entry.code < $1.entry.code
        }
        return Array(scored.prefix(limit).map { $0.entry })
    }

    private static func foldForDictionary(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es"))
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func stripGreekDiacritics(_ text: String) -> String {
        let scalars = text.decomposedStringWithCanonicalMapping.unicodeScalars.filter {
            !($0.value >= 0x0300 && $0.value <= 0x036F)
        }
        return String(String.UnicodeScalarView(scalars))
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
        let greekHits = searchGreekDictionary(query: query, limit: limit)
        if !greekHits.isEmpty {
            return greekHits
        }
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

    struct InstalledVersionInfo {
        let verseCount: Int
        let contentHash: String?
        let isPartial: Bool
    }

    func installedVersionInfo(id: String) -> InstalledVersionInfo? {
        guard let importedConn = importedConn else { return nil }
        return try? importedConn.sync { db -> InstalledVersionInfo? in
            let stmt = try importedConn.prepare(
                in: db,
                sql: "SELECT verse_count, content_hash, is_partial FROM versions WHERE id = ?"
            )
            stmt.bindText(1, id)
            guard stmt.step() == SQLITE_ROW else { return nil }
            return InstalledVersionInfo(
                verseCount: stmt.columnInt(0),
                contentHash: stmt.columnOptionalText(1),
                isPartial: stmt.columnInt(2) != 0
            )
        }
    }

    /// Versículos por capítulo de la Biblia incluida (RV1909), solo como referencia para avisos de versificación.
    /// Clave: libro * 1000 + capítulo.
    func referenceChapterMaxVerse() -> [Int: Int]? {
        guard let coreConn = coreConn else { return nil }
        return try? coreConn.sync { db -> [Int: Int] in
            let stmt = try coreConn.prepare(
                in: db,
                sql: "SELECT book * 1000 + chapter, MAX(verse) FROM verses WHERE version_id = 'RV1909' GROUP BY book, chapter"
            )
            var map: [Int: Int] = [:]
            while stmt.step() == SQLITE_ROW {
                map[stmt.columnInt(0)] = stmt.columnInt(1)
            }
            return map
        }
    }

    /// Compatibilidad con código anterior: guarda sin metadatos de integridad.
    func saveImportedVersion(version: BibleVersion, verses: [(vid: Int, book: Int, chapter: Int, verse: Int, text: String)]) throws {
        try commitImportedVersion(
            version: version,
            verses: BibleModuleValidator.canonicalized(verses),
            contentHash: nil,
            isPartial: false
        )
    }

    /// Escritura atómica de una traducción importada.
    ///
    /// - Usa una conexión de escritura propia: con WAL, la lectura y la búsqueda siguen respondiendo mientras se importa.
    /// - Todo ocurre en una sola transacción: si algo falla o el usuario cancela, SQLite revierte y la versión anterior
    ///   (si existía) queda intacta.
    /// - Cada `step()` se comprueba; antes se ignoraban los errores y una escritura parcial podía confirmarse.
    /// - El índice FTS se actualiza de forma incremental (solo esta versión), sin reconstruir el de las demás.
    func commitImportedVersion(
        version: BibleVersion,
        verses: [(vid: Int, book: Int, chapter: Int, verse: Int, text: String)],
        contentHash: String?,
        isPartial: Bool,
        cancellation: ImportCancellationToken? = nil,
        progress: ImportProgressHandler? = nil
    ) throws {
        guard importedConn != nil else {
            throw SQLiteError.openFailed("Base de datos de importación no disponible.")
        }
        let writer = try SQLiteConnection(
            path: importedDBURL.path,
            readOnly: false,
            queueLabel: "com.biblia.import.writer"
        )
        let total = max(1, verses.count)

        try writer.transaction { db in
            // 0. Si el índice FTS ya estuviera desincronizado, repararlo antes de operar sobre él.
            try Self.ensureFTSConsistent(db: db, conn: writer)

            // 1. Retirar la versión anterior (índice primero, mientras las filas aún existen).
            try Self.stepDone(
                try writer.prepare(in: db, sql: "INSERT INTO verses_fts(verses_fts, rowid, text) SELECT 'delete', id, text FROM verses WHERE version_id = ?"),
                db: db,
                bind: { $0.bindText(1, version.id) }
            )
            try Self.stepDone(
                try writer.prepare(in: db, sql: "DELETE FROM verses WHERE version_id = ?"),
                db: db,
                bind: { $0.bindText(1, version.id) }
            )

            // 2. Insertar versículos (INSERT simple: un duplicado sería un error, no un reemplazo silencioso).
            let insert = try writer.prepare(
                in: db,
                sql: "INSERT INTO verses (version_id, vid, book, chapter, verse, text) VALUES (?,?,?,?,?,?)"
            )
            for (index, v) in verses.enumerated() {
                if index % 500 == 0 {
                    try cancellation?.throwIfCancelled()
                    progress?(ImportProgress(phase: .writing, fraction: ImportPhase.writing.global(Double(index) / Double(total))))
                }
                insert.reset()
                insert.bindText(1, version.id)
                insert.bindInt(2, v.vid)
                insert.bindInt(3, v.book)
                insert.bindInt(4, v.chapter)
                insert.bindInt(5, v.verse)
                insert.bindText(6, v.text)
                try Self.stepDone(insert, db: db)
            }
            try cancellation?.throwIfCancelled()

            // 3. Indexar solo esta versión.
            progress?(ImportProgress(phase: .indexing, fraction: ImportPhase.indexing.global(0)))
            try Self.stepDone(
                try writer.prepare(in: db, sql: "INSERT INTO verses_fts(rowid, text) SELECT id, text FROM verses WHERE version_id = ?"),
                db: db,
                bind: { $0.bindText(1, version.id) }
            )
            try cancellation?.throwIfCancelled()

            // 4. Registrar la versión con sus metadatos de integridad.
            try Self.stepDone(
                try writer.prepare(
                    in: db,
                    sql: """
                    INSERT OR REPLACE INTO versions
                    (id, name, short_name, language, license, source_info, content_hash, is_partial, verse_count, imported_at)
                    VALUES (?,?,?,?,?,?,?,?,?,?)
                    """
                ),
                db: db,
                bind: { stmt in
                    stmt.bindText(1, version.id)
                    stmt.bindText(2, version.name)
                    stmt.bindText(3, version.shortName)
                    stmt.bindText(4, version.language)
                    stmt.bindText(5, version.license)
                    stmt.bindText(6, version.sourceInfo)
                    stmt.bindOptionalText(7, contentHash)
                    stmt.bindInt(8, isPartial ? 1 : 0)
                    stmt.bindInt(9, verses.count)
                    stmt.bindDouble(10, Date().timeIntervalSince1970)
                }
            )

            // 5. Verificar antes de confirmar: cantidad exacta e índice consistente.
            progress?(ImportProgress(phase: .verifying, fraction: ImportPhase.verifying.global(0)))
            let count = try writer.prepare(in: db, sql: "SELECT COUNT(*) FROM verses WHERE version_id = ?")
            count.bindText(1, version.id)
            guard count.step() == SQLITE_ROW, count.columnInt(0) == verses.count else {
                throw TranslationImportError.integrityCheckFailed("el número de versículos guardados no coincide con el importado.")
            }
            let integrity = try writer.prepare(in: db, sql: "INSERT INTO verses_fts(verses_fts) VALUES('integrity-check')")
            guard integrity.step() == SQLITE_DONE else {
                throw TranslationImportError.integrityCheckFailed("el índice de búsqueda no es consistente.")
            }
            progress?(ImportProgress(phase: .verifying, fraction: 1))
        }

        try reloadMetadata()
    }

    func deleteImportedVersion(id: String) throws {
        guard !isBundledVersion(id), importedConn != nil else { return }
        let writer = try SQLiteConnection(
            path: importedDBURL.path,
            readOnly: false,
            queueLabel: "com.biblia.import.writer"
        )
        try writer.transaction { db in
            try Self.ensureFTSConsistent(db: db, conn: writer)
            try Self.stepDone(
                try writer.prepare(in: db, sql: "INSERT INTO verses_fts(verses_fts, rowid, text) SELECT 'delete', id, text FROM verses WHERE version_id = ?"),
                db: db,
                bind: { $0.bindText(1, id) }
            )
            try Self.stepDone(
                try writer.prepare(in: db, sql: "DELETE FROM verses WHERE version_id = ?"),
                db: db,
                bind: { $0.bindText(1, id) }
            )
            try Self.stepDone(
                try writer.prepare(in: db, sql: "DELETE FROM versions WHERE id = ?"),
                db: db,
                bind: { $0.bindText(1, id) }
            )
        }
        try reloadMetadata()
    }

    /// Ejecuta una sentencia y exige SQLITE_DONE; cualquier otro código es un error (nunca se ignora).
    private static func stepDone(_ stmt: SQLiteStatement, db: OpaquePointer, bind: ((SQLiteStatement) -> Void)? = nil) throws {
        bind?(stmt)
        let rc = stmt.step()
        guard rc == SQLITE_DONE else {
            throw SQLiteError.stepFailed("\(String(cString: sqlite3_errmsg(db))) (código \(rc))")
        }
    }

    /// Comprueba el índice FTS; si no está sincronizado con la tabla, lo reconstruye (dentro de la misma transacción).
    private static func ensureFTSConsistent(db: OpaquePointer, conn: SQLiteConnection) throws {
        let check = try conn.prepare(in: db, sql: "INSERT INTO verses_fts(verses_fts) VALUES('integrity-check')")
        if check.step() != SQLITE_DONE {
            try stepDone(try conn.prepare(in: db, sql: "INSERT INTO verses_fts(verses_fts) VALUES('rebuild')"), db: db)
        }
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
