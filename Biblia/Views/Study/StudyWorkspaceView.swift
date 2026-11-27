import SwiftUI

struct StudyWorkspaceView: View {
    @EnvironmentObject private var vm: BibliaViewModel

    var body: some View {
        let palette = vm.settings.theme.palette

        GeometryReader { geo in
            let isWide = geo.size.width >= 820

            if isWide {
                HStack(spacing: 0) {
                    VStack(spacing: 0) {
                        studyTopBar(palette: palette)
                        Rectangle().fill(palette.divider).frame(height: 1)
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 10) {
                                ForEach(vm.currentVerses) { verse in
                                    let active = verse.verse == vm.activeStudyVerse
                                    Button {
                                        vm.activeStudyVerse = verse.verse
                                        vm.refreshAuxiliaryPanelsForCurrentVerse()
                                    } label: {
                                        (
                                            Text("\(verse.verse)  ")
                                                .font(.caption.weight(.bold))
                                                .foregroundColor(palette.accent)
                                            + Text(verse.text)
                                                .font(vm.settings.readerFont(sizeOverride: 18))
                                                .foregroundColor(palette.textPrimary)
                                        )
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(10)
                                        .background(active ? palette.selectionHighlight : Color.clear)
                                        .cornerRadius(8)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(20)
                        }
                    }
                    .frame(maxWidth: .infinity)

                    Rectangle().fill(palette.divider).frame(width: 1)

                    StudyInspectorPanel(compactHeader: false)
                        .frame(width: min(440, geo.size.width * 0.48))
                        .background(palette.secondaryBackground)
                }
            } else {
                VStack(spacing: 0) {
                    studyTopBar(palette: palette)
                    Rectangle().fill(palette.divider).frame(height: 1)
                    StudyInspectorPanel(compactHeader: false)
                }
            }
        }
        .background(palette.background)
    }

    private func studyTopBar(palette: BibliaPalette) -> some View {
        HStack {
            Button {
                vm.isQuickNavPresented = true
            } label: {
                HStack(spacing: 6) {
                    Text("\(vm.currentReferenceTitle):\(vm.activeStudyVerse)")
                        .font(.headline)
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.bold))
                }
                .foregroundColor(palette.textPrimary)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(palette.cardBackground)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(palette.divider, lineWidth: 1))
                .cornerRadius(8)
            }
            .buttonStyle(.plain)

            Spacer()

            Text("Modo Estudio · \(vm.currentVersion?.shortName ?? "")")
                .font(.caption.weight(.semibold))
                .foregroundColor(palette.accent)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(palette.secondaryBackground)
    }
}

struct StudyInspectorPanel: View {
    @EnvironmentObject private var vm: BibliaViewModel
    let compactHeader: Bool

    @State private var selectedTab: Int = 0 // 0=Notas, 1=Referencias, 2=Diccionario, 3=Strong/Contexto
    @State private var showNoteEditor = false
    @State private var editingNote: StudyNote?
    @State private var noteScope: String = "verse"
    @State private var dictQuery: String = ""
    @State private var strongQuery: String = ""
    @State private var strongResults: [StrongsEntry] = []

    var body: some View {
        let palette = vm.settings.theme.palette

        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                if compactHeader {
                    Text("Estudio · \(vm.currentReferenceTitle):\(vm.activeStudyVerse)")
                        .font(.subheadline.weight(.bold))
                        .foregroundColor(palette.textPrimary)
                }
                Picker("Sección", selection: $selectedTab) {
                    Text("Notas").tag(0)
                    Text("Ref. Cruzadas").tag(1)
                    Text("Diccionario").tag(2)
                    Text("Strong").tag(3)
                }
                .pickerStyle(.segmented)
            }
            .padding(12)

