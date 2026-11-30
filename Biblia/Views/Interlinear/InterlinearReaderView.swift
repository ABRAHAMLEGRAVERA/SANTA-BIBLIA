import SwiftUI
import UIKit

struct InterlinearReaderView: View {
    @EnvironmentObject private var vm: BibliaViewModel

    var body: some View {
        let palette = vm.settings.theme.palette
        let isHebrew = vm.currentTestament == 1
        let favoriteVIDs = Set(vm.favorites.map { $0.vid })

        ZStack {
            VStack(spacing: 0) {
                SynchronizedInterlinearSplitView(
                    bookId: vm.currentBookId,
                    chapter: vm.currentChapter,
                    verses: vm.currentVerses,
                    tokensByVerse: vm.chapterInterlinearTokens,
                    isHebrew: isHebrew,
                    settings: vm.settings,
                    favoriteVIDs: favoriteVIDs,
                    highlightedTokenIds: vm.interlinearHighlightedTokenIds,
                    highlightedSpanishWord: vm.interlinearHighlightedSpanishWord,
                    scrollTargetVerse: vm.interlinearScrollTargetVerse,
                    isLoading: vm.isInterlinearLoading,
                    onTapSpanishWord: { verse, wordIndex, wordText, totalWords in
                        vm.tapSpanishWordInInterlinear(
                            verse: verse,
                            wordIndex: wordIndex,
                            wordText: wordText,
                            totalWordsInVerse: totalWords
                        )
                    },
                    onTapOriginalToken: { token in
                        vm.tapOriginalTokenInInterlinear(token)
                    },
                    onToggleStar: { verse in
                        vm.toggleStarFavorite(verse: verse)
                    }
                )
            }

            // Cuadro flotante con el significado exacto al tocar una palabra en griego/hebreo
            if let token = vm.interlinearPopupToken {
                Color.black.opacity(0.32)
                    .ignoresSafeArea()
                    .onTapGesture {
                        vm.dismissInterlinearPopup()
                    }

                GreekWordMeaningPopup(
                    token: token,
                    strongs: vm.interlinearPopupStrongs,
                    morphDescription: vm.interlinearPopupMorph,
                    palette: palette,
                    onOpenDictionary: {
                        vm.openDictionaryForStrongs(token.strongs)
                    },
                    onClose: {
                        vm.dismissInterlinearPopup()
                    }
                )
                .padding(.horizontal, 20)
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .background(palette.background)
        .animation(.easeOut(duration: 0.16), value: vm.interlinearPopupToken?.id)
    }
}

// MARK: - Cuadro de significado Griego → Español

private struct GreekWordMeaningPopup: View {
    let token: InterlinearToken
    let strongs: StrongsEntry?
    let morphDescription: String
    let palette: BibliaPalette
    let onOpenDictionary: () -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(token.isHebrew ? "HEBREO BÍBLICO" : "GRIEGO KOINÉ")
                        .font(.caption2.weight(.bold))
                        .tracking(0.8)
                        .foregroundColor(palette.accent)

                    Text(token.word)
                        .font(.system(size: 32, weight: .bold, design: .serif))
                        .foregroundColor(palette.textPrimary)

                    HStack(spacing: 8) {
                        Text("Pronunciación: \(token.displayTranslit)")
                            .font(.subheadline)
                            .italic()
                            .foregroundColor(palette.textSecondary)

                        if !token.strongs.isEmpty {
                            Text(token.strongs)
                                .font(.caption.weight(.bold).monospacedDigit())
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(palette.accentSoft)
                                .foregroundColor(palette.accent)
                                .cornerRadius(6)
                        }
                    }
                }

                Spacer()

                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 24))
                        .foregroundColor(palette.textSecondary)
                }
                .buttonStyle(.plain)
            }

            Rectangle().fill(palette.divider).frame(height: 1)

            // Significado exacto en español
            VStack(alignment: .leading, spacing: 6) {
                Text("SIGNIFICADO EN ESPAÑOL")
                    .font(.caption2.weight(.bold))
                    .foregroundColor(palette.accent)

                Text(token.primarySpanishMeaning)
                    .font(.title3.weight(.semibold))
                    .foregroundColor(palette.textPrimary)

                if !token.esAligned.isEmpty && token.esAligned != token.gloss {
                    Text("Traducción en el versículo: «\(token.esAligned)»")
                        .font(.subheadline)
                        .foregroundColor(palette.textSecondary)
                }
            }

            if let s = strongs {
                VStack(alignment: .leading, spacing: 5) {
                    if !s.lemma.isEmpty {
                        Text("Forma léxica (Lema): \(s.lemma)")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(palette.textPrimary)
                    }
                    if !s.definition.isEmpty {
                        Text(s.definition)
                            .font(.subheadline)
                            .foregroundColor(palette.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if !s.kjvDef.isEmpty && s.kjvDef != s.definition {
                        Text("Acepciones bíblicas: \(s.kjvDef)")
                            .font(.caption)
                            .foregroundColor(palette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.secondaryBackground)
                .cornerRadius(10)
            }

            if !morphDescription.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    Text("GRAMÁTICA")
                        .font(.caption2.weight(.bold))
                        .foregroundColor(palette.accent)
                    Text(morphDescription)
                        .font(.caption)
                        .foregroundColor(palette.textSecondary)
                }
            }

            HStack(spacing: 10) {
                if !token.strongs.isEmpty && !token.isHebrew {
                    Button(action: onOpenDictionary) {
                        HStack(spacing: 6) {
                            Image(systemName: "character.book.closed.fill")
                            Text("Ver en Diccionario")
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(Color(red: 0.08, green: 0.09, blue: 0.11))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(palette.accent)
                        .cornerRadius(10)
                    }
                    .buttonStyle(.plain)
                }

                Button(action: onClose) {
                    Text("Cerrar")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(palette.textPrimary)
                        .frame(maxWidth: token.strongs.isEmpty || token.isHebrew ? .infinity : nil)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                        .background(palette.secondaryBackground)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(palette.divider, lineWidth: 1))
                        .cornerRadius(10)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(18)
        .frame(maxWidth: 480)
        .background(palette.cardBackground)
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(palette.accent.opacity(0.65), lineWidth: 1.5))
        .cornerRadius(16)
        .shadow(color: .black.opacity(0.45), radius: 18, y: 8)
    }
}

// MARK: - Split-Screen 50/50 con Scroll Sincronizado 60 FPS (UIKit)

private struct SynchronizedInterlinearSplitView: UIViewControllerRepresentable {
    let bookId: Int
    let chapter: Int
    let verses: [BibleVerse]
    let tokensByVerse: [Int: [InterlinearToken]]
    let isHebrew: Bool
    let settings: AppSettings
    let favoriteVIDs: Set<Int>
    let highlightedTokenIds: Set<String>
    let highlightedSpanishWord: InterlinearSpanishWordSelection?
    let scrollTargetVerse: Int?
    let isLoading: Bool

    let onTapSpanishWord: (Int, Int, String, Int) -> Void
    let onTapOriginalToken: (InterlinearToken) -> Void
    let onToggleStar: (BibleVerse) -> Void

    func makeUIViewController(context: Context) -> SynchronizedSplitViewController {
        let vc = SynchronizedSplitViewController()
        vc.onTapSpanishWord = onTapSpanishWord
        vc.onTapOriginalToken = onTapOriginalToken
        vc.onToggleStar = onToggleStar
        return vc
    }

    func updateUIViewController(_ uiViewController: SynchronizedSplitViewController, context: Context) {
        uiViewController.onTapSpanishWord = onTapSpanishWord
        uiViewController.onTapOriginalToken = onTapOriginalToken
        uiViewController.onToggleStar = onToggleStar
        uiViewController.applyState(
            bookId: bookId,
            chapter: chapter,
            verses: verses,
            tokensByVerse: tokensByVerse,
            isHebrew: isHebrew,
            settings: settings,
            favoriteVIDs: favoriteVIDs,
            highlightedTokenIds: highlightedTokenIds,
            highlightedSpanishWord: highlightedSpanishWord,
            scrollTargetVerse: scrollTargetVerse,
            isLoading: isLoading
        )
    }
}

private enum BibliaSpanAttr {
    static let verse = NSAttributedString.Key("biblia.verse")
    static let wordIndex = NSAttributedString.Key("biblia.wordIndex")
    static let wordText = NSAttributedString.Key("biblia.wordText")
    static let totalWords = NSAttributedString.Key("biblia.totalWords")
}

private final class SynchronizedSplitViewController: UIViewController, UIScrollViewDelegate {
    var onTapSpanishWord: ((Int, Int, String, Int) -> Void)?
    var onTapOriginalToken: ((InterlinearToken) -> Void)?
    var onToggleStar: ((BibleVerse) -> Void)?

    private let topHeaderView = UIView()
    private let topHeaderLabel = UILabel()
    private let topScrollView = UIScrollView()
    private let topStack = UIStackView()

    private let middleDividerBar = UIView()
    private let bottomHeaderLabel = UILabel()
    private let bottomScrollView = UIScrollView()
    private let bottomStack = UIStackView()

    private var topVerseRows: [Int: SpanishInterlinearRowView] = [:]
    private var bottomVerseRows: [Int: OriginalInterlinearRowView] = [:]
    private var orderedVerses: [Int] = []

    private var isSyncingScroll = false
    private var lastTopSignature: String = ""
    private var lastBottomSignature: String = ""
    private var lastAppliedHighlightTokenIds: Set<String> = []
    private var lastAppliedSpanishWord: InterlinearSpanishWordSelection?
    private var lastAppliedFavorites: Set<Int> = []
    private var lastScrolledTargetSignature: String = ""
    private var pendingScrollVerse: Int?

    private var currentPalette: BibliaPalette = ReaderTheme.oscuro.palette
    private var currentSettings: AppSettings = AppSettings()

    override func viewDidLoad() {
        super.viewDidLoad()
        setupHierarchy()
    }

    private let topContainerView = UIView()
    private let bottomContainerView = UIView()

    private func setupHierarchy() {
        topHeaderView.translatesAutoresizingMaskIntoConstraints = false
        topHeaderLabel.translatesAutoresizingMaskIntoConstraints = false
        topScrollView.translatesAutoresizingMaskIntoConstraints = false
        topContainerView.translatesAutoresizingMaskIntoConstraints = false
        topStack.translatesAutoresizingMaskIntoConstraints = false

        middleDividerBar.translatesAutoresizingMaskIntoConstraints = false
        bottomHeaderLabel.translatesAutoresizingMaskIntoConstraints = false
        bottomScrollView.translatesAutoresizingMaskIntoConstraints = false
        bottomContainerView.translatesAutoresizingMaskIntoConstraints = false
        bottomStack.translatesAutoresizingMaskIntoConstraints = false

        topHeaderLabel.font = .systemFont(ofSize: 11, weight: .bold)
        bottomHeaderLabel.font = .systemFont(ofSize: 11, weight: .bold)

        topScrollView.delegate = self
        bottomScrollView.delegate = self
        topScrollView.alwaysBounceVertical = true
        bottomScrollView.alwaysBounceVertical = true
        topScrollView.showsVerticalScrollIndicator = true
        bottomScrollView.showsVerticalScrollIndicator = true

        topStack.axis = .vertical
        topStack.spacing = 6
        topStack.alignment = .fill

        bottomStack.axis = .vertical
        bottomStack.spacing = 10
        bottomStack.alignment = .fill

        view.addSubview(topHeaderView)
        topHeaderView.addSubview(topHeaderLabel)
        view.addSubview(topScrollView)
        topScrollView.addSubview(topContainerView)
        topContainerView.addSubview(topStack)

        view.addSubview(middleDividerBar)
        middleDividerBar.addSubview(bottomHeaderLabel)
        view.addSubview(bottomScrollView)
        bottomScrollView.addSubview(bottomContainerView)
        bottomContainerView.addSubview(bottomStack)

        NSLayoutConstraint.activate([
            // Barra superior de la mitad Española
            topHeaderView.topAnchor.constraint(equalTo: view.topAnchor),
            topHeaderView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            topHeaderView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            topHeaderView.heightAnchor.constraint(equalToConstant: 26),

            topHeaderLabel.leadingAnchor.constraint(equalTo: topHeaderView.leadingAnchor, constant: 16),
            topHeaderLabel.trailingAnchor.constraint(equalTo: topHeaderView.trailingAnchor, constant: -16),
            topHeaderLabel.centerYAnchor.constraint(equalTo: topHeaderView.centerYAnchor),

            // Mitad superior (50%): Biblia en Español
            topScrollView.topAnchor.constraint(equalTo: topHeaderView.bottomAnchor),
            topScrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            topScrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            // Barra divisoria central exacta en el 50%
            middleDividerBar.topAnchor.constraint(equalTo: topScrollView.bottomAnchor),
            middleDividerBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            middleDividerBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            middleDividerBar.heightAnchor.constraint(equalToConstant: 30),
            middleDividerBar.centerYAnchor.constraint(equalTo: view.centerYAnchor),

            bottomHeaderLabel.leadingAnchor.constraint(equalTo: middleDividerBar.leadingAnchor, constant: 16),
            bottomHeaderLabel.trailingAnchor.constraint(equalTo: middleDividerBar.trailingAnchor, constant: -16),
            bottomHeaderLabel.centerYAnchor.constraint(equalTo: middleDividerBar.centerYAnchor),

            // Mitad inferior (50%): Griego / Hebreo
            bottomScrollView.topAnchor.constraint(equalTo: middleDividerBar.bottomAnchor),
            bottomScrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            bottomScrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            bottomScrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            // Contenedores pegados a contentLayoutGuide + ancho igual al frameLayoutGuide
            topContainerView.topAnchor.constraint(equalTo: topScrollView.contentLayoutGuide.topAnchor),
            topContainerView.bottomAnchor.constraint(equalTo: topScrollView.contentLayoutGuide.bottomAnchor),
            topContainerView.leadingAnchor.constraint(equalTo: topScrollView.contentLayoutGuide.leadingAnchor),
            topContainerView.trailingAnchor.constraint(equalTo: topScrollView.contentLayoutGuide.trailingAnchor),
            topContainerView.widthAnchor.constraint(equalTo: topScrollView.frameLayoutGuide.widthAnchor),

            bottomContainerView.topAnchor.constraint(equalTo: bottomScrollView.contentLayoutGuide.topAnchor),
            bottomContainerView.bottomAnchor.constraint(equalTo: bottomScrollView.contentLayoutGuide.bottomAnchor),
            bottomContainerView.leadingAnchor.constraint(equalTo: bottomScrollView.contentLayoutGuide.leadingAnchor),
            bottomContainerView.trailingAnchor.constraint(equalTo: bottomScrollView.contentLayoutGuide.trailingAnchor),
            bottomContainerView.widthAnchor.constraint(equalTo: bottomScrollView.frameLayoutGuide.widthAnchor),

            // Stack superior centrado dentro de topContainerView
            topStack.topAnchor.constraint(equalTo: topContainerView.topAnchor, constant: 12),
            topStack.bottomAnchor.constraint(equalTo: topContainerView.bottomAnchor, constant: -24),
            topStack.centerXAnchor.constraint(equalTo: topContainerView.centerXAnchor),
            topStack.widthAnchor.constraint(lessThanOrEqualToConstant: 780),
            topStack.leadingAnchor.constraint(greaterThanOrEqualTo: topContainerView.leadingAnchor, constant: 14),
            topStack.trailingAnchor.constraint(lessThanOrEqualTo: topContainerView.trailingAnchor, constant: -14),

            // Stack inferior centrado dentro de bottomContainerView
            bottomStack.topAnchor.constraint(equalTo: bottomContainerView.topAnchor, constant: 12),
            bottomStack.bottomAnchor.constraint(equalTo: bottomContainerView.bottomAnchor, constant: -24),
            bottomStack.centerXAnchor.constraint(equalTo: bottomContainerView.centerXAnchor),
            bottomStack.widthAnchor.constraint(lessThanOrEqualToConstant: 780),
            bottomStack.leadingAnchor.constraint(greaterThanOrEqualTo: bottomContainerView.leadingAnchor, constant: 14),
            bottomStack.trailingAnchor.constraint(lessThanOrEqualTo: bottomContainerView.trailingAnchor, constant: -14)
        ])

        let topWidthPref = topStack.widthAnchor.constraint(equalTo: topContainerView.widthAnchor, constant: -28)
        topWidthPref.priority = .defaultHigh
        topWidthPref.isActive = true

        let botWidthPref = bottomStack.widthAnchor.constraint(equalTo: bottomContainerView.widthAnchor, constant: -28)
        botWidthPref.priority = .defaultHigh
        botWidthPref.isActive = true
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        if let targetV = pendingScrollVerse {
            pendingScrollVerse = nil
            scrollBothToVerse(targetV, animated: false)
        }
    }

    func applyState(
        bookId: Int,
        chapter: Int,
        verses: [BibleVerse],
        tokensByVerse: [Int: [InterlinearToken]],
        isHebrew: Bool,
        settings: AppSettings,
        favoriteVIDs: Set<Int>,
        highlightedTokenIds: Set<String>,
        highlightedSpanishWord: InterlinearSpanishWordSelection?,
        scrollTargetVerse: Int?,
        isLoading: Bool
    ) {
        currentSettings = settings
        currentPalette = settings.theme.palette

        applyChromeColors(isHebrew: isHebrew, isLoading: isLoading)

        let totalTokens = tokensByVerse.values.reduce(0) { $0 + $1.count }
        // Firma de la mitad superior (español): no depende de los tokens. Antes una sola firma incluía el total
        // de tokens, así que al llegar los datos se reconstruía TODO el capítulo por segunda vez.
        let topSig = "\(bookId)-\(chapter)-\(settings.defaultVersionId)-\(verses.count)-\(settings.theme.rawValue)-\(settings.fontStyle.rawValue)-\(Int(settings.fontSize))-\(Int(settings.lineSpacing * 10))-\(settings.showVerseNumbers)"
        // Mientras los tokens cargan no se construye la mitad inferior; se construye una sola vez al llegar.
        let bottomSig = isLoading ? "\(topSig)-loading" : "\(topSig)-\(totalTokens)"

        if topSig != lastTopSignature {
            lastTopSignature = topSig
            DiagnosticsLog.shared.measure("interlinear.rebuildTop", detail: "\(verses.count) versículos") {
                rebuildTop(verses: verses, settings: settings, favoriteVIDs: favoriteVIDs)
            }
            DiagnosticsLog.shared.end("interlinear.first-paint", label: "interlinear → primer pintado (español)", detail: "\(verses.count) versículos")
            lastAppliedFavorites = favoriteVIDs
            lastAppliedSpanishWord = nil
        } else if favoriteVIDs != lastAppliedFavorites {
            lastAppliedFavorites = favoriteVIDs
            for v in verses {
                topVerseRows[v.verse]?.updateStar(isFavorite: favoriteVIDs.contains(v.id), palette: currentPalette)
            }
        }

        if bottomSig != lastBottomSignature {
            lastBottomSignature = bottomSig
            if isLoading {
                clearBottom()
            } else {
                DiagnosticsLog.shared.measure("interlinear.rebuildBottom", detail: "\(verses.count) versículos, \(totalTokens) palabras") {
                    rebuildBottom(verses: verses, tokensByVerse: tokensByVerse, isHebrew: isHebrew, settings: settings)
                }
                DiagnosticsLog.shared.end("interlinear.complete", label: "interlinear → completo (griego/hebreo)", detail: "\(totalTokens) palabras")
            }
            lastAppliedHighlightTokenIds = []
        }

        if highlightedSpanishWord != lastAppliedSpanishWord {
            if let old = lastAppliedSpanishWord {
                topVerseRows[old.verse]?.setHighlightedWord(nil)
            }
            if let next = highlightedSpanishWord {
                topVerseRows[next.verse]?.setHighlightedWord(next.wordIndex)
            }
            lastAppliedSpanishWord = highlightedSpanishWord
        }

        if highlightedTokenIds != lastAppliedHighlightTokenIds {
            for (_, row) in bottomVerseRows {
                row.updateHighlightedTokens(highlightedTokenIds, palette: currentPalette)
            }
            lastAppliedHighlightTokenIds = highlightedTokenIds
        }

        // El desplazamiento al versículo objetivo espera a que existan ambas mitades.
        let targetSig = "\(bookId)-\(chapter)-\(scrollTargetVerse ?? 0)"
        if let tv = scrollTargetVerse, tv > 1, targetSig != lastScrolledTargetSignature, !isLoading {
            lastScrolledTargetSignature = targetSig
            pendingScrollVerse = tv
            view.setNeedsLayout()
        } else if scrollTargetVerse == nil, topSig != lastScrolledTargetSignature {
            lastScrolledTargetSignature = topSig
            topScrollView.setContentOffset(.zero, animated: false)
            bottomScrollView.setContentOffset(.zero, animated: false)
        }
    }

    private func applyChromeColors(isHebrew: Bool, isLoading: Bool = false) {
        let uiBg = UIColor(currentPalette.background)
        let uiBar = UIColor(currentPalette.secondaryBackground)
        let uiAccent = UIColor(currentPalette.accent)
        let uiSecondary = UIColor(currentPalette.textSecondary)

        view.backgroundColor = uiBg
        topScrollView.backgroundColor = uiBg
        bottomScrollView.backgroundColor = uiBg

        topHeaderView.backgroundColor = uiBar
        topHeaderLabel.textColor = uiAccent
        topHeaderLabel.text = "ESPAÑOL · TOCA UNA PALABRA PARA ILUMINAR SU TRADUCCIÓN"

        middleDividerBar.backgroundColor = uiBar
        bottomHeaderLabel.textColor = uiAccent
        let loadingSuffix = isLoading ? " · CARGANDO…" : ""
        bottomHeaderLabel.text = (isHebrew
            ? "HEBREO BÍBLICO · TOCA CUALQUIER PALABRA PARA VER SU SIGNIFICADO"
            : "GRIEGO KOINÉ · TOCA CUALQUIER PALABRA PARA VER SU SIGNIFICADO") + loadingSuffix

        topScrollView.indicatorStyle = currentSettings.theme == .oscuro ? .white : .default
        bottomScrollView.indicatorStyle = currentSettings.theme == .oscuro ? .white : .default
        _ = uiSecondary
    }

    private func rebuildTop(
        verses: [BibleVerse],
        settings: AppSettings,
        favoriteVIDs: Set<Int>
    ) {
        topStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        topVerseRows.removeAll()
        orderedVerses = verses.map { $0.verse }

        for verse in verses {
            let topRow = SpanishInterlinearRowView(
                verse: verse,
                settings: settings,
                palette: currentPalette,
                isFavorite: favoriteVIDs.contains(verse.id),
                onTapWord: { [weak self] wIdx, wText, total in
                    self?.onTapSpanishWord?(verse.verse, wIdx, wText, total)
                },
                onToggleStar: { [weak self] in
                    self?.onToggleStar?(verse)
                }
            )
            topStack.addArrangedSubview(topRow)
            topVerseRows[verse.verse] = topRow
        }
    }

    private func clearBottom() {
        bottomStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        bottomVerseRows.removeAll()
    }

    private func rebuildBottom(
        verses: [BibleVerse],
        tokensByVerse: [Int: [InterlinearToken]],
        isHebrew: Bool,
        settings: AppSettings
    ) {
        clearBottom()
        for verse in verses {
            let tokens = tokensByVerse[verse.verse] ?? []
            let bottomRow = OriginalInterlinearRowView(
                verseNumber: verse.verse,
                tokens: tokens,
                isHebrew: isHebrew,
                settings: settings,
                palette: currentPalette,
                onTapToken: { [weak self] token in
                    self?.onTapOriginalToken?(token)
                }
            )
            bottomStack.addArrangedSubview(bottomRow)
            bottomVerseRows[verse.verse] = bottomRow
        }
    }

    // MARK: - Scroll Sincronizado Versículo por Versículo

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard !isSyncingScroll, !orderedVerses.isEmpty else { return }
        isSyncingScroll = true
        defer { isSyncingScroll = false }

        if scrollView === topScrollView {
            syncScroll(from: topScrollView, fromRows: topVerseRows, to: bottomScrollView, toRows: bottomVerseRows)
        } else if scrollView === bottomScrollView {
            syncScroll(from: bottomScrollView, fromRows: bottomVerseRows, to: topScrollView, toRows: topVerseRows)
        }
    }

    private func syncScroll(
        from sourceScroll: UIScrollView,
        fromRows: [Int: UIView],
        to targetScroll: UIScrollView,
        toRows: [Int: UIView]
    ) {
        let maxSrcY = max(1, sourceScroll.contentSize.height - sourceScroll.bounds.height)
        let maxDstY = max(0, targetScroll.contentSize.height - targetScroll.bounds.height)
        let curY = max(0, min(sourceScroll.contentOffset.y, maxSrcY))

        if curY <= 1 {
            targetScroll.contentOffset = .zero
            return
        }
        if curY >= maxSrcY - 1 {
            targetScroll.contentOffset = CGPoint(x: 0, y: maxDstY)
            return
        }

        // Interpolación precisa versículo por versículo
        for v in orderedVerses {
            guard let srcView = fromRows[v], let dstView = toRows[v] else { continue }
            let srcFrame = srcView.convert(srcView.bounds, to: sourceScroll)
            if curY <= srcFrame.maxY {
                let dstFrame = dstView.convert(dstView.bounds, to: targetScroll)
                let frac = max(0, min(1, (curY - srcFrame.minY) / max(1, srcFrame.height)))
                let mappedY = dstFrame.minY + frac * dstFrame.height
                let clamped = max(0, min(maxDstY, mappedY))
                targetScroll.contentOffset = CGPoint(x: 0, y: clamped)
                return
            }
        }

        // Fallback proporcional
        let ratio = curY / maxSrcY
        targetScroll.contentOffset = CGPoint(x: 0, y: ratio * maxDstY)
    }

    private func scrollBothToVerse(_ verse: Int, animated: Bool) {
        guard let topRow = topVerseRows[verse], let botRow = bottomVerseRows[verse] else { return }
        isSyncingScroll = true
        defer { isSyncingScroll = false }

        let topFrame = topRow.convert(topRow.bounds, to: topScrollView)
        let maxTop = max(0, topScrollView.contentSize.height - topScrollView.bounds.height)
        topScrollView.setContentOffset(CGPoint(x: 0, y: min(maxTop, max(0, topFrame.minY - 8))), animated: animated)

        let botFrame = botRow.convert(botRow.bounds, to: bottomScrollView)
        let maxBot = max(0, bottomScrollView.contentSize.height - bottomScrollView.bounds.height)
        bottomScrollView.setContentOffset(CGPoint(x: 0, y: min(maxBot, max(0, botFrame.minY - 8))), animated: animated)
    }
}

