import UIKit
import WebKit

let kDefaultURL = "http://100.78.160.0:3100"

final class WebViewController: UIViewController, WKNavigationDelegate, WKUIDelegate {

    private var webView: WKWebView!
    private let spinner = UIActivityIndicatorView(style: .large)
    private var gearButton: UIButton?
    private let inputBar = UIView()
    private let nativeInput = UITextView()
    private let sendBtn = UIButton(type: .system)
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

        let safeTop = view.safeAreaInsets.top
        webView = WKWebView(frame: CGRect(x: 0, y: safeTop, width: view.bounds.width, height: view.bounds.height - safeTop), configuration: config)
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

        setupNativeInput()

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
        gearTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            self.webView.evaluateJavaScript("(function(){try{var c=document.getElementById('chatPage');return !!(c && c.classList.contains('on'));}catch(e){return false;}})()") { value, _ in
                let inChat = (value as? Bool) ?? false
                self.gearButton?.isHidden = inChat
                self.refreshInputBar(visible: inChat)
                // 样式只在页面加载完注入一次，别每轮都塞，不然越用越卡
                if inChat { self.injectHideFooterOnce() }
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

    private var hidFooter = false
    private var keyboardOverlap: CGFloat = 0
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard keyboardOverlap <= 0 else { return }
        let top = view.safeAreaInsets.top
        webView.frame = CGRect(x: 0, y: top, width: view.bounds.width, height: view.bounds.height - top)
    }

    private func injectHideFooterOnce() {
        if hidFooter { return }
        hidFooter = true
        // 顶栏改成钉住的，翻聊天时不会跟着滚走（以前是 absolute，一整页一滚就跟着跑）
        // 网页已经从状态栏下面开始了，安全区高度归零，顶栏就不会再跑上去
        let css = "#chatPage > footer{display:none !important}"
            + " header{padding-top: 0 !important; height: 52px !important;}"
            + " #chatPage > header{padding-top: 0 !important; height: 52px !important;}"
            + " #feed{padding-bottom:84px !important;}"
        let js = "var st=document.getElementById('ns-hide');if(!st){st=document.createElement('style');st.id='ns-hide';document.head.appendChild(st);} st.textContent=\"\(css)\";"
        webView.evaluateJavaScript(js) { _,_ in }
    }

    // 原生输入条：替掉网页里的输入框，这样键盘上方就没有系统的 ^ v 完成 那条
    private func setupNativeInput() {
        inputBar.translatesAutoresizingMaskIntoConstraints = false
        inputBar.backgroundColor = UIColor(red: 0.06, green: 0.13, blue: 0.21, alpha: 0.96)
        view.addSubview(inputBar)

        nativeInput.translatesAutoresizingMaskIntoConstraints = false
        nativeInput.backgroundColor = UIColor(white: 1, alpha: 0.10)
        nativeInput.layer.cornerRadius = 17
        nativeInput.textContainerInset = UIEdgeInsets(top: 7, left: 10, bottom: 7, right: 10)
        nativeInput.font = UIFont.systemFont(ofSize: 16)
        nativeInput.textColor = .white
        nativeInput.keyboardAppearance = .dark
        nativeInput.delegate = self
        nativeInput.returnKeyType = .send
        inputBar.addSubview(nativeInput)

        sendBtn.translatesAutoresizingMaskIntoConstraints = false
        sendBtn.setTitle("发送", for: .normal)
        sendBtn.titleLabel?.font = UIFont.boldSystemFont(ofSize: 15)
        sendBtn.setTitleColor(UIColor(red: 0.30, green: 0.76, blue: 1, alpha: 1), for: .normal)
        sendBtn.addTarget(self, action: #selector(doSend), for: .touchUpInside)
        inputBar.addSubview(sendBtn)

        NSLayoutConstraint.activate([
            inputBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            inputBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            inputBar.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),

            nativeInput.leadingAnchor.constraint(equalTo: inputBar.leadingAnchor, constant: 12),
            nativeInput.topAnchor.constraint(equalTo: inputBar.topAnchor, constant: 8),
            nativeInput.bottomAnchor.constraint(equalTo: inputBar.safeAreaLayoutGuide.bottomAnchor, constant: -8),
            nativeInput.heightAnchor.constraint(greaterThanOrEqualToConstant: 34),
            nativeInput.heightAnchor.constraint(lessThanOrEqualToConstant: 96),

            sendBtn.leadingAnchor.constraint(equalTo: nativeInput.trailingAnchor, constant: 8),
            sendBtn.trailingAnchor.constraint(equalTo: inputBar.trailingAnchor, constant: -12),
            sendBtn.centerYAnchor.constraint(equalTo: nativeInput.centerYAnchor),
            sendBtn.widthAnchor.constraint(equalToConstant: 46)
        ])
        inputBar.alpha = 0
        inputBar.isUserInteractionEnabled = false
        // 网页自己的输入条收起来，留出原生条的高度
        let css = "var st=document.createElement('style');st.textContent='#chatPage > footer{display:none !important} #feed{padding-bottom:84px !important}';document.head.appendChild(st);"
        let js = "var s=document.createElement('script');s.textContent=\"window.__nsHide=1;\";document.head.appendChild(s);"
        webView.evaluateJavaScript(css + js, completionHandler: nil)
    }

