import UIKit
import SafariServices
import WebKit

@main final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    func application(_ a: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        window = UIWindow(frame: UIScreen.main.bounds)
        window!.rootViewController = Root()
        window!.makeKeyAndVisible()
        return true
    }
}
final class Root: UIViewController {
    var done = false
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if done { return }
        done = true
        view.backgroundColor = .systemBackground
        let d = UserDefaults.standard
        let url = URL(string: d.string(forKey: "url") ?? "http://localhost:8123/page.html")!
        if d.string(forKey: "mode") == "wk" {
            // A plain web view: no delegates of its own.
            let web = WKWebView(frame: view.bounds)
            web.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            view.addSubview(web)
            web.load(URLRequest(url: url))
        } else {
            present(SFSafariViewController(url: url), animated: false)
        }
    }
}