// MARK: - Fila Superior (Español con palabras tocables)

private final class SpanishInterlinearRowView: UIView {
    private let verse: BibleVerse
    private let settings: AppSettings
    private var palette: BibliaPalette
    private let onTapWord: (Int, String, Int) -> Void
    private let onToggleStar: () -> Void

    private let starButton = UIButton(type: .system)
    private let textView = UITextView()
    private var wordRanges: [(index: Int, range: NSRange, text: String)] = []
    private var totalWords: Int = 0
    private var highlightedWordIndex: Int?

    init(
        verse: BibleVerse,
        settings: AppSettings,
        palette: BibliaPalette,
        isFavorite: Bool,
        onTapWord: @escaping (Int, String, Int) -> Void,
        onToggleStar: @escaping () -> Void
    ) {
        self.verse = verse
        self.settings = settings
        self.palette = palette
        self.onTapWord = onTapWord
        self.onToggleStar = onToggleStar
        super.init(frame: .zero)
        setup(isFavorite: isFavorite)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func setup(isFavorite: Bool) {
        backgroundColor = .clear

        starButton.translatesAutoresizingMaskIntoConstraints = false
        textView.translatesAutoresizingMaskIntoConstraints = false

        starButton.addTarget(self, action: #selector(handleStarTap), for: .touchUpInside)
        updateStar(isFavorite: isFavorite, palette: palette)

        textView.isEditable = false
        textView.isScrollEnabled = false
        textView.isSelectable = false
        textView.backgroundColor = .clear
        textView.textContainerInset = .zero
        textView.textContainer.lineFragmentPadding = 0
        textView.adjustsFontForContentSizeCategory = false

        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTextTap(_:)))
        textView.addGestureRecognizer(tap)

        addSubview(textView)
        addSubview(starButton)

        NSLayoutConstraint.activate([
            starButton.topAnchor.constraint(equalTo: topAnchor, constant: 2),
            starButton.trailingAnchor.constraint(equalTo: trailingAnchor),
            starButton.widthAnchor.constraint(equalToConstant: 32),
            starButton.heightAnchor.constraint(equalToConstant: 32),

            textView.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            textView.leadingAnchor.constraint(equalTo: leadingAnchor),
            textView.trailingAnchor.constraint(equalTo: starButton.leadingAnchor, constant: -6),
            textView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -4)
        ])