    @objc private func doSend() {
        let text = nativeInput.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let escaped = text.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "'", with: "\\'")
            .replacingOccurrences(of: "\n", with: "\\n")
        webView.evaluateJavaScript("window.nativeSend ? window.nativeSend('\(escaped)') : false") { [weak self] ok, _ in
            guard let self = self else { return }
            if (ok as? Bool) == true { self.nativeInput.text = ""; self.updateSendState() }
        }
    }

    private func updateSendState() {
        let has = !nativeInput.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        sendBtn.alpha = has ? 1 : 0.4
    }

    // 输入条只在聊天页出现
    private func refreshInputBar(visible: Bool) {
        UIView.animate(withDuration: 0.18) { self.inputBar.alpha = visible ? 1 : 0 }
        inputBar.isUserInteractionEnabled = visible
        if visible {
            // 输入条永远占住底部，消息列表留出这段高度，最后一条不会被盖住
            let gap = inputBar.bounds.height > 0 ? inputBar.bounds.height + 6 : 56
            webView.scrollView.contentInset.bottom = gap
            webView.scrollView.verticalScrollIndicatorInsets.bottom = gap
        } else {
            if nativeInput.isFirstResponder { nativeInput.resignFirstResponder() }
            webView.scrollView.contentInset.bottom = 0
            webView.scrollView.verticalScrollIndicatorInsets.bottom = 0
        }
    }

    // 键盘起来时不动网页高度，只给底部加一块键盘那么高的留白，整页整体不缩
    @objc private func keyboardShown(_ note: Notification) {
        guard let info = note.userInfo,
              let frame = (info[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue else { return }
        let overlap = max(0, webView.frame.maxY - view.convert(frame, from: nil).minY)
        keyboardOverlap = overlap
        let bar = inputBar.bounds.height > 0 ? inputBar.bounds.height : 50
        let gap = overlap + bar + 8
        webView.scrollView.contentInset.bottom = gap
        webView.scrollView.verticalScrollIndicatorInsets.bottom = gap
        scrollToLatest()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) { self.scrollToLatest() }
    }

    private func scrollToLatest() {
        let js = "try{var d=document.scrollingElement||document.documentElement;window.scrollTo(0,d.scrollHeight);var f=document.getElementById('feed');if(f&&f.scrollHeight>f.clientHeight+4){f.scrollTop=f.scrollHeight;}}catch(e){}"
        webView.evaluateJavaScript(js) { _,_ in }
    }

    @objc private func keyboardHidden() {
        keyboardOverlap = 0
        let bar = inputBar.bounds.height > 0 ? inputBar.bounds.height + 6 : 56
        let gap = (inputBar.alpha > 0.5) ? bar : 0
        webView.scrollView.contentInset.bottom = gap
        webView.scrollView.verticalScrollIndicatorInsets.bottom = gap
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
        hidFooter = false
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

extension WebViewController: UITextViewDelegate {
    func textViewDidChange(_ textView: UITextView) { updateSendState() }

    func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
        if text == "\n" { doSend(); return false }
        return true
    }
}
