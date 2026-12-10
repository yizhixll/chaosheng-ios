import UIKit
import WebKit

let kDefaultURL = "http://100.78.160.0:3100"

final class WebViewController: UIViewController, WKNavigationDelegate, WKUIDelegate {

    private var webView: WKWebView!

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.04, green: 0.11, blue: 0.18, alpha: 1)

        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        config.websiteDataStore = .default()

        webView = WKWebView(frame: view.bounds, configuration: config)
        webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        webView.scrollView.keyboardDismissMode = .interactive
        webView.isOpaque = false
        webView.backgroundColor = view.backgroundColor
        view.addSubview(webView)

        navigationItem.title = "潮声"
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            image: UIImage(systemName: "gearshape"),
            style: .plain,
            target: self,
            action: #selector(editAddress)
        )

        load()
    }

    private var savedURL: String {
        get { UserDefaults.standard.string(forKey: "chaosheng.url") ?? kDefaultURL }
        set { UserDefaults.standard.set(newValue, forKey: "chaosheng.url") }
    }

    @objc private func load() {
        guard let url = URL(string: savedURL) else { return }
        webView.load(URLRequest(url: url))
    }

    @objc private func editAddress() {
        let alert = UIAlertController(title: "服务器地址", message: nil, preferredStyle: .alert)
        alert.addTextField { tf in
            tf.text = self.savedURL
            tf.placeholder = kDefaultURL
            tf.keyboardType = .URL
            tf.autocapitalizationType = .none
            tf.autocorrectionType = .no
        }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "保存并刷新", style: .default) { _ in
            var text = alert.textFields?.first?.text ?? kDefaultURL
            text = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.hasPrefix("http") { text = "http://" + text }
            self.savedURL = text
            self.load()
        })
        present(alert, animated: true)
    }

    override var canBecomeFirstResponder: Bool { true }

    // 允许 JS alert / confirm，否则潮声里的提示会静默失败
    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        let a = UIAlertController(title: "潮声", message: message, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "好", style: .default) { _ in completionHandler() })
        present(a, animated: true)
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        let a = UIAlertController(title: "潮声", message: message, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "取消", style: .cancel) { _ in completionHandler(false) })
        a.addAction(UIAlertAction(title: "好", style: .default) { _ in completionHandler(true) })
        present(a, animated: true)
    }


    // 出错时把原因显示出来，别白屏
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        showError(error)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        showError(error)
    }

    private func showError(_ error: Error) {
        let ns = error as NSError
        if ns.code == NSURLErrorCancelled { return }
        let a = UIAlertController(title: "连不上", message: "\(ns.domain) \(ns.code)\n\(ns.localizedDescription)\n\n地址：\(savedURL)", preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "改地址", style: .default) { _ in self.editAddress() })
        a.addAction(UIAlertAction(title: "重试", style: .cancel) { _ in self.load() })
        present(a, animated: true)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        title = webView.title?.isEmpty == false ? webView.title : "潮声"
    }
}
