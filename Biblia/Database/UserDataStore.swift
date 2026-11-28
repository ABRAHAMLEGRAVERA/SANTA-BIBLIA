import Foundation
import SQLite3

final class UserDataStore {
    private let conn: SQLiteConnection
    private let settingsKey = "biblia.app.settings.v1"
    private let defaults: UserDefaults

    init(customDirectory: URL? = nil, userDefaults: UserDefaults = .standard) throws {
        self.defaults = userDefaults

        let supportDir: URL
        if let custom = customDirectory {
            supportDir = custom
        } else {
            let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            supportDir = base.appendingPathComponent("SANTA-BIBLIA", isDirectory: true)
        }
        try FileManager.default.createDirectory(at: supportDir, withIntermediateDirectories: true)

        let dbURL = supportDir.appendingPathComponent("biblia_user.sqlite")
        self.conn = try SQLiteConnection(path: dbURL.path, readOnly: false, queueLabel: "com.biblia.user.sqlite")
        try createTablesIfNeeded()
        try seedDefaultCollectionsIfNeeded()
    }

    private func createTablesIfNeeded() throws {
        try conn.execute("""
        CREATE TABLE IF NOT EXISTS collections (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            icon TEXT NOT NULL,
            color_hex TEXT NOT NULL,
            is_system INTEGER NOT NULL DEFAULT 0,
            created_at REAL NOT NULL
        );

        CREATE TABLE IF NOT EXISTS favorites (
            id TEXT PRIMARY KEY,
            vid INTEGER NOT NULL,
            book INTEGER NOT NULL,
            chapter INTEGER NOT NULL,
            verse INTEGER NOT NULL,
            version_id TEXT NOT NULL,
            verse_text TEXT NOT NULL,
            collection_id TEXT,
            tags_json TEXT NOT NULL,
            comment TEXT NOT NULL,
            highlight_color TEXT NOT NULL,
            created_at REAL NOT NULL,
            updated_at REAL NOT NULL
        );
        CREATE INDEX IF NOT EXISTS idx_fav_vid ON favorites(vid);

        CREATE TABLE IF NOT EXISTS bookmarks (
            id TEXT PRIMARY KEY,
            vid INTEGER NOT NULL,
            book INTEGER NOT NULL,
            chapter INTEGER NOT NULL,
            verse INTEGER NOT NULL,
            version_id TEXT NOT NULL,
            title TEXT NOT NULL,
            folder_name TEXT NOT NULL,
            created_at REAL NOT NULL
        );

        CREATE TABLE IF NOT EXISTS notes (
            id TEXT PRIMARY KEY,
            scope TEXT NOT NULL,
            vid INTEGER NOT NULL,
            book INTEGER NOT NULL,
            chapter INTEGER NOT NULL,
            verse INTEGER,
            folder_name TEXT NOT NULL,
            title TEXT NOT NULL,
            body TEXT NOT NULL,
            tags_json TEXT NOT NULL,
            created_at REAL NOT NULL,
            updated_at REAL NOT NULL
        );
        CREATE INDEX IF NOT EXISTS idx_notes_vid ON notes(vid);

        CREATE TABLE IF NOT EXISTS history (
            id TEXT PRIMARY KEY,
            book INTEGER NOT NULL,
            chapter INTEGER NOT NULL,
            verse INTEGER NOT NULL,
            version_id TEXT NOT NULL,
            visited_at REAL NOT NULL
        );
        """)
    }

    private func seedDefaultCollectionsIfNeeded() throws {
        let count: Int = try conn.sync { db in
            let stmt = try conn.prepare(in: db, sql: "SELECT COUNT(*) FROM collections")
            guard stmt.step() == SQLITE_ROW else { return 0 }
            return stmt.columnInt(0)
        }
        guard count == 0 else { return }

        let defaultsList: [(String, String, String, String)] = [
            ("col-predicaciones", "Predicaciones", "mic.fill", "#944032"),
            ("col-promesas", "Promesas", "sun.max.fill", "#B8842E"),
            ("col-salvacion", "Salvación", "cross.fill", "#7A2E2E"),
            ("col-oracion", "Oración", "hands.sparkles.fill", "#3F6A62"),
            ("col-santificacion", "Santificación", "flame.fill", "#8E5B2A"),
            ("col-iglesia", "Iglesia", "building.columns.fill", "#39557A"),
            ("col-evangelismo", "Evangelismo", "megaphone.fill", "#5A4A78")
        ]
        let now = Date().timeIntervalSince1970
        try conn.transaction { db in
            let stmt = try conn.prepare(
                in: db,
                sql: "INSERT INTO collections (id, name, icon, color_hex, is_system, created_at) VALUES (?,?,?,?,1,?)"
            )
            for (idx, item) in defaultsList.enumerated() {
                stmt.reset()
                stmt.bindText(1, item.0)
                stmt.bindText(2, item.1)
                stmt.bindText(3, item.2)
                stmt.bindText(4, item.3)
                stmt.bindDouble(5, now + Double(idx))
                _ = stmt.step()
            }
        }
    }

