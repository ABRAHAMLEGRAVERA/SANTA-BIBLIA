import SwiftUI
import UIKit

struct LibraryView: View {
    @EnvironmentObject private var vm: BibliaViewModel
    @State private var selectedTab: Int = 0 // 0=Favoritos, 1=Colecciones, 2=Marcadores, 3=Notas, 4=Historial
    @State private var filterQuery: String = ""
    @State private var selectedCollectionId: String? = nil
    @State private var editingFavorite: FavoriteItem?
    @State private var editingNote: StudyNote?
    @State private var showNewNoteSheet = false
    @State private var showNewCollectionSheet = false
    @State private var sharingPayload: (text: String, ref: String, ver: String)?

    var body: some View {
        let palette = vm.settings.theme.palette

        VStack(spacing: 0) {
            VStack(spacing: 10) {
                HStack {
                    Text("Biblioteca Personal")
                        .font(.title2.weight(.bold))
                        .foregroundColor(palette.textPrimary)
                    Spacer()
                    if selectedTab == 1 {
                        Button {
                            showNewCollectionSheet = true
                        } label: {
                            Label("Nueva colección", systemImage: "plus")
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(palette.accent)
                                .cornerRadius(8)
                        }
                        .buttonStyle(.plain)
                    } else if selectedTab == 3 {
                        Button {
                            editingNote = nil
                            showNewNoteSheet = true
                        } label: {
                            Label("Nueva nota", systemImage: "square.and.pencil")
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(palette.accent)
                                .cornerRadius(8)
                        }
                        .buttonStyle(.plain)
                    }
                }

                Picker("Sección", selection: $selectedTab) {
                    Text("Favoritos (\(vm.favorites.count))").tag(0)
                    Text("Colecciones").tag(1)
                    Text("Marcadores (\(vm.bookmarks.count))").tag(2)
                    Text("Notas (\(vm.notes.count))").tag(3)
                    Text("Historial").tag(4)
                }
                .pickerStyle(.segmented)

                if selectedTab == 0 || selectedTab == 3 {
                    TextField("Buscar en guardados, etiquetas o comentarios…", text: $filterQuery)
                        .textFieldStyle(.roundedBorder)
                }
            }
            .padding(16)
            .background(palette.secondaryBackground)

            Rectangle().fill(palette.divider).frame(height: 1)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    if selectedTab == 0 {
                        favoritesTab(palette: palette)
                    } else if selectedTab == 1 {
                        collectionsTab(palette: palette)
                    } else if selectedTab == 2 {
                        bookmarksTab(palette: palette)
                    } else if selectedTab == 3 {
                        notesTab(palette: palette)
                    } else {
                        historyTab(palette: palette)
                    }
                }
                .padding(16)
            }
        }
        .background(palette.background)
        .sheet(item: $editingFavorite) { fav in
            EditFavoriteSheet(favorite: fav)
                .environmentObject(vm)
        }
        .sheet(isPresented: $showNewNoteSheet) {
            VerseNoteEditorSheet(
                book: vm.currentBookId,
                chapter: vm.currentChapter,
                verse: nil,
                existingNote: editingNote
            )
            .environmentObject(vm)
        }
        .sheet(isPresented: $showNewCollectionSheet) {
            CreateCollectionSheet()
                .environmentObject(vm)
        }
        .sheet(isPresented: Binding(
            get: { sharingPayload != nil },
            set: { if !$0 { sharingPayload = nil } }
        )) {
            if let p = sharingPayload {
                ShareVerseSheet(verseText: p.text, reference: p.ref, versionName: p.ver)
                    .environmentObject(vm)
            }
        }
    }

    @ViewBuilder
    private func favoritesTab(palette: BibliaPalette) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Button {
                    selectedCollectionId = nil
                } label: {
                    Text("Todas")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(selectedCollectionId == nil ? palette.accent : palette.cardBackground)
                        .foregroundColor(selectedCollectionId == nil ? .white : palette.textPrimary)
                        .cornerRadius(8)
                }
                .buttonStyle(.plain)

                ForEach(vm.collections) { col in
                    let active = selectedCollectionId == col.id
                    Button {
                        selectedCollectionId = col.id
                    } label: {
                        Text(col.name)
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(active ? palette.accent : palette.cardBackground)
                            .foregroundColor(active ? .white : palette.textPrimary)
                            .cornerRadius(8)
                    }
                    .buttonStyle(.plain)
                }
            }
        }

        let items = filteredFavorites
        if items.isEmpty {
            emptyBox("No hay versículos favoritos en esta vista. Toca cualquier versículo en el lector para guardarlo.", palette: palette)
        } else {
            ForEach(items) { fav in
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Button {
                            vm.navigateTo(book: fav.book, chapter: fav.chapter, verse: fav.verse, versionId: fav.versionId)
                            vm.activeSection = .reader
                        } label: {
                            Text("\(vm.bookName(for: fav.book)) \(fav.chapter):\(fav.verse) · \(fav.versionId)")
                                .font(.subheadline.weight(.bold))
                                .foregroundColor(palette.accent)
                        }
                        .buttonStyle(.plain)

                        Spacer()

                        if let colId = fav.collectionId,
                           let col = vm.collections.first(where: { $0.id == colId }) {
                            Text(col.name)
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(palette.accentSoft)
                                .foregroundColor(palette.accent)
                                .cornerRadius(5)
                        }
                    }

                    Text(fav.verseText)
                        .font(vm.settings.readerFont(sizeOverride: 17))
                        .foregroundColor(palette.textPrimary)

                    if !fav.comment.isEmpty {
                        Text("Comentario: \(fav.comment)")
                            .font(.caption)
                            .foregroundColor(palette.textSecondary)
                    }

                    if !fav.tags.isEmpty {
                        Text("Etiquetas: \(fav.tagsDisplay)")
                            .font(.caption2)
                            .foregroundColor(palette.accent)
                    }

                    HStack(spacing: 14) {
                        Button("Editar") {
                            editingFavorite = fav
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundColor(palette.accent)

                        Button("Compartir") {
                            sharingPayload = (fav.verseText, "\(vm.bookName(for: fav.book)) \(fav.chapter):\(fav.verse)", fav.versionId)
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundColor(palette.textPrimary)

                        Spacer()

                        Button("Eliminar") {
                            vm.deleteFavorite(id: fav.id)
                        }
                        .font(.caption)
                        .foregroundColor(.red)
                    }
                }
                .padding(14)
                .background(palette.cardBackground)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(palette.divider, lineWidth: 1))
                .cornerRadius(12)
            }
        }
    }

    @ViewBuilder
    private func collectionsTab(palette: BibliaPalette) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 12)], spacing: 12) {
            ForEach(vm.collections) { col in
                let count = vm.favorites.filter { $0.collectionId == col.id }.count
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Image(systemName: col.icon)
                            .font(.title3)
                            .foregroundColor(Color(hex: col.colorHex))
                        Spacer()
                        Text("\(count) vers.")
                            .font(.caption.weight(.bold))
                            .foregroundColor(palette.textSecondary)
                    }
                    Text(col.name)
                        .font(.headline)
                        .foregroundColor(palette.textPrimary)

                    HStack {
                        Button("Ver versículos") {
                            selectedCollectionId = col.id
                            selectedTab = 0
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundColor(palette.accent)

                        Spacer()

                        if !col.isSystemDefault {
                            Button("Eliminar") {
                                vm.deleteCollection(id: col.id)
                            }
                            .font(.caption)
                            .foregroundColor(.red)
                        }
                    }
                }
                .padding(14)
                .background(palette.cardBackground)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(palette.divider, lineWidth: 1))
                .cornerRadius(12)
            }
        }
    }

    @ViewBuilder
    private func bookmarksTab(palette: BibliaPalette) -> some View {
        if vm.bookmarks.isEmpty {
            emptyBox("Sin marcadores aún. Selecciona un versículo en el lector y toca «Marcador».", palette: palette)
        } else {
            ForEach(vm.bookmarks) { bm in
                HStack {
                    Button {
                        vm.navigateTo(book: bm.book, chapter: bm.chapter, verse: bm.verse, versionId: bm.versionId)
                        vm.activeSection = .reader
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "bookmark.fill")
                                .foregroundColor(palette.bookmarkMark)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(bm.title)
                                    .font(.subheadline.weight(.bold))
                                    .foregroundColor(palette.textPrimary)
                                Text("\(bm.folderName) · \(bm.versionId)")
                                    .font(.caption)
                                    .foregroundColor(palette.textSecondary)
                            }
                            Spacer()
                        }
                    }
                    .buttonStyle(.plain)

                    Button {
                        vm.deleteBookmark(id: bm.id)
                    } label: {
                        Image(systemName: "trash")
                            .foregroundColor(.red)
                    }
                    .buttonStyle(.plain)
                }
                .padding(14)
                .background(palette.cardBackground)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(palette.divider, lineWidth: 1))
                .cornerRadius(10)
            }
        }
    }

    @ViewBuilder
    private func notesTab(palette: BibliaPalette) -> some View {
        let items = filteredNotes
        if items.isEmpty {
            emptyBox("Sin notas guardadas. Crea notas de estudio, bosquejos o apuntes de predicación.", palette: palette)
        } else {
            ForEach(items) { note in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Button {
                            vm.navigateTo(book: note.book, chapter: note.chapter, verse: note.verse)
                            vm.activeSection = .study
                        } label: {
                            Text(note.title)
                                .font(.headline)
                                .foregroundColor(palette.accent)
                        }
                        .buttonStyle(.plain)
                        Spacer()
                        Text(note.folderName)
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(palette.accentSoft)
                            .foregroundColor(palette.accent)
                            .cornerRadius(5)
                    }

                    Text("\(vm.bookName(for: note.book)) \(note.chapter)\(note.verse.map { ":\($0)" } ?? "")")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(palette.textSecondary)

                    Text(note.body)
                        .font(.subheadline)
                        .foregroundColor(palette.textPrimary)
                        .lineLimit(5)

                    HStack {
                        Button("Editar") {
                            editingNote = note
                            showNewNoteSheet = true
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundColor(palette.accent)

                        Spacer()

                        Button("Eliminar") {
                            vm.deleteNote(id: note.id)
                        }
                        .font(.caption)
                        .foregroundColor(.red)
                    }
                }
                .padding(14)
                .background(palette.cardBackground)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(palette.divider, lineWidth: 1))
                .cornerRadius(12)
            }
        }
    }

    @ViewBuilder
    private func historyTab(palette: BibliaPalette) -> some View {
        HStack {
            Text("Lecturas recientes")
                .font(.headline)
                .foregroundColor(palette.textPrimary)
            Spacer()
            if !vm.history.isEmpty {
                Button("Limpiar historial") {
                    vm.clearReadingHistory()
                }
                .font(.caption.weight(.semibold))
                .foregroundColor(.red)
            }
        }

        if vm.history.isEmpty {
            emptyBox("El historial de lectura se registrará automáticamente conforme navegues por la Biblia.", palette: palette)
        } else {
            ForEach(vm.history) { entry in
                Button {
                    vm.navigateTo(book: entry.book, chapter: entry.chapter, verse: entry.verse, versionId: entry.versionId)
                    vm.activeSection = .reader
                } label: {
                    HStack {
                        Image(systemName: "clock")
                            .foregroundColor(palette.accent)
                        Text("\(vm.bookName(for: entry.book)) \(entry.chapter):\(entry.verse)")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(palette.textPrimary)
                        Spacer()
                        Text(entry.versionId)
                            .font(.caption.weight(.bold))
                            .foregroundColor(palette.textSecondary)
                    }
                    .padding(12)
                    .background(palette.cardBackground)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(palette.divider, lineWidth: 1))
                    .cornerRadius(10)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var filteredFavorites: [FavoriteItem] {
        let base = vm.favorites.filter { selectedCollectionId == nil || $0.collectionId == selectedCollectionId }
        let q = filterQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return base }
        let norm = q.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es_ES"))
        return base.filter {
            ($0.verseText + " " + $0.comment + " " + $0.tagsDisplay)
                .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es_ES"))
                .contains(norm)
        }
    }

    private var filteredNotes: [StudyNote] {
        let q = filterQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return vm.notes }
        let norm = q.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es_ES"))
        return vm.notes.filter {
            ($0.title + " " + $0.body + " " + $0.folderName)
                .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es_ES"))
                .contains(norm)
        }
    }

    private func emptyBox(_ text: String, palette: BibliaPalette) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundColor(palette.textSecondary)
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.cardBackground)
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(palette.divider, lineWidth: 1))
            .cornerRadius(12)
    }
}

