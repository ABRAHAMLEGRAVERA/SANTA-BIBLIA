import SwiftUI

/// Diagnóstico local: tiempos recientes (consulta, renderizado, transición, importación) y memoria.
/// Todo queda en el dispositivo; nada se envía a ningún servidor.
struct DiagnosticsView: View {
    @EnvironmentObject private var vm: BibliaViewModel
    @Environment(\.presentationMode) private var presentationMode
    @State private var entries: [DiagnosticsLog.Entry] = []
    @State private var memoryText: String = "—"
    @State private var shareText: String?

    var body: some View {
        let palette = vm.settings.theme.palette

        NavigationView {
            List {
                Section(header: Text("Memoria")) {
                    HStack {
                        Text("Memoria residente")
                        Spacer()
                        Text(memoryText).foregroundColor(palette.textSecondary)
                    }
                }
                Section(header: Text("Tiempos recientes (más nuevo primero)")) {
                    if entries.isEmpty {
                        Text("Aún no hay mediciones. Cambia a interlineal o navega entre capítulos y vuelve aquí.")
                            .font(.footnote)
                            .foregroundColor(palette.textSecondary)
                    }
                    ForEach(entries) { entry in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(entry.label).font(.subheadline.weight(.semibold))
                                Spacer()
                                Text(String(format: "%.1f ms", entry.milliseconds))
                                    .font(.subheadline.monospacedDigit())
                            }
                            if !entry.detail.isEmpty {
                                Text(entry.detail).font(.caption).foregroundColor(palette.textSecondary)
                            }
                        }
                    }
                }
                Section(footer: Text("Estas cifras son mediciones reales hechas en este dispositivo durante el uso.")) {
                    Button("Actualizar") { refresh() }
                    Button("Copiar informe") { UIPasteboard.general.string = DiagnosticsLog.shared.exportText() }
                    Button("Borrar mediciones", role: .destructive) {
                        DiagnosticsLog.shared.clear()
                        refresh()
                    }
                }
            }
            .navigationTitle("Diagnóstico local")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Cerrar") { presentationMode.wrappedValue.dismiss() }
                }
            }
            .onAppear { refresh() }
        }
        .navigationViewStyle(.stack)
    }

    private func refresh() {
        entries = DiagnosticsLog.shared.entries
        if let mb = DiagnosticsLog.memoryFootprintMB() {
            memoryText = String(format: "%.0f MB", mb)
        } else {
            memoryText = "no disponible"
        }
    }
}
