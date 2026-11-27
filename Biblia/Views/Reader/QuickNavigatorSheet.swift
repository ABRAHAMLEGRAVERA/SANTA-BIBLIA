import SwiftUI

struct QuickNavigatorSheet: View {
    @EnvironmentObject private var vm: BibliaViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var filterText: String = ""
    @State private var selectedTestament: Int = 0 // 0=Todos, 1=AT, 2=NT
    @State private var pickedBook: BibleBook?
    @State private var pickedChapter: Int?

    var body: some View {
        let palette = vm.settings.theme.palette

        NavigationView {
            VStack(spacing: 0) {
                // Buscador directo de cita o libro (ej. "Jn 3:16", "Salmos 23", "Romanos")
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(palette.textSecondary)
                    TextField("Ir a cita o libro (ej. Jn 3:16, Sal 23, Efesios)", text: $filterText)
                        .textFieldStyle(.plain)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                        .onSubmit {
                            jumpIfDirectReference()
                        }

                    if !filterText.isEmpty {
                        Button {
                            filterText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(palette.textSecondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(12)
                .background(palette.cardBackground)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(palette.divider, lineWidth: 1))
                .cornerRadius(10)
                .padding(.horizontal, 16)
                .padding(.top, 12)

                if let parsedRef = BibleReferenceParser.parse(filterText, books: vm.books) {
                    Button {
                        vm.navigateTo(book: parsedRef.book, chapter: parsedRef.chapter, verse: parsedRef.verseStart)
                        dismiss()
                    } label: {
                        HStack {
                            Image(systemName: "bolt.fill")
                            Text("Ir directamente a \(vm.bookName(for: parsedRef.book)) \(parsedRef.chapter)\(parsedRef.verseStart.map { ":\($0)" } ?? "")")
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                            Image(systemName: "arrow.right")
                        }
                        .foregroundColor(.white)
                        .padding(12)
                        .background(palette.accent)
                        .cornerRadius(10)
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 16)
                    .padding(.top, 10)
                }

                // Historial rápido reciente
                if pickedBook == nil && !vm.history.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(vm.history.prefix(6)) { item in
                                Button {
                                    vm.navigateTo(book: item.book, chapter: item.chapter, verse: item.verse, versionId: item.versionId)
                                    dismiss()
                                } label: {
                                    Text("\(vm.bookName(for: item.book)) \(item.chapter):\(item.verse)")
                                        .font(.caption.weight(.medium))
                                        .foregroundColor(palette.textPrimary)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                        .background(palette.cardBackground)
                                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(palette.divider, lineWidth: 1))
                                        .cornerRadius(8)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                    .padding(.top, 10)
                }

                if let book = pickedBook {
                    chapterAndVersePicker(for: book, palette: palette)
                } else {
                    booksGrid(palette: palette)
                }
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle(pickedBook?.nameES ?? "Selector Rápido")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    if pickedBook != nil {
                        Button("Libros") {
                            if pickedChapter != nil {
                                pickedChapter = nil
                            } else {
                                pickedBook = nil
                            }
                        }
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Cerrar") { dismiss() }
                }
            }
        }
        .navigationViewStyle(.stack)
    }

    private func booksGrid(palette: BibliaPalette) -> some View {
        VStack(spacing: 10) {
            Picker("Testamento", selection: $selectedTestament) {
                Text("Todos (66)").tag(0)
                Text("Antiguo T. (39)").tag(1)
                Text("Nuevo T. (27)").tag(2)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.top, 10)

            let filtered = filteredBooks
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 145), spacing: 10)], spacing: 10) {
                    ForEach(filtered) { book in
                        let isCurrent = book.id == vm.currentBookId
                        Button {
                            if book.chapters == 1 {
                                vm.navigateTo(book: book.id, chapter: 1)
                                dismiss()
                            } else {
                                pickedBook = book
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(book.abbrES)
                                        .font(.caption.weight(.bold))
                                        .foregroundColor(palette.accent)
                                    Spacer()
                                    Text("\(book.chapters) cap.")
                                        .font(.caption2)
                                        .foregroundColor(palette.textSecondary)
                                }
                                Text(book.nameES)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(palette.textPrimary)
                                    .lineLimit(1)
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(isCurrent ? palette.accentSoft : palette.cardBackground)
                            .overlay(
                                RoundedRectangle(cornerRadius: 10)
                                    .stroke(isCurrent ? palette.accent : palette.divider, lineWidth: 1)
                            )
                            .cornerRadius(10)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(16)
            }
        }
    }

    private func chapterAndVersePicker(for book: BibleBook, palette: BibliaPalette) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if let ch = pickedChapter {
                HStack {
                    Text("\(book.nameES) \(ch) — Elige versículo")
                        .font(.headline)
                        .foregroundColor(palette.textPrimary)
                    Spacer()
                    Button("Ir al cap. \(ch)") {
                        vm.navigateTo(book: book.id, chapter: ch)
                        dismiss()
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(palette.accent)
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)

                ScrollView {
                    let totalVerses = vm.verseCount(book: book.id, chapter: ch)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 56), spacing: 10)], spacing: 10) {
                        ForEach(1...totalVerses, id: \.self) { v in
                            Button {
                                vm.navigateTo(book: book.id, chapter: ch, verse: v)
                                dismiss()
                            } label: {
                                Text("\(v)")
                                    .font(.headline)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 46)
                                    .foregroundColor(palette.textPrimary)
                                    .background(palette.cardBackground)
                                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(palette.divider, lineWidth: 1))
                                    .cornerRadius(10)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(16)
                }
            } else {
                Text("Elige un capítulo de \(book.nameES)")
                    .font(.headline)
                    .foregroundColor(palette.textPrimary)
                    .padding(.horizontal, 16)
                    .padding(.top, 12)

                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 62), spacing: 10)], spacing: 10) {
                        ForEach(1...book.chapters, id: \.self) { ch in
                            let isCurrent = (book.id == vm.currentBookId && ch == vm.currentChapter)
                            Button {
                                vm.navigateTo(book: book.id, chapter: ch)
                                dismiss()
                            } label: {
                                Text("\(ch)")
                                    .font(.headline)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 50)
                                    .foregroundColor(isCurrent ? .white : palette.textPrimary)
                                    .background(isCurrent ? palette.accent : palette.cardBackground)
                                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(palette.divider, lineWidth: 1))
                                    .cornerRadius(10)
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button("Elegir versículo en cap. \(ch)") {
                                    pickedChapter = ch
                                }
                            }
                        }
                    }
                    .padding(16)
                }
            }
        }
    }

    private var filteredBooks: [BibleBook] {
        let base = vm.books.filter { selectedTestament == 0 || $0.testament == selectedTestament }
        let norm = BibleReferenceParser.normalizeKey(filterText)
        guard !norm.isEmpty else { return base }
        return base.filter {
            BibleReferenceParser.normalizeKey($0.nameES).contains(norm)
                || BibleReferenceParser.normalizeKey($0.nameEN).contains(norm)
                || BibleReferenceParser.normalizeKey($0.abbrES).contains(norm)
        }
    }

    private func jumpIfDirectReference() {
        if let ref = BibleReferenceParser.parse(filterText, books: vm.books) {
            vm.navigateTo(book: ref.book, chapter: ref.chapter, verse: ref.verseStart)
            dismiss()
        }
    }
}
