import Foundation
import SwiftUI

enum ReaderTheme: String, CaseIterable, Codable, Identifiable {
    case claro
    case oscuro
    case sepia

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .claro: return "Claro"
        case .oscuro: return "Oscuro"
        case .sepia: return "Sepia"
        }
    }

    var preferredColorScheme: ColorScheme {
        self == .oscuro ? .dark : .light
    }
}

enum ReaderFontStyle: String, CaseIterable, Codable, Identifiable {
    case serif
    case sansSerif

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .serif: return "Clásica (Serif)"
        case .sansSerif: return "Moderna (Sans)"
        }
    }
}

enum AppWorkspaceSection: String, CaseIterable, Identifiable {
    case reader
    case search
    case study       // Diccionario Griego → Español
    case library     // Versículos en Favoritos (Estrella)
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .reader: return "Biblia"
        case .search: return "Buscar"
        case .study: return "Diccionario"
        case .library: return "Favoritos"
        case .settings: return "Ajustes"
        }
    }

    var systemImage: String {
        switch self {
        case .reader: return "book.closed.fill"
        case .search: return "magnifyingglass"
        case .study: return "character.book.closed.fill"
        case .library: return "star.fill"
        case .settings: return "gearshape.fill"
        }
    }
}

struct AppSettings: Codable, Equatable {
    var defaultVersionId: String = "RV1909"
    var theme: ReaderTheme = .oscuro
    var fontStyle: ReaderFontStyle = .serif
    var fontSize: Double = 20.0
    var lineSpacing: Double = 9.0
    var showVerseNumbers: Bool = true
    var keepScreenAwakeInPulpit: Bool = true
    var comparisonVersionIds: [String] = ["RV1909"]
    var interlinearDetailedMode: Bool = true
    var lastBook: Int = 43        // Juan
    var lastChapter: Int = 3      // Capítulo 3
    var lastVerse: Int = 16
}

struct StudyCollection: Identifiable, Hashable, Codable {
    let id: String
    var name: String
    var icon: String
    var colorHex: String
    let isSystemDefault: Bool
    var createdAt: Double
}

struct FavoriteItem: Identifiable, Hashable, Codable {
    let id: String
    let vid: Int
    let book: Int
    let chapter: Int
    let verse: Int
    let versionId: String
    let verseText: String
    var collectionId: String?
    var tags: [String]
    var comment: String
    var highlightColor: String
    let createdAt: Double
    var updatedAt: Double

    var tagsDisplay: String {
        tags.joined(separator: ", ")
    }
}

struct BookmarkItem: Identifiable, Hashable, Codable {
    let id: String
    let vid: Int
    let book: Int
    let chapter: Int
    let verse: Int
    let versionId: String
    var title: String
    var folderName: String
    let createdAt: Double
}

struct StudyNote: Identifiable, Hashable, Codable {
    let id: String
    let scope: String
    let vid: Int
    let book: Int
    let chapter: Int
    let verse: Int?
    var folderName: String
    var title: String
    var body: String
    var tags: [String]
    let createdAt: Double
    var updatedAt: Double
}

struct ReadingHistoryEntry: Identifiable, Hashable, Codable {
    let id: String
    let book: Int
    let chapter: Int
    let verse: Int
    let versionId: String
    let visitedAt: Double
}

enum VerseCardStyle: String, CaseIterable, Identifiable {
    case oscuro
    case dorado
    case claro
    case sepia

    var id: String { rawValue }

    var title: String {
        switch self {
        case .oscuro: return "Noche"
        case .dorado: return "Solemnidad"
        case .claro: return "Papel"
        case .sepia: return "Pergamino"
        }
    }
}
