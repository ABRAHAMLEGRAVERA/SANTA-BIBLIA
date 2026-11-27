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

    // MARK: - Navigation & Workspace
    @Published var activeSection: AppWorkspaceSection = .reader
    @Published var isPulpitFullscreen: Bool = false
    @Published var isQuickNavPresented: Bool = false
    @Published var isInspectorVisible: Bool = true

    // MARK: - Reading State
    @Published var settings: AppSettings = AppSettings()
    @Published var books: [BibleBook] = []
    @Published var versions: [BibleVersion] = []

    @Published var currentBookId: Int = 43
    @Published var currentChapter: Int = 3
    @Published var highlightedVerse: Int? = 16
    @Published var currentVerses: [BibleVerse] = []
    @Published var selectedVerses: Set<Int> = []

    // MARK: - Study, Interlinear & Comparison State
    @Published var activeStudyVerse: Int = 16
    @Published var currentCrossReferences: [CrossReferenceItem] = []
    @Published var currentInterlinearTokens: [InterlinearToken] = []
    @Published var interlinearVerseNumber: Int = 16
    @Published var inspectedToken: InterlinearToken?
    @Published var inspectedStrongs: StrongsEntry?
    @Published var inspectedMorphDescription: String = ""
    @Published var inspectedConcordanceCount: Int = 0
    @Published var inspectedConcordanceHits: [ConcordanceHit] = []

    @Published var comparisonVerseNumber: Int = 16
    @Published var comparisonRows: [ComparisonRow] = []

    // MARK: - Search State
    @Published var searchQuery: String = ""
    @Published var searchScopeVersionId: String = "ALL"
    @Published var searchTestamentFilter: Int = 0 // 0=Todos, 1=AT, 2=NT
    @Published var searchBookFilter: Int = 0      // 0=Todos
    @Published var searchResults: [SearchResultItem] = []
    @Published var detectedReference: BibleReference?
    @Published var searchPageOffset: Int = 0
    @Published var canLoadMoreSearch: Bool = false

    // MARK: - User Library State
    @Published var collections: [StudyCollection] = []
    @Published var favorites: [FavoriteItem] = []
    @Published var bookmarks: [BookmarkItem] = []
    @Published var notes: [StudyNote] = []
    @Published var history: [ReadingHistoryEntry] = []

    // MARK: - Bounded Chapter LRU Cache (iPad Air 2 2GB RAM optimization)
    private var chapterCache: [String: [BibleVerse]] = [:]
    private var cacheOrder: [String] = []
    private let maxCachedChapters = 8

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
                    self.activeStudyVerse = loadedSettings.lastVerse
                    self.interlinearVerseNumber = loadedSettings.lastVerse
                    self.comparisonVerseNumber = loadedSettings.lastVerse
                    self.currentVerses = initialVerses
                    self.collections = cols
                    self.favorites = favs
                    self.bookmarks = bms
                    self.notes = nts
                    self.history = hist
                    self.isReady = true
                    self.refreshAuxiliaryPanelsForCurrentVerse()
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
        if inspectedConcordanceHits.count > 20 {
            inspectedConcordanceHits = Array(inspectedConcordanceHits.prefix(20))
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
        loadCurrentChapter()

        let targetVerse = verse ?? 1
        highlightedVerse = verse
        activeStudyVerse = targetVerse
        interlinearVerseNumber = targetVerse
        comparisonVerseNumber = targetVerse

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
        refreshAuxiliaryPanelsForCurrentVerse()
    }

    func switchVersion(_ versionId: String) {
        guard versions.contains(where: { $0.id == versionId }) else { return }
        settings.defaultVersionId = versionId
        userStore?.saveSettings(settings)
        loadCurrentChapter()
        refreshAuxiliaryPanelsForCurrentVerse()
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
        settings.lastVerse = highlightedVerse ?? activeStudyVerse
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

    // MARK: - Selection & Quick Actions

    func toggleVerseSelection(_ verseNumber: Int) {
        if selectedVerses.contains(verseNumber) {
            selectedVerses.remove(verseNumber)
        } else {
            selectedVerses.insert(verseNumber)
        }
        activeStudyVerse = verseNumber
        interlinearVerseNumber = verseNumber
        comparisonVerseNumber = verseNumber
        refreshAuxiliaryPanelsForCurrentVerse()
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
        let list = chosen.isEmpty
            ? currentVerses.filter { $0.verse == activeStudyVerse }
            : chosen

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
            // Verificar si son versículos contiguos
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

    // MARK: - Favorites, Bookmarks, Collections & Notes

    func isFavorite(vid: Int) -> Bool {
        favorites.contains { $0.vid == vid }
    }

    func isBookmarked(vid: Int) -> Bool {
        bookmarks.contains { $0.vid == vid }
    }

    func addSelectionToFavorites(collectionId: String?, tags: [String], comment: String, highlightColor: String = "#D9B45A") {
        let targets = selectedVerseObjects()
        let versesToSave = targets.isEmpty ? currentVerses.filter { $0.verse == activeStudyVerse } : targets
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
        showBanner("Guardado en Favoritos")
    }

    func updateFavorite(_ fav: FavoriteItem) {
        var updated = fav
        updated.updatedAt = Date().timeIntervalSince1970
        try? userStore?.saveFavorite(updated)
        favorites = userStore?.fetchFavorites() ?? favorites
    }

    func deleteFavorite(id: String) {
        try? userStore?.deleteFavorite(id: id)
        favorites = userStore?.fetchFavorites() ?? favorites
    }

    func toggleBookmark(verseNumber: Int, folderName: String = "General") {
        let vid = BibleVerse.makeVID(book: currentBookId, chapter: currentChapter, verse: verseNumber)
        if let existing = bookmarks.first(where: { $0.vid == vid }) {
            try? userStore?.deleteBookmark(id: existing.id)
            showBanner("Marcador eliminado")
        } else {
            let title = "\(currentBook?.nameES ?? "Libro") \(currentChapter):\(verseNumber)"
            let bm = BookmarkItem(
                id: "bm-\(vid)",
                vid: vid,
                book: currentBookId,
                chapter: currentChapter,
                verse: verseNumber,
                versionId: settings.defaultVersionId,
                title: title,
                folderName: folderName,
                createdAt: Date().timeIntervalSince1970
            )
            try? userStore?.saveBookmark(bm)
            showBanner("Marcador añadido")
        }
        bookmarks = userStore?.fetchBookmarks() ?? bookmarks
    }

    func deleteBookmark(id: String) {
        try? userStore?.deleteBookmark(id: id)
        bookmarks = userStore?.fetchBookmarks() ?? bookmarks
    }

    func createCollection(name: String, icon: String, colorHex: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let col = StudyCollection(
            id: "col-\(UUID().uuidString.prefix(8))",
            name: trimmed,
            icon: icon,
            colorHex: colorHex,
            isSystemDefault: false,
            createdAt: Date().timeIntervalSince1970
        )
        try? userStore?.saveCollection(col)
        collections = userStore?.fetchCollections() ?? collections
    }

    func deleteCollection(id: String) {
        try? userStore?.deleteCollection(id: id)
        collections = userStore?.fetchCollections() ?? collections
        favorites = userStore?.fetchFavorites() ?? favorites
    }

    func saveStudyNote(
        id: String? = nil,
        scope: String,
        book: Int,
        chapter: Int,
        verse: Int?,
        folderName: String,
        title: String,
        body: String,
        tags: [String]
    ) {
        let now = Date().timeIntervalSince1970
        let vid = BibleVerse.makeVID(book: book, chapter: chapter, verse: verse ?? 0)
        let existingCreated = notes.first(where: { $0.id == id })?.createdAt ?? now
        let note = StudyNote(
            id: id ?? "note-\(UUID().uuidString.prefix(10))",
            scope: scope,
            vid: vid,
            book: book,
            chapter: chapter,
            verse: verse,
            folderName: folderName.isEmpty ? "Estudio General" : folderName,
            title: title.isEmpty ? "\(bookName(for: book)) \(chapter)\(verse.map { ":\($0)" } ?? "")" : title,
            body: body,
            tags: tags,
            createdAt: existingCreated,
            updatedAt: now
        )
        try? userStore?.saveNote(note)
        notes = userStore?.fetchNotes() ?? notes
        showBanner("Nota guardada")
    }

    func deleteNote(id: String) {
        try? userStore?.deleteNote(id: id)
        notes = userStore?.fetchNotes() ?? notes
    }

    func notesForCurrentVerse() -> [StudyNote] {
        notes.filter { $0.book == currentBookId && $0.chapter == currentChapter && $0.verse == activeStudyVerse }
    }

    func notesForCurrentChapter() -> [StudyNote] {
        notes.filter { $0.book == currentBookId && $0.chapter == currentChapter }
    }

    // MARK: - Study, Interlinear & Comparison

    func refreshAuxiliaryPanelsForCurrentVerse() {
        guard let db = dbManager else { return }
        let studyVID = BibleVerse.makeVID(book: currentBookId, chapter: currentChapter, verse: activeStudyVerse)
        let interVID = BibleVerse.makeVID(book: currentBookId, chapter: currentChapter, verse: interlinearVerseNumber)
        let compVID = BibleVerse.makeVID(book: currentBookId, chapter: currentChapter, verse: comparisonVerseNumber)
        let verId = settings.defaultVersionId
        let compVersions = settings.comparisonVersionIds

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let xrefs = db.fetchCrossReferences(forVID: studyVID, versionId: verId, limit: 25)
            let tokens = db.fetchInterlinearTokens(vid: interVID)
            let compRows = db.compareVerse(vid: compVID, versionIds: compVersions)

            DispatchQueue.main.async {
                guard let self = self else { return }
                self.currentCrossReferences = xrefs
                self.currentInterlinearTokens = tokens
                self.comparisonRows = compRows
            }
        }
    }

    func selectInterlinearVerse(_ verseNumber: Int) {
        interlinearVerseNumber = verseNumber
        refreshAuxiliaryPanelsForCurrentVerse()
    }

    func inspectInterlinearToken(_ token: InterlinearToken) {
        inspectedToken = token
        guard let db = dbManager else { return }
        let strongsCode = token.strongs
        let morph = token.morph
        let isHeb = token.isHebrew
        let verId = settings.defaultVersionId

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let strongsEntry = strongsCode.isEmpty ? nil : db.fetchStrongs(code: strongsCode)
            let morphDesc = db.describeMorphology(code: morph, isHebrew: isHeb)
            let totalCount = strongsCode.isEmpty ? 0 : db.countConcordance(strongsCode: strongsCode)
            let hits = strongsCode.isEmpty ? [] : db.fetchConcordanceHits(strongsCode: strongsCode, versionId: verId, limit: 40)

            DispatchQueue.main.async {
                guard let self = self else { return }
                self.inspectedStrongs = strongsEntry
                self.inspectedMorphDescription = morphDesc
                self.inspectedConcordanceCount = totalCount
                self.inspectedConcordanceHits = hits
            }
        }
    }

    func toggleComparisonVersion(_ versionId: String) {
        if settings.comparisonVersionIds.contains(versionId) {
            if settings.comparisonVersionIds.count > 1 {
                settings.comparisonVersionIds.removeAll { $0 == versionId }
            }
        } else {
            settings.comparisonVersionIds.append(versionId)
        }
        userStore?.saveSettings(settings)
        refreshAuxiliaryPanelsForCurrentVerse()
    }

    func selectComparisonVerse(_ verseNumber: Int) {
        comparisonVerseNumber = verseNumber
        refreshAuxiliaryPanelsForCurrentVerse()
    }

    // MARK: - Search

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

        let targetVersions = searchScopeVersionId == "ALL"
            ? versions.map { $0.id }
            : [searchScopeVersionId]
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

    func searchStrongsLexicon(_ query: String) -> [StrongsEntry] {
        dbManager?.searchStrongs(query: query, limit: 40) ?? []
    }

    func fetchStrongsDirect(_ code: String) -> StrongsEntry? {
        dbManager?.fetchStrongs(code: code)
    }

    // MARK: - Settings & Modular Import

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
                    if !self.settings.comparisonVersionIds.contains(imported.id) {
                        self.settings.comparisonVersionIds.append(imported.id)
                        self.userStore?.saveSettings(self.settings)
                    }
                    self.showBanner("Versión \(imported.shortName) importada")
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
            settings.comparisonVersionIds.removeAll { $0 == id }
            if settings.comparisonVersionIds.isEmpty, let first = versions.first?.id {
                settings.comparisonVersionIds = [first]
            }
            userStore?.saveSettings(settings)
            showBanner("Versión eliminada")
        } catch {
            showBanner("No se pudo eliminar: \(error.localizedDescription)")
        }
    }

    func exportUserStudyBackupURL() -> URL? {
        struct BackupPayload: Codable {
            let exportedAt: Double
            let collections: [StudyCollection]
            let favorites: [FavoriteItem]
            let bookmarks: [BookmarkItem]
            let notes: [StudyNote]
        }

        let payload = BackupPayload(
            exportedAt: Date().timeIntervalSince1970,
            collections: collections,
            favorites: favorites,
            bookmarks: bookmarks,
            notes: notes
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(payload) else { return nil }
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent("SANTA-BIBLIA-Respaldo.json")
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
