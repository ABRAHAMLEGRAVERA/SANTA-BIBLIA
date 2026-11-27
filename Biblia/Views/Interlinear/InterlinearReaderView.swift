import SwiftUI

struct InterlinearReaderView: View {
    @EnvironmentObject private var vm: BibliaViewModel
    @State private var showWordInspectorSheet = false

    var body: some View {
        let palette = vm.settings.theme.palette
        let isHebrew = (vm.currentBook?.testament ?? 2) == 1

        GeometryReader { geo in
            let isWide = geo.size.width >= 940

            VStack(spacing: 0) {
                interlinearHeader(palette: palette, isHebrew: isHebrew)
                Rectangle().fill(palette.divider).frame(height: 1)

                HStack(spacing: 0) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 18) {
                            // Línea superior: texto bíblico en español (RV1909)
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text("TEXTO BÍBLICO EN ESPAÑOL (RV1909)")
                                        .font(.caption.weight(.bold))
                                        .tracking(0.8)
                                        .foregroundColor(palette.accent)
                                    Spacer()
                                    Text("\(vm.currentBook?.nameES ?? "") \(vm.currentChapter):\(vm.interlinearVerseNumber)")
                                        .font(.caption.weight(.semibold))
                                        .foregroundColor(palette.textSecondary)
                                }

                                let spanishVerse = vm.currentVerses.first(where: { $0.verse == vm.interlinearVerseNumber })?.text
                                    ?? "Cargando versículo…"

                                Text(spanishVerse)
                                    .font(.system(size: 21, weight: .regular, design: .serif))
                                    .foregroundColor(palette.textPrimary)
                                    .lineSpacing(6)
                            }
                            .padding(16)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(palette.cardBackground)
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(palette.divider, lineWidth: 1))
                            .cornerRadius(12)

