import UIKit
import WebKit

let kDefaultURL = "http://100.78.160.0:3100"

final class WebViewController: UIViewController, WKNavigationDelegate, WKUIDelegate {

    private var webView: WKWebView!
    private let spinner = UIActivityIndicatorView(style: .large)
    private var retries = 0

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
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.isOpaque = false
        webView.backgroundColor = view.backgroundColor
        webView.scrollView.backgroundColor = view.backgroundColor
        view.addSubview(webView)

        spinner.color = .white
        spinner.hidesWhenStopped = true
        spinner.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(spinner)
        NSLayoutConstraint.activate([
            spinner.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])

        navigationItem.title = "潮声"
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            image: UIImage(systemName: "gearshape"),
            style: .plain,
            target: self,
            action: #selector(editAddress)
        )

        NotificationCenter.default.addObserver(self, selector: #selector(keyboardShown(_:)),
                                               name: UIResponder.keyboardWillShowNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardHidden),
                                               name: UIResponder.keyboardWillHideNotification, object: nil)

        load()
    }

    deinit { NotificationCenter.default.removeObserver(self) }

    private var savedURL: String {
        get { UserDefaults.standard.string(forKey: "chaosheng.url") ?? kDefaultURL }
        set { UserDefaults.standard.set(newValue, forKey: "chaosheng.url") }
    }

    @objc private func load() {
        guard let url = URL(string: savedURL) else { return }
        spinner.startAnimating()
        webView.load(URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15))
    }

    // 键盘顶上来时把网页整体上移，别让输入框被盖住
    @objc private func keyboardShown(_ note: Notification) {
        guard let info = note.userInfo,
              let frame = (info[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue else { return }
        let overlap = max(0, view.bounds.maxY - view.convert(frame, from: nil).minY)
        webView.scrollView.contentInset.bottom = overlap
        webView.scrollView.verticalScrollIndicatorInsets.bottom = overlap
    }

    @objc private func keyboardHidden() {
        webView.scrollView.contentInset.bottom = 0
        webView.scrollView.verticalScrollIndicatorInsets.bottom = 0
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
            self.retries = 0
            self.load()
        })
        present(alert, animated: true)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        spinner.stopAnimating()
        retries = 0
        title = webView.title?.isEmpty == false ? webView.title : "潮声"
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        retryOrReport(error)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        retryOrReport(error)
    }

    // Tailscale 刚起来那几秒常连不上，先自动重试几次再喊人
    private func retryOrReport(_ error: Error) {
        let ns = error as NSError
        if ns.code == NSURLErrorCancelled { return }
        if retries < 6 {
            retries += 1
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.load() }
            return
        }
        spinner.stopAnimating()
        let a = UIAlertController(title: "连不上",
                                  message: "\(ns.domain) \(ns.code)\n\(ns.localizedDescription)\n\n地址：\(savedURL)",
                                  preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "改地址", style: .default) { _ in self.editAddress() })
        a.addAction(UIAlertAction(title: "重试", style: .cancel) { _ in self.retries = 0; self.load() })
        present(a, animated: true)
    }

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
}