    // MARK: - Settings

    func loadSettings() -> AppSettings {
        guard let data = defaults.data(forKey: settingsKey),
              let decoded = try? JSONDecoder().decode(AppSettings.self, from: data)
        else {
            return AppSettings()
        }
        return decoded
    }

    func saveSettings(_ settings: AppSettings) {
        if let data = try? JSONEncoder().encode(settings) {
            defaults.set(data, forKey: settingsKey)
        }
    }

    // MARK: - Collections

    func fetchCollections() -> [StudyCollection] {
        (try? conn.sync { db in
            let stmt = try conn.prepare(
                in: db,
                sql: "SELECT id, name, icon, color_hex, is_system, created_at FROM collections ORDER BY is_system DESC, created_at ASC"
            )
            var list: [StudyCollection] = []
            while stmt.step() == SQLITE_ROW {
                list.append(StudyCollection(
                    id: stmt.columnText(0),
                    name: stmt.columnText(1),
                    icon: stmt.columnText(2),
                    colorHex: stmt.columnText(3),
                    isSystemDefault: stmt.columnInt(4) == 1,
                    createdAt: stmt.columnDouble(5)
                ))
            }
            return list
        }) ?? []
    }

    func saveCollection(_ collection: StudyCollection) throws {
        try conn.sync { db in
            let stmt = try conn.prepare(
                in: db,
                sql: "INSERT OR REPLACE INTO collections (id, name, icon, color_hex, is_system, created_at) VALUES (?,?,?,?,?,?)"
            )
            stmt.bindText(1, collection.id)
            stmt.bindText(2, collection.name)
            stmt.bindText(3, collection.icon)
            stmt.bindText(4, collection.colorHex)
            stmt.bindInt(5, collection.isSystemDefault ? 1 : 0)
            stmt.bindDouble(6, collection.createdAt)
            _ = stmt.step()
        }
    }

    func deleteCollection(id: String) throws {
        try conn.transaction { db in
            let u = try conn.prepare(in: db, sql: "UPDATE favorites SET collection_id = NULL WHERE collection_id = ?")
            u.bindText(1, id)
            _ = u.step()

            let d = try conn.prepare(in: db, sql: "DELETE FROM collections WHERE id = ?")
            d.bindText(1, id)
            _ = d.step()
        }
    }

    // MARK: - Favorites

