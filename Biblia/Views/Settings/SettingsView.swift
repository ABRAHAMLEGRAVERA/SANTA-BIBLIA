import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var vm: BibliaViewModel
    @State private var showImportPicker = false
    @State private var importName: String = "Reina-Valera 1960"
    @State private var importCode: String = "RVR1960"
    @State private var showImportOptionsSheet = false
    @State private var pendingImportURL: URL?
    @State private var backupShareURL: URL?
    @State private var showDiagnostics = false

    var body: some View {
        let palette = vm.settings.theme.palette

        VStack(spacing: 0) {
            HStack {
                Text("Ajustes")
                    .font(.title2.weight(.bold))
                    .foregroundColor(palette.textPrimary)
                Spacer()
            }
            .padding(16)
            .background(palette.secondaryBackground)

            Rectangle().fill(palette.divider).frame(height: 1)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    // 1. Biblia Activa e Importación RVR1960
                    settingsCard(title: "BIBLIA EN ESPAÑOL", palette: palette) {
                        VStack(alignment: .leading, spacing: 12) {
                            ForEach(vm.versions) { ver in
                                let isActive = ver.id == vm.settings.defaultVersionId
                                HStack(spacing: 12) {
                                    Button {
                                        vm.switchVersion(ver.id)
                                    } label: {
                                        HStack(spacing: 10) {
                                            Image(systemName: isActive ? "checkmark.circle.fill" : "circle")
                                                .foregroundColor(isActive ? palette.accent : palette.textSecondary)
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(ver.name)
                                                    .font(.subheadline.weight(.semibold))
                                                    .foregroundColor(palette.textPrimary)
                                                Text("\(ver.shortName) · \(ver.license)")
                                                    .font(.caption)
                                                    .foregroundColor(palette.textSecondary)
                                            }
                                            Spacer()
                                        }
                                    }
                                    .buttonStyle(.plain)

                                    if !ver.isBundled {
                                        Button {
                                            vm.deleteImportedVersion(id: ver.id)
                                        } label: {
                                            Image(systemName: "trash")
                                                .foregroundColor(.red)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(10)
                                .background(isActive ? palette.accentSoft : palette.secondaryBackground)
                                .cornerRadius(10)
                            }

                            Text("La aplicación incluye Reina-Valera 1909 (dominio público) completa de Génesis a Apocalipsis. Como Reina-Valera 1960 está protegida por derechos de autor de Sociedades Bíblicas Unidas, puedes cargar aquí tu archivo local adquirido (.json, .xml, .sqlite o .mybible) para activarla como Biblia principal.")
                                .font(.caption)
                                .foregroundColor(palette.textSecondary)

                            Button {
                                showImportPicker = true
                            } label: {
                                HStack {
                                    Image(systemName: "square.and.arrow.down")
                                    Text("Importar Reina-Valera 1960 local (.json, .xml, .sqlite, .mybible)")
                                        .font(.subheadline.weight(.semibold))
                                }
                                .foregroundColor(Color(red: 0.08, green: 0.09, blue: 0.11))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(palette.accent)
                                .cornerRadius(10)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    // 2. Apariencia y Lectura
                    settingsCard(title: "APARIENCIA Y LECTURA", palette: palette) {
                        VStack(alignment: .leading, spacing: 14) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Tema visual")
                                    .font(.subheadline.weight(.medium))
                                    .foregroundColor(palette.textPrimary)

                                HStack(spacing: 8) {
                                    ForEach(ReaderTheme.allCases) { theme in
                                        let active = vm.settings.theme == theme
                                        Button {
                                            vm.updateSettings { $0.theme = theme }
                                        } label: {
                                            Text(theme.displayName)
                                                .font(.subheadline.weight(.semibold))
                                                .frame(maxWidth: .infinity)
                                                .padding(.vertical, 8)
                                                .background(active ? palette.accent : palette.secondaryBackground)
                                                .foregroundColor(active ? Color(red: 0.08, green: 0.09, blue: 0.11) : palette.textPrimary)
                                                .cornerRadius(8)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }

                            VStack(alignment: .leading, spacing: 6) {
                                Text("Tipografía")
                                    .font(.subheadline.weight(.medium))
                                    .foregroundColor(palette.textPrimary)

                                Picker("Tipografía", selection: Binding(
                                    get: { vm.settings.fontStyle },
                                    set: { val in vm.updateSettings { $0.fontStyle = val } }
                                )) {
                                    ForEach(ReaderFontStyle.allCases) { f in
                                        Text(f.displayName).tag(f)
                                    }
                                }
                                .pickerStyle(.segmented)
                            }

                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text("Tamaño de letra")
                                        .font(.subheadline)
                                        .foregroundColor(palette.textPrimary)
                                    Spacer()
                                    Text("\(Int(vm.settings.fontSize)) pt")
                                        .font(.caption.monospacedDigit())
                                        .foregroundColor(palette.textSecondary)
                                }
                                Slider(
                                    value: Binding(
                                        get: { vm.settings.fontSize },
                                        set: { val in vm.updateSettings { $0.fontSize = val } }
                                    ),
                                    in: 14...34,
                                    step: 1
                                )
                                .tint(palette.accent)
                            }

                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text("Espaciado entre versículos")
                                        .font(.subheadline)
                                        .foregroundColor(palette.textPrimary)
                                    Spacer()
                                    Text("\(Int(vm.settings.lineSpacing)) pt")
                                        .font(.caption.monospacedDigit())
                                        .foregroundColor(palette.textSecondary)
                                }
                                Slider(
                                    value: Binding(
                                        get: { vm.settings.lineSpacing },
                                        set: { val in vm.updateSettings { $0.lineSpacing = val } }
                                    ),
                                    in: 2...20,
                                    step: 1
                                )
                                .tint(palette.accent)
                            }

                            Toggle("Mostrar números de versículos", isOn: Binding(
                                get: { vm.settings.showVerseNumbers },
                                set: { val in vm.updateSettings { $0.showVerseNumbers = val } }
                            ))
                            .font(.subheadline)
                            .foregroundColor(palette.textPrimary)
                            .tint(palette.accent)

                            Toggle("Mantener pantalla encendida en lectura", isOn: Binding(
                                get: { vm.settings.keepScreenAwakeInPulpit },
                                set: { val in vm.updateSettings { $0.keepScreenAwakeInPulpit = val } }
                            ))
                            .font(.subheadline)
                            .foregroundColor(palette.textPrimary)
                            .tint(palette.accent)
                        }
                    }

                    // 3. Favoritos y Respaldo
                    settingsCard(title: "FAVORITOS Y RESPALDO", palette: palette) {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Text("Versículos en Favoritos")
                                    .font(.subheadline)
                                    .foregroundColor(palette.textPrimary)
                                Spacer()
                                Text("\(vm.favorites.count)")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundColor(palette.accent)
                            }

                            Button {
                                backupShareURL = vm.exportUserStudyBackupURL()
                            } label: {
                                Label("Exportar favoritos (JSON)", systemImage: "externaldrive.badge.checkmark")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(palette.textPrimary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(10)
                                    .background(palette.secondaryBackground)
                                    .cornerRadius(8)
                            }
                            .buttonStyle(.plain)

                            Button {
                                vm.clearReadingHistory()
                            } label: {
                                Text("Borrar historial reciente")
                                    .font(.subheadline.weight(.medium))
                                    .foregroundColor(.red)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    // 4. Información Técnica
                    settingsCard(title: "ACERCA DE BIBLIA", palette: palette) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("BIBLIA · Edición iPadOS 15+")
                                .font(.subheadline.weight(.bold))
                                .foregroundColor(palette.textPrimary)
                            Text("Optimizada para iPad Air 2 (Apple A8X, 2 GB RAM, iOS 15.8.9). Funcionamiento 100% sin conexión.")
                                .font(.caption)
                                .foregroundColor(palette.textSecondary)
                            Text("• Texto bíblico español completo (66 libros, Génesis a Apocalipsis)\n• Interlineal sincronizado Español / Griego Koiné (OpenGNT Español + SBLGNT)\n• Léxico Griego → Español (5,439 entradas Strong en español)")
                                .font(.caption2)
                                .foregroundColor(palette.textSecondary)
                                .padding(.top, 2)

                            Button {
                                showDiagnostics = true
                            } label: {
                                Text("Diagnóstico local (tiempos y memoria)")
                                    .font(.subheadline.weight(.medium))
                                    .foregroundColor(palette.accent)
                            }
                            .buttonStyle(.plain)
                            .padding(.top, 6)
                        }
                    }
                }
                .frame(maxWidth: 740, alignment: .leading)
                .padding(18)
                .frame(maxWidth: .infinity)
            }
        }
        .background(palette.background)
        .sheet(isPresented: $showImportPicker) {
            DocumentPickerRepresentable { url in
                pendingImportURL = url
                importName = "Reina-Valera 1960"
                importCode = "RVR1960"
                showImportOptionsSheet = true
            }
        }
        .sheet(isPresented: $showImportOptionsSheet) {
            NavigationView {
                Form {
                    Section(header: Text("Datos de la Biblia en español")) {
                        TextField("Nombre (ej. Reina-Valera 1960)", text: $importName)
                        TextField("Siglas (ej. RVR1960)", text: $importCode)
                    }
                }
                .navigationTitle("Importar Biblia")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .navigationBarLeading) {
                        Button("Cancelar") { showImportOptionsSheet = false }
                    }
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button("Revisar y validar") {
                            let url = pendingImportURL
                            let name = importName
                            let code = importCode
                            showImportOptionsSheet = false
                            // Se espera a que termine de cerrarse esta hoja antes de abrir la de progreso/revisión.
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                                if let url = url {
                                    vm.importTranslationFile(url: url, customName: name, customCode: code, language: "es")
                                }
                            }
                        }
                    }
                }
            }
            .navigationViewStyle(.stack)
        }
        .sheet(isPresented: Binding(
            get: { vm.importState != .idle },
            set: { if !$0 { vm.dismissImportUI() } }
        )) {
            ImportReviewSheet()
                .environmentObject(vm)
        }
        .sheet(isPresented: $showDiagnostics) {
            DiagnosticsView()
                .environmentObject(vm)
        }
        .sheet(isPresented: Binding(
            get: { backupShareURL != nil },
            set: { if !$0 { backupShareURL = nil } }
        )) {
            if let url = backupShareURL {
                ShareSheetRepresentable(activityItems: [url])
            }
        }
    }

    private func settingsCard<Content: View>(title: String, palette: BibliaPalette, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.caption.weight(.bold))
                .tracking(0.8)
                .foregroundColor(palette.accent)
                .padding(.horizontal, 4)

            content()
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.cardBackground)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(palette.divider, lineWidth: 1))
                .cornerRadius(12)
        }
    }
}