        buildAttributedText()
    }

    private func buildAttributedText() {
        let attr = NSMutableAttributedString()
        let baseFont = settings.uiKitReaderFont()
        let numFont = UIFont.systemFont(ofSize: max(12, CGFloat(settings.fontSize) * 0.68), weight: .bold)

        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = max(3, CGFloat(settings.lineSpacing) * 0.65)

        if settings.showVerseNumbers {
            let numStr = NSAttributedString(
                string: "\(verse.verse)  ",
                attributes: [
                    .font: numFont,
                    .foregroundColor: UIColor(palette.accent),
                    .paragraphStyle: paragraph
                ]
            )
            attr.append(numStr)
        }

        let words = verse.text.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }
        totalWords = words.count
        wordRanges.removeAll()

        for (idx, word) in words.enumerated() {
            if idx > 0 {
                attr.append(NSAttributedString(string: " ", attributes: [.font: baseFont, .paragraphStyle: paragraph]))
            }
            let startLoc = attr.length
            let wordAttr = NSAttributedString(
                string: word,
                attributes: [
                    .font: baseFont,
                    .foregroundColor: UIColor(palette.textPrimary),
                    .paragraphStyle: paragraph,
                    BibliaSpanAttr.verse: verse.verse,
                    BibliaSpanAttr.wordIndex: idx,
                    BibliaSpanAttr.wordText: word,
                    BibliaSpanAttr.totalWords: words.count
                ]
            )
            attr.append(wordAttr)
            let range = NSRange(location: startLoc, length: wordAttr.length)
            wordRanges.append((idx, range, word))
        }

        textView.attributedText = attr
    }

    func setHighlightedWord(_ wordIndex: Int?) {
        highlightedWordIndex = wordIndex
        guard let current = textView.attributedText else { return }
        let mutable = NSMutableAttributedString(attributedString: current)
        let fullRange = NSRange(location: 0, length: mutable.length)
        mutable.removeAttribute(.backgroundColor, range: fullRange)

        for item in wordRanges {
            mutable.addAttribute(.foregroundColor, value: UIColor(palette.textPrimary), range: item.range)
        }

        if let targetIdx = wordIndex, let item = wordRanges.first(where: { $0.index == targetIdx }) {
            mutable.addAttribute(.backgroundColor, value: UIColor(palette.accent).withAlphaComponent(0.28), range: item.range)
            mutable.addAttribute(.foregroundColor, value: UIColor(palette.accent), range: item.range)
        }

        textView.attributedText = mutable
    }

    func updateStar(isFavorite: Bool, palette: BibliaPalette) {
        self.palette = palette
        let iconName = isFavorite ? "star.fill" : "star"
        let config = UIImage.SymbolConfiguration(pointSize: 15, weight: .medium)
        starButton.setImage(UIImage(systemName: iconName, withConfiguration: config), for: .normal)
        starButton.tintColor = isFavorite ? UIColor(palette.favoriteMark) : UIColor(palette.textSecondary)
    }

    @objc private func handleStarTap() {
        onToggleStar()
    }

    @objc private func handleTextTap(_ recognizer: UITapGestureRecognizer) {
        let location = recognizer.location(in: textView)
        var pt = location
        pt.x -= textView.textContainerInset.left
        pt.y -= textView.textContainerInset.top

        let layoutManager = textView.layoutManager
        let textContainer = textView.textContainer
        var distance: CGFloat = 1.0
        let charIndex = layoutManager.characterIndex(for: pt, in: textContainer, fractionOfDistanceBetweenInsertionPoints: &distance)

        guard charIndex < textView.attributedText.length else { return }
        let attrs = textView.attributedText.attributes(at: charIndex, effectiveRange: nil)
        if let wordIdx = attrs[BibliaSpanAttr.wordIndex] as? Int,
           let wordText = attrs[BibliaSpanAttr.wordText] as? String {
            onTapWord(wordIdx, wordText, totalWords)
        }
    }
}

