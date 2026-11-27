import SwiftUI
import UIKit

struct BibleReaderView: View {
    @EnvironmentObject private var vm: BibliaViewModel
    @State private var showTypographyPopover = false
    @State private var showFavoriteSheet = false
    @State private var showNoteSheet = false
    @State private var showShareSheet = false

    var body: some View {
        let palette = vm.settings.theme.palette

        GeometryReader { geo in
            let showInlineStudy = geo.size.width >= 960 && vm.isInspectorVisible

            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    readerToolbar(palette: palette, isWide: geo.size.width >= 700)
                    Rectangle().fill(palette.divider).frame(height: 1)

                    ZStack(alignment: .bottom) {
                        ScrollViewReader { proxy in
                            ScrollView {
                                LazyVStack(alignment: .leading, spacing: CGFloat(vm.settings.lineSpacing)) {
                                    chapterHeader(palette: palette)

                                    ForEach(vm.currentVerses) { verse in
                                        VerseRowView(
                                            verse: verse,
                                            isSelected: vm.selectedVerses.contains(verse.verse),
                                            isHighlighted: vm.highlightedVerse == verse.verse,
                                            isFavorite: vm.isFavorite(vid: verse.id),
                                            isBookmarked: vm.isBookmarked(vid: verse.id),
                                            hasNote: vm.notes.contains { $0.book == verse.book && $0.chapter == verse.chapter && $0.verse == verse.verse },
                                            palette: palette,
                                            settings: vm.settings
                                        ) {
                                            vm.toggleVerseSelection(verse.verse)
                                        }
                                        .id(verse.verse)
                                    }

                                    chapterFooter(palette: palette)
                                }
                                .frame(maxWidth: 740, alignment: .leading)
                                .padding(.horizontal, geo.size.width >= 700 ? 40 : 18)
                                .padding(.top, 24)
                                .padding(.bottom, vm.selectedVerses.isEmpty ? 36 : 96)
                                .frame(maxWidth: .infinity)
                            }
                            .onAppear {
                                if let target = vm.highlightedVerse {
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                                        proxy.scrollTo(target, anchor: .center)
                                    }
                                }
                            }
                            .onChange(of: vm.highlightedVerse) { target in
                                if let target = target {
                                    proxy.scrollTo(target, anchor: .center)
                                }
                            }
                        }

                        if !vm.selectedVerses.isEmpty {
                            selectionActionBar(palette: palette)
                                .padding(.horizontal, 16)
                                .padding(.bottom, 14)
                        }
                    }
                }

