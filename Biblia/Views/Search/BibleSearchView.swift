import SwiftUI

struct BibleSearchView: View {
    @EnvironmentObject private var vm: BibliaViewModel

    var body: some View {
        let palette = vm.settings.theme.palette
        let queryTokens = BibleDatabaseManager.extractSearchTokens(vm.searchQuery)

        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Buscar en las Escrituras")
                    .font(.title2.weight(.bold))
                    .foregroundColor(palette.textPrimary)

                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(palette.textSecondary)

                    TextField("Ej. Dios está aquí, amor mundo, o cita Jn 3:16", text: $vm.searchQuery)
                        .textFieldStyle(.plain)
                        .foregroundColor(palette.textPrimary)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                        .onSubmit {
                            vm.performSearch(reset: true)
                        }

                    if !vm.searchQuery.isEmpty {
                        Button {
                            vm.searchQuery = ""
                            vm.performSearch(reset: true)
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(palette.textSecondary)
                        }
                        .buttonStyle(.plain)
                    }

                    Button("Buscar") {
                        vm.performSearch(reset: true)
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(Color(red: 0.08, green: 0.09, blue: 0.11))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(palette.accent)
                    .cornerRadius(8)
                    .buttonStyle(.plain)
                }
                .padding(10)
                .background(palette.cardBackground)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(palette.divider, lineWidth: 1))
                .cornerRadius(10)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        Menu {
                            Button("Toda la Biblia") {
                                vm.searchTestamentFilter = 0
                                vm.searchBookFilter = 0
                                vm.performSearch(reset: true)
                            }
                            Button("Antiguo Testamento") {
                                vm.searchTestamentFilter = 1
                                vm.searchBookFilter = 0
                                vm.performSearch(reset: true)
                            }
                            Button("Nuevo Testamento") {
                                vm.searchTestamentFilter = 2
                                vm.searchBookFilter = 0
                                vm.performSearch(reset: true)
                            }
                        } label: {
                            let label: String = {
                                switch vm.searchTestamentFilter {
                                case 1: return "Testamento: Antiguo"
                                case 2: return "Testamento: Nuevo"
                                default: return "Testamento: Todos"
                                }
                            }()
                            filterChip(title: label, palette: palette)
                        }