// MARK: - Fila Inferior (Griego/Hebreo con flujo compacto de palabras tocables)

private final class OriginalInterlinearRowView: UIView {
    private let verseNumber: Int
    private let tokens: [InterlinearToken]
    private let isHebrew: Bool
    private let settings: AppSettings
    private let palette: BibliaPalette
    private let onTapToken: (InterlinearToken) -> Void

    private let verseBadgeLabel = UILabel()
    private let flowContainer = InterlinearTokenFlowView()
    private var chipButtons: [String: InterlinearWordChipButton] = [:]

    init(
        verseNumber: Int,
        tokens: [InterlinearToken],
        isHebrew: Bool,
        settings: AppSettings,
        palette: BibliaPalette,
        onTapToken: @escaping (InterlinearToken) -> Void
    ) {
        self.verseNumber = verseNumber
        self.tokens = tokens
        self.isHebrew = isHebrew
        self.settings = settings
        self.palette = palette
        self.onTapToken = onTapToken
        super.init(frame: .zero)
        setup()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func setup() {
        backgroundColor = UIColor(palette.secondaryBackground).withAlphaComponent(0.55)
        layer.cornerRadius = 10
        layer.borderWidth = 1
        layer.borderColor = UIColor(palette.divider).cgColor

        verseBadgeLabel.translatesAutoresizingMaskIntoConstraints = false
        flowContainer.translatesAutoresizingMaskIntoConstraints = false

        verseBadgeLabel.text = "\(verseNumber)"
        verseBadgeLabel.font = .systemFont(ofSize: 12, weight: .bold)
        verseBadgeLabel.textColor = UIColor(palette.accent)
        verseBadgeLabel.textAlignment = .center

        flowContainer.isRTL = isHebrew

        addSubview(verseBadgeLabel)
        addSubview(flowContainer)

        NSLayoutConstraint.activate([
            verseBadgeLabel.topAnchor.constraint(equalTo: topAnchor, constant: 10),
            verseBadgeLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            verseBadgeLabel.widthAnchor.constraint(equalToConstant: 26),

            flowContainer.topAnchor.constraint(equalTo: topAnchor, constant: 8),
            flowContainer.leadingAnchor.constraint(equalTo: verseBadgeLabel.trailingAnchor, constant: 4),
            flowContainer.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            flowContainer.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8)
        ])

        for token in tokens {
            let chip = InterlinearWordChipButton(token: token, palette: palette) { [weak self] in
                self?.onTapToken(token)
            }
            chipButtons[token.id] = chip
            flowContainer.addChip(chip)
        }
    }

