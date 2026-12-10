import SafariServices
import UIKit
import WebKit

/// 只服务一个站点（muse.ai）的单站点浏览器。
/// 没有地址栏，没有标签页，跨站链接默认拦下来问一句。
final class BrowserViewController: UIViewController {

    // MARK: - 站点规则

    private enum Site {
        static let homeURL = URL(string: "https://muse.ai/")!
        static let ownHost = "muse.ai"

        /// 登录、验证码这类流程必须放行，否则会卡在登录页。
        static let trustedHosts: [String] = [
            "muse.ai",
            "accounts.google.com",
            "accounts.youtube.com",
            "appleid.apple.com",
            "idmsa.apple.com",
            "auth0.com",
            "okta.com",
            "google.com",
            "gstatic.com",
            "googleapis.com",
            "facebook.com",
            "instagram.com",
            "threads.net",
            "meta.com",
            "apple.com",
            "stripe.com",
            "clerk.com",
            "clerk.accounts.dev",
            "supabase.co",
            "firebaseapp.com",
            "hcaptcha.com",
            "recaptcha.net",
            "cloudflare.com"
        ]

        static let mobileUA = "Mozilla/5.0 (iPhone; CPU iPhone OS 16_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/16.0 Mobile/15E148 Safari/604.1"
        static let desktopUA = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"
    }

    // MARK: - 状态

    private var observations: [NSKeyValueObservation] = []
    private var toastView: ToastView?
    private var keyboardHeight: CGFloat = 0

    private var isDesktopUA: Bool {
        get { UserDefaults.standard.bool(forKey: "muse.desktopUA") }
        set { UserDefaults.standard.set(newValue, forKey: "muse.desktopUA") }
    }

    // MARK: - 视图

