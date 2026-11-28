import Foundation

// MARK: - Canonical Book & Verse Reference

struct BibleBook: Identifiable, Hashable, Codable {
    let id: Int              // 1...66
    let osis: String
    let testament: Int       // 1 = AT, 2 = NT
    let chapters: Int
    let nameES: String
    let nameEN: String
    let abbrES: String
    let summaryES: String

    var testamentTitle: String {
        testament == 1 ? "Antiguo Testamento" : "Nuevo Testamento"
    }
}

struct BibleVersion: Identifiable, Hashable, Codable {
    let id: String
    let name: String
    let shortName: String
    let language: String
    let license: String
    let sourceInfo: String
    let isBundled: Bool

    var languageDisplayName: String {
        switch language.lowercased() {
        case "es": return "Español"
        case "grc": return "Griego"
        case "heb": return "Hebreo"
        default: return language.uppercased()
        }
    }
}

struct BibleVerse: Identifiable, Hashable {
    let id: Int              // vid: book * 1_000_000 + chapter * 1_000 + verse
    let versionId: String
    let book: Int
    let chapter: Int
    let verse: Int
    let text: String

    static func makeVID(book: Int, chapter: Int, verse: Int) -> Int {
        book * 1_000_000 + chapter * 1_000 + verse
    }

    static func parseVID(_ vid: Int) -> (book: Int, chapter: Int, verse: Int) {
        let book = vid / 1_000_000
        let rem = vid % 1_000_000
        let chapter = rem / 1_000
        let verse = rem % 1_000
        return (book, chapter, verse)
    }
}

struct BibleReference: Hashable, Codable {
    let book: Int
    let chapter: Int
    let verseStart: Int?
    let verseEnd: Int?

    var vidStart: Int {
        BibleVerse.makeVID(book: book, chapter: chapter, verse: verseStart ?? 1)
    }
}

// MARK: - Interlinear & Greek-Spanish Lexicon

struct InterlinearToken: Identifiable, Hashable {
    var id: String { "\(vid)-\(seq)" }
    let vid: Int
    let seq: Int
    let lang: Int            // 1 = Hebrew, 2 = Greek
    let word: String
    let translit: String
    let strongs: String
    let morph: String
    let gloss: String        // Exact Spanish literal gloss
    let esAligned: String    // RV1909 word alignment

    var isHebrew: Bool { lang == 1 }
    var isGreek: Bool { lang == 2 }

    var primarySpanishMeaning: String {
        if !gloss.isEmpty { return gloss }
        if !esAligned.isEmpty { return esAligned }
        return "—"
    }

    var displayTranslit: String {
        if !translit.isEmpty { return translit }
        return HebrewGreekTransliterator.transliterate(word, isHebrew: isHebrew)
    }
}

struct StrongsEntry: Identifiable, Hashable {
    var id: String { code }
    let code: String
    let testament: Int       // 1 = Hebrew, 2 = Greek
    let lemma: String
    let translit: String
    let pronunciation: String
    let derivation: String
    let definition: String   // Spanish meanings
    let kjvDef: String       // Spanish RV1909 usages

    var languageLabel: String {
        testament == 1 ? "Hebreo Bíblico" : "Griego Koiné"
    }
}

struct ConcordanceHit: Identifiable, Hashable {
    var id: Int { vid }
    let vid: Int
    let book: Int
    let chapter: Int
    let verse: Int
    let bookNameES: String
    let text: String
    let matchedWord: String
}

struct CrossReferenceItem: Identifiable, Hashable {
    var id: String { "\(fromVID)-\(toVID)-\(toEndVID)" }
    let fromVID: Int
    let toVID: Int
    let toEndVID: Int
    let votes: Int
    let targetBookNameES: String
    let targetBook: Int
    let targetChapter: Int
    let targetVerse: Int
    let targetEndVerse: Int
    let previewText: String

    var formattedRef: String {
        if targetEndVerse > targetVerse {
            return "\(targetBookNameES) \(targetChapter):\(targetVerse)-\(targetEndVerse)"
        }
        return "\(targetBookNameES) \(targetChapter):\(targetVerse)"
    }
}

struct SearchResultItem: Identifiable, Hashable {
    var id: String { "\(versionId)-\(vid)" }
    let versionId: String
    let vid: Int
    let book: Int
    let chapter: Int
    let verse: Int
    let bookNameES: String
    let text: String
    let matchedTermsCount: Int
    let totalTermsCount: Int

    var referenceString: String {
        "\(bookNameES) \(chapter):\(verse)"
    }

    var isFullMatch: Bool {
        totalTermsCount == 0 || matchedTermsCount >= totalTermsCount
    }
}

struct ComparisonRow: Identifiable, Hashable {
    var id: String { "\(version.id)-\(vid)" }
    let version: BibleVersion
    let vid: Int
    let text: String
}

struct DictionaryEntry: Identifiable, Hashable, Codable {
    let id: String
    let term: String
    let category: String
    let summary: String
    let references: [String]
}
