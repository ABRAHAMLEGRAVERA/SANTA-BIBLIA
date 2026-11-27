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

    func testCoreDatabaseDecompressionAndQueries() throws {
        let db = try BibleDatabaseManager(customSupportDirectory: tempDir)
        XCTAssertEqual(db.books.count, 66)
        XCTAssertGreaterThanOrEqual(db.versions.count, 3)

        let john3 = db.fetchChapter(versionId: "RV1909", book: 43, chapter: 3)
        XCTAssertEqual(john3.count, 36)
        let jn316 = john3.first { $0.verse == 16 }
        XCTAssertNotNil(jn316)
        XCTAssertTrue(jn316!.text.contains("amó Dios al mundo"))

        let searchHits = db.searchVerses(query: "amor", versionIds: ["RV1909"], limit: 20)
        XCTAssertFalse(searchHits.isEmpty)

        let tokens = db.fetchInterlinearTokens(vid: BibleVerse.makeVID(book: 43, chapter: 3, verse: 16))
        XCTAssertFalse(tokens.isEmpty)
        XCTAssertTrue(tokens.contains { $0.strongs == "G25" })

        let strongG25 = db.fetchStrongs(code: "G0025")
        XCTAssertNotNil(strongG25)
        XCTAssertEqual(strongG25?.code, "G25")

        let xrefs = db.fetchCrossReferences(forVID: BibleVerse.makeVID(book: 43, chapter: 3, verse: 16), versionId: "RV1909")
        XCTAssertFalse(xrefs.isEmpty)
    }

    func testUserPersistenceAndModularJSONImport() throws {
        let store = try UserDataStore(customDirectory: tempDir)
        XCTAssertGreaterThanOrEqual(store.fetchCollections().count, 7)

        let fav = FavoriteItem(
            id: "fav-test",
            vid: 43003016,
            book: 43,
            chapter: 3,
            verse: 16,
            versionId: "RV1909",
            verseText: "Porque de tal manera amó Dios al mundo...",
            collectionId: "col-promesas",
            tags: ["amor", "salvación"],
            comment: "Versículo clave",
            highlightColor: "#D9B45A",
            createdAt: 1000,
            updatedAt: 1000
        )
        try store.saveFavorite(fav)
        let fetched = store.fetchFavorites(searchQuery: "salvacion")
        XCTAssertEqual(fetched.count, 1)

        // Probar importación JSON modular
        let jsonSample = """
        {
          "translation": "Traducción de Prueba",
          "short_name": "PRUEBA",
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
            fallbackName: "Prueba",
            customCode: "PRUEBA",
            language: "es"
        )
        XCTAssertEqual(parsed.version.id, "PRUEBA")
        XCTAssertEqual(parsed.verses.count, 1)
    }
}
