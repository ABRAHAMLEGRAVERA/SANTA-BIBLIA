import Foundation
import SwiftUI

@MainActor
final class BibliaViewModel: ObservableObject {
    // MARK: - Core Services
    private var dbManager: BibleDatabaseManager?
    private var userStore: UserDataStore?

    // MARK: - Lifecycle & Status
    @Published var isReady: Bool = false
    @Published var startupError: String?
    @Published var statusBanner: String?

    // MARK: - Navigation & Workspace (5 Bottom Tabs)
    @Published var activeSection: AppWorkspaceSection = .reader
    @Published var isPulpitFullscreen: Bool = false
    @Published var isQuickNavPresented: Bool = false

    // MARK: - Reading State (Single Active Spanish Bible)
    @Published var settings: AppSettings = AppSettings()
    @Published var books: [BibleBook] = []
    @Published var versions: [BibleVersion] = []

    @Published var currentBookId: Int = 43
    @Published var currentChapter: Int = 3
    @Published var highlightedVerse: Int? = 16
    @Published var currentVerses: [BibleVerse] = []
    @Published var selectedVerses: Set<Int> = []

    // MARK: - Interlinear Split-Screen State (Top Bar Toggle)
    @Published var isInterlinearActive: Bool = false
    @Published var chapterInterlinearTokens: [Int: [InterlinearToken]] = [:]
    @Published var interlinearHighlightedTokenIds: Set<String> = []
    @Published var interlinearHighlightedSpanishWord: InterlinearSpanishWordSelection?
    @Published var interlinearPopupToken: InterlinearToken?
    @Published var interlinearPopupStrongs: StrongsEntry?
    @Published var interlinearPopupMorph: String = ""
    @Published var interlinearScrollTargetVerse: Int?

    // MARK: - Greek → Spanish Dictionary State
    @Published var dictionaryQuery: String = ""
    @Published var dictionaryResults: [StrongsEntry] = []
    @Published var selectedDictionaryEntry: StrongsEntry?
    @Published var dictionaryConcordanceCount: Int = 0
    @Published var dictionaryConcordanceHits: [ConcordanceHit] = []

    // MARK: - Search State
    @Published var searchQuery: String = ""
    @Published var searchTestamentFilter: Int = 0 // 0=Todos, 1=AT, 2=NT
    @Published var searchBookFilter: Int = 0      // 0=Todos
    @Published var searchResults: [SearchResultItem] = []
    @Published var detectedReference: BibleReference?
    @Published var searchPageOffset: Int = 0
    @Published var canLoadMoreSearch: Bool = false

    // MARK: - User Favorites & History
    @Published var collections: [StudyCollection] = []
    @Published var favorites: [FavoriteItem] = []
    @Published var bookmarks: [BookmarkItem] = []
    @Published var notes: [StudyNote] = []
    @Published var history: [ReadingHistoryEntry] = []

    // MARK: - Bounded Caches (iPad Air 2 2GB RAM optimization)
    private var chapterCache: [String: [BibleVerse]] = [:]
    private var cacheOrder: [String] = []
    private let maxCachedChapters = 8

    private var interlinearChapterCache: [String: [Int: [InterlinearToken]]] = [:]
    private var interlinearCacheOrder: [String] = []
    private let maxCachedInterlinearChapters = 4

    init() {
        bootstrap()
    }

