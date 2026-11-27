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
    case study
    case interlinear
    case compare
    case search
    case library
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .reader: return "Biblia"
        case .study: return "Estudio"
        case .interlinear: return "Interlineal"
        case .compare: return "Comparar"
        case .search: return "Buscar"
        case .library: return "Guardados"
        case .settings: return "Ajustes"
        }
    }

    var systemImage: String {
        switch self {
        case .reader: return "book.closed"
        case .study: return "text.book.closed"
        case .interlinear: return "character.book.closed"
        case .compare: return "rectangle.split.2x1"
        case .search: return "magnifyingglass"
        case .library: return "bookmark"
        case .settings: return "slider.horizontal.3"
        }
    }
}

struct AppSettings: Codable, Equatable {
    var defaultVersionId: String = "RV1909"
    var theme: ReaderTheme = .claro
    var fontStyle: ReaderFontStyle = .serif
    var fontSize: Double = 20.0
    var lineSpacing: Double = 8.0
    var showVerseNumbers: Bool = true
    var keepScreenAwakeInPulpit: Bool = true
    var comparisonVersionIds: [String] = ["RV1909", "KJV", "ASV"]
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
    let scope: String            // "verse" | "chapter" | "notebook"
    let vid: Int                 // verse vid or book*1_000_000 + chapter*1_000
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
    case claro
    case oscuro
    case sepia
    case dorado

    var id: String { rawValue }

    var title: String {
        switch self {
        case .claro: return "Papel"
        case .oscuro: return "Noche"
        case .sepia: return "Pergamino"
        case .dorado: return "Solemnidad"
        }
    }
}
