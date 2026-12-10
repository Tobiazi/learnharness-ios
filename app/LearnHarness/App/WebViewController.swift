import UIKit
import WebKit

/// Shows the LearnHarness server's page full screen. Everything the user sees
/// comes from the server, so upstream UI changes need no app update.
///
/// Hidden menu: press and hold with two fingers for Reload and Change server.
/// The Settings app can also change the server address.
final class WebViewController: UIViewController {
    private var webView: WKWebView!
    private let errorView = ErrorView()
    private let spinner = UIActivityIndicatorView(style: .large)

    /// The server the web view was last told to load.
    private var serverURL: URL?
    /// True after the server page loaded once since the last loadServer().
    private var loaded = false
    /// True while the error screen is up.
    private var failed = false
    private var askedOnLaunch = false
    private var pageIsDark = false
    private var downloads: [ObjectIdentifier: URL] = [:]

    override var preferredStatusBarStyle: UIStatusBarStyle {
        pageIsDark ? .lightContent : .darkContent
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground

        let contentController = WKUserContentController()
        contentController.add(WeakScriptHandler(self), name: "lhPageColor")
        contentController.addUserScript(WKUserScript(
            source: Self.mobileLoaderScript,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true
        ))
        contentController.addUserScript(WKUserScript(
            source: Self.pageColorScript,
            injectionTime: .atDocumentEnd,
            forMainFrameOnly: true
        ))

        let config = WKWebViewConfiguration()
        config.userContentController = contentController
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        // Keep Safari's "Mobile/…" token so the page still sees a phone.
        config.applicationNameForUserAgent = "Mobile/15E148 LearnHarnessiOS"

        webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsLinkPreview = false
        // A sideways swipe would leave the lesson, and the page has its own navigation.
        webView.allowsBackForwardNavigationGestures = false
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        if #available(iOS 16.4, *) { webView.isInspectable = true }

        webView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(webView)
        let safe = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: safe.topAnchor),
            webView.bottomAnchor.constraint(equalTo: safe.bottomAnchor),
            webView.leadingAnchor.constraint(equalTo: safe.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: safe.trailingAnchor),
        ])

        spinner.hidesWhenStopped = true
        spinner.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(spinner)
        NSLayoutConstraint.activate([
            spinner.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: view.centerYAnchor),
        ])

        errorView.isHidden = true
        errorView.onRetry = { [weak self] in self?.loadServer() }
        errorView.onChangeServer = { [weak self] in self?.askForServer() }
        errorView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(errorView)
        NSLayoutConstraint.activate([
            errorView.topAnchor.constraint(equalTo: view.topAnchor),
            errorView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            errorView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            errorView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])

        let hold = UILongPressGestureRecognizer(target: self, action: #selector(showMenu(_:)))
        hold.numberOfTouchesRequired = 2
        hold.minimumPressDuration = 0.8
        hold.cancelsTouchesInView = false
        hold.delegate = self
        webView.addGestureRecognizer(hold)

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(defaultsChanged),
            name: UserDefaults.didChangeNotification,
            object: nil
        )

        if ServerAddress.current != nil { loadServer() }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if ServerAddress.current == nil, !askedOnLaunch {
            askedOnLaunch = true
            askForServer()
        }
    }

    // MARK: Loading

    func loadServer() {
        guard let url = ServerAddress.current else {
            askForServer()
            return
        }
        serverURL = url
        loaded = false
        setFailed(false)
        spinner.startAnimating()
        webView.load(URLRequest(url: url))
    }

    func appWillEnterForeground() {
        // Tailscale may have been off when the last load failed.
        if failed || (serverURL != nil && webView.url == nil) { loadServer() }
    }

    @objc private func defaultsChanged() {
        DispatchQueue.main.async { [weak self] in
            guard let self, let url = ServerAddress.current, url != self.serverURL else { return }
            self.loadServer()
        }
    }

    private func setFailed(_ value: Bool, message: String = "") {
        failed = value
        errorView.isHidden = !value
        if value {
            spinner.stopAnimating()
            errorView.show(message: message, server: serverURL)
        }
    }

    private func isServer(_ url: URL) -> Bool {
        guard let serverURL else { return false }
        return ServerAddress.sameServer(url, serverURL)
    }

    // MARK: Menu and server address

    @objc private func showMenu(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began, presentedViewController == nil else { return }
        let sheet = UIAlertController(title: serverURL?.absoluteString, message: nil, preferredStyle: .actionSheet)
        sheet.addAction(UIAlertAction(title: "Reload", style: .default) { [weak self] _ in self?.loadServer() })
        sheet.addAction(UIAlertAction(title: "Change server", style: .default) { [weak self] _ in self?.askForServer() })
        sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        sheet.popoverPresentationController?.sourceView = view
        sheet.popoverPresentationController?.sourceRect = CGRect(origin: gesture.location(in: view), size: .zero)
        present(sheet, animated: true)
    }

    private func askForServer(problem: String? = nil) {
        let message = problem
            ?? "The address of your LearnHarness server, for example https://macbook.your-tailnet.ts.net"
        let alert = UIAlertController(title: "LearnHarness server", message: message, preferredStyle: .alert)
        alert.addTextField { field in
            field.text = UserDefaults.standard.string(forKey: ServerAddress.key)
            field.placeholder = "https://"
            field.keyboardType = .URL
            field.autocapitalizationType = .none
            field.autocorrectionType = .no
            field.clearButtonMode = .whileEditing
        }
        if ServerAddress.current != nil {
            alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        }
        alert.addAction(UIAlertAction(title: "Save", style: .default) { [weak self, weak alert] _ in
            guard let self else { return }
            let text = alert?.textFields?.first?.text ?? ""
            guard let url = ServerAddress.normalize(text) else {
                self.askForServer(problem: "\"\(text)\" is not a web address. Try again.")
                return
            }
            ServerAddress.save(url)
            // defaultsChanged() loads a new address. Load here too when the
            // address is unchanged, so Save also works as Retry.
            if url == self.serverURL { self.loadServer() }
        })
        presentOnTop(alert)
    }

    // MARK: Presenting

    private var topController: UIViewController {
        var top: UIViewController = self
        while let next = top.presentedViewController, !next.isBeingDismissed { top = next }
        return top
    }

    /// Presents on top of whatever is showing. Returns false when that isn't
    /// possible, so callers can still answer WebKit's completion handlers.
    @discardableResult
    private func presentOnTop(_ controller: UIViewController) -> Bool {
        let top = topController
        guard top.viewIfLoaded?.window != nil, !(top is UIAlertController) else { return false }
        top.present(controller, animated: true)
        return true
    }

    private func share(_ file: URL) {
        let sheet = UIActivityViewController(activityItems: [file], applicationActivities: nil)
        sheet.popoverPresentationController?.sourceView = view
        sheet.popoverPresentationController?.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 0, height: 0)
        presentOnTop(sheet)
    }

    private func openOutside(_ url: URL) {
        UIApplication.shared.open(url)
    }

    // MARK: Phone layout

    /// LearnHarness has no phone layout of its own. The fixes live on the
    /// server in /lh-mobile.js, so they can change without a new IPA. Only
    /// the sidebar preference is set here: React reads it right after the
    /// page loads, before an external script could run. Before the viewport
    /// meta tag is parsed, innerWidth is 980, so this checks the screen.
    private static let mobileLoaderScript = """
    (function () {
      if (Math.min(screen.width, screen.height) < 700) {
        try { localStorage.setItem('lh:sidebar-open', '0'); } catch (e) {}
      }
      function add() {
        var s = document.createElement('script');
        s.src = '/lh-mobile.js';
        s.async = true;
        document.head.appendChild(s);
      }
      if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', add);
      else add();
    })();
    """

    // MARK: Page color

    /// Reports the color behind the top of the page, so the status bar strip
    /// and the home indicator strip match the page's theme. A canvas turns any
    /// CSS color (Tailwind uses oklch) into RGB.
    private static let pageColorScript = """
    (function () {
      var canvas = document.createElement('canvas');
      canvas.width = canvas.height = 1;
      var ctx = canvas.getContext('2d', { willReadFrequently: true });
      var last = '';
      function rgbOf(el) {
        var css = getComputedStyle(el).backgroundColor;
        if (!css || css === 'transparent') return null;
        ctx.clearRect(0, 0, 1, 1);
        ctx.fillStyle = '#000';
        ctx.fillStyle = css;
        ctx.fillRect(0, 0, 1, 1);
        var d = ctx.getImageData(0, 0, 1, 1).data;
        return d[3] < 200 ? null : [d[0], d[1], d[2]];
      }
      function send() {
        var el = document.elementFromPoint(window.innerWidth / 2, 1);
        var rgb = null;
        while (el && !rgb) { rgb = rgbOf(el); el = el.parentElement; }
        rgb = rgb || (document.body && rgbOf(document.body)) || rgbOf(document.documentElement);
        if (!rgb) return;
        var key = rgb.join(',');
        if (key === last) return;
        last = key;
        window.webkit.messageHandlers.lhPageColor.postMessage(rgb);
      }
      send();
      setInterval(send, 1500);
      window.matchMedia('(prefers-color-scheme: dark)').addEventListener('change', send);
    })();
    """

    private func applyPageColor(_ rgb: [Double]) {
        guard rgb.count == 3 else { return }
        view.backgroundColor = UIColor(red: rgb[0] / 255, green: rgb[1] / 255, blue: rgb[2] / 255, alpha: 1)
        let dark = 0.2126 * rgb[0] + 0.7152 * rgb[1] + 0.0722 * rgb[2] < 128
        if dark != pageIsDark {
            pageIsDark = dark
            setNeedsStatusBarAppearanceUpdate()
        }
    }
}