// MARK: - Sheets for Favorites, Collections, and Notes

struct AddFavoriteSheet: View {
    @EnvironmentObject private var vm: BibliaViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var selectedCollectionId: String? = "col-predicaciones"
    @State private var tagsText: String = ""
    @State private var commentText: String = ""

    var body: some View {
        let info = vm.formattedSelectedTextAndReference()
        NavigationView {
            Form {
                Section(header: Text("Pasaje")) {
                    Text(info.reference)
                        .font(.headline)
                    Text(info.text)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        .lineLimit(4)
                }

                Section(header: Text("Colección temática")) {
                    Picker("Colección", selection: $selectedCollectionId) {
                        Text("Sin colección").tag(String?.none)
                        ForEach(vm.collections) { col in
                            Text(col.name).tag(String?.some(col.id))
                        }
                    }
                }

                Section(header: Text("Etiquetas (separadas por comas)")) {
                    TextField("fe, gracia, evangelio", text: $tagsText)
                }

                Section(header: Text("Comentario personal")) {
                    TextEditor(text: $commentText)
                        .frame(minHeight: 90)
                }
            }
            .navigationTitle("Guardar Favorito")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Guardar") {
                        let tags = tagsText.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
                        vm.addSelectionToFavorites(collectionId: selectedCollectionId, tags: tags, comment: commentText)
                        vm.clearSelection()
                        dismiss()
                    }
                    .font(.headline)
                }
            }
        }
        .navigationViewStyle(.stack)
    }
}

