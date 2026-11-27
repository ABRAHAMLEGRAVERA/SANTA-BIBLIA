import SwiftUI
import UIKit

struct PulpitModeView: View {
    @EnvironmentObject private var vm: BibliaViewModel
    @State private var localFontSize: CGFloat = 26

    var body: some View {
        let palette = vm.settings.theme.palette

        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button {
                    vm.isQuickNavPresented = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "book.fill")
                        Text(vm.currentReferenceTitle)
                            .font(.title3.weight(.bold))
                        Image(systemName: "chevron.down")
                            .font(.caption.weight(.bold))
                    }
                    .foregroundColor(palette.textPrimary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(palette.cardBackground)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(palette.divider, lineWidth: 1))
                    .cornerRadius(10)
                }
                .buttonStyle(.plain)

                Menu {
                    ForEach(vm.versions) { ver in
                        Button(ver.shortName) {
                            vm.switchVersion(ver.id)
                        }
                    }
                } label: {
                    Text(vm.currentVersion?.shortName ?? vm.settings.defaultVersionId)
                        .font(.subheadline.weight(.bold))
                        .foregroundColor(palette.accent)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(palette.accentSoft)
                        .cornerRadius(10)
                }

                Spacer()

                HStack(spacing: 8) {
                    Button {
                        localFontSize = max(18, localFontSize - 2)
                    } label: {
                        Text("A-")
                            .font(.headline)
                            .frame(width: 40, height: 36)
                            .background(palette.cardBackground)
                            .cornerRadius(8)
                    }
                    .buttonStyle(.plain)

                    Button {
                        localFontSize = min(40, localFontSize + 2)
                    } label: {
                        Text("A+")
                            .font(.headline)
                            .frame(width: 40, height: 36)
                            .background(palette.cardBackground)
                            .cornerRadius(8)
                    }
                    .buttonStyle(.plain)
                }
                .foregroundColor(palette.textPrimary)

                Button {
                    vm.isPulpitFullscreen = false
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.down.right.and.arrow.up.left")
                        Text("Salir")
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(palette.accent)
                    .cornerRadius(10)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(palette.secondaryBackground)

            Rectangle().fill(palette.divider).frame(height: 1)

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 16) {
                        ForEach(vm.currentVerses) { verse in
                            let isMarked = vm.highlightedVerse == verse.verse || vm.selectedVerses.contains(verse.verse)
                            Button {
                                vm.toggleVerseSelection(verse.verse)
                            } label: {
                                (
                                    Text("\(verse.verse)  ")
                                        .font(.system(size: localFontSize * 0.65, weight: .bold))
                                        .foregroundColor(palette.accent)
                                    + Text(verse.text)
                                        .font(.system(size: localFontSize, weight: .regular, design: .serif))
                                        .foregroundColor(palette.textPrimary)
                                )
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(10)
                                .background(isMarked ? palette.selectionHighlight : Color.clear)
                                .cornerRadius(10)
                            }
                            .buttonStyle(.plain)
                            .id(verse.verse)
                        }
                    }
                    .frame(maxWidth: 860, alignment: .leading)
                    .padding(.horizontal, 32)
                    .padding(.vertical, 28)
                    .frame(maxWidth: .infinity)
                }
                .onAppear {
                    localFontSize = max(24, CGFloat(vm.settings.fontSize) + 4)
                    if let target = vm.highlightedVerse {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                            proxy.scrollTo(target, anchor: .center)
                        }
                    }
                }
            }

            Rectangle().fill(palette.divider).frame(height: 1)

            HStack {
                Button {
                    vm.previousChapter()
                } label: {
                    Label("Anterior", systemImage: "chevron.left")
                        .font(.headline)
                        .foregroundColor(palette.textPrimary)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                        .background(palette.cardBackground)
                        .cornerRadius(10)
                }
                .buttonStyle(.plain)

                Spacer()

                Text("\(vm.currentReferenceTitle) · \(vm.currentVersion?.shortName ?? "")")
                    .font(.subheadline.weight(.medium))
                    .foregroundColor(palette.textSecondary)

                Spacer()

                Button {
                    vm.nextChapter()
                } label: {
                    HStack {
                        Text("Siguiente")
                        Image(systemName: "chevron.right")
                    }
                    .font(.headline)
                    .foregroundColor(.white)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(palette.accent)
                    .cornerRadius(10)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .background(palette.secondaryBackground)
        }
        .background(palette.background.ignoresSafeArea())
        .onAppear {
            if vm.settings.keepScreenAwakeInPulpit {
                UIApplication.shared.isIdleTimerDisabled = true
            }
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }
}
