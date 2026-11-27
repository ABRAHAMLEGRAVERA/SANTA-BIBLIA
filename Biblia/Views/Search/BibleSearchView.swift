import SwiftUI

struct BibleSearchView: View {
    @EnvironmentObject private var vm: BibliaViewModel
    @State private var searchTargetTab: Int = 0 // 0=Biblia, 1=Favoritos, 2=Notas

    var body: some View {
        let palette = vm.settings.theme.palette

        VStack(spacing: 0) {
            VStack(spacing: 12) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(palette.textSecondary)

                    TextField("Buscar palabras, frases exactas (\"...\") o citas (Jn 3:16)", text: $vm.searchQuery)
                        .textFieldStyle(.plain)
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
                    .foregroundColor(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(palette.accent)
                    .cornerRadius(8)
                    .buttonStyle(.plain)
                }
                .padding(10)
                .background(palette.cardBackground)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(palette.divider, lineWidth: 1))
                .cornerRadius(10)

                Picker("Ámbito", selection: $searchTargetTab) {
                    Text("Escrituras").tag(0)
                    Text("Favoritos (\(filteredFavorites.count))").tag(1)
                    Text("Notas (\(filteredNotes.count))").tag(2)
                }
                .pickerStyle(.segmented)

                if searchTargetTab == 0 {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            Menu {
                                Button("Todas las versiones") {
                                    vm.searchScopeVersionId = "ALL"
                                    vm.performSearch(reset: true)
                                }
                                ForEach(vm.versions) { ver in
                                    Button(ver.shortName) {
                                        vm.searchScopeVersionId = ver.id
                                        vm.performSearch(reset: true)
                                    }
                                }
                            } label: {
                                filterChip(
                                    title: vm.searchScopeVersionId == "ALL" ? "Versión: Todas" : "Versión: \(vm.searchScopeVersionId)",
                                    palette: palette
                                )
                            }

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
                                    case 1: return "Testamento: AT"
                                    case 2: return "Testamento: NT"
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
            }
            .padding(16)
            .background(palette.secondaryBackground)

            Rectangle().fill(palette.divider).frame(height: 1)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    if searchTargetTab == 0 {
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
                                .foregroundColor(.white)
                                .padding(14)
                                .background(palette.accent)
                                .cornerRadius(10)
                            }
                            .buttonStyle(.plain)
                        }

                        if vm.searchResults.isEmpty && !vm.searchQuery.trimmingCharacters(in: .whitespaces).isEmpty {
                            Text("No se encontraron versículos para «\(vm.searchQuery)». Prueba otra palabra o quita comillas.")
                                .font(.subheadline)
                                .foregroundColor(palette.textSecondary)
                                .padding(20)
                        } else if vm.searchResults.isEmpty {
                            VStack(spacing: 10) {
                                Image(systemName: "text.magnifyingglass")
                                    .font(.system(size: 32))
                                    .foregroundColor(palette.accent)
                                Text("Búsqueda Bíblica Rápida")
                                    .font(.headline)
                                    .foregroundColor(palette.textPrimary)
                                Text("Busca palabras sin preocuparte por tildes, frases exactas entre comillas o citas como «Salmos 23» o «1 Co 13:4».")
                                    .font(.subheadline)
                                    .foregroundColor(palette.textSecondary)
                                    .multilineTextAlignment(.center)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(32)
                        } else {
                            ForEach(vm.searchResults) { hit in
                                Button {
                                    vm.navigateTo(book: hit.book, chapter: hit.chapter, verse: hit.verse, versionId: hit.versionId)
                                    vm.activeSection = .reader
                                } label: {
                                    VStack(alignment: .leading, spacing: 5) {
                                        HStack {
                                            Text(hit.referenceString)
                                                .font(.subheadline.weight(.bold))
                                                .foregroundColor(palette.accent)
                                            Spacer()
                                            Text(hit.versionId)
                                                .font(.caption2.weight(.bold))
                                                .foregroundColor(palette.textSecondary)
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(palette.secondaryBackground)
                                                .cornerRadius(4)
                                        }
                                        Text(hit.text)
                                            .font(.body)
                                            .foregroundColor(palette.textPrimary)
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
                    } else if searchTargetTab == 1 {
                        ForEach(filteredFavorites) { fav in
                            Button {
                                vm.navigateTo(book: fav.book, chapter: fav.chapter, verse: fav.verse, versionId: fav.versionId)
                                vm.activeSection = .reader
                            } label: {
                                VStack(alignment: .leading, spacing: 5) {
                                    Text("\(vm.bookName(for: fav.book)) \(fav.chapter):\(fav.verse) · \(fav.versionId)")
                                        .font(.subheadline.weight(.bold))
                                        .foregroundColor(palette.accent)
                                    Text(fav.verseText)
                                        .font(.body)
                                        .foregroundColor(palette.textPrimary)
                                    if !fav.comment.isEmpty {
                                        Text(fav.comment)
                                            .font(.caption)
                                            .foregroundColor(palette.textSecondary)
                                    }
                                }
                                .padding(14)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(palette.cardBackground)
                                .overlay(RoundedRectangle(cornerRadius: 10).stroke(palette.divider, lineWidth: 1))
                                .cornerRadius(10)
                            }
                            .buttonStyle(.plain)
                        }
                    } else {
                        ForEach(filteredNotes) { note in
                            Button {
                                vm.navigateTo(book: note.book, chapter: note.chapter, verse: note.verse)
                                vm.activeSection = .study
                            } label: {
                                VStack(alignment: .leading, spacing: 5) {
                                    HStack {
                                        Text(note.title)
                                            .font(.subheadline.weight(.bold))
                                            .foregroundColor(palette.accent)
                                        Spacer()
                                        Text(note.folderName)
                                            .font(.caption2)
                                            .foregroundColor(palette.textSecondary)
                                    }
                                    Text(note.body)
                                        .font(.body)
                                        .foregroundColor(palette.textPrimary)
                                        .lineLimit(3)
                                }
                                .padding(14)
                                .frame(maxWidth: .infinity, alignment: .leading)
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

    private var filteredFavorites: [FavoriteItem] {
        let q = vm.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return vm.favorites }
        let norm = q.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es_ES"))
        return vm.favorites.filter {
            ($0.verseText + " " + $0.comment + " " + $0.tagsDisplay)
                .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es_ES"))
                .contains(norm)
        }
    }

    private var filteredNotes: [StudyNote] {
        let q = vm.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return vm.notes }
        let norm = q.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es_ES"))
        return vm.notes.filter {
            ($0.title + " " + $0.body + " " + $0.folderName)
                .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es_ES"))
                .contains(norm)
        }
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
