import Foundation

enum BiblicalDictionaryData {
    static let entries: [DictionaryEntry] = [
        DictionaryEntry(
            id: "dict-agape",
            term: "Ágape (Ἀγάπη)",
            category: "Léxico Griego",
            summary: "Término griego (Strong G26 / verbo G25 ἀγαπάω) empleado en el Nuevo Testamento para expresar amor abnegado, voluntario y de pacto, especialmente el amor de Dios hacia el mundo y entre los creyentes.",
            references: ["Juan 3:16", "Romanos 5:8", "1 Corintios 13:4", "1 Juan 4:8"]
        ),
        DictionaryEntry(
            id: "dict-charis",
            term: "Gracia (Χάρις)",
            category: "Teología Bíblica",
            summary: "En griego χάρις (Strong G5485); favor inmerecido y don gratuito de Dios en Cristo para salvación y fortalecimiento espiritual. En el Antiguo Testamento corresponde frecuentemente al hebreo חֵן (chen, H2580).",
            references: ["Efesios 2:8", "Romanos 3:24", "2 Corintios 12:9", "Tito 2:11"]
        ),
        DictionaryEntry(
            id: "dict-hesed",
            term: "Misericordia / Amor leal (חֶסֶד)",
            category: "Léxico Hebreo",
            summary: "Término hebreo hesed (Strong H2617). Designa la fidelidad constante, bondad y lealtad de pacto de Dios hacia su pueblo.",
            references: ["Salmos 23:6", "Salmos 136:1", "Lamentaciones 3:22", "Miqueas 6:8"]
        ),
        DictionaryEntry(
            id: "dict-pistis",
            term: "Fe (Πίστις)",
            category: "Teología Bíblica",
            summary: "En griego πίστις (Strong G4102); confianza firme, persuasión y fidelidad en Dios y en su promesa revelada en Jesucristo.",
            references: ["Romanos 1:17", "Gálatas 2:20", "Hebreos 11:1", "Efesios 2:8"]
        ),
        DictionaryEntry(
            id: "dict-dikaiosyne",
            term: "Justicia / Justificación (Δικαιοσύνη)",
            category: "Teología Bíblica",
            summary: "En griego δικαιοσύνη (Strong G1343) y hebreo צְדָקָה (tsedaqah, H6666). Rectitud conforme al carácter de Dios y declaración de rectitud otorgada por fe en Cristo.",
            references: ["Romanos 3:21", "Romanos 5:1", "2 Corintios 5:21", "Filipenses 3:9"]
        ),
        DictionaryEntry(
            id: "dict-hagiasmos",
            term: "Santificación (Ἁγιασμός)",
            category: "Vida Cristiana",
            summary: "En griego ἁγιασμός (Strong G38), derivado de ἅγιος (santo/apartado, G40). Consagración a Dios y transformación moral progresiva obrada por el Espíritu Santo.",
            references: ["Juan 17:17", "1 Tesalonicenses 4:3", "Hebreos 12:14", "1 Pedro 1:15"]
        ),
        DictionaryEntry(
            id: "dict-ekklesia",
            term: "Iglesia (Ἐκκλησία)",
            category: "Eclesiología",
            summary: "En griego ἐκκλησία (Strong G1577): asamblea o congregación convocada. En el Nuevo Testamento designa tanto a las congregaciones locales como al cuerpo universal de los creyentes en Cristo.",
            references: ["Mateo 16:18", "Hechos 2:47", "Efesios 1:22", "Colosenses 1:18"]
        ),
        DictionaryEntry(
            id: "dict-logos",
            term: "Verbo / Palabra (Λόγος)",
            category: "Léxico Griego",
            summary: "En griego λόγος (Strong G3056). Palabra declarada, razón o mensaje; en el prólogo del Evangelio de Juan designa al Hijo eterno como revelación plena de Dios.",
            references: ["Juan 1:1", "Juan 1:14", "Hebreos 4:12", "Apocalipsis 19:13"]
        ),
        DictionaryEntry(
            id: "dict-pneuma",
            term: "Espíritu (Πνεῦμα / רוּחַ)",
            category: "Léxico Bíblico",
            summary: "Griego πνεῦμα (Strong G4151) y hebreo ruach (Strong H7307): aliento, viento o espíritu. Se aplica al Espíritu Santo, al aliento de vida y al espíritu humano.",
            references: ["Génesis 1:2", "Juan 3:5", "Hechos 1:8", "Gálatas 5:22"]
        ),
        DictionaryEntry(
            id: "dict-berit",
            term: "Pacto / Alianza (בְּרִית / Διαθήκη)",
            category: "Historia Bíblica",
            summary: "Hebreo berit (Strong H1285) y griego διαθήκη (Strong G1242). Acuerdo o compromiso solemne establecido por Dios con Noé, Abraham, Israel en el Sinaí, David y el Nuevo Pacto en Cristo.",
            references: ["Génesis 15:18", "Jeremías 31:31", "Lucas 22:20", "Hebreos 8:6"]
        ),
        DictionaryEntry(
            id: "dict-metanoia",
            term: "Arrepentimiento (Μετάνοια)",
            category: "Salvación",
            summary: "En griego μετάνοια (Strong G3341), literalmente cambio de mente y propósito que se traduce en volverse del pecado hacia Dios.",
            references: ["Mateo 4:17", "Hechos 2:38", "Hechos 3:19", "2 Corintios 7:10"]
        ),
        DictionaryEntry(
            id: "dict-shalom",
            term: "Paz (שָׁלוֹם / Εἰρήνη)",
            category: "Léxico Bíblico",
            summary: "Hebreo shalom (Strong H7965) y griego εἰρήνη (Strong G1515): integridad, bienestar pleno y reconciliación con Dios.",
            references: ["Números 6:26", "Isaías 9:6", "Juan 14:27", "Romanos 5:1"]
        ),
        DictionaryEntry(
            id: "dict-evangelio",
            term: "Evangelio (Εὐαγγέλιον)",
            category: "Salvación",
            summary: "En griego εὐαγγέλιον (Strong G2098): buena noticia. Proclamación de la muerte redentora y resurrección de Jesucristo para salvación.",
            references: ["Marcos 1:15", "Romanos 1:16", "1 Corintios 15:1", "Efesios 1:13"]
        ),
        DictionaryEntry(
            id: "dict-septuaginta",
            term: "Septuaginta (LXX)",
            category: "Glosario Textual",
            summary: "Traducción antigua del Antiguo Testamento del hebreo al griego koiné realizada en Alejandría entre los siglos III y II a. C., ampliamente citada en el Nuevo Testamento.",
            references: ["Lucas 4:18", "Hechos 8:32"]
        ),
        DictionaryEntry(
            id: "dict-texto-masoretico",
            term: "Texto Masorético (Códice de Leningrado)",
            category: "Glosario Textual",
            summary: "Transmisión hebrea tradicional del Antiguo Testamento preservada por los masoretas con vocalización (niqqud) y acentos de cantilación. El Códice de Leningrado (c. 1008 d. C.) es la base de ediciones críticas como la utilizada en el módulo interlineal.",
            references: ["Génesis 1:1", "Salmos 119:105"]
        ),
        DictionaryEntry(
            id: "dict-strong",
            term: "Numeración de Strong",
            category: "Glosario Textual",
            summary: "Índice léxico creado por James Strong (1890) que asigna un número único a cada raíz hebrea/aramea (H1–H8674) y griega (G1–G5624) para facilitar la consulta de concordancias.",
            references: ["2 Timoteo 2:15", "Salmos 119:18"]
        )
    ]

    static func search(_ query: String) -> [DictionaryEntry] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return entries }
        let norm = trimmed.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es_ES"))
        return entries.filter { entry in
            let hay = (entry.term + " " + entry.category + " " + entry.summary)
                .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es_ES"))
            return hay.contains(norm)
        }
    }
}