    func bootstrap() {
        isReady = false
        startupError = nil

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            do {
                let db = try BibleDatabaseManager()
                let store = try UserDataStore()
                let loadedSettings = store.loadSettings()
                let loadedBooks = db.books
                let loadedVersions = db.versions

                var safeVersion = loadedSettings.defaultVersionId
                if !loadedVersions.contains(where: { $0.id == safeVersion }) {
                    safeVersion = loadedVersions.first?.id ?? "RV1909"
                }

                let safeBook = max(1, min(66, loadedSettings.lastBook))
                let maxCh = loadedBooks.first(where: { $0.id == safeBook })?.chapters ?? 1
                let safeChapter = max(1, min(maxCh, loadedSettings.lastChapter))
                let initialVerses = db.fetchChapter(versionId: safeVersion, book: safeBook, chapter: safeChapter)
                let initialDict = db.searchGreekDictionary(query: "", limit: 80)

                let cols = store.fetchCollections()
                let favs = store.fetchFavorites()
                let bms = store.fetchBookmarks()
                let nts = store.fetchNotes()
                let hist = store.fetchHistory()

                DispatchQueue.main.async {
                    guard let self = self else { return }
                    self.dbManager = db
                    self.userStore = store
                    var updatedSettings = loadedSettings
                    updatedSettings.defaultVersionId = safeVersion
                    self.settings = updatedSettings
                    self.books = loadedBooks
                    self.versions = loadedVersions
                    self.currentBookId = safeBook
                    self.currentChapter = safeChapter
                    self.highlightedVerse = loadedSettings.lastVerse
                    self.currentVerses = initialVerses
                    self.dictionaryResults = initialDict
                    self.selectedDictionaryEntry = initialDict.first
                    self.collections = cols
                    self.favorites = favs
                    self.bookmarks = bms
                    self.notes = nts
                    self.history = hist
                    self.isReady = true
                    if let firstDict = initialDict.first {
                        self.loadDictionaryDetails(for: firstDict)
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    self?.startupError = error.localizedDescription
                }
            }
        }
    }

    func handleMemoryWarning() {
        chapterCache.removeAll()
        cacheOrder.removeAll()
        interlinearChapterCache.removeAll()
        interlinearCacheOrder.removeAll()
        if dictionaryConcordanceHits.count > 20 {
            dictionaryConcordanceHits = Array(dictionaryConcordanceHits.prefix(20))
        }
    }

    // MARK: - Current Context Helpers

    var currentBook: BibleBook? {
        books.first { $0.id == currentBookId }
    }

    var currentVersion: BibleVersion? {
        versions.first { $0.id == settings.defaultVersionId }
    }

    var currentReferenceTitle: String {
        "\(currentBook?.nameES ?? "Libro") \(currentChapter)"
    }

    var currentTestament: Int {
        currentBook?.testament ?? 2
    }

    func bookName(for bookId: Int) -> String {
        books.first(where: { $0.id == bookId })?.nameES ?? "Libro \(bookId)"
    }

    func verseCount(book: Int, chapter: Int) -> Int {
        guard let db = dbManager else { return 50 }
        let count = db.fetchChapter(versionId: settings.defaultVersionId, book: book, chapter: chapter).count
        return max(1, count)
    }

    // MARK: - Navigation & Reading

    func navigateTo(book: Int, chapter: Int, verse: Int? = nil, versionId: String? = nil) {
        let clampedBook = max(1, min(66, book))
        let maxChap = books.first(where: { $0.id == clampedBook })?.chapters ?? 1
        let clampedChapter = max(1, min(maxChap, chapter))

        if let ver = versionId, versions.contains(where: { $0.id == ver }) {
            settings.defaultVersionId = ver
            userStore?.saveSettings(settings)
        }

        currentBookId = clampedBook
        currentChapter = clampedChapter
        selectedVerses.removeAll()
        clearInterlinearHighlights()
        loadCurrentChapter()

        if isInterlinearActive {
            loadInterlinearChapter()
        }

        let targetVerse = verse ?? 1
        highlightedVerse = verse
        interlinearScrollTargetVerse = verse

        settings.lastBook = clampedBook
        settings.lastChapter = clampedChapter
        settings.lastVerse = targetVerse
        userStore?.saveSettings(settings)

        userStore?.recordHistory(
            book: clampedBook,
            chapter: clampedChapter,
            verse: targetVerse,
            versionId: settings.defaultVersionId
        )
        history = userStore?.fetchHistory() ?? history
    }

    func switchTestament(_ testament: Int) {
        if testament == 1 && currentTestament != 1 {
            navigateTo(book: 1, chapter: 1, verse: 1) // Génesis 1
        } else if testament == 2 && currentTestament != 2 {
            navigateTo(book: 40, chapter: 1, verse: 1) // Mateo 1
        }
    }