// MARK: - WKScriptMessageHandler

extension WebViewController: WKScriptMessageHandler {
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "lhPageColor", let values = message.body as? [NSNumber] else { return }
        applyPageColor(values.map(\.doubleValue))
    }
}

/// WKUserContentController keeps its handlers alive. This breaks the cycle
/// between the controller and WebViewController.
private final class WeakScriptHandler: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?
    init(_ target: WKScriptMessageHandler) { self.target = target }
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(controller, didReceive: message)
    }
}

// MARK: - WKNavigationDelegate

extension WebViewController: WKNavigationDelegate {
    func webView(
        _ webView: WKWebView,
        decidePolicyFor action: WKNavigationAction,
        preferences: WKWebpagePreferences,
        decisionHandler: @escaping (WKNavigationActionPolicy, WKWebpagePreferences) -> Void
    ) {
        if action.shouldPerformDownload {
            decisionHandler(.download, preferences)
            return
        }
        guard let url = action.request.url, let scheme = url.scheme?.lowercased() else {
            decisionHandler(.allow, preferences)
            return
        }
        let mainFrame = action.targetFrame?.isMainFrame ?? true
        switch scheme {
        case "http", "https":
            // Links to other sites open in Safari. Frames, such as the
            // teacher's demos, load wherever the page puts them.
            if mainFrame, !isServer(url), webView === self.webView {
                openOutside(url)
                decisionHandler(.cancel, preferences)
                return
            }
        case "about", "blob", "data", "javascript":
            break
        default:
            // mailto:, tel: and other apps' links.
            openOutside(url)
            decisionHandler(.cancel, preferences)
            return
        }
        decisionHandler(.allow, preferences)
    }