    func updateHighlightedTokens(_ ids: Set<String>, palette: BibliaPalette) {
        for (id, chip) in chipButtons {
            chip.setHighlighted(ids.contains(id), palette: palette)
        }
    }
}

private final class InterlinearWordChipButton: UIControl {
    private let token: InterlinearToken
    private let originalLabel = UILabel()
    private let spanishLabel = UILabel()
    private var isChipHighlighted = false

    private let onTapAction: () -> Void

    init(token: InterlinearToken, palette: BibliaPalette, onTap: @escaping () -> Void) {
        self.token = token
        self.onTapAction = onTap
        super.init(frame: .zero)
        setup(palette: palette)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func setup(palette: BibliaPalette) {
        backgroundColor = UIColor(palette.cardBackground)
        layer.cornerRadius = 8
        layer.borderWidth = 1
        layer.borderColor = UIColor(palette.divider).cgColor

        let serifDesc = UIFontDescriptor.preferredFontDescriptor(withTextStyle: .body).withDesign(.serif)
        let origFont = serifDesc.map { UIFont(descriptor: $0, size: token.isHebrew ? 19 : 17) }
            ?? UIFont.systemFont(ofSize: 17, weight: .semibold)

        originalLabel.text = token.word
        originalLabel.font = origFont
        originalLabel.textColor = UIColor(palette.textPrimary)
        originalLabel.textAlignment = .center
        originalLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        spanishLabel.text = token.primarySpanishMeaning
        spanishLabel.font = .systemFont(ofSize: 11, weight: .medium)
        spanishLabel.textColor = UIColor(palette.textSecondary)
        spanishLabel.textAlignment = .center
        spanishLabel.lineBreakMode = .byTruncatingTail

        let stack = UIStackView(arrangedSubviews: [originalLabel, spanishLabel])
        stack.axis = .vertical
        stack.spacing = 2
        stack.alignment = .center
        stack.isUserInteractionEnabled = false
        stack.translatesAutoresizingMaskIntoConstraints = false

        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 6),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -6),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 9),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -9)
        ])

        addTarget(self, action: #selector(handleTap), for: .touchUpInside)
    }

    /// Tamaño natural del chip calculado a partir de las etiquetas (equivale a las restricciones de `setup`:
    /// 9 pt laterales, 6 pt arriba y abajo, 2 pt entre etiquetas). No dispara Auto Layout.
    func naturalSize() -> CGSize {
        let original = originalLabel.intrinsicContentSize
        let spanish = spanishLabel.intrinsicContentSize
        return CGSize(
            width: ceil(max(original.width, spanish.width)) + 18,
            height: ceil(original.height + 2 + spanish.height) + 12
        )
    }

    func setHighlighted(_ highlighted: Bool, palette: BibliaPalette) {
        guard highlighted != isChipHighlighted else { return }
        isChipHighlighted = highlighted
        if highlighted {
            backgroundColor = UIColor(palette.accent).withAlphaComponent(0.24)
            layer.borderColor = UIColor(palette.accent).cgColor
            layer.borderWidth = 1.75
            originalLabel.textColor = UIColor(palette.accent)
            spanishLabel.textColor = UIColor(palette.textPrimary)
        } else {
            backgroundColor = UIColor(palette.cardBackground)
            layer.borderColor = UIColor(palette.divider).cgColor
            layer.borderWidth = 1.0
            originalLabel.textColor = UIColor(palette.textPrimary)
            spanishLabel.textColor = UIColor(palette.textSecondary)
        }
    }

    @objc private func handleTap() {
        onTapAction()
    }
}