    func switchVersion(_ versionId: String) {
        guard versions.contains(where: { $0.id == versionId }) else { return }
        settings.defaultVersionId = versionId
        userStore?.saveSettings(settings)
        loadCurrentChapter()
    }

    func nextChapter() {
        guard let book = currentBook else { return }
        if currentChapter < book.chapters {
            navigateTo(book: currentBookId, chapter: currentChapter + 1)
        } else if currentBookId < 66 {
            navigateTo(book: currentBookId + 1, chapter: 1)
        }
    }

    func previousChapter() {
        if currentChapter > 1 {
            navigateTo(book: currentBookId, chapter: currentChapter - 1)
        } else if currentBookId > 1 {
            let prevBookId = currentBookId - 1
            let prevMax = books.first(where: { $0.id == prevBookId })?.chapters ?? 1
            navigateTo(book: prevBookId, chapter: prevMax)
        }
    }

    func jumpToReferenceString(_ refString: String) {
        guard let ref = BibleReferenceParser.parse(refString, books: books) else { return }
        navigateTo(book: ref.book, chapter: ref.chapter, verse: ref.verseStart)
        activeSection = .reader
    }

    func persistReadingProgress() {
        settings.lastBook = currentBookId
        settings.lastChapter = currentChapter
        settings.lastVerse = highlightedVerse ?? 1
        userStore?.saveSettings(settings)
    }

    private func loadCurrentChapter() {
        guard let db = dbManager else { return }
        let key = "\(settings.defaultVersionId)-\(currentBookId)-\(currentChapter)"
        if let cached = chapterCache[key] {
            currentVerses = cached
            return
        }
        let fetched = db.fetchChapter(versionId: settings.defaultVersionId, book: currentBookId, chapter: currentChapter)
        chapterCache[key] = fetched
        cacheOrder.append(key)
        if cacheOrder.count > maxCachedChapters {
            let oldest = cacheOrder.removeFirst()
            chapterCache.removeValue(forKey: oldest)
        }
        currentVerses = fetched
    }

    // MARK: - Interlinear Mode (Top Bar Toggle + Synchronized Split-Screen)

    func toggleInterlinear() {
        isInterlinearActive.toggle()
        clearInterlinearHighlights()
        if isInterlinearActive {
            loadInterlinearChapter()
            interlinearScrollTargetVerse = highlightedVerse ?? selectedVerses.sorted().first ?? 1
        }
    }