    private lazy var webView: WKWebView = {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.allowsPictureInPictureMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = true
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.translatesAutoresizingMaskIntoConstraints = false
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.scrollView.alwaysBounceVertical = true
        webView.scrollView.keyboardDismissMode = .interactive
        webView.scrollView.scrollsToTop = true

        let refresh = UIRefreshControl()
        refresh.tintColor = .secondaryLabel
        refresh.addTarget(self, action: #selector(handlePullToRefresh), for: .valueChanged)
        webView.scrollView.refreshControl = refresh
        return webView
    }()

    private let progressView: UIProgressView = {
        let view = UIProgressView(progressViewStyle: .bar)
        view.translatesAutoresizingMaskIntoConstraints = false
        view.progressTintColor = UIColor(named: "AccentColor") ?? .systemBlue
        view.trackTintColor = .clear
        view.isHidden = true
        return view
    }()

    private let toolbar: UIVisualEffectView = {
        let view = UIVisualEffectView(effect: UIBlurEffect(style: .systemChromeMaterial))
        view.translatesAutoresizingMaskIntoConstraints = false
        return view
    }()

    private let buttonStack: UIStackView = {
        let stack = UIStackView()
        stack.axis = .horizontal
        stack.alignment = .center
        stack.distribution = .equalSpacing
        stack.translatesAutoresizingMaskIntoConstraints = false
        return stack
    }()

    private lazy var backButton = makeToolButton(symbol: "chevron.backward", action: #selector(goBack))
    private lazy var forwardButton = makeToolButton(symbol: "chevron.forward", action: #selector(goForward))
    private lazy var homeButton = makeToolButton(symbol: "house", action: #selector(goHome))
    private lazy var reloadButton = makeToolButton(symbol: "arrow.clockwise", action: #selector(reloadPage))
    private lazy var menuButton: UIButton = {
        let button = makeToolButton(symbol: "ellipsis", action: nil)
        button.showsMenuAsPrimaryAction = true
        button.menu = makeMenu()
        button.accessibilityLabel = "更多"
        return button
    }()

    private lazy var splashView: SplashView = {
        let view = SplashView()
        view.translatesAutoresizingMaskIntoConstraints = false
        return view
    }()

    private lazy var errorView: ErrorView = {
        let view = ErrorView()
        view.translatesAutoresizingMaskIntoConstraints = false
        view.isHidden = true
        view.retryButton.addTarget(self, action: #selector(retryLoad), for: .touchUpInside)
        return view
    }()

    private lazy var privacyView: UIVisualEffectView = {
        let view = UIVisualEffectView(effect: UIBlurEffect(style: .systemMaterial))
        view.translatesAutoresizingMaskIntoConstraints = false
        view.alpha = 0
        view.isHidden = true

        let logo = UIImageView(image: UIImage(named: "Logo"))
        logo.contentMode = .scaleAspectFill
        logo.clipsToBounds = true
        logo.layer.cornerRadius = 18
        logo.layer.cornerCurve = .continuous
        logo.translatesAutoresizingMaskIntoConstraints = false
        view.contentView.addSubview(logo)

        NSLayoutConstraint.activate([
            logo.centerXAnchor.constraint(equalTo: view.contentView.centerXAnchor),
            logo.centerYAnchor.constraint(equalTo: view.contentView.centerYAnchor),
            logo.widthAnchor.constraint(equalToConstant: 72),
            logo.heightAnchor.constraint(equalToConstant: 72)
        ])
        return view
    }()

    private var webBottomConstraint: NSLayoutConstraint!
    private var buttonStackBottomConstraint: NSLayoutConstraint!
    private var forcedURL: URL?

    // MARK: - 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        setupLayout()
        observeWebView()
        observeAppLifecycle()
        observeKeyboard()
        applyUserAgent()
        loadHome(showSplash: true)
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    override var preferredStatusBarStyle: UIStatusBarStyle { .default }
    override var prefersStatusBarHidden: Bool { false }
    override var prefersHomeIndicatorAutoHidden: Bool { false }

    override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        let inset = view.safeAreaInsets.bottom
        buttonStackBottomConstraint?.constant = -inset
        guard keyboardHeight == 0 else { return }
        webBottomConstraint?.constant = -(48 + inset)
    }

    private var toolbarHeight: CGFloat { 48 + view.safeAreaInsets.bottom }

    // MARK: - 布局

    private func setupLayout() {
        view.addSubview(webView)
        view.addSubview(progressView)
        view.addSubview(toolbar)
        view.addSubview(splashView)
        view.addSubview(errorView)
        view.addSubview(privacyView)

        toolbar.contentView.addSubview(buttonStack)
        [backButton, forwardButton, homeButton, reloadButton, menuButton].forEach { buttonStack.addArrangedSubview($0) }

        webBottomConstraint = webView.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -48)
        buttonStackBottomConstraint = buttonStack.bottomAnchor.constraint(equalTo: toolbar.contentView.bottomAnchor, constant: 0)

        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            webView.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            webBottomConstraint,

            progressView.topAnchor.constraint(equalTo: webView.topAnchor),
            progressView.leadingAnchor.constraint(equalTo: webView.leadingAnchor),
            progressView.trailingAnchor.constraint(equalTo: webView.trailingAnchor),
            progressView.heightAnchor.constraint(equalToConstant: 2),

            toolbar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            toolbar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            toolbar.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            buttonStack.topAnchor.constraint(equalTo: toolbar.contentView.topAnchor),
            buttonStackBottomConstraint,
            buttonStack.heightAnchor.constraint(equalToConstant: 48),
            buttonStack.centerXAnchor.constraint(equalTo: toolbar.contentView.centerXAnchor),
            buttonStack.leadingAnchor.constraint(greaterThanOrEqualTo: toolbar.contentView.leadingAnchor, constant: 16),
            buttonStack.trailingAnchor.constraint(lessThanOrEqualTo: toolbar.contentView.trailingAnchor, constant: -16),

            splashView.topAnchor.constraint(equalTo: view.topAnchor),
            splashView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            splashView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            splashView.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            errorView.topAnchor.constraint(equalTo: webView.topAnchor),
            errorView.bottomAnchor.constraint(equalTo: webView.bottomAnchor),
            errorView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            errorView.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            privacyView.topAnchor.constraint(equalTo: view.topAnchor),
            privacyView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            privacyView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            privacyView.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])

        backButton.isEnabled = false
        forwardButton.isEnabled = false
    }

    private func makeToolButton(symbol: String, action: Selector?) -> UIButton {
        let button = UIButton(type: .system)
        let config = UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold)
        button.setImage(UIImage(systemName: symbol, withConfiguration: config), for: .normal)
        button.tintColor = .label
        button.translatesAutoresizingMaskIntoConstraints = false
        button.widthAnchor.constraint(equalToConstant: 52).isActive = true
        button.heightAnchor.constraint(equalToConstant: 44).isActive = true
        if let action = action {
            button.addTarget(self, action: action, for: .touchUpInside)
        }
        return button
    }

    // MARK: - 加载

    private func applyUserAgent() {
        webView.customUserAgent = isDesktopUA ? Site.desktopUA : Site.mobileUA
    }

    private func loadHome(showSplash: Bool) {
        errorView.isHidden = true
        if showSplash {
            splashView.isHidden = false
            splashView.alpha = 1
        }
        webView.load(URLRequest(url: Site.homeURL))
    }

    @objc private func goBack() {
        guard webView.canGoBack else { return }
        webView.goBack()
    }

    @objc private func goForward() {
        guard webView.canGoForward else { return }
        webView.goForward()
    }

    @objc private func goHome() {
        if let url = webView.url, isInternal(url), url.path.isEmpty || url.path == "/" {
            let top = CGPoint(x: 0, y: -webView.scrollView.adjustedContentInset.top)
            webView.scrollView.setContentOffset(top, animated: true)
            return
        }
        loadHome(showSplash: false)
    }

    @objc private func reloadPage() {
        if webView.url == nil {
            loadHome(showSplash: false)
        } else {
            webView.reload()
        }
    }

    @objc private func retryLoad() {
        errorView.isHidden = true
        if let url = webView.url {
            webView.load(URLRequest(url: url))
        } else {
            loadHome(showSplash: true)
        }
    }

    @objc private func handlePullToRefresh() {
        webView.reload()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            self?.webView.scrollView.refreshControl?.endRefreshing()
        }
    }