                            // Línea inferior: palabras originales alineadas
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Text(isHebrew ? "HEBREO MASORÉTICO (WLCM) + ALINEACIÓN RV1909" : "GRIEGO KOINÉ (SBLGNT) + ALINEACIÓN RV1909")
                                        .font(.caption.weight(.bold))
                                        .tracking(0.8)
                                        .foregroundColor(palette.accent)
                                    Spacer()
                                    Text("\(vm.currentInterlinearTokens.count) palabras")
                                        .font(.caption)
                                        .foregroundColor(palette.textSecondary)
                                }

                                if vm.currentInterlinearTokens.isEmpty {
                                    Text("No hay datos interlineales disponibles para este versículo.")
                                        .font(.subheadline)
                                        .foregroundColor(palette.textSecondary)
                                        .padding(16)
                                } else {
                                    LazyVGrid(
                                        columns: [GridItem(.adaptive(minimum: 132), spacing: 10)],
                                        spacing: 10
                                    ) {
                                        ForEach(vm.currentInterlinearTokens) { token in
                                            InterlinearTokenCard(
                                                token: token,
                                                detailed: vm.settings.interlinearDetailedMode,
                                                isSelected: vm.inspectedToken?.id == token.id,
                                                palette: palette
                                            ) {
                                                vm.inspectInterlinearToken(token)
                                                if !isWide {
                                                    showWordInspectorSheet = true
                                                }
                                            }
                                        }
                                    }
                                    .environment(\.layoutDirection, isHebrew ? .rightToLeft : .leftToRight)
                                }
                            }

                            // Selector rápido de versículos del capítulo
                            if !vm.currentVerses.isEmpty {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("Versículos de \(vm.currentReferenceTitle)")
                                        .font(.caption.weight(.semibold))
                                        .foregroundColor(palette.textSecondary)
                                    ScrollView(.horizontal, showsIndicators: false) {
                                        HStack(spacing: 6) {
                                            ForEach(vm.currentVerses) { v in
                                                let active = v.verse == vm.interlinearVerseNumber
                                                Button {
                                                    vm.selectInterlinearVerse(v.verse)
                                                } label: {
                                                    Text("\(v.verse)")
                                                        .font(.subheadline.weight(.semibold))
                                                        .frame(width: 36, height: 34)
                                                        .foregroundColor(active ? .white : palette.textPrimary)
                                                        .background(active ? palette.accent : palette.cardBackground)
                                                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(palette.divider, lineWidth: 1))
                                                        .cornerRadius(8)
                                                }
                                                .buttonStyle(.plain)
                                            }
                                        }
                                    }
                                }
                                .padding(.top, 6)
                            }
                        }
                        .padding(20)
                    }

                    if isWide {
                        Rectangle().fill(palette.divider).frame(width: 1)
                        LexiconInspectorPanel()
                            .frame(width: 360)
                            .background(palette.secondaryBackground)
                    }
                }
            }
        }
        .background(palette.background)
        .sheet(isPresented: $showWordInspectorSheet) {
            NavigationView {
                LexiconInspectorPanel()
                    .environmentObject(vm)
                    .navigationTitle("Análisis Léxico")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .navigationBarTrailing) {
                            Button("Cerrar") { showWordInspectorSheet = false }
                        }
                    }
            }
            .navigationViewStyle(.stack)
        }
    }

    private func interlinearHeader(palette: BibliaPalette, isHebrew: Bool) -> some View {
        HStack(spacing: 10) {
            Button {
                vm.isQuickNavPresented = true
            } label: {
                HStack(spacing: 6) {
                    Text("\(vm.currentReferenceTitle):\(vm.interlinearVerseNumber)")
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

            HStack(spacing: 4) {
                Button {
                    let prev = max(1, vm.interlinearVerseNumber - 1)
                    vm.selectInterlinearVerse(prev)
                } label: {
                    Image(systemName: "chevron.left")
                        .frame(width: 30, height: 30)
                }
                .buttonStyle(.plain)

                Button {
                    let maxV = vm.currentVerses.last?.verse ?? vm.interlinearVerseNumber
                    let next = min(maxV, vm.interlinearVerseNumber + 1)
                    vm.selectInterlinearVerse(next)
                } label: {
                    Image(systemName: "chevron.right")
                        .frame(width: 30, height: 30)
                }
                .buttonStyle(.plain)
            }
            .foregroundColor(palette.textSecondary)

            Spacer()

            Picker("Vista", selection: Binding(
                get: { vm.settings.interlinearDetailedMode },
                set: { val in vm.updateSettings { $0.interlinearDetailedMode = val } }
            )) {
                Text("Sencilla").tag(false)
                Text("Detallada").tag(true)
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 190)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(palette.secondaryBackground)
    }
}

private struct InterlinearTokenCard: View {
    let token: InterlinearToken
    let detailed: Bool
    let isSelected: Bool
    let palette: BibliaPalette
    let onTap: () -> Void

    var body: some View {
        let translit = HebrewGreekTransliterator.transliterate(token.word, isHebrew: token.isHebrew)

        Button(action: onTap) {
            VStack(alignment: .center, spacing: 5) {
                // Equivalencia española alineada (Aquifer RV1909)
                Text(token.esAligned.isEmpty ? "—" : token.esAligned)
                    .font(.caption.weight(.semibold))
                    .foregroundColor(palette.accent)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)

                // Palabra original griega o hebrea
                Text(token.word)
                    .font(.system(size: token.isHebrew ? 22 : 19, weight: .semibold, design: .serif))
                    .foregroundColor(palette.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                // Transliteración
                Text(translit)
                    .font(.caption2)
                    .italic()
                    .foregroundColor(palette.textSecondary)
                    .lineLimit(1)

                if detailed {
                    Divider()
                    HStack(spacing: 4) {
                        if !token.strongs.isEmpty {
                            Text(token.strongs)
                                .font(.caption2.weight(.bold).monospacedDigit())
                                .foregroundColor(palette.accent)
                        }
                        if !token.morph.isEmpty {
                            Text(token.morph)
                                .font(.caption2.monospaced())
                                .foregroundColor(palette.textSecondary)
                        }
                    }
                    .lineLimit(1)

                    if !token.gloss.isEmpty {
                        Text(token.gloss)
                            .font(.caption2)
                            .foregroundColor(palette.textSecondary)
                            .lineLimit(1)
                    }
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: detailed ? 116 : 86)
            .background(isSelected ? palette.accentSoft : palette.cardBackground)
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(isSelected ? palette.accent : palette.divider, lineWidth: isSelected ? 1.5 : 1)
            )
            .cornerRadius(10)
        }
        .buttonStyle(.plain)
        .environment(\.layoutDirection, .leftToRight)
    }
}

struct LexiconInspectorPanel: View {
    @EnvironmentObject private var vm: BibliaViewModel

    var body: some View {
        let palette = vm.settings.theme.palette

        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let token = vm.inspectedToken {
                    let translit = HebrewGreekTransliterator.transliterate(token.word, isHebrew: token.isHebrew)

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(token.isHebrew ? "HEBREO" : "GRIEGO")
                                .font(.caption2.weight(.bold))
                                .foregroundColor(palette.accent)
                            Spacer()
                            if !token.strongs.isEmpty {
                                Text("Strong \(token.strongs)")
                                    .font(.caption.weight(.bold))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(palette.accentSoft)
                                    .foregroundColor(palette.accent)
                                    .cornerRadius(6)
                            }
                        }

                        Text(token.word)
                            .font(.system(size: 32, weight: .bold, design: .serif))
                            .foregroundColor(palette.textPrimary)

                        Text("Transliteración: \(translit)")
                            .font(.subheadline)
                            .italic()
                            .foregroundColor(palette.textSecondary)

                        if !token.esAligned.isEmpty {
                            Text("Alineación RV1909: \(token.esAligned)")
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(palette.textPrimary)
                        }
                        if !token.gloss.isEmpty {
                            Text("Glosa léxica base: \(token.gloss)")
                                .font(.caption)
                                .foregroundColor(palette.textSecondary)
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(palette.cardBackground)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(palette.divider, lineWidth: 1))
                    .cornerRadius(12)

                    // Análisis morfológico
                    VStack(alignment: .leading, spacing: 6) {
                        Text("MORFOLOGÍA")
                            .font(.caption.weight(.bold))
                            .foregroundColor(palette.accent)
                        Text(vm.inspectedMorphDescription)
                            .font(.subheadline)
                            .foregroundColor(palette.textPrimary)
                        if !token.morph.isEmpty {
                            Text("Etiqueta: \(token.morph)")
                                .font(.caption.monospaced())
                                .foregroundColor(palette.textSecondary)
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(palette.cardBackground)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(palette.divider, lineWidth: 1))
                    .cornerRadius(12)

                    // Entrada de Strong
                    if let strong = vm.inspectedStrongs {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("DICCIONARIO STRONG (\(strong.code))")
                                .font(.caption.weight(.bold))
                                .foregroundColor(palette.accent)
                            if !strong.lemma.isEmpty {
                                Text("Forma léxica (Lema): \(strong.lemma)")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(palette.textPrimary)
                            }
                            if !strong.translit.isEmpty {
                                Text("Translit. académica: \(strong.translit)")
                                    .font(.caption)
                                    .foregroundColor(palette.textSecondary)
                            }
                            if !strong.derivation.isEmpty {
                                Text("Derivación: \(strong.derivation)")
                                    .font(.caption)
                                    .foregroundColor(palette.textSecondary)
                            }
                            if !strong.definition.isEmpty {
                                Text(strong.definition)
                                    .font(.subheadline)
                                    .foregroundColor(palette.textPrimary)
                                    .padding(.top, 2)
                            }
                            if !strong.kjvDef.isEmpty {
                                Text("Usos léxicos (EN): \(strong.kjvDef)")
                                    .font(.caption)
                                    .foregroundColor(palette.textSecondary)
                            }
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(palette.cardBackground)
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(palette.divider, lineWidth: 1))
                        .cornerRadius(12)
                    }

                    // Concordancia en otros pasajes
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("CONCORDANCIA")
                                .font(.caption.weight(.bold))
                                .foregroundColor(palette.accent)
                            Spacer()
                            Text("\(vm.inspectedConcordanceCount) versículos")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(palette.textSecondary)
                        }

                        ForEach(vm.inspectedConcordanceHits) { hit in
                            Button {
                                vm.navigateTo(book: hit.book, chapter: hit.chapter, verse: hit.verse)
                                vm.activeSection = .reader
                            } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack {
                                        Text("\(hit.bookNameES) \(hit.chapter):\(hit.verse)")
                                            .font(.caption.weight(.bold))
                                            .foregroundColor(palette.accent)
                                        Spacer()
                                        Text(hit.matchedWord)
                                            .font(.caption)
                                            .foregroundColor(palette.textSecondary)
                                    }
                                    Text(hit.text)
                                        .font(.caption)
                                        .foregroundColor(palette.textPrimary)
                                        .lineLimit(2)
                                }
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(palette.cardBackground)
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(palette.divider, lineWidth: 1))
                                .cornerRadius(8)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                } else {
                    VStack(spacing: 12) {
                        Image(systemName: "character.book.closed")
                            .font(.system(size: 34))
                            .foregroundColor(palette.accent)
                        Text("Toca cualquier palabra griega o hebrea")
                            .font(.headline)
                            .foregroundColor(palette.textPrimary)
                        Text("Verás su forma léxica, transliteración, morfología gramatical, entrada Strong y concordancia de apariciones en toda la Biblia.")
                            .font(.subheadline)
                            .foregroundColor(palette.textSecondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(16)
        }
    }
}
