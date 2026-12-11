import UIKit
import WebKit

let kDefaultURL = "http://100.78.160.0:3100"

final class WebViewController: UIViewController, WKNavigationDelegate, WKUIDelegate {

    private var webView: WKWebView!
    private let spinner = UIActivityIndicatorView(style: .large)
    private var gearButton: UIButton?
    private var gearTimer: Timer?
    private var retries = 0

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: false)
    }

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

        // 顶栏交给网页自己画，系统这行不要
        let gear = UIButton(type: .system)
        gear.setImage(UIImage(systemName: "gearshape"), for: .normal)
        gear.tintColor = UIColor.white.withAlphaComponent(0.55)
        gear.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(gear)
        NSLayoutConstraint.activate([
            gear.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 2),
            gear.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -6),
            gear.widthAnchor.constraint(equalToConstant: 34),
            gear.heightAnchor.constraint(equalToConstant: 34)
        ])
        gear.addTarget(self, action: #selector(editAddress), for: .touchUpInside)
        self.gearButton = gear
        startGearWatcher()

        NotificationCenter.default.addObserver(self, selector: #selector(keyboardShown(_:)),
                                               name: UIResponder.keyboardWillShowNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardHidden),
                                               name: UIResponder.keyboardWillHideNotification, object: nil)

        load()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
        gearTimer?.invalidate()
    }

    // 聊天页里把齿轮收起来，只在首页露出来
    private func startGearWatcher() {
        gearTimer?.invalidate()
        gearTimer = Timer.scheduledTimer(withTimeInterval: 0.6, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            self.webView.evaluateJavaScript("!!(document.getElementById('chatPage') && document.getElementById('chatPage').classList.contains('on'))") { value, _ in
                let inChat = (value as? Bool) ?? false
                self.gearButton?.isHidden = inChat
            }
        }
    }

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
        // 直接把网页高度缩到键盘上方，页面自己会把输入框顶起来
        var f = webView.frame
        f.size.height = max(0, view.bounds.height - overlap)
        UIView.animate(withDuration: 0.22) { self.webView.frame = f }
        webView.scrollView.contentInset.bottom = 0
        webView.scrollView.verticalScrollIndicatorInsets.bottom = 0
    }

    @objc private func keyboardHidden() {
        UIView.animate(withDuration: 0.22) { self.webView.frame = self.view.bounds }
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