    // MARK: - 菜单

    private func makeMenu() -> UIMenu {
        let share = UIAction(title: "分享此页面", image: UIImage(systemName: "square.and.arrow.up")) { [weak self] _ in
            self?.sharePage()
        }
        let safari = UIAction(title: "在 Safari 中打开", image: UIImage(systemName: "safari")) { [weak self] _ in
            guard let url = self?.webView.url else { return }
            UIApplication.shared.open(url)
        }
        let desktop = UIAction(title: "桌面版网站",
                               image: UIImage(systemName: "desktopcomputer"),
                               state: isDesktopUA ? .on : .off) { [weak self] _ in
            self?.toggleDesktopUA()
        }
        let reload = UIAction(title: "刷新", image: UIImage(systemName: "arrow.clockwise")) { [weak self] _ in
            self?.reloadPage()
        }
        let clear = UIAction(title: "清除网站数据",
                             image: UIImage(systemName: "trash"),
                             attributes: .destructive) { [weak self] _ in
            self?.confirmClearData()
        }
        let about = UIAction(title: "关于", image: UIImage(systemName: "info.circle")) { [weak self] _ in
            self?.showAbout()
        }
        return UIMenu(children: [share, safari, desktop, reload, clear, about])
    }

    private func refreshMenu() {
        menuButton.menu = makeMenu()
    }

    private func sharePage() {
        guard let url = webView.url else { return }
        let activity = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        present(activity, animated: true)
    }

    private func toggleDesktopUA() {
        isDesktopUA.toggle()
        applyUserAgent()
        refreshMenu()
        webView.reload()
        showToast(isDesktopUA ? "已切换为桌面版" : "已切换为手机版")
    }