            Rectangle().fill(palette.divider).frame(height: 1)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if selectedTab == 0 {
                        notesTab(palette: palette)
                    } else if selectedTab == 1 {
                        crossReferencesTab(palette: palette)
                    } else if selectedTab == 2 {
                        dictionaryTab(palette: palette)
                    } else {
                        strongAndContextTab(palette: palette)
                    }
                }
                .padding(14)
            }
        }
        .sheet(isPresented: $showNoteEditor) {
            VerseNoteEditorSheet(
                book: vm.currentBookId,
                chapter: vm.currentChapter,
                verse: noteScope == "verse" ? vm.activeStudyVerse : nil,
                existingNote: editingNote
            )
            .environmentObject(vm)
        }
    }

    private func notesTab(palette: BibliaPalette) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Button {
                    noteScope = "verse"
                    editingNote = nil
                    showNoteEditor = true
                } label: {
                    Label("Nota del vers. \(vm.activeStudyVerse)", systemImage: "plus")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(palette.accent)
                        .cornerRadius(8)
                }
                .buttonStyle(.plain)

                Button {
                    noteScope = "chapter"
                    editingNote = nil
                    showNoteEditor = true
                } label: {
                    Label("Nota del capítulo", systemImage: "doc.text")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(palette.textPrimary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(palette.cardBackground)
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(palette.divider, lineWidth: 1))
                        .cornerRadius(8)
                }
                .buttonStyle(.plain)
            }

            let chapterNotes = vm.notesForCurrentChapter()
            if chapterNotes.isEmpty {
                Text("Aún no hay notas en \(vm.currentReferenceTitle). Crea notas de versículo, de capítulo o sermones organizados en cuadernos.")
                    .font(.subheadline)
                    .foregroundColor(palette.textSecondary)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(palette.cardBackground)
                    .cornerRadius(10)
            } else {
                ForEach(chapterNotes) { note in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(note.title)
                                .font(.subheadline.weight(.bold))
                                .foregroundColor(palette.accent)
                            Spacer()
                            Text(note.folderName)
                                .font(.caption2)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(palette.accentSoft)
                                .foregroundColor(palette.accent)
                                .cornerRadius(4)
                        }
                        Text(note.body)
                            .font(.subheadline)
                            .foregroundColor(palette.textPrimary)
                        HStack {
                            if !note.tags.isEmpty {
                                Text(note.tags.joined(separator: " · "))
                                    .font(.caption2)
                                    .foregroundColor(palette.textSecondary)
                            }
                            Spacer()
                            Button("Editar") {
                                editingNote = note
                                noteScope = note.scope
                                showNoteEditor = true
                            }
                            .font(.caption.weight(.semibold))
                            .foregroundColor(palette.accent)

                            Button("Eliminar") {
                                vm.deleteNote(id: note.id)
                            }
                            .font(.caption)
                            .foregroundColor(.red)
                        }
                    }
                    .padding(12)
                    .background(palette.cardBackground)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(palette.divider, lineWidth: 1))
                    .cornerRadius(10)
                }
            }
        }
    }

    private func crossReferencesTab(palette: BibliaPalette) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Referencias cruzadas para \(vm.currentReferenceTitle):\(vm.activeStudyVerse)")
                .font(.caption.weight(.bold))
                .foregroundColor(palette.accent)

            if vm.currentCrossReferences.isEmpty {
                Text("No hay referencias cruzadas registradas para este versículo.")
                    .font(.subheadline)
                    .foregroundColor(palette.textSecondary)
            } else {
                ForEach(vm.currentCrossReferences) { xref in
                    Button {
                        vm.navigateTo(book: xref.targetBook, chapter: xref.targetChapter, verse: xref.targetVerse)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(xref.formattedRef)
                                    .font(.subheadline.weight(.bold))
                                    .foregroundColor(palette.accent)
                                Spacer()
                                Text("Rel. \(xref.votes)")
                                    .font(.caption2)
                                    .foregroundColor(palette.textSecondary)
                            }
                            if !xref.previewText.isEmpty {
                                Text(xref.previewText)
                                    .font(.caption)
                                    .foregroundColor(palette.textPrimary)
                                    .lineLimit(3)
                            }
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
    }

    private func dictionaryTab(palette: BibliaPalette) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("Filtrar diccionario y glosario…", text: $dictQuery)
                .textFieldStyle(.roundedBorder)

            ForEach(BiblicalDictionaryData.search(dictQuery)) { entry in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(entry.term)
                            .font(.subheadline.weight(.bold))
                            .foregroundColor(palette.textPrimary)
                        Spacer()
                        Text(entry.category)
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(palette.accent)
                    }
                    Text(entry.summary)
                        .font(.caption)
                        .foregroundColor(palette.textSecondary)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(entry.references, id: \.self) { refStr in
                                Button {
                                    vm.jumpToReferenceString(refStr)
                                } label: {
                                    Text(refStr)
                                        .font(.caption2.weight(.semibold))
                                        .foregroundColor(palette.accent)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(palette.accentSoft)
                                        .cornerRadius(6)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(12)
                .background(palette.cardBackground)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(palette.divider, lineWidth: 1))
                .cornerRadius(10)
            }
        }
    }

    private func strongAndContextTab(palette: BibliaPalette) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if let book = vm.currentBook {
                VStack(alignment: .leading, spacing: 4) {
                    Text("CONTEXTO CANÓNICO DEL LIBRO")
                        .font(.caption2.weight(.bold))
                        .foregroundColor(palette.accent)
                    Text("\(book.nameES) (\(book.testamentTitle))")
                        .font(.subheadline.weight(.bold))
                        .foregroundColor(palette.textPrimary)
                    Text(book.summaryES)
                        .font(.caption)
                        .foregroundColor(palette.textSecondary)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.cardBackground)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(palette.divider, lineWidth: 1))
                .cornerRadius(10)
            }

            Text("Buscador Léxico Strong (Griego y Hebreo)")
                .font(.caption.weight(.bold))
                .foregroundColor(palette.accent)

            HStack(spacing: 8) {
                TextField("Ej. G25, H430, agapao, love", text: $strongQuery)
                    .textFieldStyle(.roundedBorder)
                    .autocapitalization(.none)
                    .onSubmit {
                        strongResults = vm.searchStrongsLexicon(strongQuery)
                    }
                Button("Buscar") {
                    strongResults = vm.searchStrongsLexicon(strongQuery)
                }
                .font(.caption.weight(.semibold))
                .foregroundColor(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(palette.accent)
                .cornerRadius(8)
                .buttonStyle(.plain)
            }

            ForEach(strongResults) { s in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(s.code)
                            .font(.caption.weight(.bold))
                            .foregroundColor(palette.accent)
                        Text(s.lemma)
                            .font(.headline)
                            .foregroundColor(palette.textPrimary)
                        Spacer()
                        Text(s.translit)
                            .font(.caption)
                            .italic()
                            .foregroundColor(palette.textSecondary)
                    }
                    if !s.definition.isEmpty {
                        Text(s.definition)
                            .font(.caption)
                            .foregroundColor(palette.textPrimary)
                    }
                    if !s.derivation.isEmpty {
                        Text(s.derivation)
                            .font(.caption2)
                            .foregroundColor(palette.textSecondary)
                    }
                }
                .padding(12)
                .background(palette.cardBackground)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(palette.divider, lineWidth: 1))
                .cornerRadius(10)
            }
        }
    }
}