    private func loadInterlinearChapter() {
        guard let db = dbManager else { return }
        let book = currentBookId
        let chapter = currentChapter
        let key = "\(book)-\(chapter)"

        if let cached = interlinearChapterCache[key] {
            chapterInterlinearTokens = cached
            return
        }

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let loaded = db.fetchInterlinearChapter(book: book, chapter: chapter)
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.interlinearChapterCache[key] = loaded
                self.interlinearCacheOrder.append(key)
                if self.interlinearCacheOrder.count > self.maxCachedInterlinearChapters {
                    let oldest = self.interlinearCacheOrder.removeFirst()
                    self.interlinearChapterCache.removeValue(forKey: oldest)
                }
                if self.currentBookId == book && self.currentChapter == chapter {
                    self.chapterInterlinearTokens = loaded
                }
            }
        }
    }

    func clearInterlinearHighlights() {
        interlinearHighlightedTokenIds.removeAll()
        interlinearHighlightedSpanishWord = nil
        interlinearPopupToken = nil
        interlinearPopupStrongs = nil
        interlinearPopupMorph = ""
    }

    func tapSpanishWordInInterlinear(verse: Int, wordIndex: Int, wordText: String, totalWordsInVerse: Int) {
        let selection = InterlinearSpanishWordSelection(verse: verse, wordIndex: wordIndex, wordText: wordText)
        interlinearHighlightedSpanishWord = selection
        interlinearPopupToken = nil
        highlightedVerse = verse

        let tokens = chapterInterlinearTokens[verse] ?? []
        guard !tokens.isEmpty else {
            interlinearHighlightedTokenIds.removeAll()
            return
        }

        let matchedIds = Self.matchSpanishWordToTokens(
            wordText: wordText,
            wordIndex: wordIndex,
            totalWordsInVerse: totalWordsInVerse,
            tokens: tokens
        )
        interlinearHighlightedTokenIds = matchedIds
    }

    func tapOriginalTokenInInterlinear(_ token: InterlinearToken) {
        let parsed = BibleVerse.parseVID(token.vid)
        let verseNum = parsed.verse
        highlightedVerse = verseNum
        interlinearHighlightedTokenIds = [token.id]

        // Iluminar también la palabra equivalente en la mitad superior (Español)
        if let spanishText = currentVerses.first(where: { $0.verse == verseNum })?.text {
            let tokens = chapterInterlinearTokens[verseNum] ?? []
            interlinearHighlightedSpanishWord = Self.matchTokenToSpanishWord(
                token: token,
                tokensInVerse: tokens,
                verseNumber: verseNum,
                spanishText: spanishText
            )
        } else {
            interlinearHighlightedSpanishWord = nil
        }

        // Mostrar cuadro emergente con el significado exacto en español
        interlinearPopupToken = token
        interlinearPopupStrongs = nil
        interlinearPopupMorph = ""

        guard let db = dbManager else { return }
        let strongsCode = token.strongs
        let morph = token.morph
        let isHeb = token.isHebrew

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let strongsEntry = strongsCode.isEmpty ? nil : db.fetchStrongs(code: strongsCode)
            let morphDesc = db.describeMorphology(code: morph, isHebrew: isHeb)
            DispatchQueue.main.async {
                guard let self = self, self.interlinearPopupToken?.id == token.id else { return }
                self.interlinearPopupStrongs = strongsEntry
                self.interlinearPopupMorph = morphDesc
            }
        }
    }

    func dismissInterlinearPopup() {
        interlinearPopupToken = nil
    }

    func openDictionaryForStrongs(_ code: String) {
        let normalized = BibleDatabaseManager.normalizeStrongsCode(code)
        guard !normalized.isEmpty else { return }
        interlinearPopupToken = nil
        dictionaryQuery = normalized
        activeSection = .study
        performDictionarySearch()
        if let direct = dbManager?.fetchStrongs(code: normalized) {
            selectDictionaryEntry(direct)
        }
    }

    // MARK: - Word Alignment Matching Helpers

    private static func normalizeAlignmentWord(_ raw: String) -> String {
        raw.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es"))
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .joined()
    }

    private static func alignmentWords(in text: String) -> [String] {
        text.components(separatedBy: .whitespacesAndNewlines)
            .map { normalizeAlignmentWord($0) }
            .filter { !$0.isEmpty }
    }

    private static let spanishStopWords: Set<String> = [
        "de", "el", "la", "los", "las", "un", "una", "unos", "unas",
        "y", "e", "o", "u", "a", "al", "del", "en", "por", "para",
        "con", "sin", "su", "sus", "se", "que", "es", "le", "les",
        "lo", "me", "te", "nos", "mi", "tu", "mas", "pero", "si", "no"
    ]

    private static func matchSpanishWordToTokens(
        wordText: String,
        wordIndex: Int,
        totalWordsInVerse: Int,
        tokens: [InterlinearToken]
    ) -> Set<String> {
        let query = normalizeAlignmentWord(wordText)
        guard !query.isEmpty, !tokens.isEmpty else { return [] }

        let relSpan = Double(wordIndex) / Double(max(1, totalWordsInVerse - 1))
        var scored: [(id: String, score: Int, alignedGroup: String)] = []

        for (idx, token) in tokens.enumerated() {
            let relTok = Double(idx) / Double(max(1, tokens.count - 1))
            let proximity = Int((1.0 - min(1.0, abs(relSpan - relTok))) * 25.0)

            let alignedWords = alignmentWords(in: token.esAligned)
            let glossWords = alignmentWords(in: token.gloss)

            var matchScore = 0
            if alignedWords.contains(query) {
                matchScore = 120
            } else if glossWords.contains(query) {
                matchScore = 95
            } else if query.count >= 4 {
                let prefix4 = String(query.prefix(4))
                if alignedWords.contains(where: { $0.count >= 4 && ($0.hasPrefix(prefix4) || query.hasPrefix(String($0.prefix(4)))) }) {
                    matchScore = 70
                } else if glossWords.contains(where: { $0.count >= 4 && ($0.hasPrefix(prefix4) || query.hasPrefix(String($0.prefix(4)))) }) {
                    matchScore = 55
                }
            } else if query.count >= 2 && (alignedWords.contains(where: { $0.hasPrefix(query) }) || glossWords.contains(where: { $0.hasPrefix(query) })) {
                matchScore = 45
            }

            if matchScore > 0 {
                scored.append((token.id, matchScore + proximity, token.esAligned))
            }
        }

        guard let best = scored.max(by: { $0.score < $1.score }) else {
            // Fallback por posición relativa si no hubo coincidencia léxica directa
            let approxIdx = min(tokens.count - 1, max(0, Int(round(relSpan * Double(max(0, tokens.count - 1))))))
            return [tokens[approxIdx].id]
        }

        // Si varios tokens consecutivos comparten la misma alineación exacta, iluminar todo el grupo
        var result: Set<String> = [best.id]
        if !best.alignedGroup.isEmpty {
            for item in scored where item.alignedGroup == best.alignedGroup && abs(item.score - best.score) <= 18 {
                result.insert(item.id)
            }
        }
        return result
    }

    private static func matchTokenToSpanishWord(
        token: InterlinearToken,
        tokensInVerse: [InterlinearToken],
        verseNumber: Int,
        spanishText: String
    ) -> InterlinearSpanishWordSelection? {
        let rawSpanishTokens = spanishText.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }
        guard !rawSpanishTokens.isEmpty else { return nil }

        let normalizedSpanish = rawSpanishTokens.map { normalizeAlignmentWord($0) }
        let alignedCandidates = alignmentWords(in: token.esAligned)
        let glossCandidates = alignmentWords(in: token.gloss)
        let allCandidates = alignedCandidates + glossCandidates

        let tokenIndex = tokensInVerse.firstIndex(where: { $0.id == token.id }) ?? 0
        let relTok = Double(tokenIndex) / Double(max(1, tokensInVerse.count - 1))

        var bestIndex: Int?
        var bestScore = 0

        for (wIdx, wNorm) in normalizedSpanish.enumerated() where !wNorm.isEmpty {
            let relSpan = Double(wIdx) / Double(max(1, normalizedSpanish.count - 1))
            let proximity = Int((1.0 - min(1.0, abs(relSpan - relTok))) * 25.0)
            var score = 0

            if alignedCandidates.contains(wNorm) {
                score = spanishStopWords.contains(wNorm) ? 65 : 120
            } else if glossCandidates.contains(wNorm) {
                score = spanishStopWords.contains(wNorm) ? 55 : 95
            } else if wNorm.count >= 4 {
                let p4 = String(wNorm.prefix(4))
                if allCandidates.contains(where: { $0.count >= 4 && $0.hasPrefix(p4) }) {
                    score = 70
                }
            }

            if score > 0 {
                let total = score + proximity
                if total > bestScore {
                    bestScore = total
                    bestIndex = wIdx
                }
            }
        }

        if let idx = bestIndex {
            return InterlinearSpanishWordSelection(verse: verseNumber, wordIndex: idx, wordText: rawSpanishTokens[idx])
        }
        return nil
    }

    // MARK: - Selection & 1-Tap Star Favorites

    func toggleVerseSelection(_ verseNumber: Int) {
        if selectedVerses.contains(verseNumber) {
            selectedVerses.remove(verseNumber)
        } else {
            selectedVerses.insert(verseNumber)
        }
        highlightedVerse = verseNumber
    }

    func clearSelection() {
        selectedVerses.removeAll()
    }

    func selectedVerseObjects() -> [BibleVerse] {
        let sortedNums = selectedVerses.sorted()
        return currentVerses.filter { sortedNums.contains($0.verse) }
    }

    func formattedSelectedTextAndReference() -> (text: String, reference: String, versionName: String) {
        let chosen = selectedVerseObjects()
        let firstFallback = highlightedVerse.flatMap { hv in currentVerses.first { $0.verse == hv } }
        let list = chosen.isEmpty ? (firstFallback.map { [$0] } ?? []) : chosen

        let bName = currentBook?.nameES ?? "Libro"
        let versionTitle = currentVersion?.name ?? settings.defaultVersionId

        guard let first = list.first else {
            return ("", "\(bName) \(currentChapter)", versionTitle)
        }

        let textBody: String
        if list.count == 1 {
            textBody = first.text
        } else {
            textBody = list.map { "\($0.verse) \($0.text)" }.joined(separator: " ")
        }

        let refLabel: String
        if list.count == 1 {
            refLabel = "\(bName) \(currentChapter):\(first.verse)"
        } else if let last = list.last {
            let nums = list.map { $0.verse }
            let isContiguous = zip(nums, nums.dropFirst()).allSatisfy { $1 == $0 + 1 }
            if isContiguous {
                refLabel = "\(bName) \(currentChapter):\(first.verse)-\(last.verse)"
            } else {
                refLabel = "\(bName) \(currentChapter):\(nums.map(String.init).joined(separator: ","))"
            }
        } else {
            refLabel = "\(bName) \(currentChapter)"
        }

        return (textBody, refLabel, versionTitle)
    }

    func isFavorite(vid: Int) -> Bool {
        favorites.contains { $0.vid == vid }
    }

    func toggleStarFavorite(verse: BibleVerse) {
        if let existing = favorites.first(where: { $0.vid == verse.id }) {
            try? userStore?.deleteFavorite(id: existing.id)
            favorites = userStore?.fetchFavorites() ?? favorites
            showBanner("Quitado de Favoritos")
        } else {
            let now = Date().timeIntervalSince1970
            let item = FavoriteItem(
                id: "fav-\(verse.id)",
                vid: verse.id,
                book: verse.book,
                chapter: verse.chapter,
                verse: verse.verse,
                versionId: verse.versionId,
                verseText: verse.text,
                collectionId: nil,
                tags: [],
                comment: "",
                highlightColor: "#DFB054",
                createdAt: now,
                updatedAt: now
            )
            try? userStore?.saveFavorite(item)
            favorites = userStore?.fetchFavorites() ?? favorites
            showBanner("Guardado en Favoritos ★")
        }
    }

    func addSelectionToFavorites(collectionId: String?, tags: [String], comment: String, highlightColor: String = "#DFB054") {
        let targets = selectedVerseObjects()
        let fallback = highlightedVerse.flatMap { hv in currentVerses.filter { $0.verse == hv } } ?? []
        let versesToSave = targets.isEmpty ? fallback : targets
        let now = Date().timeIntervalSince1970

        for v in versesToSave {
            let item = FavoriteItem(
                id: "fav-\(v.id)",
                vid: v.id,
                book: v.book,
                chapter: v.chapter,
                verse: v.verse,
                versionId: v.versionId,
                verseText: v.text,
                collectionId: collectionId,
                tags: tags,
                comment: comment,
                highlightColor: highlightColor,
                createdAt: now,
                updatedAt: now
            )
            try? userStore?.saveFavorite(item)
        }
        favorites = userStore?.fetchFavorites() ?? favorites
        showBanner("Guardado en Favoritos ★")
    }

    func deleteFavorite(id: String) {
        try? userStore?.deleteFavorite(id: id)
        favorites = userStore?.fetchFavorites() ?? favorites
    }

    // MARK: - Greek → Spanish Dictionary

    func performDictionarySearch() {
        guard let db = dbManager else { return }
        let q = dictionaryQuery
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let hits = db.searchGreekDictionary(query: q, limit: 80)
            DispatchQueue.main.async {
                guard let self = self, self.dictionaryQuery == q else { return }
                self.dictionaryResults = hits
                if let currentSelected = self.selectedDictionaryEntry,
                   hits.contains(where: { $0.code == currentSelected.code }) {
                    // Mantener selección actual
                } else if let first = hits.first {
                    self.selectDictionaryEntry(first)
                }
            }
        }
    }

    func selectDictionaryEntry(_ entry: StrongsEntry) {
        selectedDictionaryEntry = entry
        loadDictionaryDetails(for: entry)
    }

    private func loadDictionaryDetails(for entry: StrongsEntry) {
        guard let db = dbManager else { return }
        let code = entry.code
        let verId = settings.defaultVersionId
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let count = db.countConcordance(strongsCode: code)
            let hits = db.fetchConcordanceHits(strongsCode: code, versionId: verId, limit: 35)
            DispatchQueue.main.async {
                guard let self = self, self.selectedDictionaryEntry?.code == code else { return }
                self.dictionaryConcordanceCount = count
                self.dictionaryConcordanceHits = hits
            }
        }
    }

    // MARK: - Unordered & Equality Search

    func performSearch(reset: Bool = true) {
        guard let db = dbManager else { return }
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if query.isEmpty {
            searchResults = []
            detectedReference = nil
            canLoadMoreSearch = false
            return
        }

        if reset {
            searchPageOffset = 0
            detectedReference = BibleReferenceParser.parse(query, books: books)
        }

        let targetVersions = [settings.defaultVersionId]
        let bookFilter = searchBookFilter > 0 ? searchBookFilter : nil
        let testFilter = searchTestamentFilter > 0 ? searchTestamentFilter : nil
        let offset = searchPageOffset
        let pageSize = 60

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let hits = db.searchVerses(
                query: query,
                versionIds: targetVersions,
                bookFilter: bookFilter,
                testamentFilter: testFilter,
                limit: pageSize,
                offset: offset
            )
            DispatchQueue.main.async {
                guard let self = self else { return }
                if reset {
                    self.searchResults = hits
                } else {
                    self.searchResults.append(contentsOf: hits)
                }
                self.canLoadMoreSearch = hits.count == pageSize
                self.searchPageOffset = offset + hits.count
            }
        }
    }

    // MARK: - Settings & Local RVR1960 Import

    func updateSettings(_ mutate: (inout AppSettings) -> Void) {
        mutate(&settings)
        userStore?.saveSettings(settings)
    }

    func importTranslationFile(url: URL, customName: String?, customCode: String?, language: String) {
        guard let db = dbManager else { return }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            do {
                let imported = try TranslationImporter.importFile(
                    at: url,
                    into: db,
                    customName: customName,
                    customCode: customCode,
                    language: language
                )
                DispatchQueue.main.async {
                    guard let self = self else { return }
                    self.versions = db.versions
                    self.switchVersion(imported.id)
                    self.showBanner("Biblia \(imported.shortName) activada")
                }
            } catch {
                DispatchQueue.main.async {
                    self?.showBanner("Error al importar: \(error.localizedDescription)")
                }
            }
        }
    }

    func deleteImportedVersion(id: String) {
        guard let db = dbManager else { return }
        do {
            try db.deleteImportedVersion(id: id)
            versions = db.versions
            if settings.defaultVersionId == id {
                settings.defaultVersionId = versions.first?.id ?? "RV1909"
                userStore?.saveSettings(settings)
                loadCurrentChapter()
            }
            showBanner("Traducción eliminada")
        } catch {
            showBanner("No se pudo eliminar: \(error.localizedDescription)")
        }
    }

    func exportUserStudyBackupURL() -> URL? {
        struct BackupPayload: Codable {
            let exportedAt: Double
            let favorites: [FavoriteItem]
        }

        let payload = BackupPayload(
            exportedAt: Date().timeIntervalSince1970,
            favorites: favorites
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(payload) else { return nil }
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent("BIBLIA-Favoritos-Respaldo.json")
        try? data.write(to: tempURL, options: .atomic)
        return tempURL
    }

    func clearReadingHistory() {
        try? userStore?.clearHistory()
        history = []
        showBanner("Historial borrado")
    }

    private func showBanner(_ message: String) {
        statusBanner = message
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) { [weak self] in
            if self?.statusBanner == message {
                self?.statusBanner = nil
            }
        }
    }
}

struct InterlinearSpanishWordSelection: Equatable {
    let verse: Int
    let wordIndex: Int
    let wordText: String
}
