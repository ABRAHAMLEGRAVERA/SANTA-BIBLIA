import SwiftUI

@main
struct BibliaApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var viewModel = BibliaViewModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootSplitView()
                .environmentObject(viewModel)
                .preferredColorScheme(viewModel.settings.theme.preferredColorScheme)
                .onReceive(NotificationCenter.default.publisher(for: .bibliaMemoryWarning)) { _ in
                    viewModel.handleMemoryWarning()
                }
                .onChange(of: scenePhase) { phase in
                    if phase == .background || phase == .inactive {
                        viewModel.persistReadingProgress()
                    }
                }
        }
    }
}