    private func confirmClearData() {
        let alert = UIAlertController(title: "清除网站数据？",
                                      message: "会退出当前登录，并删除缓存、Cookie 和本地存储。",
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "清除", style: .destructive) { [weak self] _ in
            let types = WKWebsiteDataStore.allWebsiteDataTypes()
            WKWebsiteDataStore.default().removeData(ofTypes: types, modifiedSince: .distantPast) {
                DispatchQueue.main.async {
                    self?.loadHome(showSplash: true)
                    self?.showToast("网站数据已清除")
                }
            }
        })
        present(alert, animated: true)
    }

    private func showAbout() {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        let alert = UIAlertController(title: "Muse",
                                      message: "版本 \(version) (\(build))\n只用于 muse.ai 的单站点浏览器。",
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "好", style: .default))
        present(alert, animated: true)
    }

    // MARK: - 外链

    private func isInternal(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return true }
        if let scheme = url.scheme?.lowercased(), !["http", "https", "about", "file", "data", "blob"].contains(scheme) {
            return true
        }
        return host == Site.ownHost || host.hasSuffix("." + Site.ownHost)
    }

    private func isTrusted(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        return Site.trustedHosts.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    private func promptExternal(_ url: URL) {
        guard presentedViewController == nil else { return }
        let host = url.host ?? url.absoluteString
        let alert = UIAlertController(title: "要离开 muse.ai 吗？",
                                      message: "这个链接指向 \(host)。\n这是一个只用于 muse.ai 的浏览器。",
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "用 Safari 打开", style: .default) { [weak self] _ in
            let safari = SFSafariViewController(url: url)
            safari.preferredControlTintColor = UIColor(named: "AccentColor")
            self?.present(safari, animated: true)
        })
        alert.addAction(UIAlertAction(title: "仍在此打开", style: .default) { [weak self] _ in
            self?.forcedURL = url
            self?.webView.load(URLRequest(url: url))
        })
        present(alert, animated: true)
    }

    // MARK: - 观察

    private func observeWebView() {
        observations.append(webView.observe(\.estimatedProgress, options: [.new]) { [weak self] _, _ in
            DispatchQueue.main.async { self?.updateProgress() }
        })
        observations.append(webView.observe(\.canGoBack, options: [.new]) { [weak self] webView, _ in
            DispatchQueue.main.async { self?.backButton.isEnabled = webView.canGoBack }
        })
        observations.append(webView.observe(\.canGoForward, options: [.new]) { [weak self] webView, _ in
            DispatchQueue.main.async { self?.forwardButton.isEnabled = webView.canGoForward }
        })
    }

    private func updateProgress() {
        let progress = Float(webView.estimatedProgress)
        let hidden = progress >= 0.999 || progress <= 0
        if !hidden {
            progressView.setProgress(progress, animated: true)
        }
        if progressView.isHidden != hidden {
            progressView.isHidden = hidden
        }
    }

    private func observeAppLifecycle() {
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(hideForPrivacy),
                                               name: UIApplication.willResignActiveNotification,
                                               object: nil)
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(restoreFromPrivacy),
                                               name: UIApplication.didBecomeActiveNotification,
                                               object: nil)
    }

    @objc private func hideForPrivacy() {
        privacyView.isHidden = false
        privacyView.alpha = 1
    }

    @objc private func restoreFromPrivacy() {
        UIView.animate(withDuration: 0.2, animations: { self.privacyView.alpha = 0 }) { _ in
            self.privacyView.isHidden = true
        }
    }

    private func observeKeyboard() {
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(keyboardWillChange),
                                               name: UIResponder.keyboardWillChangeFrameNotification,
                                               object: nil)
    }

    @objc private func keyboardWillChange(_ note: Notification) {
        guard let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect,
              let duration = note.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double,
              let curve = note.userInfo?[UIResponder.keyboardAnimationCurveUserInfoKey] as? UInt else {
            return
        }
        let converted = view.convert(frame, from: nil)
        let overlap = max(0, view.bounds.maxY - converted.minY)
        keyboardHeight = overlap

        let target = overlap > 0 ? -overlap : -toolbarHeight
        let options = UIView.AnimationOptions(rawValue: curve << 16).union(.beginFromCurrentState)
        UIView.animate(withDuration: duration, delay: 0, options: options) {
            self.webBottomConstraint.constant = target
            self.toolbar.alpha = overlap > 0 ? 0 : 1
            self.view.layoutIfNeeded()
        }
    }

    // MARK: - 提示

    private func showToast(_ text: String) {
        toastView?.removeFromSuperview()
        let toast = ToastView(text: text)
        toast.translatesAutoresizingMaskIntoConstraints = false
        toast.alpha = 0
        view.addSubview(toast)
        NSLayoutConstraint.activate([
            toast.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            toast.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -64),
            toast.widthAnchor.constraint(lessThanOrEqualTo: view.widthAnchor, constant: -48)
        ])
        toastView = toast
        UIView.animate(withDuration: 0.2) { toast.alpha = 1 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.6) { [weak self, weak toast] in
            guard let toast = toast else { return }
            UIView.animate(withDuration: 0.25, animations: { toast.alpha = 0 }) { _ in
                toast.removeFromSuperview()
                if self?.toastView === toast { self?.toastView = nil }
            }
        }
    }

    // MARK: - 失败处理

    private func handleFailure(_ error: Error) {
        webView.scrollView.refreshControl?.endRefreshing()
        let nsError = error as NSError
        guard nsError.code != NSURLErrorCancelled else { return }
        hideSplash()
        errorView.configure(message: failureMessage(for: nsError))
        errorView.isHidden = false
    }

    private func failureMessage(for error: NSError) -> String {
        switch error.code {
        case NSURLErrorNotConnectedToInternet:
            return "网络似乎断开了，检查一下 Wi-Fi 或流量。"
        case NSURLErrorTimedOut:
            return "连接超时，muse.ai 没有响应。"
        case NSURLErrorCannotFindHost, NSURLErrorCannotConnectToHost:
            return "连不上 muse.ai，稍后再试。"
        default:
            return "加载失败：\(error.localizedDescription)"
        }
    }

    private func hideSplash() {
        guard !splashView.isHidden else { return }
        UIView.animate(withDuration: 0.25, animations: { self.splashView.alpha = 0 }) { _ in
            self.splashView.isHidden = true
        }
    }

    // MARK: - 下载

    private func downloadDirectory() -> URL {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let directory = documents.appendingPathComponent("Downloads", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    private func uniqueDestination(for name: String) -> URL {
        let directory = downloadDirectory()
        let sanitized = name.replacingOccurrences(of: "/", with: "-")
        var candidate = directory.appendingPathComponent(sanitized)
        let base = (sanitized as NSString).deletingPathExtension
        let ext = (sanitized as NSString).pathExtension
        var index = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            let fileName = ext.isEmpty ? "\(base) \(index)" : "\(base) \(index).\(ext)"
            candidate = directory.appendingPathComponent(fileName)
            index += 1
        }
        return candidate
    }
}