                if showInlineStudy {
                    Rectangle().fill(palette.divider).frame(width: 1)
                    StudyInspectorPanel(compactHeader: true)
                        .frame(width: 340)
                        .background(palette.secondaryBackground)
                }
            }
        }
        .background(palette.background)
        .sheet(isPresented: $showFavoriteSheet) {
            AddFavoriteSheet()
                .environmentObject(vm)
        }
        .sheet(isPresented: $showNoteSheet) {
            VerseNoteEditorSheet(
                book: vm.currentBookId,
                chapter: vm.currentChapter,
                verse: vm.selectedVerses.sorted().first ?? vm.activeStudyVerse,
                existingNote: nil
            )
            .environmentObject(vm)
        }
        .sheet(isPresented: $showShareSheet) {
            let formatted = vm.formattedSelectedTextAndReference()
            ShareVerseSheet(
                verseText: formatted.text,
                reference: formatted.reference,
                versionName: formatted.versionName
            )
            .environmentObject(vm)
        }
    }

    private func readerToolbar(palette: BibliaPalette, isWide: Bool) -> some View {
        HStack(spacing: 10) {
            Button {
                vm.isQuickNavPresented = true
            } label: {
                HStack(spacing: 6) {
                    Text(vm.currentReferenceTitle)
                        .font(.system(size: 16, weight: .semibold))
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                }
                .foregroundColor(palette.textPrimary)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(palette.cardBackground)
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(palette.divider, lineWidth: 1))
                .cornerRadius(9)
            }
            .buttonStyle(.plain)

            Menu {
                ForEach(vm.versions) { version in
                    Button {
                        vm.switchVersion(version.id)
                    } label: {
                        HStack {
                            Text("\(version.shortName) — \(version.name)")
                            if version.id == vm.settings.defaultVersionId {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(vm.currentVersion?.shortName ?? vm.settings.defaultVersionId)
                        .font(.system(size: 13, weight: .bold))
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .bold))
                }
                .foregroundColor(palette.accent)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(palette.accentSoft)
                .cornerRadius(9)
            }

            Spacer()

            HStack(spacing: 6) {
                Button {
                    vm.previousChapter()
                } label: {
                    Image(systemName: "chevron.left")
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)
                .foregroundColor(palette.textSecondary)

                Button {
                    vm.nextChapter()
                } label: {
                    Image(systemName: "chevron.right")
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)
                .foregroundColor(palette.textSecondary)
            }

            Button {
                showTypographyPopover.toggle()
            } label: {
                Image(systemName: "textformat.size")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(palette.textPrimary)
                    .frame(width: 36, height: 34)
                    .background(palette.cardBackground)
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(palette.divider, lineWidth: 1))
                    .cornerRadius(8)
            }
            .buttonStyle(.plain)
            .popover(isPresented: $showTypographyPopover) {
                TypographyPopoverView()
                    .environmentObject(vm)
                    .frame(width: 310)
            }

            Button {
                vm.isPulpitFullscreen = true
            } label: {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(palette.textPrimary)
                    .frame(width: 36, height: 34)
                    .background(palette.cardBackground)
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(palette.divider, lineWidth: 1))
                    .cornerRadius(8)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Modo lectura a pantalla completa")

            if isWide {
                Button {
                    vm.isInspectorVisible.toggle()
                } label: {
                    Image(systemName: vm.isInspectorVisible ? "sidebar.right" : "sidebar.left")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(vm.isInspectorVisible ? palette.accent : palette.textSecondary)
                        .frame(width: 36, height: 34)
                        .background(vm.isInspectorVisible ? palette.accentSoft : palette.cardBackground)
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(palette.divider, lineWidth: 1))
                        .cornerRadius(8)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Panel de estudio")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(palette.secondaryBackground)
    }

    private func chapterHeader(palette: BibliaPalette) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(vm.currentBook?.testamentTitle.uppercased() ?? "")
                    .font(.caption.weight(.semibold))
                    .tracking(1.1)
                    .foregroundColor(palette.accent)
                Spacer()
                Text(vm.currentVersion?.name ?? "")
                    .font(.caption)
                    .foregroundColor(palette.textSecondary)
            }

            Text("\(vm.currentBook?.nameES ?? "") \(vm.currentChapter)")
                .font(.system(size: 30, weight: .bold, design: .serif))
                .foregroundColor(palette.textPrimary)

            if let summary = vm.currentBook?.summaryES {
                Text(summary)
                    .font(.caption)
                    .foregroundColor(palette.textSecondary)
                    .padding(.bottom, 6)
            }

            Rectangle()
                .fill(palette.divider)
                .frame(height: 1)
                .padding(.bottom, 8)
        }
    }

    private func chapterFooter(palette: BibliaPalette) -> some View {
        HStack {
            Button {
                vm.previousChapter()
            } label: {
                Label("Capítulo anterior", systemImage: "chevron.left")
                    .font(.subheadline.weight(.medium))
                    .foregroundColor(palette.textPrimary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(palette.cardBackground)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(palette.divider, lineWidth: 1))
                    .cornerRadius(10)
            }
            .buttonStyle(.plain)

            Spacer()

            Button {
                vm.nextChapter()
            } label: {
                HStack(spacing: 6) {
                    Text("Siguiente capítulo")
                    Image(systemName: "chevron.right")
                }
                .font(.subheadline.weight(.medium))
                .foregroundColor(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(palette.accent)
                .cornerRadius(10)
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 20)
    }

    private func selectionActionBar(palette: BibliaPalette) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Text("\(vm.selectedVerses.count) sel.")
                    .font(.caption.weight(.bold))
                    .foregroundColor(palette.accent)
                    .padding(.horizontal, 8)

                actionChip(title: "Favorito", icon: "star.fill", palette: palette) {
                    showFavoriteSheet = true
                }

                actionChip(title: "Marcador", icon: "bookmark.fill", palette: palette) {
                    if let first = vm.selectedVerses.sorted().first {
                        vm.toggleBookmark(verseNumber: first)
                    }
                }

                actionChip(title: "Nota", icon: "square.and.pencil", palette: palette) {
                    showNoteSheet = true
                }

                actionChip(title: "Interlineal", icon: "character.book.closed", palette: palette) {
                    if let first = vm.selectedVerses.sorted().first {
                        vm.selectInterlinearVerse(first)
                    }
                    vm.activeSection = .interlinear
                }

                actionChip(title: "Comparar", icon: "rectangle.split.2x1", palette: palette) {
                    if let first = vm.selectedVerses.sorted().first {
                        vm.selectComparisonVerse(first)
                    }
                    vm.activeSection = .compare
                }

                actionChip(title: "Copiar", icon: "doc.on.doc", palette: palette) {
                    let info = vm.formattedSelectedTextAndReference()
                    UIPasteboard.general.string = "\(info.text)\n— \(info.reference) (\(info.versionName))"
                    vm.clearSelection()
                }

                actionChip(title: "Compartir", icon: "square.and.arrow.up", palette: palette) {
                    showShareSheet = true
                }

                Button {
                    vm.clearSelection()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 18))
                        .foregroundColor(palette.textSecondary)
                        .padding(.horizontal, 4)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
        }
        .background(palette.elevatedBackground)
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(palette.divider, lineWidth: 1))
        .cornerRadius(14)
    }

    private func actionChip(title: String, icon: String, palette: BibliaPalette, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 12))
                Text(title)
                    .font(.caption.weight(.semibold))
            }
            .foregroundColor(palette.textPrimary)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(palette.cardBackground)
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(palette.divider, lineWidth: 1))
            .cornerRadius(8)
        }
        .buttonStyle(.plain)
    }
}

