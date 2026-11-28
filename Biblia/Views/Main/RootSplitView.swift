import SwiftUI

struct RootSplitView: View {
    @EnvironmentObject private var vm: BibliaViewModel

    var body: some View {
        let palette = vm.settings.theme.palette

        ZStack {
            palette.background.ignoresSafeArea()

            if let error = vm.startupError {
                VStack(spacing: 16) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 40))
                        .foregroundColor(palette.accent)
                    Text("No se pudo iniciar BIBLIA")
                        .font(.title2.weight(.semibold))
                        .foregroundColor(palette.textPrimary)
                    Text(error)
                        .font(.body)
                        .foregroundColor(palette.textSecondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                    Button("Reintentar") {
                        vm.bootstrap()
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 10)
                    .background(palette.accent)
                    .foregroundColor(Color(red: 0.08, green: 0.09, blue: 0.11))
                    .cornerRadius(10)
                }
            } else if !vm.isReady {
                VStack(spacing: 14) {
                    ProgressView()
                        .scaleEffect(1.3)
                        .tint(palette.accent)
                    Text("BIBLIA")
                        .font(.system(size: 28, weight: .bold, design: .serif))
                        .foregroundColor(palette.textPrimary)
                    Text("Preparando Escrituras y diccionario griego…")
                        .font(.subheadline)
                        .foregroundColor(palette.textSecondary)
                }
            } else if vm.isPulpitFullscreen {
                PulpitModeView()
            } else {
                VStack(spacing: 0) {
                    activeContentView
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                    Rectangle()
                        .fill(palette.divider)
                        .frame(height: 1)

                    bottomNavigationPanel(palette: palette)
                }
            }

            if let banner = vm.statusBanner {
                VStack {
                    Spacer()
                    Text(banner)
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(Color(red: 0.08, green: 0.09, blue: 0.11))
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                        .background(palette.accent)
                        .cornerRadius(20)
                        .shadow(color: .black.opacity(0.35), radius: 8, y: 4)
                        .padding(.bottom, 84)
                }
                .transition(.opacity)
                .allowsHitTesting(false)
            }
        }
        .sheet(isPresented: $vm.isQuickNavPresented) {
            QuickNavigatorSheet()
                .environmentObject(vm)
        }
    }

    private func bottomNavigationPanel(palette: BibliaPalette) -> some View {
        HStack(spacing: 6) {
            ForEach(AppWorkspaceSection.allCases) { section in
                let isSelected = vm.activeSection == section
                Button {
                    vm.activeSection = section
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: section.systemImage)
                            .font(.system(size: 18, weight: isSelected ? .semibold : .regular))
                        Text(section.title)
                            .font(.system(size: 11, weight: isSelected ? .semibold : .regular))
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .foregroundColor(isSelected ? palette.accent : palette.textSecondary)
                    .background(isSelected ? palette.accentSoft : Color.clear)
                    .cornerRadius(12)
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: 740)
        .padding(.horizontal, 14)
        .padding(.top, 6)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity)
        .background(palette.secondaryBackground.ignoresSafeArea(edges: .bottom))
    }

    @ViewBuilder
    private var activeContentView: some View {
        switch vm.activeSection {
        case .reader:
            BibleReaderView()
        case .search:
            BibleSearchView()
        case .study:
            StudyWorkspaceView()
        case .library:
            LibraryView()
        case .settings:
            SettingsView()
        }
    }
}