                        Menu {
                            Button("Todos los libros") {
                                vm.searchBookFilter = 0
                                vm.performSearch(reset: true)
                            }
                            ForEach(vm.books) { b in
                                Button(b.nameES) {
                                    vm.searchBookFilter = b.id
                                    vm.searchTestamentFilter = 0
                                    vm.performSearch(reset: true)
                                }
                            }
                        } label: {
                            filterChip(
                                title: vm.searchBookFilter == 0 ? "Libro: Todos" : "Libro: \(vm.bookName(for: vm.searchBookFilter))",
                                palette: palette
                            )
                        }
                    }
                }
            }
            .padding(16)
            .background(palette.secondaryBackground)

            Rectangle().fill(palette.divider).frame(height: 1)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    if let ref = vm.detectedReference {
                        Button {
                            vm.navigateTo(book: ref.book, chapter: ref.chapter, verse: ref.verseStart)
                            vm.activeSection = .reader
                        } label: {
                            HStack {
                                Image(systemName: "arrow.right.circle.fill")
                                Text("Abrir cita: \(vm.bookName(for: ref.book)) \(ref.chapter)\(ref.verseStart.map { ":\($0)" } ?? "")")
                                    .font(.subheadline.weight(.semibold))
                                Spacer()
                                Text("Ir ahora")
                                    .font(.caption.weight(.bold))
                            }
                            .foregroundColor(Color(red: 0.08, green: 0.09, blue: 0.11))
                            .padding(14)
                            .background(palette.accent)
                            .cornerRadius(10)
                        }
                        .buttonStyle(.plain)
                    }

                    if vm.searchResults.isEmpty && !vm.searchQuery.trimmingCharacters(in: .whitespaces).isEmpty {
                        Text("No se encontraron versículos para «\(vm.searchQuery)». Prueba con palabras clave más cortas.")
                            .font(.subheadline)
                            .foregroundColor(palette.textSecondary)
                            .padding(20)
                    } else if vm.searchResults.isEmpty {
                        VStack(spacing: 12) {
                            Image(systemName: "text.magnifyingglass")
                                .font(.system(size: 34))
                                .foregroundColor(palette.accent)
                            Text("Buscador inteligente de palabras y frases")
                                .font(.headline)
                                .foregroundColor(palette.textPrimary)
                            Text("Localiza versículos según las palabras que coincidan sin importar el orden ni las tildes. Por ejemplo, al buscar «Dios está aquí» también encontrará versículos como «Dios siempre está aquí».")
                                .font(.subheadline)
                                .foregroundColor(palette.textSecondary)
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: 520)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(34)
                    } else {
                        ForEach(vm.searchResults) { hit in
                            Button {
                                vm.navigateTo(book: hit.book, chapter: hit.chapter, verse: hit.verse)
                                vm.activeSection = .reader
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Text(hit.referenceString)
                                            .font(.subheadline.weight(.bold))
                                            .foregroundColor(palette.accent)
                                        Spacer()
                                        if hit.totalTermsCount > 1 {
                                            Text(hit.isFullMatch ? "Todas las palabras" : "\(hit.matchedTermsCount)/\(hit.totalTermsCount) igualdades")
                                                .font(.caption2.weight(.semibold))
                                                .foregroundColor(hit.isFullMatch ? palette.accent : palette.textSecondary)
                                                .padding(.horizontal, 8)
                                                .padding(.vertical, 3)
                                                .background(hit.isFullMatch ? palette.accentSoft : palette.secondaryBackground)
                                                .cornerRadius(6)
                                        }
                                    }

                                    highlightedVerseText(hit.text, tokens: queryTokens, palette: palette)
                                        .font(.body)
                                        .multilineTextAlignment(.leading)
                                }
                                .padding(14)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(palette.cardBackground)
                                .overlay(RoundedRectangle(cornerRadius: 10).stroke(palette.divider, lineWidth: 1))
                                .cornerRadius(10)
                            }
                            .buttonStyle(.plain)
                        }

                        if vm.canLoadMoreSearch {
                            Button {
                                vm.performSearch(reset: false)
                            } label: {
                                Text("Cargar más resultados")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(palette.accent)
                                    .frame(maxWidth: .infinity)
                                    .padding(12)
                                    .background(palette.cardBackground)
                                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(palette.divider, lineWidth: 1))
                                    .cornerRadius(10)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(16)
            }
        }
        .background(palette.background)
    }

    private func highlightedVerseText(_ text: String, tokens: [String], palette: BibliaPalette) -> Text {
        guard !tokens.isEmpty else {
            return Text(text).foregroundColor(palette.textPrimary)
        }
        let parts = text.components(separatedBy: " ")
        var combined = Text("")
        for (idx, part) in parts.enumerated() {
            if idx > 0 {
                combined = combined + Text(" ")
            }
            let folded = part
                .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es"))
                .components(separatedBy: CharacterSet.alphanumerics.inverted)
                .joined()
            let isMatch = !folded.isEmpty && tokens.contains { q in
                folded == q || folded.hasPrefix(q)
            }
            if isMatch {
                combined = combined + Text(part)
                    .fontWeight(.bold)
                    .foregroundColor(palette.accent)
            } else {
                combined = combined + Text(part)
                    .foregroundColor(palette.textPrimary)
            }
        }
        return combined
    }

    private func filterChip(title: String, palette: BibliaPalette) -> some View {
        HStack(spacing: 4) {
            Text(title)
                .font(.caption.weight(.semibold))
            Image(systemName: "chevron.down")
                .font(.caption2)
        }
        .foregroundColor(palette.textPrimary)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(palette.cardBackground)
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(palette.divider, lineWidth: 1))
        .cornerRadius(8)
    }
}
