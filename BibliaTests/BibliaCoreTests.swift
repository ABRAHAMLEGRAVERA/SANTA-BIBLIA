import XCTest
@testable import Biblia

final class BibliaCoreTests: XCTestCase {
    private var tempDir: URL!

    override func setUpWithError() throws {
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("BibliaTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempDir)
    }

    func testReferenceParserSpanishAndEnglish() throws {
        let books = [
            BibleBook(id: 1, osis: "Gen", testament: 1, chapters: 50, nameES: "Génesis", nameEN: "Genesis", abbrES: "Gén", summaryES: ""),
            BibleBook(id: 19, osis: "Ps", testament: 1, chapters: 150, nameES: "Salmos", nameEN: "Psalms", abbrES: "Sal", summaryES: ""),
            BibleBook(id: 43, osis: "John", testament: 2, chapters: 21, nameES: "Juan", nameEN: "John", abbrES: "Jn", summaryES: ""),
            BibleBook(id: 46, osis: "1Cor", testament: 2, chapters: 16, nameES: "1 Corintios", nameEN: "1 Corinthians", abbrES: "1 Co", summaryES: "")
        ]

        let r1 = BibleReferenceParser.parse("Jn 3:16", books: books)
        XCTAssertEqual(r1?.book, 43)
        XCTAssertEqual(r1?.chapter, 3)
        XCTAssertEqual(r1?.verseStart, 16)

        let r2 = BibleReferenceParser.parse("Salmos 23:1-6", books: books)
        XCTAssertEqual(r2?.book, 19)
        XCTAssertEqual(r2?.chapter, 23)
        XCTAssertEqual(r2?.verseStart, 1)
        XCTAssertEqual(r2?.verseEnd, 6)

        let r3 = BibleReferenceParser.parse("1 Co 13", books: books)
        XCTAssertEqual(r3?.book, 46)
        XCTAssertEqual(r3?.chapter, 13)
        XCTAssertNil(r3?.verseStart)

        let r4 = BibleReferenceParser.parse("Genesis 1:1", books: books)
        XCTAssertEqual(r4?.book, 1)
        XCTAssertEqual(r4?.chapter, 1)
        XCTAssertEqual(r4?.verseStart, 1)
    }

    func testGreekAndHebrewTransliteration() throws {
        let greek = HebrewGreekTransliterator.transliterate("ἀγαπάω", isHebrew: false)
        XCTAssertTrue(greek.lowercased().contains("agap"))

        let hebrew = HebrewGreekTransliterator.transliterate("בְּרֵאשִׁית", isHebrew: true)
        XCTAssertFalse(hebrew.isEmpty)
        XCTAssertTrue(hebrew.contains("r"))
    }

    func testSingleSpanishBibleInterlinearAndDictionary() throws {
        let db = try BibleDatabaseManager(customSupportDirectory: tempDir)
        XCTAssertEqual(db.books.count, 66)
        XCTAssertEqual(db.versions.count, 1)
        XCTAssertEqual(db.versions.first?.id, "RV1909")

        // Génesis a Apocalipsis completos
        let gen1 = db.fetchChapter(versionId: "RV1909", book: 1, chapter: 1)
        XCTAssertFalse(gen1.isEmpty)
        let rev22 = db.fetchChapter(versionId: "RV1909", book: 66, chapter: 22)
        XCTAssertFalse(rev22.isEmpty)

        let john3 = db.fetchChapter(versionId: "RV1909", book: 43, chapter: 3)
        XCTAssertEqual(john3.count, 36)
        let jn316 = john3.first { $0.verse == 16 }
        XCTAssertNotNil(jn316)
        XCTAssertTrue(jn316!.text.contains("amó Dios al mundo"))

        // Búsqueda sin límite de orden ni tildes
        let unorderedHits = db.searchVerses(query: "mundo Dios unigenito", versionIds: ["RV1909"], limit: 20)
        XCTAssertTrue(unorderedHits.contains { $0.book == 43 && $0.chapter == 3 && $0.verse == 16 })

        // Búsqueda por igualdades parciales cuando el usuario recuerda palabras aproximadas
        let equalityHits = db.searchVerses(query: "Dios siempre mundo unigenito", versionIds: ["RV1909"], limit: 20)
        XCTAssertTrue(equalityHits.contains { $0.book == 43 && $0.chapter == 3 && $0.verse == 16 })

        // Interlineal de capítulo completo con glosas exactas en español
        let chapterTokens = db.fetchInterlinearChapter(book: 43, chapter: 3)
        XCTAssertEqual(chapterTokens.count, 36)
        let jn316Tokens = chapterTokens[16] ?? []
        XCTAssertFalse(jn316Tokens.isEmpty)
        XCTAssertTrue(jn316Tokens.contains { $0.strongs == "G25" && !$0.gloss.isEmpty && !$0.translit.isEmpty })

        // Diccionario Griego → Español
        let dictAmor = db.searchGreekDictionary(query: "amor", limit: 20)
        XCTAssertFalse(dictAmor.isEmpty)
        let strongG25 = db.fetchStrongs(code: "G0025")
        XCTAssertNotNil(strongG25)
        XCTAssertEqual(strongG25?.code, "G25")
        XCTAssertFalse(strongG25?.definition.isEmpty ?? true)
    }

    func testUserPersistenceAndModularRVR1960JSONImport() throws {
        let store = try UserDataStore(customDirectory: tempDir)

        let fav = FavoriteItem(
            id: "fav-test",
            vid: 43003016,
            book: 43,
            chapter: 3,
            verse: 16,
            versionId: "RV1909",
            verseText: "Porque de tal manera amó Dios al mundo...",
            collectionId: nil,
            tags: ["amor", "salvación"],
            comment: "Versículo clave",
            highlightColor: "#DFB054",
            createdAt: 1000,
            updatedAt: 1000
        )
        try store.saveFavorite(fav)
        let fetched = store.fetchFavorites(searchQuery: "salvacion")
        XCTAssertEqual(fetched.count, 1)

        // Probar importación JSON local (ejemplo RVR1960)
        let jsonSample = """
        {
          "translation": "Reina-Valera 1960",
          "short_name": "RVR1960",
          "language": "es",
          "books": [
            {
              "id": 1,
              "chapters": [
                {
                  "chapter": 1,
                  "verses": [
                    { "verse": 1, "text": "En el principio creó Dios los cielos y la tierra." }
                  ]
                }
              ]
            }
          ]
        }
        """.data(using: .utf8)!

        let parsed = try TranslationImporter.parseJSONModule(
            data: jsonSample,
            fallbackName: "Reina-Valera 1960",
            customCode: "RVR1960",
            language: "es"
        )
        XCTAssertEqual(parsed.version.id, "RVR1960")
        XCTAssertEqual(parsed.verses.count, 1)
    }
}