    func webView(
        _ webView: WKWebView,
        decidePolicyFor response: WKNavigationResponse,
        decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void
    ) {
        if let http = response.response as? HTTPURLResponse,
           let disposition = http.value(forHTTPHeaderField: "Content-Disposition"),
           disposition.lowercased().hasPrefix("attachment") {
            decisionHandler(.download)
            return
        }
        decisionHandler(response.canShowMIMEType ? .allow : .download)
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        download.delegate = self
    }

    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        download.delegate = self
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard webView === self.webView else { return }
        loaded = true
        spinner.stopAnimating()
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        navigationFailed(webView, error)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        navigationFailed(webView, error)
    }

    private func navigationFailed(_ webView: WKWebView, _ error: Error) {
        guard webView === self.webView else { return }
        let nsError = error as NSError
        // Cancelled loads, and loads that turned into downloads, aren't failures.
        if nsError.domain == NSURLErrorDomain, nsError.code == NSURLErrorCancelled { return }
        if nsError.domain == "WebKitErrorDomain", nsError.code == 102 { return }
        if loaded {
            spinner.stopAnimating()
            return
        }
        setFailed(true, message: error.localizedDescription)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        guard webView === self.webView else { return }
        if webView.url != nil { webView.reload() } else { loadServer() }
    }
}

