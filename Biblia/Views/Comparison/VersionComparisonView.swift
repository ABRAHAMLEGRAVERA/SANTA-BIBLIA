import SwiftUI
import UIKit

struct VersionComparisonView: View {
    @EnvironmentObject private var vm: BibliaViewModel
    @State private var splitMode: Bool = true

    var body: some View {
        let palette = vm.settings.theme.palette

        GeometryReader { geo in
            let canSplit = geo.size.width >= 760

            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Button {
                        vm.isQuickNavPresented = true
                    } label: {
                        HStack(spacing: 6) {
                            Text("\(vm.currentReferenceTitle):\(vm.comparisonVerseNumber)")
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
                            vm.selectComparisonVerse(max(1, vm.comparisonVerseNumber - 1))
                        } label: {
                            Image(systemName: "chevron.left").frame(width: 30, height: 30)
                        }
                        .buttonStyle(.plain)

                        Button {
                            let maxV = vm.currentVerses.last?.verse ?? vm.comparisonVerseNumber
                            vm.selectComparisonVerse(min(maxV, vm.comparisonVerseNumber + 1))
                        } label: {
                            Image(systemName: "chevron.right").frame(width: 30, height: 30)
                        }
                        .buttonStyle(.plain)
                    }
                    .foregroundColor(palette.textSecondary)

                    Spacer()

                    if canSplit {
                        Picker("Modo", selection: $splitMode) {
                            Text("Pantalla dividida").tag(true)
                            Text("Lista").tag(false)
                        }
                        .pickerStyle(.segmented)
                        .frame(maxWidth: 240)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(palette.secondaryBackground)

                Rectangle().fill(palette.divider).frame(height: 1)

                // Selector de versiones a comparar
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        Text("Versiones:")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(palette.textSecondary)

                        ForEach(vm.versions) { ver in
                            let selected = vm.settings.comparisonVersionIds.contains(ver.id)
                            Button {
                                vm.toggleComparisonVersion(ver.id)
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                        .font(.caption)
                                    Text(ver.shortName)
                                        .font(.caption.weight(.semibold))
                                }
                                .foregroundColor(selected ? .white : palette.textPrimary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(selected ? palette.accent : palette.cardBackground)
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(palette.divider, lineWidth: 1))
                                .cornerRadius(8)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                }
                .background(palette.background)

                Rectangle().fill(palette.divider).frame(height: 1)

                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if canSplit && splitMode {
                            LazyVGrid(
                                columns: [GridItem(.adaptive(minimum: 320), spacing: 14)],
                                spacing: 14
                            ) {
                                ForEach(vm.comparisonRows) { row in
                                    comparisonCard(row: row, palette: palette)
                                }
                            }
                        } else {
                            LazyVStack(spacing: 12) {
                                ForEach(vm.comparisonRows) { row in
                                    comparisonCard(row: row, palette: palette)
                                }
                            }
                        }

                        if !vm.currentVerses.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Elegir versículo del capítulo")
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(palette.textSecondary)
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 6) {
                                        ForEach(vm.currentVerses) { v in
                                            let active = v.verse == vm.comparisonVerseNumber
                                            Button {
                                                vm.selectComparisonVerse(v.verse)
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
                            .padding(.top, 8)
                        }
                    }
                    .padding(20)
                }
            }
        }
        .background(palette.background)
    }

    private func comparisonCard(row: ComparisonRow, palette: BibliaPalette) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(row.version.shortName)
                    .font(.caption.weight(.bold))
                    .foregroundColor(palette.accent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(palette.accentSoft)
                    .cornerRadius(6)

                Text(row.version.name)
                    .font(.caption)
                    .foregroundColor(palette.textSecondary)
                    .lineLimit(1)

                Spacer()

                Button {
                    UIPasteboard.general.string = "\(row.text) — \(vm.currentReferenceTitle):\(vm.comparisonVerseNumber) (\(row.version.shortName))"
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.caption)
                        .foregroundColor(palette.textSecondary)
                }
                .buttonStyle(.plain)
            }

            Text(row.text)
                .font(vm.settings.readerFont(sizeOverride: 19))
                .foregroundColor(palette.textPrimary)
                .lineSpacing(6)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(palette.cardBackground)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(palette.divider, lineWidth: 1))
        .cornerRadius(12)
    }
}
