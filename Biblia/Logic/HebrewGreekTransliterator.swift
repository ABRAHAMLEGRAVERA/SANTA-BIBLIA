import Foundation

enum HebrewGreekTransliterator {
    static func transliterate(_ text: String, isHebrew: Bool) -> String {
        if isHebrew {
            return transliterateHebrew(text)
        } else {
            return transliterateGreek(text)
        }
    }

    static func transliterateGreek(_ input: String) -> String {
        // Descomponer en NFD para inspeccionar espíritu áspero (U+0314) y diacríticos
        let decomposed = input.decomposedStringWithCanonicalMapping
        var result = ""
        let scalars = Array(decomposed.unicodeScalars)
        var i = 0

        while i < scalars.count {
            let s = scalars[i]
            let v = s.value

            // Omitir marcas diacríticas combinantes excepto espíritu áspero / iota suscrita
            if v >= 0x0300 && v <= 0x036F {
                i += 1
                continue
            }

            // Verificar dígrafos y espíritu áspero siguiente
            var hasRoughBreathing = false
            var hasIotaSubscript = false
            var j = i + 1
            while j < scalars.count && scalars[j].value >= 0x0300 && scalars[j].value <= 0x036F {
                if scalars[j].value == 0x0314 { hasRoughBreathing = true }
                if scalars[j].value == 0x0345 { hasIotaSubscript = true }
                j += 1
            }

            let nextBase: UnicodeScalar? = (j < scalars.count) ? scalars[j] : nil
            let lower = String(s).lowercased()

            // Dígrafos γγ, γκ, γξ, γχ
            if lower == "γ", let nb = nextBase {
                let nbLower = String(nb).lowercased()
                if nbLower == "γ" || nbLower == "κ" || nbLower == "ξ" || nbLower == "χ" {
                    result.append(isUppercaseScalar(s) ? "N" : "n")
                    i += 1
                    continue
                }
            }

            var mapped = greekMap[lower] ?? String(s)
            if hasRoughBreathing {
                if mapped.lowercased() == "r" {
                    mapped = isUppercaseScalar(s) ? "Rh" : "rh"
                } else {
                    mapped = (isUppercaseScalar(s) ? "H" : "h") + mapped.lowercased()
                }
            } else if isUppercaseScalar(s) && mapped.count >= 1 {
                mapped = mapped.prefix(1).uppercased() + mapped.dropFirst()
            }

            result.append(mapped)
            if hasIotaSubscript {
                result.append("i")
            }
            i += 1
        }
        return result
    }

    static func transliterateHebrew(_ input: String) -> String {
        let scalars = Array(input.unicodeScalars)
        var out = ""
        for s in scalars {
            let v = s.value
            // Cantilación hebrea (0591..05AF) y maqaf/puntuación menor
            if v >= 0x0591 && v <= 0x05AF { continue }
            if v == 0x05BE { out.append("-"); continue }
            if v == 0x05C0 || v == 0x05C3 { continue }
            if let mapped = hebrewMap[v] {
                out.append(mapped)
            } else if v >= 0x0590 && v <= 0x05FF {
                continue
            } else {
                out.append(Character(s))
            }
        }
        return out
    }

    private static func isUppercaseScalar(_ s: UnicodeScalar) -> Bool {
        CharacterSet.uppercaseLetters.contains(s)
    }

    private static let greekMap: [String: String] = [
        "α": "a", "β": "b", "γ": "g", "δ": "d", "ε": "e",
        "ζ": "z", "η": "ē", "θ": "th", "ι": "i", "κ": "k",
        "λ": "l", "μ": "m", "ν": "n", "ξ": "x", "ο": "o",
        "π": "p", "ρ": "r", "σ": "s", "ς": "s", "τ": "t",
        "υ": "y", "φ": "ph", "χ": "ch", "ψ": "ps", "ω": "ō"
    ]

    private static let hebrewMap: [UInt32: String] = [
        // Consonantes
        0x05D0: "ʼ",  0x05D1: "b",  0x05D2: "g",  0x05D3: "d",
        0x05D4: "h",  0x05D5: "w",  0x05D6: "z",  0x05D7: "ḥ",
        0x05D8: "ṭ",  0x05D9: "y",  0x05DA: "k",  0x05DB: "k",
        0x05DC: "l",  0x05DD: "m",  0x05DE: "m",  0x05DF: "n",
        0x05E0: "n",  0x05E1: "s",  0x05E2: "ʻ",  0x05E3: "p",
        0x05E4: "p",  0x05E5: "ṣ",  0x05E6: "ṣ",  0x05E7: "q",
        0x05E8: "r",  0x05E9: "sh", 0x05EA: "t",
        // Vocales (Niqqud)
        0x05B0: "e",  0x05B1: "ĕ",  0x05B2: "ă",  0x05B3: "ŏ",
        0x05B4: "i",  0x05B5: "ē",  0x05B6: "e",  0x05B7: "a",
        0x05B8: "ā",  0x05B9: "ō",  0x05BA: "ō",  0x05BB: "u",
        0x05BC: "",   0x05C1: "",   0x05C2: ""
    ]
}
