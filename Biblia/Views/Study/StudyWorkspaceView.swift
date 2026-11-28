import SwiftUI

struct StudyWorkspaceView: View {
    @EnvironmentObject private var vm: BibliaViewModel
    @State private var showCompactDetailSheet = false

    var body: some View {
        let palette = vm.settings.theme.palette

        GeometryReader { geo in
            let isWide = geo.size.width >= 780

            VStack(spacing: 0) {
                dictionaryHeader(palette: palette)
                Rectangle().fill(palette.divider).frame(height: 1)

                if isWide {
                    HStack(spacing: 0) {
                        resultsList(palette: palette, isWide: true)
                            .frame(width: min(370, geo.size.width * 0.42))

                        Rectangle().fill(palette.divider).frame(width: 1)

                        dictionaryDetailPanel(palette: palette)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                } else {
                    resultsList(palette: palette, isWide: false)
                }
            }
        }
        .background(palette.background)
        .sheet(isPresented: $showCompactDetailSheet) {
            NavigationView {
                dictionaryDetailPanel(palette: palette)
                    .background(palette.background.ignoresSafeArea())
                    .navigationTitle(vm.selectedDictionaryEntry?.lemma ?? "Definición")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .navigationBarTrailing) {
                            Button("Cerrar") { showCompactDetailSheet = false }
                        }
                    }
            }
            .navigationViewStyle(.stack)
        }
    }

    private func dictionaryHeader(palette: BibliaPalette) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Diccionario Griego → Español")
                    .font(.title2.weight(.bold))
                    .foregroundColor(palette.textPrimary)
                Spacer()
                Text("\(vm.dictionaryResults.count) términos")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(palette.accent)
            }

            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(palette.textSecondary)

                TextField("Buscar en español o griego (ej. amor, gracia, λόγος, G25)", text: $vm.dictionaryQuery)
                    .textFieldStyle(.plain)
                    .foregroundColor(palette.textPrimary)
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
                    .onChange(of: vm.dictionaryQuery) { _ in
                        vm.performDictionarySearch()
                    }
                    .onSubmit {
                        vm.performDictionarySearch()
                    }

                if !vm.dictionaryQuery.isEmpty {
                    Button {
                        vm.dictionaryQuery = ""
                        vm.performDictionarySearch()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(palette.textSecondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(10)
            .background(palette.cardBackground)
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(palette.divider, lineWidth: 1))
            .cornerRadius(10)
        }
        .padding(16)
        .background(palette.secondaryBackground)
    }

    private func resultsList(palette: BibliaPalette, isWide: Bool) -> some View {
        ScrollView {
            LazyVStack(spacing: 8) {
                if vm.dictionaryResults.isEmpty {
                    Text("No se encontraron palabras griegas para «\(vm.dictionaryQuery)».")
                        .font(.subheadline)
                        .foregroundColor(palette.textSecondary)
                        .padding(24)
                } else {
                    ForEach(vm.dictionaryResults) { entry in
                        let isSelected = vm.selectedDictionaryEntry?.code == entry.code
                        Button {
                            vm.selectDictionaryEntry(entry)
                            if !isWide {
                                showCompactDetailSheet = true
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 5) {
                                HStack(alignment: .firstTextBaseline) {
                                    Text(entry.lemma)
                                        .font(.system(size: 20, weight: .bold, design: .serif))
                                        .foregroundColor(isSelected ? palette.accent : palette.textPrimary)

                                    if !entry.translit.isEmpty {
                                        Text(entry.translit)
                                            .font(.caption)
                                            .italic()
                                            .foregroundColor(palette.textSecondary)
                                    }

                                    Spacer()

                                    Text(entry.code)
                                        .font(.caption2.weight(.bold).monospacedDigit())
                                        .foregroundColor(palette.accent)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(palette.accentSoft)
                                        .cornerRadius(5)
                                }

                                if !entry.definition.isEmpty {
                                    Text(entry.definition)
                                        .font(.subheadline)
                                        .foregroundColor(palette.textPrimary)
                                        .lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                }
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(isSelected && isWide ? palette.accentSoft : palette.cardBackground)
                            .overlay(
                                RoundedRectangle(cornerRadius: 10)
                                    .stroke(isSelected && isWide ? palette.accent : palette.divider, lineWidth: isSelected && isWide ? 1.5 : 1)
                            )
                            .cornerRadius(10)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(14)
        }
    }

    @ViewBuilder
    private func dictionaryDetailPanel(palette: BibliaPalette) -> some View {
        if let entry = vm.selectedDictionaryEntry {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // Cabecera de palabra griega
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("GRIEGO KOINÉ → ESPAÑOL")
                                .font(.caption2.weight(.bold))
                                .tracking(0.8)
                                .foregroundColor(palette.accent)
                            Spacer()
                            Text("Strong \(entry.code)")
                                .font(.caption.weight(.bold).monospacedDigit())
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(palette.accentSoft)
                                .foregroundColor(palette.accent)
                                .cornerRadius(6)
                        }

                        Text(entry.lemma)
                            .font(.system(size: 36, weight: .bold, design: .serif))
                            .foregroundColor(palette.textPrimary)

                        HStack(spacing: 12) {
                            if !entry.translit.isEmpty {
                                Text("Transliteración: \(entry.translit)")
                                    .font(.subheadline)
                                    .italic()
                                    .foregroundColor(palette.textSecondary)
                            }
                            if !entry.pronunciation.isEmpty && entry.pronunciation != entry.translit {
                                Text("· Pron.: \(entry.pronunciation)")
                                    .font(.subheadline)
                                    .foregroundColor(palette.textSecondary)
                            }
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(palette.cardBackground)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(palette.divider, lineWidth: 1))
                    .cornerRadius(12)

                    // Significado exacto en español
                    VStack(alignment: .leading, spacing: 8) {
                        Text("SIGNIFICADO EN ESPAÑOL")
                            .font(.caption.weight(.bold))
                            .foregroundColor(palette.accent)

                        if !entry.definition.isEmpty {
                            Text(entry.definition)
                                .font(.title3.weight(.medium))
                                .foregroundColor(palette.textPrimary)
                        }

                        if !entry.kjvDef.isEmpty && entry.kjvDef != entry.definition {
                            Text("Acepciones bíblicas: \(entry.kjvDef)")
                                .font(.subheadline)
                                .foregroundColor(palette.textSecondary)
                                .padding(.top, 2)
                        }

                        if !entry.derivation.isEmpty {
                            Text("Origen / Derivación: \(entry.derivation)")
                                .font(.caption)
                                .foregroundColor(palette.textSecondary)
                                .padding(.top, 2)
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(palette.cardBackground)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(palette.divider, lineWidth: 1))
                    .cornerRadius(12)

                    // Apariciones en el Nuevo Testamento
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("APARICIONES EN EL NUEVO TESTAMENTO")
                                .font(.caption.weight(.bold))
                                .foregroundColor(palette.accent)
                            Spacer()
                            Text("\(vm.dictionaryConcordanceCount) versículos")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(palette.textSecondary)
                        }

                        ForEach(vm.dictionaryConcordanceHits) { hit in
                            Button {
                                showCompactDetailSheet = false
                                vm.navigateTo(book: hit.book, chapter: hit.chapter, verse: hit.verse)
                                vm.activeSection = .reader
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text("\(hit.bookNameES) \(hit.chapter):\(hit.verse)")
                                            .font(.subheadline.weight(.bold))
                                            .foregroundColor(palette.accent)
                                        Spacer()
                                        Text(hit.matchedWord)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundColor(palette.textSecondary)
                                    }
                                    Text(hit.text)
                                        .font(.subheadline)
                                        .foregroundColor(palette.textPrimary)
                                        .multilineTextAlignment(.leading)
                                        .lineLimit(3)
                                }
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(palette.cardBackground)
                                .overlay(RoundedRectangle(cornerRadius: 10).stroke(palette.divider, lineWidth: 1))
                                .cornerRadius(10)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(18)
            }
        } else {
            VStack(spacing: 12) {
                Image(systemName: "character.book.closed.fill")
                    .font(.system(size: 38))
                    .foregroundColor(palette.accent)
                Text("Diccionario Griego → Español")
                    .font(.headline)
                    .foregroundColor(palette.textPrimary)
                Text("Selecciona una palabra de la lista o escribe en español o griego para consultar su significado exacto y sus apariciones bíblicas.")
                    .font(.subheadline)
                    .foregroundColor(palette.textSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 380)
            }
            .padding(32)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
