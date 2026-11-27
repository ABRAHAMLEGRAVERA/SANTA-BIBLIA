import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var vm: BibliaViewModel
    @State private var showImportPicker = false
    @State private var importName: String = ""
    @State private var importCode: String = ""
    @State private var importLang: String = "es"
    @State private var showImportOptionsSheet = false
    @State private var pendingImportURL: URL?
    @State private var backupShareURL: URL?

    var body: some View {
        let palette = vm.settings.theme.palette

        Form {
            Section(header: Text("Lectura y Tipografía")) {
                Picker("Tema visual", selection: Binding(
                    get: { vm.settings.theme },
                    set: { val in vm.updateSettings { $0.theme = val } }
                )) {
                    ForEach(ReaderTheme.allCases) { t in
                        Text(t.displayName).tag(t)
                    }
                }
                .pickerStyle(.segmented)

                Picker("Tipografía", selection: Binding(
                    get: { vm.settings.fontStyle },
                    set: { val in vm.updateSettings { $0.fontStyle = val } }
                )) {
                    ForEach(ReaderFontStyle.allCases) { f in
                        Text(f.displayName).tag(f)
                    }
                }

                VStack(alignment: .leading) {
                    HStack {
                        Text("Tamaño de letra")
                        Spacer()
                        Text("\(Int(vm.settings.fontSize)) pt")
                            .foregroundColor(.secondary)
                    }
                    Slider(
                        value: Binding(
                            get: { vm.settings.fontSize },
                            set: { val in vm.updateSettings { $0.fontSize = val } }
                        ),
                        in: 14...34,
                        step: 1
                    )
                }

                VStack(alignment: .leading) {
                    HStack {
                        Text("Espaciado entre versículos")
                        Spacer()
                        Text("\(Int(vm.settings.lineSpacing)) pt")
                            .foregroundColor(.secondary)
                    }
                    Slider(
                        value: Binding(
                            get: { vm.settings.lineSpacing },
                            set: { val in vm.updateSettings { $0.lineSpacing = val } }
                        ),
                        in: 2...20,
                        step: 1
                    )
                }

                Toggle("Mostrar números de versículos", isOn: Binding(
                    get: { vm.settings.showVerseNumbers },
                    set: { val in vm.updateSettings { $0.showVerseNumbers = val } }
                ))

                Toggle("Mantener pantalla encendida en modo lectura pública", isOn: Binding(
                    get: { vm.settings.keepScreenAwakeInPulpit },
                    set: { val in vm.updateSettings { $0.keepScreenAwakeInPulpit = val } }
                ))
            }

            Section(
                header: Text("Versiones Bíblicas Instaladas"),
                footer: Text("Las versiones incluidas son de dominio público. Puedes importar traducciones adicionales legalmente adquiridas (RVR1960, NVI, LBLA, NTV, DHH, etc.) en formato JSON, Zefania/OSIS XML o SQLite.")
            ) {
                Picker("Versión predeterminada", selection: Binding(
                    get: { vm.settings.defaultVersionId },
                    set: { val in vm.switchVersion(val) }
                )) {
                    ForEach(vm.versions) { ver in
                        Text("\(ver.shortName) — \(ver.name)").tag(ver.id)
                    }
                }

                ForEach(vm.versions) { ver in
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(ver.shortName)
                                    .font(.subheadline.weight(.bold))
                                    .foregroundColor(palette.accent)
                                Text(ver.name)
                                    .font(.subheadline)
                            }
                            Text("\(ver.languageDisplayName) · \(ver.license)")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                        if !ver.isBundled {
                            Button("Eliminar") {
                                vm.deleteImportedVersion(id: ver.id)
                            }
                            .font(.caption)
                            .foregroundColor(.red)
                        } else {
                            Text("Incluida")
                                .font(.caption2.weight(.semibold))
                                .foregroundColor(.secondary)
                        }
                    }
                }

                Button {
                    showImportPicker = true
                } label: {
                    Label("Importar traducción local (.json, .xml, .sqlite)", systemImage: "square.and.arrow.down")
                }
            }

            Section(header: Text("Datos Personales y Respaldo")) {
                HStack {
                    Text("Favoritos guardados")
                    Spacer()
                    Text("\(vm.favorites.count)").foregroundColor(.secondary)
                }
                HStack {
                    Text("Marcadores")
                    Spacer()
                    Text("\(vm.bookmarks.count)").foregroundColor(.secondary)
                }
                HStack {
                    Text("Notas de estudio")
                    Spacer()
                    Text("\(vm.notes.count)").foregroundColor(.secondary)
                }
                HStack {
                    Text("Colecciones")
                    Spacer()
                    Text("\(vm.collections.count)").foregroundColor(.secondary)
                }

                Button {
                    backupShareURL = vm.exportUserStudyBackupURL()
                } label: {
                    Label("Exportar respaldo de notas y favoritos (JSON)", systemImage: "externaldrive.badge.checkmark")
                }

                Button("Borrar historial de lectura") {
                    vm.clearReadingHistory()
                }
                .foregroundColor(.red)
            }

            Section(header: Text("Acerca de BIBLIA y Fuentes")) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("BIBLIA · Edición iPadOS 15+")
                        .font(.headline)
                    Text("Optimizada para iPad Air 2 (Apple A8X, 2 GB RAM, iOS 15.8.9). Funcionamiento 100% sin conexión con SQLite FTS5.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text("Fuentes abiertas y de dominio público integradas:")
                        .font(.caption.weight(.semibold))
                        .padding(.top, 4)
                    Text("• Reina-Valera 1909 (CC0 / Dominio Público)\n• King James Version 1769 & American Standard Version 1901 (Dominio Público)\n• Interlineal Griego SBLGNT (CC BY 4.0) y Hebreo WLCM con alineaciones Aquifer RV1909 (CC0)\n• Diccionario Léxico de Strong (OpenScriptures) y morfología RMAC en español (OpenGNT)\n• Referencias cruzadas OpenBible / Treasury of Scripture Knowledge")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                .padding(.vertical, 4)
            }
        }
        .sheet(isPresented: $showImportPicker) {
            DocumentPickerRepresentable { url in
                pendingImportURL = url
                importName = url.deletingPathExtension().lastPathComponent
                importCode = String(importName.uppercased().prefix(8))
                showImportOptionsSheet = true
            }
        }
        .sheet(isPresented: $showImportOptionsSheet) {
            NavigationView {
                Form {
                    Section(header: Text("Datos de la traducción a importar")) {
                        TextField("Nombre completo (ej. Reina-Valera 1960)", text: $importName)
                        TextField("Siglas (ej. RVR1960)", text: $importCode)
                        Picker("Idioma", selection: $importLang) {
                            Text("Español").tag("es")
                            Text("Inglés").tag("en")
                            Text("Otro").tag("und")
                        }
                    }
                }
                .navigationTitle("Confirmar Importación")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .navigationBarLeading) {
                        Button("Cancelar") { showImportOptionsSheet = false }
                    }
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button("Importar") {
                            if let url = pendingImportURL {
                                vm.importTranslationFile(
                                    url: url,
                                    customName: importName,
                                    customCode: importCode,
                                    language: importLang
                                )
                            }
                            showImportOptionsSheet = false
                        }
                    }
                }
            }
            .navigationViewStyle(.stack)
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
}