// MARK: - WKNavigationDelegate

extension BrowserViewController: WKNavigationDelegate {

    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if navigationAction.shouldPerformDownload {
            decisionHandler(.download)
            return
        }

        guard let url = navigationAction.request.url else {
            decisionHandler(.allow)
            return
        }

        if let scheme = url.scheme?.lowercased(), !["http", "https", "about", "file", "data", "blob"].contains(scheme) {
            UIApplication.shared.open(url)
            decisionHandler(.cancel)
            return
        }

        let isMainFrame = navigationAction.targetFrame?.isMainFrame ?? true

        if let forced = forcedURL, forced == url {
            forcedURL = nil
            decisionHandler(.allow)
            return
        }

        if isMainFrame, !isInternal(url), !isTrusted(url) {
            decisionHandler(.cancel)
            promptExternal(url)
            return
        }

        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationResponse: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        if !navigationResponse.canShowMIMEType {
            decisionHandler(.download)
        } else {
            decisionHandler(.allow)
        }
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        errorView.isHidden = true
        updateProgress()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        hideSplash()
        updateProgress()
        refreshMenu()
        webView.scrollView.refreshControl?.endRefreshing()
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        handleFailure(error)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        handleFailure(error)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        webView.reload()
    }

    func webView(_ webView: WKWebView,
                 navigationAction: WKNavigationAction,
                 didBecome download: WKDownload) {
        download.delegate = self
        showToast("开始下载…")
    }

    func webView(_ webView: WKWebView,
                 navigationResponse: WKNavigationResponse,
                 didBecome download: WKDownload) {
        download.delegate = self
        showToast("开始下载…")
    }
}