private final class InterlinearTokenFlowView: UIView {
    var isRTL = false
    private var chips: [UIView] = []
    /// Tamaño natural de cada chip, medido UNA sola vez al agregarlo (antes se resolvía Auto Layout por chip
    /// en cada pasada de intrinsicContentSize y de layoutSubviews).
    private var chipSizes: [CGSize] = []
    private let hSpacing: CGFloat = 6
    private let vSpacing: CGFloat = 6
    private var lastKnownWidth: CGFloat = 0

    private var cachedWidth: CGFloat = -1
    private var cachedFrames: [CGRect] = []
    private var cachedHeight: CGFloat = 0
    private var framesNeedApply = false

    func addChip(_ chip: UIView) {
        chips.append(chip)
        chipSizes.append(measure(chip))
        addSubview(chip)
        invalidateLayoutCache()
        invalidateIntrinsicContentSize()
    }

    private func measure(_ chip: UIView) -> CGSize {
        if let word = chip as? InterlinearWordChipButton {
            return word.naturalSize()
        }
        return chip.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize)
    }

    private func invalidateLayoutCache() {
        cachedWidth = -1
        cachedFrames.removeAll(keepingCapacity: true)
        framesNeedApply = true
    }

    override var intrinsicContentSize: CGSize {
        let targetWidth = bounds.width > 10 ? bounds.width : 600
        computeLayoutIfNeeded(forWidth: targetWidth)
        return CGSize(width: cachedWidth, height: cachedHeight)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if abs(bounds.width - lastKnownWidth) > 0.5 {
            lastKnownWidth = bounds.width
            invalidateIntrinsicContentSize()
        }
        computeLayoutIfNeeded(forWidth: max(100, bounds.width))
        guard framesNeedApply else { return }
        framesNeedApply = false
        for (index, chip) in chips.enumerated() where index < cachedFrames.count {
            chip.frame = cachedFrames[index]
        }
    }

    /// Calcula posiciones solo si cambió el ancho o los chips; es aritmética pura sobre tamaños ya medidos.
    private func computeLayoutIfNeeded(forWidth width: CGFloat) {
        if abs(width - cachedWidth) < 0.5, cachedFrames.count == chips.count { return }

        var frames: [CGRect] = []
        frames.reserveCapacity(chips.count)
        var rowStart = 0
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0

        func flushRow(upTo end: Int) {
            guard rowStart < end else { return }
            for i in rowStart..<end {
                let size = frames[i].size
                let originX = isRTL ? (width - frames[i].origin.x - size.width) : frames[i].origin.x
                frames[i] = CGRect(x: originX, y: frames[i].origin.y, width: size.width, height: size.height)
            }
            rowStart = end
        }

        for (index, natural) in chipSizes.enumerated() {
            let clampedW = min(natural.width, width)
            if x > 0 && x + clampedW > width {
                flushRow(upTo: index)
                x = 0
                y += rowHeight + vSpacing
                rowHeight = 0
            }
            frames.append(CGRect(x: x, y: y, width: clampedW, height: natural.height))
            x += clampedW + hSpacing
            rowHeight = max(rowHeight, natural.height)
        }
        flushRow(upTo: frames.count)

        cachedWidth = width
        cachedFrames = frames
        cachedHeight = frames.isEmpty ? 0 : y + rowHeight
        framesNeedApply = true
    }
}
