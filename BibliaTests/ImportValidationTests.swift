import XCTest
@testable import Biblia

/// Pruebas de la validación e integridad de importaciones. No requieren ningún texto bíblico protegido:
/// usan versículos sintéticos y la Biblia de dominio público incluida (RV1909) como referencia.
final class ImportValidationTests: XCTestCase {
    private var tempDir: URL!

    override func setUpWithError() throws {
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("BibliaImportTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempDir)
    }

    private func makeVerse(_ book: Int, _ chapter: Int, _ verse: Int, _ text: String) -> ImportVerseTuple {
        (BibleVerse.makeVID(book: book, chapter: chapter, verse: verse), book, chapter, verse, text)
    }

    private func smallBooks() -> [BibleBook] {
        [
            BibleBook(id: 1, osis: "Gen", testament: 1, chapters: 2, nameES: "Génesis", nameEN: "Genesis", abbrES: "Gn", summaryES: ""),
            BibleBook(id: 2, osis: "Exod", testament: 1, chapters: 1, nameES: "Éxodo", nameEN: "Exodus", abbrES: "Éx", summaryES: "")
        ]
    }

    // MARK: Validador

    func testDetectsConflictingDuplicateAsBlockingError() {
        let verses = [makeVerse(1, 1, 1, "texto uno"), makeVerse(1, 1, 1, "texto distinto")]
        let report = BibleModuleValidator.validate(verses: verses, books: smallBooks())
        XCTAssertTrue(report.hasBlockingErrors)
        XCTAssertEqual(report.totals["duplicate_conflict"], 1)
    }

    func testIdenticalDuplicateIsWarningAndCanonicalizedAway() {
        let verses = [makeVerse(1, 1, 1, "igual"), makeVerse(1, 1, 1, "igual"), makeVerse(1, 1, 2, "otro")]
        let report = BibleModuleValidator.validate(verses: verses, books: smallBooks())
        XCTAssertFalse(report.hasBlockingErrors)
        XCTAssertEqual(report.totals["duplicate_identical"], 1)
        XCTAssertEqual(BibleModuleValidator.canonicalized(verses).count, 2)
    }

    func testDetectsGapsMissingChaptersAndMissingBooks() {
        let verses = [makeVerse(1, 1, 1, "a"), makeVerse(1, 1, 3, "c")]   // falta 1:2 y el capítulo 2
        let report = BibleModuleValidator.validate(verses: verses, books: smallBooks())
        XCTAssertEqual(report.totals["gap"], 1)
        XCTAssertEqual(report.totals["missing_chapter"], 1)
        XCTAssertFalse(report.isComplete)
        XCTAssertEqual(report.distinctBooks, 1)
        XCTAssertEqual(report.missingBooks.count, 65)   // de los 66 canónicos, solo hay uno
    }

    func testDetectsExtractionArtifactsWithoutAlteringText() {
        let ligature = "Y dĳo Dios"
        let verses = [
            makeVerse(1, 1, 1, ligature),
            makeVerse(1, 1, 2, "palabra cortada por guion-"),
            makeVerse(1, 1, 3, "3 empieza con número"),
            makeVerse(1, 2, 1, "texto con \u{FFFD} dañado")
        ]
        let report = BibleModuleValidator.validate(verses: verses, books: smallBooks())
        XCTAssertEqual(report.totals["ligature_ij"], 1)
        XCTAssertEqual(report.totals["hyphen_end"], 1)
        XCTAssertEqual(report.totals["digit_edge"], 1)
        XCTAssertEqual(report.totals["replacement_char"], 1)
        XCTAssertTrue(report.hasBlockingErrors)
        // El validador no modifica nada: el texto canónico es idéntico al de entrada.
        XCTAssertEqual(BibleModuleValidator.canonicalized(verses).first?.text, ligature)
    }

    func testContentHashIsStableAndSensitiveToChanges() {
        let a = [makeVerse(1, 1, 1, "uno"), makeVerse(1, 1, 2, "dos")]
        let sameOrderShuffled = [a[1], a[0]]
        var changed = a
        changed[1] = makeVerse(1, 1, 2, "dos!")
        let r1 = BibleModuleValidator.validate(verses: a, books: smallBooks())
        let r2 = BibleModuleValidator.validate(verses: sameOrderShuffled, books: smallBooks())
        let r3 = BibleModuleValidator.validate(verses: changed, books: smallBooks())
        XCTAssertFalse(r1.contentHash.isEmpty)
        XCTAssertEqual(r1.contentHash, r2.contentHash)
        XCTAssertNotEqual(r1.contentHash, r3.contentHash)
    }

    // MARK: Importación atómica contra la base real

    private func makeSyntheticModule(from db: BibleDatabaseManager, versionId: String) throws -> PreparedImport {
        // Un módulo mínimo (Juan 3) para probar escritura, búsqueda y reemplazo sin usar texto protegido.
        let verses: [ImportVerseTuple] = (1...5).map { makeVerse(43, 3, $0, "versículo sintético número \($0) zzprueba") }
        let report = BibleModuleValidator.validate(verses: verses, books: db.books, referenceChapterMaxVerse: db.referenceChapterMaxVerse())
        let version = BibleVersion(id: versionId, name: "Prueba", shortName: versionId, language: "es", license: "test", sourceInfo: "test", isBundled: false)
        return PreparedImport(version: version, verses: verses, report: report, installed: db.installedVersionInfo(id: versionId))
    }

    func testCommitWritesSearchableVersionAndReimportIsDetectedAsUnchanged() throws {
        let db = try BibleDatabaseManager(customSupportDirectory: tempDir)
        let prepared = try makeSyntheticModule(from: db, versionId: "TSTA")
        XCTAssertFalse(prepared.report.hasBlockingErrors)

        let first = try TranslationImporter.commit(prepared, replaceExisting: true, into: db)
        XCTAssertFalse(first.wasUnchanged)
        XCTAssertEqual(db.fetchChapter(versionId: "TSTA", book: 43, chapter: 3).count, 5)
        XCTAssertEqual(db.installedVersionInfo(id: "TSTA")?.verseCount, 5)

        // Misma fuente otra vez: se detecta por hash y no se reescribe nada.
        let again = try makeSyntheticModule(from: db, versionId: "TSTA")
        XCTAssertTrue(again.isIdenticalToInstalled)
        let second = try TranslationImporter.commit(again, replaceExisting: true, into: db)
        XCTAssertTrue(second.wasUnchanged)
    }

    func testCancelledImportLeavesPreviousVersionUntouched() throws {
        let db = try BibleDatabaseManager(customSupportDirectory: tempDir)
        let original = try makeSyntheticModule(from: db, versionId: "TSTB")
        _ = try TranslationImporter.commit(original, replaceExisting: true, into: db)
        let hashBefore = db.installedVersionInfo(id: "TSTB")?.contentHash

        // Nueva versión con otro contenido, cancelada antes de escribir.
        let changedVerses: [ImportVerseTuple] = (1...3).map { makeVerse(43, 3, $0, "contenido nuevo \($0)") }
        let report = BibleModuleValidator.validate(verses: changedVerses, books: db.books)
        let version = BibleVersion(id: "TSTB", name: "Prueba", shortName: "TSTB", language: "es", license: "test", sourceInfo: "test", isBundled: false)
        let prepared = PreparedImport(version: version, verses: changedVerses, report: report, installed: db.installedVersionInfo(id: "TSTB"))

        let token = ImportCancellationToken()
        token.cancel()
        XCTAssertThrowsError(try TranslationImporter.commit(prepared, replaceExisting: true, into: db, cancellation: token)) { error in
            guard case TranslationImportError.cancelled = error else {
                return XCTFail("Se esperaba .cancelled, llegó \(error)")
            }
        }

        XCTAssertEqual(db.fetchChapter(versionId: "TSTB", book: 43, chapter: 3).count, 5)
        XCTAssertEqual(db.installedVersionInfo(id: "TSTB")?.contentHash, hashBefore)
    }

    func testReplacingVersionUpdatesSearchIndexWithoutStaleHits() throws {
        let db = try BibleDatabaseManager(customSupportDirectory: tempDir)
        _ = try TranslationImporter.commit(try makeSyntheticModule(from: db, versionId: "TSTC"), replaceExisting: true, into: db)

        let newVerses: [ImportVerseTuple] = [makeVerse(43, 3, 1, "otro texto xxnuevo")]
        let report = BibleModuleValidator.validate(verses: newVerses, books: db.books)
        let version = BibleVersion(id: "TSTC", name: "Prueba", shortName: "TSTC", language: "es", license: "test", sourceInfo: "test", isBundled: false)
        let prepared = PreparedImport(version: version, verses: newVerses, report: report, installed: db.installedVersionInfo(id: "TSTC"))
        _ = try TranslationImporter.commit(prepared, replaceExisting: true, into: db)

        XCTAssertEqual(db.fetchChapter(versionId: "TSTC", book: 43, chapter: 3).count, 1)
        let stale = db.searchVerses(query: "zzprueba", versionIds: ["TSTC"], bookFilter: nil, testamentFilter: nil, limit: 20, offset: 0)
        XCTAssertTrue(stale.isEmpty, "El índice FTS conservó versículos de la versión reemplazada")
        let fresh = db.searchVerses(query: "xxnuevo", versionIds: ["TSTC"], bookFilter: nil, testamentFilter: nil, limit: 20, offset: 0)
        XCTAssertEqual(fresh.count, 1)
    }

    func testBundledCodeIsReservedAndPDFIsRejectedWithExplanation() throws {
        let db = try BibleDatabaseManager(customSupportDirectory: tempDir)
        let pdfURL = tempDir.appendingPathComponent("biblia.pdf")
        try Data("%PDF-1.4".utf8).write(to: pdfURL)
        XCTAssertThrowsError(try TranslationImporter.prepare(at: pdfURL, into: db)) { error in
            guard case TranslationImportError.unsupportedFormat(let detail) = error else {
                return XCTFail("Se esperaba unsupportedFormat")
            }
            XCTAssertTrue(detail.contains("PDF"))
        }

        let jsonURL = tempDir.appendingPathComponent("rv.json")
        let json = #"[{"book":43,"chapter":3,"verse":16,"text":"prueba"}]"#
        try Data(json.utf8).write(to: jsonURL)
        XCTAssertThrowsError(try TranslationImporter.prepare(at: jsonURL, into: db, customCode: "RV1909")) { error in
            guard case TranslationImportError.reservedCode = error else {
                return XCTFail("Se esperaba reservedCode")
            }
        }
    }
}
