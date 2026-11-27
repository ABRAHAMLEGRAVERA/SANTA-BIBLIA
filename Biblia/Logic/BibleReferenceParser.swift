import Foundation

enum BibleReferenceParser {
    static func normalizeKey(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es_ES"))
            .replacingOccurrences(of: ".", with: "")
            .replacingOccurrences(of: ",", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
    }

    static func parse(_ rawQuery: String, books: [BibleBook]) -> BibleReference? {
        let trimmed = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // Patrón: [libro] [capítulo] ([: .] [versículoInicio] (- [versículoFin])?)?
        let pattern = #"^(.+?)\s+(\d+)(?:[:.](\d+)(?:\s*-\s*(\d+))?)?$"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)),
              let bookRange = Range(match.range(at: 1), in: trimmed),
              let chapRange = Range(match.range(at: 2), in: trimmed)
        else {
            // Intentar coincidencia directa solo por nombre de libro -> capítulo 1
            if let book = findBook(matching: trimmed, in: books) {
                return BibleReference(book: book.id, chapter: 1, verseStart: nil, verseEnd: nil)
            }
            return nil
        }

        let bookText = String(trimmed[bookRange])
        guard let book = findBook(matching: bookText, in: books),
              let rawChapter = Int(trimmed[chapRange]), rawChapter >= 1
        else {
            return nil
        }

        let clampedChapter = min(rawChapter, book.chapters)
        var verseStart: Int?
        var verseEnd: Int?

        if let v1Range = Range(match.range(at: 3), in: trimmed),
           let v1 = Int(trimmed[v1Range]), v1 >= 1 {
            verseStart = v1
            if let v2Range = Range(match.range(at: 4), in: trimmed),
               let v2 = Int(trimmed[v2Range]), v2 >= v1 {
                verseEnd = v2
            }
        }

        return BibleReference(
            book: book.id,
            chapter: clampedChapter,
            verseStart: verseStart,
            verseEnd: verseEnd
        )
    }

    static func findBook(matching query: String, in books: [BibleBook]) -> BibleBook? {
        let norm = normalizeKey(query)
        guard !norm.isEmpty else { return nil }

        // Aliases comunes en español e inglés para acceso rápido
        if let aliasId = commonAliases[norm], let found = books.first(where: { $0.id == aliasId }) {
            return found
        }

        // Coincidencia exacta
        for book in books {
            if normalizeKey(book.nameES) == norm
                || normalizeKey(book.nameEN) == norm
                || normalizeKey(book.abbrES) == norm
                || normalizeKey(book.osis) == norm {
                return book
            }
        }

        // Coincidencia por prefijo (mínimo 2 caracteres)
        if norm.count >= 2 {
            if let prefixMatch = books.first(where: {
                normalizeKey($0.nameES).hasPrefix(norm)
                    || normalizeKey($0.nameEN).hasPrefix(norm)
                    || normalizeKey($0.abbrES).hasPrefix(norm)
            }) {
                return prefixMatch
            }
        }

        return nil
    }

    private static let commonAliases: [String: Int] = [
        "gn": 1, "gen": 1, "genesis": 1,
        "ex": 2, "exo": 2, "exodo": 2,
        "lv": 3, "lev": 3, "levitico": 3,
        "nm": 4, "num": 4, "numeros": 4,
        "dt": 5, "deut": 5, "deuteronomio": 5,
        "jos": 6, "josue": 6,
        "jue": 7, "jueces": 7,
        "rt": 8, "rut": 8,
        "1s": 9, "1 s": 9, "1sam": 9, "1 sam": 9, "1 samuel": 9,
        "2s": 10, "2 s": 10, "2sam": 10, "2 sam": 10, "2 samuel": 10,
        "1r": 11, "1 r": 11, "1rey": 11, "1 reyes": 11, "1kgs": 11,
        "2r": 12, "2 r": 12, "2rey": 12, "2 reyes": 12, "2kgs": 12,
        "1cr": 13, "1 cr": 13, "1 cronicas": 13,
        "2cr": 14, "2 cr": 14, "2 cronicas": 14,
        "esd": 15, "esdras": 15,
        "neh": 16, "nehemias": 16,
        "est": 17, "ester": 17,
        "jb": 18, "job": 18,
        "sal": 19, "salmo": 19, "salmos": 19, "ps": 19, "psalm": 19, "psalms": 19,
        "pr": 20, "prov": 20, "proverbios": 20,
        "ec": 21, "ecl": 21, "eclesiastes": 21,
        "cnt": 22, "cant": 22, "cantares": 22, "cantar de los cantares": 22,
        "is": 23, "isa": 23, "isaias": 23,
        "jr": 24, "jer": 24, "jeremias": 24,
        "lm": 25, "lam": 25, "lamentaciones": 25,
        "ez": 26, "eze": 26, "ezequiel": 26,
        "dn": 27, "dan": 27, "daniel": 27,
        "os": 28, "oseas": 28,
        "jl": 29, "joel": 29,
        "am": 30, "amos": 30,
        "abd": 31, "abdias": 31,
        "jon": 32, "jonas": 32,
        "mi": 33, "miq": 33, "miqueas": 33,
        "nah": 34, "nahum": 34,
        "hab": 35, "habacuc": 35,
        "sof": 36, "sofonias": 36,
        "hag": 37, "hageo": 37,
        "zac": 38, "zacarias": 38,
        "mal": 39, "malaquias": 39,
        "mt": 40, "mat": 40, "mateo": 40,
        "mr": 41, "mc": 41, "mar": 41, "marcos": 41,
        "lc": 42, "luc": 42, "lucas": 42,
        "jn": 43, "jua": 43, "juan": 43, "john": 43,
        "hch": 44, "hechos": 44, "acts": 44,
        "ro": 45, "rm": 45, "rom": 45, "romanos": 45,
        "1co": 46, "1 co": 46, "1cor": 46, "1 cor": 46, "1 corintios": 46,
        "2co": 47, "2 co": 47, "2cor": 47, "2 cor": 47, "2 corintios": 47,
        "ga": 48, "gal": 48, "galatas": 48,
        "ef": 49, "efesios": 49, "eph": 49,
        "fil": 50, "flp": 50, "filipenses": 50, "phil": 50,
        "col": 51, "colosenses": 51,
        "1ts": 52, "1 ts": 52, "1tes": 52, "1 tesalonicenses": 52,
        "2ts": 53, "2 ts": 53, "2tes": 53, "2 tesalonicenses": 53,
        "1ti": 54, "1 ti": 54, "1tim": 54, "1 timoteo": 54,
        "2ti": 55, "2 ti": 55, "2tim": 55, "2 timoteo": 55,
        "tit": 56, "tito": 56,
        "flm": 57, "filemon": 57,
        "he": 58, "heb": 58, "hebreos": 58,
        "stg": 59, "sant": 59, "santiago": 59,
        "1p": 60, "1 p": 60, "1pe": 60, "1ped": 60, "1 pedro": 60,
        "2p": 61, "2 p": 61, "2pe": 61, "2ped": 61, "2 pedro": 61,
        "1jn": 62, "1 jn": 62, "1 juan": 62,
        "2jn": 63, "2 jn": 63, "2 juan": 63,
        "3jn": 64, "3 jn": 64, "3 juan": 64,
        "jud": 65, "judas": 65,
        "ap": 66, "apoc": 66, "apocalipsis": 66, "rev": 66
    ]
}