private struct VerseRowView: View {
    let verse: BibleVerse
    let isSelected: Bool
    let isHighlighted: Bool
    let isFavorite: Bool
    let isBookmarked: Bool
    let hasNote: Bool
    let palette: BibliaPalette
    let settings: AppSettings
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(alignment: .top, spacing: 10) {
                if isFavorite || isBookmarked || hasNote {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(isFavorite ? palette.favoriteMark : palette.bookmarkMark)
                        .frame(width: 3)
                        .padding(.vertical, 4)
                }

                verseTextContent
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(isSelected ? palette.selectionHighlight : (isHighlighted ? palette.accentSoft : Color.clear))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var verseTextContent: Text {
        if settings.showVerseNumbers {
            return Text("\(verse.verse)  ")
                .font(.system(size: max(12, CGFloat(settings.fontSize) * 0.65), weight: .bold))
                .foregroundColor(palette.accent)
            + Text(verse.text)
                .font(settings.readerFont())
                .foregroundColor(palette.textPrimary)
        } else {
            return Text(verse.text)
                .font(settings.readerFont())
                .foregroundColor(palette.textPrimary)
        }
    }
}

struct TypographyPopoverView: View {
    @EnvironmentObject private var vm: BibliaViewModel

    var body: some View {
        let palette = vm.settings.theme.palette

        VStack(alignment: .leading, spacing: 16) {
            Text("Lectura y Apariencia")
                .font(.headline)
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
                            .background(active ? palette.accent : palette.cardBackground)
                            .foregroundColor(active ? .white : palette.textPrimary)
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(palette.divider, lineWidth: 1))
                            .cornerRadius(8)
                    }
                    .buttonStyle(.plain)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Tamaño de letra")
                        .font(.subheadline)
                    Spacer()
                    Text("\(Int(vm.settings.fontSize)) pt")
                        .font(.caption.monospacedDigit())
                        .foregroundColor(palette.textSecondary)
                }
                Slider(
                    value: Binding(
                        get: { vm.settings.fontSize },
                        set: { newVal in vm.updateSettings { $0.fontSize = newVal } }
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
                    Spacer()
                    Text("\(Int(vm.settings.lineSpacing)) pt")
                        .font(.caption.monospacedDigit())
                        .foregroundColor(palette.textSecondary)
                }
                Slider(
                    value: Binding(
                        get: { vm.settings.lineSpacing },
                        set: { newVal in vm.updateSettings { $0.lineSpacing = newVal } }
                    ),
                    in: 2...20,
                    step: 1
                )
                .tint(palette.accent)
            }

            Picker("Tipografía", selection: Binding(
                get: { vm.settings.fontStyle },
                set: { val in vm.updateSettings { $0.fontStyle = val } }
            )) {
                ForEach(ReaderFontStyle.allCases) { style in
                    Text(style.displayName).tag(style)
                }
            }
            .pickerStyle(.segmented)

            Toggle("Mostrar números de versículos", isOn: Binding(
                get: { vm.settings.showVerseNumbers },
                set: { val in vm.updateSettings { $0.showVerseNumbers = val } }
            ))
            .font(.subheadline)
        }
        .padding(16)
        .background(palette.background)
    }
}
