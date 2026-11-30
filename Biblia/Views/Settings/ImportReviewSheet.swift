import SwiftUI

/// Hoja única para todo el ciclo de importación: progreso, revisión del informe de validación, resultado o error.
struct ImportReviewSheet: View {
    @EnvironmentObject private var vm: BibliaViewModel

    var body: some View {
        let palette = vm.settings.theme.palette

        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    switch vm.importState {
                    case .idle:
                        EmptyView()
                    case .working(let title, let fraction, let cancellable):
                        workingView(title: title, fraction: fraction, cancellable: cancellable, palette: palette)
                    case .review(let summary):
                        reviewView(summary, palette: palette)
                    case .failed(let message):
                        messageView(icon: "exclamationmark.triangle.fill", tint: .red, title: "No se importó nada", message: message, palette: palette)
                    case .finished(let message):
                        messageView(icon: "checkmark.circle.fill", tint: .green, title: "Listo", message: message, palette: palette)
                    }
                }
                .frame(maxWidth: 640, alignment: .leading)
                .padding(18)
                .frame(maxWidth: .infinity)
            }
            .background(palette.background)
            .navigationTitle("Importar Biblia")
            .navigationBarTitleDisplayMode(.inline)
        }
        .navigationViewStyle(.stack)
        .interactiveDismissDisabled(vm.importState.isWorking)
    }

    // MARK: Progreso

    private func workingView(title: String, fraction: Double, cancellable: Bool, palette: BibliaPalette) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title)
                .font(.headline)
                .foregroundColor(palette.textPrimary)
            ProgressView(value: max(0, min(1, fraction)))
                .progressViewStyle(.linear)
            Text("\(Int(fraction * 100)) %")
                .font(.caption)
                .foregroundColor(palette.textSecondary)
            Text("Si cancelas, no se modifica ningún dato: la escritura es una sola transacción.")
                .font(.caption)
                .foregroundColor(palette.textSecondary)
            if cancellable {
                Button("Cancelar importación") { vm.cancelImport() }
                    .foregroundColor(.red)
            }
        }
    }

    // MARK: Revisión

    private func reviewView(_ summary: ImportReviewSummary, palette: BibliaPalette) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("\(summary.versionName) (\(summary.versionCode))")
                .font(.title3.weight(.bold))
                .foregroundColor(palette.textPrimary)

            VStack(alignment: .leading, spacing: 4) {
                statRow("Versículos", "\(summary.verseCount)", palette)
                statRow("Libros presentes", "\(summary.booksPresent) de 66", palette)
                statRow("Estado", summary.isComplete ? "Completa" : (summary.isPartial ? "Parcial" : "Con avisos"), palette)
                statRow("Errores / avisos", "\(summary.errorCount) / \(summary.warningCount)", palette)
            }
            .padding(12)
            .background(palette.secondaryBackground)
            .cornerRadius(10)

            if summary.isIdenticalToInstalled {
                Text("Esta traducción ya está instalada con exactamente el mismo contenido. No hace falta importarla otra vez.")
                    .font(.subheadline)
                    .foregroundColor(palette.textPrimary)
            } else if summary.willReplace {
                Text("Ya existe una traducción con estas siglas. Se reemplazará solo si todo el proceso termina bien; si falla o cancelas, se conserva la actual.")
                    .font(.subheadline)
                    .foregroundColor(palette.textPrimary)
            }

            if !summary.errorLines.isEmpty {
                issueList(title: "Errores (impiden instalar)", lines: summary.errorLines, tint: .red, palette: palette)
            }
            if !summary.warningLines.isEmpty {
                issueList(title: "Avisos (revisa antes de instalar)", lines: summary.warningLines, tint: .orange, palette: palette)
            }
            if !summary.referenceComparisonAvailable {
                Text("No se pudo comparar la versificación con la Biblia incluida.")
                    .font(.caption)
                    .foregroundColor(palette.textSecondary)
            }
            Text("El texto se guarda exactamente como viene en el archivo; la app no corrige ni completa versículos.")
                .font(.caption)
                .foregroundColor(palette.textSecondary)

            HStack(spacing: 12) {
                Button("Descartar") { vm.cancelImport() }
                    .foregroundColor(.red)
                Spacer()
                if summary.isIdenticalToInstalled {
                    Button("Cerrar") { vm.dismissImportUI() }
                } else {
                    Button(summary.willReplace ? "Reemplazar" : "Instalar") { vm.confirmPendingImport() }
                        .disabled(!summary.canInstall)
                        .font(.body.weight(.semibold))
                }
            }
            .padding(.top, 6)
        }
    }

    private func statRow(_ label: String, _ value: String, _ palette: BibliaPalette) -> some View {
        HStack {
            Text(label).foregroundColor(palette.textSecondary)
            Spacer()
            Text(value).foregroundColor(palette.textPrimary).font(.body.weight(.semibold))
        }
        .font(.subheadline)
    }

    private func issueList(title: String, lines: [String], tint: Color, palette: BibliaPalette) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.subheadline.weight(.bold))
                .foregroundColor(tint)
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                Text("• \(line)")
                    .font(.caption)
                    .foregroundColor(palette.textPrimary)
            }
        }
    }

    // MARK: Resultado

    private func messageView(icon: String, tint: Color, title: String, message: String, palette: BibliaPalette) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: icon).foregroundColor(tint)
                Text(title).font(.headline).foregroundColor(palette.textPrimary)
            }
            Text(message)
                .font(.subheadline)
                .foregroundColor(palette.textPrimary)
            Button("Cerrar") { vm.dismissImportUI() }
                .font(.body.weight(.semibold))
                .padding(.top, 6)
        }
    }
}
