import Foundation

/// Resumen legible de un módulo ya leído y validado, para que el usuario confirme antes de escribir nada.
struct ImportReviewSummary: Equatable {
    let versionName: String
    let versionCode: String
    let verseCount: Int
    let booksPresent: Int
    let isComplete: Bool
    let isPartial: Bool
    let willReplace: Bool
    let isIdenticalToInstalled: Bool
    let errorCount: Int
    let warningCount: Int
    let errorLines: [String]
    let warningLines: [String]
    let referenceComparisonAvailable: Bool

    var canInstall: Bool { errorCount == 0 }
}

enum ImportUIState: Equatable {
    case idle
    case working(title: String, fraction: Double, cancellable: Bool)
    case review(ImportReviewSummary)
    case failed(String)
    case finished(String)

    var isWorking: Bool {
        if case .working = self { return true }
        return false
    }
}

extension PreparedImport {
    var reviewSummary: ImportReviewSummary {
        ImportReviewSummary(
            versionName: version.name,
            versionCode: version.shortName,
            verseCount: report.verseCount,
            booksPresent: report.distinctBooks,
            isComplete: report.isComplete,
            isPartial: isPartial,
            willReplace: installed != nil,
            isIdenticalToInstalled: isIdenticalToInstalled,
            errorCount: report.errorCount,
            warningCount: report.warningCount,
            errorLines: report.errors.map { $0.message },
            warningLines: report.warnings.map { $0.message },
            referenceComparisonAvailable: report.referenceComparisonAvailable
        )
    }
}