    func fetchFavorites(searchQuery: String = "", collectionId: String? = nil) -> [FavoriteItem] {
        let items: [FavoriteItem] = (try? conn.sync { db in
            var sql = """
            SELECT id, vid, book, chapter, verse, version_id, verse_text, collection_id, tags_json, comment, highlight_color, created_at, updated_at
            FROM favorites
            WHERE 1=1
            """
            if collectionId != nil {
                sql += " AND collection_id = ?"
            }
            sql += " ORDER BY updated_at DESC"

            let stmt = try conn.prepare(in: db, sql: sql)
            if let colId = collectionId {
                stmt.bindText(1, colId)
            }

            var list: [FavoriteItem] = []
            while stmt.step() == SQLITE_ROW {
                list.append(FavoriteItem(
                    id: stmt.columnText(0),
                    vid: stmt.columnInt(1),
                    book: stmt.columnInt(2),
                    chapter: stmt.columnInt(3),
                    verse: stmt.columnInt(4),
                    versionId: stmt.columnText(5),
                    verseText: stmt.columnText(6),
                    collectionId: stmt.columnOptionalText(7),
                    tags: decodeTags(stmt.columnText(8)),
                    comment: stmt.columnText(9),
                    highlightColor: stmt.columnText(10),
                    createdAt: stmt.columnDouble(11),
                    updatedAt: stmt.columnDouble(12)
                ))
            }
            return list
        }) ?? []

        let needle = Self.normalizeForSearch(searchQuery.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !needle.isEmpty else { return items }
        return items.filter { item in
            Self.normalizeForSearch(item.verseText).contains(needle)
                || Self.normalizeForSearch(item.comment).contains(needle)
                || item.tags.contains { Self.normalizeForSearch($0).contains(needle) }
        }
    }

    func saveFavorite(_ fav: FavoriteItem) throws {
        try conn.sync { db in
            let stmt = try conn.prepare(
                in: db,
                sql: """
                INSERT OR REPLACE INTO favorites
                (id, vid, book, chapter, verse, version_id, verse_text, collection_id, tags_json, comment, highlight_color, created_at, updated_at)
                VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?)
                """
            )
            stmt.bindText(1, fav.id)
            stmt.bindInt(2, fav.vid)
            stmt.bindInt(3, fav.book)
            stmt.bindInt(4, fav.chapter)
            stmt.bindInt(5, fav.verse)
            stmt.bindText(6, fav.versionId)
            stmt.bindText(7, fav.verseText)
            stmt.bindOptionalText(8, fav.collectionId)
            stmt.bindText(9, encodeTags(fav.tags))
            stmt.bindText(10, fav.comment)
            stmt.bindText(11, fav.highlightColor)
            stmt.bindDouble(12, fav.createdAt)
            stmt.bindDouble(13, fav.updatedAt)
            _ = stmt.step()
        }
    }

    func deleteFavorite(id: String) throws {
        try conn.sync { db in
            let stmt = try conn.prepare(in: db, sql: "DELETE FROM favorites WHERE id = ?")
            stmt.bindText(1, id)
            _ = stmt.step()
        }
    }

    // MARK: - Bookmarks

    func fetchBookmarks() -> [BookmarkItem] {
        (try? conn.sync { db in
            let stmt = try conn.prepare(
                in: db,
                sql: "SELECT id, vid, book, chapter, verse, version_id, title, folder_name, created_at FROM bookmarks ORDER BY created_at DESC"
            )
            var items: [BookmarkItem] = []
            while stmt.step() == SQLITE_ROW {
                items.append(BookmarkItem(
                    id: stmt.columnText(0),
                    vid: stmt.columnInt(1),
                    book: stmt.columnInt(2),
                    chapter: stmt.columnInt(3),
                    verse: stmt.columnInt(4),
                    versionId: stmt.columnText(5),
                    title: stmt.columnText(6),
                    folderName: stmt.columnText(7),
                    createdAt: stmt.columnDouble(8)
                ))
            }
            return items
        }) ?? []
    }

    func saveBookmark(_ bookmark: BookmarkItem) throws {
        try conn.sync { db in
            let stmt = try conn.prepare(
                in: db,
                sql: "INSERT OR REPLACE INTO bookmarks (id, vid, book, chapter, verse, version_id, title, folder_name, created_at) VALUES (?,?,?,?,?,?,?,?,?)"
            )
            stmt.bindText(1, bookmark.id)
            stmt.bindInt(2, bookmark.vid)
            stmt.bindInt(3, bookmark.book)
            stmt.bindInt(4, bookmark.chapter)
            stmt.bindInt(5, bookmark.verse)
            stmt.bindText(6, bookmark.versionId)
            stmt.bindText(7, bookmark.title)
            stmt.bindText(8, bookmark.folderName)
            stmt.bindDouble(9, bookmark.createdAt)
            _ = stmt.step()
        }
    }

    func deleteBookmark(id: String) throws {
        try conn.sync { db in
            let stmt = try conn.prepare(in: db, sql: "DELETE FROM bookmarks WHERE id = ?")
            stmt.bindText(1, id)
            _ = stmt.step()
        }
    }

    // MARK: - Study Notes

    func fetchNotes(searchQuery: String = "", folderName: String? = nil) -> [StudyNote] {
        let items: [StudyNote] = (try? conn.sync { db in
            var sql = """
            SELECT id, scope, vid, book, chapter, verse, folder_name, title, body, tags_json, created_at, updated_at
            FROM notes
            WHERE 1=1
            """
            if folderName != nil {
                sql += " AND folder_name = ?"
            }
            sql += " ORDER BY updated_at DESC"

            let stmt = try conn.prepare(in: db, sql: sql)
            if let folder = folderName {
                stmt.bindText(1, folder)
            }

            var list: [StudyNote] = []
            while stmt.step() == SQLITE_ROW {
                list.append(StudyNote(
                    id: stmt.columnText(0),
                    scope: stmt.columnText(1),
                    vid: stmt.columnInt(2),
                    book: stmt.columnInt(3),
                    chapter: stmt.columnInt(4),
                    verse: stmt.columnOptionalInt(5),
                    folderName: stmt.columnText(6),
                    title: stmt.columnText(7),
                    body: stmt.columnText(8),
                    tags: decodeTags(stmt.columnText(9)),
                    createdAt: stmt.columnDouble(10),
                    updatedAt: stmt.columnDouble(11)
                ))
            }
            return list
        }) ?? []

        let needle = Self.normalizeForSearch(searchQuery.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !needle.isEmpty else { return items }
        return items.filter { note in
            Self.normalizeForSearch(note.title).contains(needle)
                || Self.normalizeForSearch(note.body).contains(needle)
                || Self.normalizeForSearch(note.folderName).contains(needle)
                || note.tags.contains { Self.normalizeForSearch($0).contains(needle) }
        }
    }

    func saveNote(_ note: StudyNote) throws {
        try conn.sync { db in
            let stmt = try conn.prepare(
                in: db,
                sql: """
                INSERT OR REPLACE INTO notes
                (id, scope, vid, book, chapter, verse, folder_name, title, body, tags_json, created_at, updated_at)
                VALUES (?,?,?,?,?,?,?,?,?,?,?,?)
                """
            )
            stmt.bindText(1, note.id)
            stmt.bindText(2, note.scope)
            stmt.bindInt(3, note.vid)
            stmt.bindInt(4, note.book)
            stmt.bindInt(5, note.chapter)
            stmt.bindOptionalInt(6, note.verse)
            stmt.bindText(7, note.folderName)
            stmt.bindText(8, note.title)
            stmt.bindText(9, note.body)
            stmt.bindText(10, encodeTags(note.tags))
            stmt.bindDouble(11, note.createdAt)
            stmt.bindDouble(12, note.updatedAt)
            _ = stmt.step()
        }
    }

    func deleteNote(id: String) throws {
        try conn.sync { db in
            let stmt = try conn.prepare(in: db, sql: "DELETE FROM notes WHERE id = ?")
            stmt.bindText(1, id)
            _ = stmt.step()
        }
    }

    // MARK: - Reading History

    func recordHistory(book: Int, chapter: Int, verse: Int, versionId: String) {
        let now = Date().timeIntervalSince1970
        let entryId = "\(book)-\(chapter)-\(versionId)"
        try? conn.transaction { db in
            let ins = try conn.prepare(
                in: db,
                sql: "INSERT OR REPLACE INTO history (id, book, chapter, verse, version_id, visited_at) VALUES (?,?,?,?,?,?)"
            )
            ins.bindText(1, entryId)
            ins.bindInt(2, book)
            ins.bindInt(3, chapter)
            ins.bindInt(4, verse)
            ins.bindText(5, versionId)
            ins.bindDouble(6, now)
            _ = ins.step()

            // Mantener máximo 150 entradas recientes para bajo uso de memoria y almacenamiento
            let trim = try conn.prepare(
                in: db,
                sql: "DELETE FROM history WHERE id NOT IN (SELECT id FROM history ORDER BY visited_at DESC LIMIT 150)"
            )
            _ = trim.step()
        }
    }

    func fetchHistory() -> [ReadingHistoryEntry] {
        (try? conn.sync { db in
            let stmt = try conn.prepare(
                in: db,
                sql: "SELECT id, book, chapter, verse, version_id, visited_at FROM history ORDER BY visited_at DESC LIMIT 100"
            )
            var list: [ReadingHistoryEntry] = []
            while stmt.step() == SQLITE_ROW {
                list.append(ReadingHistoryEntry(
                    id: stmt.columnText(0),
                    book: stmt.columnInt(1),
                    chapter: stmt.columnInt(2),
                    verse: stmt.columnInt(3),
                    versionId: stmt.columnText(4),
                    visitedAt: stmt.columnDouble(5)
                ))
            }
            return list
        }) ?? []
    }

    func clearHistory() throws {
        try conn.execute("DELETE FROM history;")
    }

    // MARK: - Helpers

    private func encodeTags(_ tags: [String]) -> String {
        guard let data = try? JSONEncoder().encode(tags),
              let str = String(data: data, encoding: .utf8)
        else { return "[]" }
        return str
    }

    private func decodeTags(_ json: String) -> [String] {
        guard let data = json.data(using: .utf8),
              let arr = try? JSONDecoder().decode([String].self, from: data)
        else { return [] }
        return arr
    }

    private static func normalizeForSearch(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es"))
    }
}
