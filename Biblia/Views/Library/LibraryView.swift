import SwiftUI
import UIKit

struct LibraryView: View {
    @EnvironmentObject private var vm: BibliaViewModel
    @State private var filterQuery: String = ""
    @State private var testamentFilter: Int = 0 // 0=Todos, 1=AT, 2=NT
    @State private var sharingPayload: (text: String, ref: String, ver: String)?

    var body: some View {
        let palette = vm.settings.theme.palette

        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    HStack(spacing: 8) {
                        Image(systemName: "star.fill")
                            .foregroundColor(palette.favoriteMark)
                        Text("Versículos Favoritos")
                            .font(.title2.weight(.bold))
                            .foregroundColor(palette.textPrimary)
                    }
                    Spacer()
                    Text("\(vm.favorites.count) guardados")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(palette.accent)
                }

                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(palette.textSecondary)
                    TextField("Filtrar favoritos por texto o libro…", text: $filterQuery)
                        .textFieldStyle(.plain)
                        .foregroundColor(palette.textPrimary)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)

                    if !filterQuery.isEmpty {
                        Button {
                            filterQuery = ""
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

                Picker("Testamento", selection: $testamentFilter) {
                    Text("Todos").tag(0)
                    Text("Antiguo T.").tag(1)
                    Text("Nuevo T.").tag(2)
                }
                .pickerStyle(.segmented)
            }
            .padding(16)
            .background(palette.secondaryBackground)

            Rectangle().fill(palette.divider).frame(height: 1)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    let items = filteredFavorites
                    if items.isEmpty {
                        VStack(spacing: 12) {
                            Image(systemName: "star")
                                .font(.system(size: 36))
                                .foregroundColor(palette.accent)
                            Text(vm.favorites.isEmpty ? "Aún no tienes versículos con estrella" : "Sin resultados con ese filtro")
                                .font(.headline)
                                .foregroundColor(palette.textPrimary)
                            Text("Toca la estrella ☆ junto a cualquier versículo mientras lees la Biblia para guardarlo aquí al instante.")
                                .font(.subheadline)
                                .foregroundColor(palette.textSecondary)
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: 420)
                        }
                        .padding(36)
                        .frame(maxWidth: .infinity)
                    } else {
                        ForEach(items) { fav in
                            let refTitle = "\(vm.bookName(for: fav.book)) \(fav.chapter):\(fav.verse)"
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Button {
                                        vm.navigateTo(book: fav.book, chapter: fav.chapter, verse: fav.verse)
                                        vm.activeSection = .reader
                                    } label: {
                                        HStack(spacing: 6) {
                                            Image(systemName: "star.fill")
                                                .font(.caption)
                                                .foregroundColor(palette.favoriteMark)
                                            Text(refTitle)
                                                .font(.subheadline.weight(.bold))
                                                .foregroundColor(palette.accent)
                                        }
                                    }
                                    .buttonStyle(.plain)

                                    Spacer()

                                    Button {
                                        vm.deleteFavorite(id: fav.id)
                                    } label: {
                                        Image(systemName: "star.slash")
                                            .font(.subheadline)
                                            .foregroundColor(palette.textSecondary)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Quitar de favoritos")
                                }

                                Button {
                                    vm.navigateTo(book: fav.book, chapter: fav.chapter, verse: fav.verse)
                                    vm.activeSection = .reader
                                } label: {
                                    Text(fav.verseText)
                                        .font(vm.settings.readerFont(sizeOverride: 18))
                                        .foregroundColor(palette.textPrimary)
                                        .multilineTextAlignment(.leading)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .buttonStyle(.plain)

                                HStack(spacing: 14) {
                                    Button {
                                        vm.navigateTo(book: fav.book, chapter: fav.chapter, verse: fav.verse)
                                        vm.activeSection = .reader
                                    } label: {
                                        Label("Ir al pasaje", systemImage: "book.closed")
                                            .font(.caption.weight(.semibold))
                                            .foregroundColor(palette.accent)
                                    }
                                    .buttonStyle(.plain)

                                    Button {
                                        UIPasteboard.general.string = "\(fav.verseText)\n— \(refTitle)"
                                    } label: {
                                        Label("Copiar", systemImage: "doc.on.doc")
                                            .font(.caption.weight(.semibold))
                                            .foregroundColor(palette.textSecondary)
                                    }
                                    .buttonStyle(.plain)

                                    Button {
                                        sharingPayload = (fav.verseText, refTitle, vm.currentVersion?.name ?? fav.versionId)
                                    } label: {
                                        Label("Compartir", systemImage: "square.and.arrow.up")
                                            .font(.caption.weight(.semibold))
                                            .foregroundColor(palette.textSecondary)
                                    }
                                    .buttonStyle(.plain)

                                    Spacer()
                                }
                                .padding(.top, 2)
                            }
                            .padding(14)
                            .background(palette.cardBackground)
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(palette.divider, lineWidth: 1))
                            .cornerRadius(12)
                        }
                    }
                }
                .padding(16)
            }
        }
        .background(palette.background)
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

    private var filteredFavorites: [FavoriteItem] {
        let byTestament = vm.favorites.filter { fav in
            if testamentFilter == 1 { return fav.book <= 39 }
            if testamentFilter == 2 { return fav.book >= 40 }
            return true
        }
        let q = filterQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return byTestament }
        let norm = q.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es"))
        return byTestament.filter { fav in
            let ref = "\(vm.bookName(for: fav.book)) \(fav.chapter):\(fav.verse)"
            return (fav.verseText + " " + ref)
                .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es"))
                .contains(norm)
        }
    }
}