struct EditFavoriteSheet: View {
    @EnvironmentObject private var vm: BibliaViewModel
    @Environment(\.dismiss) private var dismiss

    @State var favorite: FavoriteItem
    @State private var tagsText: String = ""

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("Texto")) {
                    Text(favorite.verseText)
                        .font(.subheadline)
                }
                Section(header: Text("Colección")) {
                    Picker("Colección", selection: $favorite.collectionId) {
                        Text("Sin colección").tag(String?.none)
                        ForEach(vm.collections) { col in
                            Text(col.name).tag(String?.some(col.id))
                        }
                    }
                }
                Section(header: Text("Etiquetas")) {
                    TextField("Separadas por coma", text: $tagsText)
                }
                Section(header: Text("Comentario")) {
                    TextEditor(text: $favorite.comment)
                        .frame(minHeight: 100)
                }
            }
            .navigationTitle("Editar Favorito")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                tagsText = favorite.tagsDisplay
            }
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Guardar") {
                        favorite.tags = tagsText.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
                        vm.updateFavorite(favorite)
                        dismiss()
                    }
                    .font(.headline)
                }
            }
        }
        .navigationViewStyle(.stack)
    }
}

struct VerseNoteEditorSheet: View {
    @EnvironmentObject private var vm: BibliaViewModel
    @Environment(\.dismiss) private var dismiss