// MARK: - WKUIDelegate

extension WebViewController: WKUIDelegate {
    /// window.open and target="_blank". Server pages open in a sheet with a
    /// Done button. Other sites open in Safari.
    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for action: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if let url = action.request.url, ["http", "https"].contains(url.scheme?.lowercased() ?? ""), !isServer(url) {
            openOutside(url)
            return nil
        }
        let popup = PopupViewController(configuration: configuration)
        popup.webView.uiDelegate = self
        popup.webView.navigationDelegate = self
        let nav = UINavigationController(rootViewController: popup)
        guard presentOnTop(nav) else { return nil }
        return popup.webView
    }

    func webViewDidClose(_ webView: WKWebView) {
        guard webView !== self.webView else { return }
        var top: UIViewController? = presentedViewController
        while let controller = top {
            if let nav = controller as? UINavigationController,
               let popup = nav.viewControllers.first as? PopupViewController,
               popup.webView === webView {
                controller.dismiss(animated: true)
                return
            }
            top = controller.presentedViewController
        }
    }

    func webView(
        _ webView: WKWebView,
        runJavaScriptAlertPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping () -> Void
    ) {
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler() })
        if !presentOnTop(alert) { completionHandler() }
    }

    func webView(
        _ webView: WKWebView,
        runJavaScriptConfirmPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping (Bool) -> Void
    ) {
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in completionHandler(false) })
        alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler(true) })
        if !presentOnTop(alert) { completionHandler(false) }
    }

    func webView(
        _ webView: WKWebView,
        runJavaScriptTextInputPanelWithPrompt prompt: String,
        defaultText: String?,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping (String?) -> Void
    ) {
        let alert = UIAlertController(title: nil, message: prompt, preferredStyle: .alert)
        alert.addTextField { $0.text = defaultText }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in completionHandler(nil) })
        alert.addAction(UIAlertAction(title: "OK", style: .default) { [weak alert] _ in
            completionHandler(alert?.textFields?.first?.text ?? "")
        })
        if !presentOnTop(alert) { completionHandler(nil) }
    }

    /// Dictation. The microphone is only offered to the server's own pages.
    func webView(
        _ webView: WKWebView,
        requestMediaCapturePermissionFor origin: WKSecurityOrigin,
        initiatedByFrame frame: WKFrameInfo,
        type: WKMediaCaptureType,
        decisionHandler: @escaping (WKPermissionDecision) -> Void
    ) {
        let fromServer = serverURL?.host?.lowercased() == origin.host.lowercased()
        decisionHandler(fromServer ? .grant : .deny)
    }
}

// MARK: - WKDownloadDelegate

extension WebViewController: WKDownloadDelegate {
    func download(
        _ download: WKDownload,
        decideDestinationUsing response: URLResponse,
        suggestedFilename: String,
        completionHandler: @escaping (URL?) -> Void
    ) {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            completionHandler(nil)
            return
        }
        let name = suggestedFilename.isEmpty ? "download" : suggestedFilename
        let file = folder.appendingPathComponent(name)
        downloads[ObjectIdentifier(download)] = file
        completionHandler(file)
    }

    func downloadDidFinish(_ download: WKDownload) {
        guard let file = downloads.removeValue(forKey: ObjectIdentifier(download)) else { return }
        share(file)
    }

    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        downloads.removeValue(forKey: ObjectIdentifier(download))
        let alert = UIAlertController(title: "Download failed", message: error.localizedDescription, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        presentOnTop(alert)
    }
}

// MARK: - UIGestureRecognizerDelegate

extension WebViewController: UIGestureRecognizerDelegate {
    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
    ) -> Bool {
        true
    }
}