// MARK: - WKUIDelegate

extension BrowserViewController: WKUIDelegate {

    func webView(_ webView: WKWebView,
                 createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction,
                 windowFeatures: WKWindowFeatures) -> WKWebView? {
        guard let url = navigationAction.request.url else { return nil }

        if url.absoluteString == "about:blank" { return nil }

        if let scheme = url.scheme?.lowercased(), !["http", "https", "about", "file", "data", "blob"].contains(scheme) {
            UIApplication.shared.open(url)
            return nil
        }

        if isInternal(url) || isTrusted(url) {
            webView.load(navigationAction.request)
        } else {
            promptExternal(url)
        }
        return nil
    }

    func webView(_ webView: WKWebView,
                 requestMediaCapturePermissionFor origin: WKSecurityOrigin,
                 initiatedByFrame frame: WKFrameInfo,
                 type: WKMediaCaptureType,
                 decisionHandler: @escaping (WKPermissionDecision) -> Void) {
        let host = origin.host.lowercased()
        let allowed = Site.trustedHosts.contains { host == $0 || host.hasSuffix("." + $0) }
        decisionHandler(allowed ? .grant : .prompt)
    }

    func webView(_ webView: WKWebView,
                 runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping () -> Void) {
        guard presentedViewController == nil else {
            completionHandler()
            return
        }
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "好", style: .default) { _ in completionHandler() })
        present(alert, animated: true)
    }

    func webView(_ webView: WKWebView,
                 runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping (Bool) -> Void) {
        guard presentedViewController == nil else {
            completionHandler(false)
            return
        }
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "取消", style: .cancel) { _ in completionHandler(false) })
        alert.addAction(UIAlertAction(title: "确定", style: .default) { _ in completionHandler(true) })
        present(alert, animated: true)
    }

    func webView(_ webView: WKWebView,
                 runJavaScriptTextInputPanelWithPrompt prompt: String,
                 defaultText: String?,
                 initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping (String?) -> Void) {
        guard presentedViewController == nil else {
            completionHandler(nil)
            return
        }
        let alert = UIAlertController(title: nil, message: prompt, preferredStyle: .alert)
        alert.addTextField { field in
            field.text = defaultText
        }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel) { _ in completionHandler(nil) })
        alert.addAction(UIAlertAction(title: "确定", style: .default) { _ in
            completionHandler(alert.textFields?.first?.text)
        })
        present(alert, animated: true)
    }
}

// MARK: - WKDownloadDelegate

extension BrowserViewController: WKDownloadDelegate {

    func download(_ download: WKDownload,
                  decideDestinationUsing response: URLResponse,
                  suggestedFilename: String,
                  completionHandler: @escaping (URL?) -> Void) {
        let name = response.suggestedFilename ?? suggestedFilename
        completionHandler(uniqueDestination(for: name))
    }

    func downloadDidFinish(_ download: WKDownload) {
        showToast("已保存到「文件」App 的 Downloads")
    }

    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        showToast("下载失败：\(error.localizedDescription)")
    }
}
