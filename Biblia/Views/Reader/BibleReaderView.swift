import SwiftUI
import UIKit

struct BibleReaderView: View {
    @EnvironmentObject private var vm: BibliaViewModel
    @State private var showTypographyPopover = false
    @State private var showShareSheet = false

    var body: some View {
        let palette = vm.settings.theme.palette

        GeometryReader { geo in
            let isWide = geo.size.width >= 680

            VStack(spacing: 0) {
                readerToolbar(palette: palette, isWide: isWide)
                Rectangle().fill(palette.divider).frame(height: 1)

                if vm.isInterlinearActive {
                    InterlinearReaderView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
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
                                            palette: palette,
                                            settings: vm.settings,
                                            onTapVerse: {
                                                vm.toggleVerseSelection(verse.verse)
                                            },
                                            onToggleStar: {
                                                vm.toggleStarFavorite(verse: verse)
                                            }
                                        )
                                        .id(verse.verse)
                                    }

                                    chapterFooter(palette: palette)
                                }
                                .frame(maxWidth: 740, alignment: .leading)
                                .padding(.horizontal, isWide ? 36 : 16)
                                .padding(.top, 22)
                                .padding(.bottom, vm.selectedVerses.isEmpty ? 34 : 90)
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
            }
        }
        .background(palette.background)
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
        HStack(spacing: 8) {
            // Selector rápido Antiguo / Nuevo Testamento
            HStack(spacing: 2) {
                testamentPill(title: "AT", testament: 1, palette: palette)
                testamentPill(title: "NT", testament: 2, palette: palette)
            }
            .padding(2)
            .background(palette.cardBackground)
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(palette.divider, lineWidth: 1))
            .cornerRadius(9)

            // Selector de Libro y Capítulo (Génesis a Apocalipsis)
            Button {
                vm.isQuickNavPresented = true
            } label: {
                HStack(spacing: 6) {
                    Text(vm.currentReferenceTitle)
                        .font(.system(size: 15, weight: .semibold))
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .bold))
                }
                .foregroundColor(palette.textPrimary)
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(palette.cardBackground)
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(palette.divider, lineWidth: 1))
                .cornerRadius(9)
            }
            .buttonStyle(.plain)

            // Flechas capítulo anterior / siguiente
            HStack(spacing: 2) {
                Button {
                    vm.previousChapter()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 14, weight: .semibold))
                        .frame(width: 30, height: 32)
                }
                .buttonStyle(.plain)

                Button {
                    vm.nextChapter()
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .semibold))
                        .frame(width: 30, height: 32)
                }
                .buttonStyle(.plain)
            }
            .foregroundColor(palette.textSecondary)

            Spacer()

            // Botón superior para activar/desactivar Interlineal (Español arriba / Griego abajo)
            Button {
                vm.toggleInterlinear()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "rectangle.split.1x2.fill")
                        .font(.system(size: 13, weight: .semibold))
                    Text("Interlineal")
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                }
                .foregroundColor(vm.isInterlinearActive ? Color(red: 0.08, green: 0.09, blue: 0.11) : palette.accent)
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(vm.isInterlinearActive ? palette.accent : palette.accentSoft)
                .overlay(
                    RoundedRectangle(cornerRadius: 9)
                        .stroke(vm.isInterlinearActive ? palette.accent : palette.accent.opacity(0.35), lineWidth: 1)
                )
                .cornerRadius(9)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Activar o desactivar modo interlineal")

            // Tipografía rápida
            Button {
                showTypographyPopover.toggle()
            } label: {
                Image(systemName: "textformat.size")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(palette.textPrimary)
                    .frame(width: 34, height: 34)
                    .background(palette.cardBackground)
                    .overlay(RoundedRectangle(cornerRadius: 9).stroke(palette.divider, lineWidth: 1))
                    .cornerRadius(9)
            }
            .buttonStyle(.plain)
            .popover(isPresented: $showTypographyPopover) {
                TypographyPopoverView()
                    .environmentObject(vm)
                    .frame(width: 310)
            }

            if isWide && !vm.isInterlinearActive {
                Button {
                    vm.isPulpitFullscreen = true
                } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(palette.textPrimary)
                        .frame(width: 34, height: 34)
                        .background(palette.cardBackground)
                        .overlay(RoundedRectangle(cornerRadius: 9).stroke(palette.divider, lineWidth: 1))
                        .cornerRadius(9)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Lectura a pantalla completa")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(palette.secondaryBackground)
    }

    private func testamentPill(title: String, testament: Int, palette: BibliaPalette) -> some View {
        let active = vm.currentTestament == testament
        return Button {
            vm.switchTestament(testament)
        } label: {
            Text(title)
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(active ? Color(red: 0.08, green: 0.09, blue: 0.11) : palette.textSecondary)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(active ? palette.accent : Color.clear)
                .cornerRadius(7)
        }
        .buttonStyle(.plain)
    }

    private func chapterHeader(palette: BibliaPalette) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(vm.currentBook?.testamentTitle.uppercased() ?? "")
                    .font(.caption.weight(.semibold))
                    .tracking(1.1)
                    .foregroundColor(palette.accent)
                Spacer()
                Text(vm.currentVersion?.shortName ?? "RV1909")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(palette.textSecondary)
            }

            Text("\(vm.currentBook?.nameES ?? "") \(vm.currentChapter)")
                .font(.system(size: 28, weight: .bold, design: .serif))
                .foregroundColor(palette.textPrimary)

            if let summary = vm.currentBook?.summaryES, !summary.isEmpty {
                Text(summary)
                    .font(.caption)
                    .foregroundColor(palette.textSecondary)
                    .padding(.bottom, 4)
            }

            Rectangle()
                .fill(palette.divider)
                .frame(height: 1)
                .padding(.bottom, 6)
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
                .font(.subheadline.weight(.semibold))
                .foregroundColor(Color(red: 0.08, green: 0.09, blue: 0.11))
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(palette.accent)
                .cornerRadius(10)
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 18)
    }

    private func selectionActionBar(palette: BibliaPalette) -> some View {
        HStack(spacing: 10) {
            Text("\(vm.selectedVerses.count) sel.")
                .font(.caption.weight(.bold))
                .foregroundColor(palette.accent)
                .padding(.leading, 6)

            actionChip(title: "Favorito ★", icon: "star.fill", palette: palette) {
                vm.addSelectionToFavorites(collectionId: nil, tags: [], comment: "")
                vm.clearSelection()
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
                    .font(.system(size: 20))
                    .foregroundColor(palette.textSecondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(palette.elevatedBackground)
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(palette.divider, lineWidth: 1))
        .cornerRadius(14)
        .shadow(color: .black.opacity(0.3), radius: 10, y: 4)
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
            .padding(.horizontal, 11)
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
    let palette: BibliaPalette
    let settings: AppSettings
    let onTapVerse: () -> Void
    let onToggleStar: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Button(action: onTapVerse) {
                verseTextContent
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button(action: onToggleStar) {
                Image(systemName: isFavorite ? "star.fill" : "star")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(isFavorite ? palette.favoriteMark : palette.textSecondary.opacity(0.55))
                    .frame(width: 34, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isFavorite ? "Quitar estrella de favorito" : "Marcar versículo con estrella")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(isSelected ? palette.selectionHighlight : (isHighlighted ? palette.accentSoft : Color.clear))
        )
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
                            .foregroundColor(active ? Color(red: 0.08, green: 0.09, blue: 0.11) : palette.textPrimary)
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
                        .foregroundColor(palette.textPrimary)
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
                        .foregroundColor(palette.textPrimary)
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
            .foregroundColor(palette.textPrimary)
            .tint(palette.accent)
        }
        .padding(16)
        .background(palette.background)
    }
}