    let book: Int
    let chapter: Int
    let verse: Int?
    let existingNote: StudyNote?

    @State private var title: String = ""
    @State private var folderName: String = "Estudio General"
    @State private var tagsText: String = ""
    @State private var bodyText: String = ""

    var body: some View {
        let palette = vm.settings.theme.palette

        NavigationView {
            Form {
                Section(header: Text("Referencia")) {
                    Text("\(vm.bookName(for: book)) \(chapter)\(verse.map { ":\($0)" } ?? " (Capítulo completo)")")
                        .font(.headline)
                }

                Section(header: Text("Título y Cuaderno")) {
                    TextField("Título de la nota o sermón", text: $title)
                    TextField("Cuaderno o carpeta (ej. Predicaciones, Romanos)", text: $folderName)
                    TextField("Etiquetas (separadas por coma)", text: $tagsText)
                }

                Section(header: Text("Contenido")) {
                    MultilineNoteEditor(
                        text: $bodyText,
                        textColor: UIColor(palette.textPrimary),
                        backgroundColor: UIColor(palette.cardBackground)
                    )
                    .frame(minHeight: 220)
                }
            }
            .navigationTitle(existingNote == nil ? "Nueva Nota de Estudio" : "Editar Nota")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                if let n = existingNote {
                    title = n.title
                    folderName = n.folderName
                    tagsText = n.tags.joined(separator: ", ")
                    bodyText = n.body
                } else {
                    title = "\(vm.bookName(for: book)) \(chapter)\(verse.map { ":\($0)" } ?? "")"
                }
            }
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Guardar") {
                        let tags = tagsText.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
                        vm.saveStudyNote(
                            id: existingNote?.id,
                            scope: existingNote?.scope ?? (verse == nil ? "chapter" : "verse"),
                            book: existingNote?.book ?? book,
                            chapter: existingNote?.chapter ?? chapter,
                            verse: existingNote?.verse ?? verse,
                            folderName: folderName,
                            title: title,
                            body: bodyText,
                            tags: tags
                        )
                        dismiss()
                    }
                    .font(.headline)
                }
            }
        }
        .navigationViewStyle(.stack)
    }
}

struct CreateCollectionSheet: View {
    @EnvironmentObject private var vm: BibliaViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var name: String = ""
    @State private var icon: String = "bookmark.fill"
    @State private var colorHex: String = "#8F3D30"

    private let iconOptions = ["bookmark.fill", "star.fill", "heart.fill", "flame.fill", "sun.max.fill", "book.fill", "mic.fill"]

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("Nombre de la colección")) {
                    TextField("Ej. Estudio de Romanos, Jóvenes", text: $name)
                }
                Section(header: Text("Ícono")) {
                    Picker("Ícono", selection: $icon) {
                        ForEach(iconOptions, id: \.self) { ic in
                            Label(ic, systemImage: ic).tag(ic)
                        }
                    }
                }
            }
            .navigationTitle("Nueva Colección")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Crear") {
                        vm.createCollection(name: name, icon: icon, colorHex: colorHex)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .navigationViewStyle(.stack)
    }
}
