import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {

    var window: UIWindow?

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        let window = UIWindow(frame: UIScreen.main.bounds)
        let nav = UINavigationController(rootViewController: WebViewController())
        nav.navigationBar.prefersLargeTitles = false
        nav.navigationBar.standardAppearance.configureWithOpaqueBackground()
        nav.navigationBar.standardAppearance.backgroundColor = UIColor(red: 0.04, green: 0.11, blue: 0.18, alpha: 1)
        nav.navigationBar.standardAppearance.titleTextAttributes = [.foregroundColor: UIColor.white]
        nav.navigationBar.scrollEdgeAppearance = nav.navigationBar.standardAppearance
        nav.navigationBar.tintColor = .white
        window.rootViewController = nav
        window.makeKeyAndVisible()
        self.window = window
        return true
    }
}
