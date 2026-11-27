import SwiftUI

struct RootSplitView: View {
    @EnvironmentObject private var vm: BibliaViewModel
    @Environment(\.horizontalSizeClass) private var sizeClass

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
                    .foregroundColor(.white)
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
                    Text("Preparando biblioteca bíblica sin conexión…")
                        .font(.subheadline)
                        .foregroundColor(palette.textSecondary)
                }
            } else if vm.isPulpitFullscreen {
                PulpitModeView()
            } else {
                mainWorkspace(palette: palette)
            }

            if let banner = vm.statusBanner {
                VStack {
                    Spacer()
                    Text(banner)
                        .font(.subheadline.weight(.medium))
                        .foregroundColor(.white)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                        .background(Color.black.opacity(0.82))
                        .cornerRadius(20)
                        .padding(.bottom, 28)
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

    @ViewBuilder
    private func mainWorkspace(palette: BibliaPalette) -> some View {
        if sizeClass == .regular {
            HStack(spacing: 0) {
                iPadNavigationRail(palette: palette)
                Rectangle()
                    .fill(palette.divider)
                    .frame(width: 1)
                activeContentView
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } else {
            VStack(spacing: 0) {
                activeContentView
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                Rectangle()
                    .fill(palette.divider)
                    .frame(height: 1)
                compactTabBar(palette: palette)
            }
        }
    }

    private func iPadNavigationRail(palette: BibliaPalette) -> some View {
        VStack(spacing: 6) {
            VStack(spacing: 2) {
                Image(systemName: "book.closed.fill")
                    .font(.system(size: 20))
                    .foregroundColor(palette.accent)
                Text("BIBLIA")
                    .font(.system(size: 10, weight: .bold, design: .serif))
                    .foregroundColor(palette.textPrimary)
            }
            .padding(.top, 14)
            .padding(.bottom, 10)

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
                    .frame(width: 68, height: 54)
                    .foregroundColor(isSelected ? palette.accent : palette.textSecondary)
                    .background(isSelected ? palette.accentSoft : Color.clear)
                    .cornerRadius(12)
                }
                .buttonStyle(.plain)
            }

            Spacer()

            Button {
                vm.isQuickNavPresented = true
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 16))
                    Text("Ir rápido")
                        .font(.system(size: 10, weight: .medium))
                }
                .frame(width: 68, height: 50)
                .foregroundColor(palette.accent)
                .background(palette.accentSoft)
                .cornerRadius(12)
            }
            .buttonStyle(.plain)
            .padding(.bottom, 14)
        }
        .frame(width: 82)
        .background(palette.secondaryBackground)
    }

    private func compactTabBar(palette: BibliaPalette) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(AppWorkspaceSection.allCases) { section in
                    let isSelected = vm.activeSection == section
                    Button {
                        vm.activeSection = section
                    } label: {
                        VStack(spacing: 3) {
                            Image(systemName: section.systemImage)
                                .font(.system(size: 17))
                            Text(section.title)
                                .font(.system(size: 10, weight: isSelected ? .semibold : .regular))
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .foregroundColor(isSelected ? palette.accent : palette.textSecondary)
                        .background(isSelected ? palette.accentSoft : Color.clear)
                        .cornerRadius(10)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
        }
        .background(palette.secondaryBackground)
    }

    @ViewBuilder
    private var activeContentView: some View {
        switch vm.activeSection {
        case .reader:
            BibleReaderView()
        case .study:
            StudyWorkspaceView()
        case .interlinear:
            InterlinearReaderView()
        case .compare:
            VersionComparisonView()
        case .search:
            BibleSearchView()
        case .library:
            LibraryView()
        case .settings:
            SettingsView()
        }
    }
}
