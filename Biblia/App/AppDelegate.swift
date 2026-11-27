import UIKit

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        return true
    }

    func applicationDidReceiveMemoryWarning(_ application: UIApplication) {
        NotificationCenter.default.post(name: .bibliaMemoryWarning, object: nil)
    }
}

extension Notification.Name {
    static let bibliaMemoryWarning = Notification.Name("BibliaDidReceiveMemoryWarning")
}
