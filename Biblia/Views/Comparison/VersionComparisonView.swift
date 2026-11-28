import SwiftUI

// Mantenido por compatibilidad de referencias del proyecto Xcode;
// la aplicación usa una única Biblia en español sin pestaña comparativa.
struct VersionComparisonView: View {
    @EnvironmentObject private var vm: BibliaViewModel

    var body: some View {
        BibleReaderView()
    }
}
