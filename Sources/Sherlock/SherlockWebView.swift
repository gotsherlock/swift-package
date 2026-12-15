import Combine
import SwiftUI
import UIKit
import WebKit

private final class WeakScriptMessageHandler: NSObject, WKScriptMessageHandler {
    private weak var target: WKScriptMessageHandler?

    init(target: WKScriptMessageHandler) {
        self.target = target
    }

    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        target?.userContentController(userContentController, didReceive: message)
    }
}

private enum WebBridgeMessage: Decodable {
    case submitted(url: URL?)
    case status(SherlockSubmissionStatus)
    case loggingIn(url: URL)

    private enum CodingKeys: String, CodingKey {
        case event
        case url
        case status
    }

    private enum EventKind: String, Decodable {
        case submitted
        case status
        case loggingIn
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        switch try container.decode(EventKind.self, forKey: .event) {
        case .submitted:
            let url = try container.decodeIfPresent(String.self, forKey: .url).flatMap(URL.init(string:))
            self = .submitted(url: url)
        case .status:
            self = .status(try container.decode(SherlockSubmissionStatus.self, forKey: .status))
        case .loggingIn:
            self = .loggingIn(url: try container.decode(URL.self, forKey: .url))
        }
    }
}

enum SherlockState: Equatable {
    case loading
    case loaded
    case failed(SherlockError)
}

@MainActor
final class SherlockWebViewSession: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler, UIScrollViewDelegate {
    static let messageHandlerName = "sherlock"
    private static let transparentBackgroundScript = """
    (() => {
        const style = document.createElement("style");
        style.textContent = ":root, body, .submit-page { background: transparent !important; }";
        (document.head ?? document.documentElement).appendChild(style);
    })();
    """

    let configuration: SherlockConfiguration
    let webView: WKWebView

    @Published private(set) var state: SherlockState = .loading

    var onEvent: (@MainActor (SherlockEvent) -> Void)?
    var onError: (@MainActor (SherlockError) -> Void)?

    init(configuration: SherlockConfiguration) {
        self.configuration = configuration

        let webConfiguration = WKWebViewConfiguration()
        webConfiguration.allowsInlineMediaPlayback = true
        webConfiguration.userContentController.addUserScript(
            WKUserScript(
                source: Self.transparentBackgroundScript,
                injectionTime: .atDocumentStart,
                forMainFrameOnly: true
            )
        )

        self.webView = WKWebView(frame: .zero, configuration: webConfiguration)
        super.init()

        webConfiguration.userContentController.add(
            WeakScriptMessageHandler(target: self),
            name: Self.messageHandlerName
        )

        webView.backgroundColor = .clear
        webView.isOpaque = false
        webView.scrollView.backgroundColor = .clear
        webView.scrollView.bounces = false
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.scrollView.delegate = self
        webView.allowsBackForwardNavigationGestures = false
        webView.allowsLinkPreview = false
        webView.navigationDelegate = self
        webView.uiDelegate = self
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(keyboardFrameChanged),
            name: UIResponder.keyboardWillChangeFrameNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(applicationDidBecomeActive),
            name: UIApplication.didBecomeActiveNotification,
            object: nil
        )
    }

    private var lockedContentOffset: CGPoint?
    private var needsReloadOnActive = false

    @objc private func applicationDidBecomeActive() {
        guard needsReloadOnActive else { return }
        needsReloadOnActive = false
        webView.reload()
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        if let lockedContentOffset, scrollView.contentOffset != lockedContentOffset {
            scrollView.setContentOffset(lockedContentOffset, animated: false)
        }
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? {
        nil
    }

    @objc private func keyboardFrameChanged(_ notification: Notification) {
        guard let window = webView.window,
              let frame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
        let keyboard = webView.convert(frame, from: window.screen.coordinateSpace)
        let height = min(webView.bounds.height, max(0, keyboard.minY))
        if height < webView.bounds.height {
            if lockedContentOffset == nil {
                lockedContentOffset = webView.scrollView.contentOffset
                webView.scrollView.isScrollEnabled = false
            }
        } else {
            lockedContentOffset = nil
            webView.scrollView.isScrollEnabled = true
        }
        webView.evaluateJavaScript("window.sherlockKeyboardTop?.(\(height))")
    }

    func load() {
        state = .loading
        webView.load(URLRequest(url: configuration.submitURL))
    }

    func teardown() {
        webView.configuration.userContentController.removeAllUserScripts()
        webView.configuration.userContentController.removeScriptMessageHandler(
            forName: Self.messageHandlerName
        )
        NotificationCenter.default.removeObserver(self)
        webView.scrollView.delegate = nil
        webView.navigationDelegate = nil
        webView.uiDelegate = nil
    }

    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        guard message.name == Self.messageHandlerName,
              JSONSerialization.isValidJSONObject(message.body),
              let data = try? JSONSerialization.data(withJSONObject: message.body),
              let bridgeMessage = try? JSONDecoder().decode(WebBridgeMessage.self, from: data) else {
            return
        }

        switch bridgeMessage {
        case .submitted(let url):
            onEvent?(.submitted(url: url))
        case .status(let status):
            onEvent?(.loaded(status))
        case .loggingIn(let url):
            needsReloadOnActive = true
            UIApplication.shared.open(url)
        }
    }

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void
    ) {
        if let url = navigationAction.request.url,
           navigationAction.navigationType == .linkActivated,
           navigationAction.targetFrame?.isMainFrame ?? true,
           !isPortalURL(url) {
            UIApplication.shared.open(url)
            decisionHandler(.cancel)
            return
        }

        decisionHandler(.allow)
    }

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationResponse: WKNavigationResponse,
        decisionHandler: @escaping @MainActor (WKNavigationResponsePolicy) -> Void
    ) {
        if navigationResponse.isForMainFrame,
           let httpResponse = navigationResponse.response as? HTTPURLResponse,
           httpResponse.statusCode == 404 || httpResponse.statusCode >= 500 {
            let error = SherlockError.httpError(statusCode: httpResponse.statusCode)
            state = .failed(error)
            onError?(error)
            decisionHandler(.cancel)
            return
        }

        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        state = .loaded
    }

    func webView(
        _ webView: WKWebView,
        didFailProvisionalNavigation navigation: WKNavigation!,
        withError error: Error
    ) {
        handleLoadFailure(error)
    }

    func webView(
        _ webView: WKWebView,
        didFail navigation: WKNavigation!,
        withError error: Error
    ) {
        handleLoadFailure(error)
    }

    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if let url = navigationAction.request.url {
            UIApplication.shared.open(url)
        }
        return nil
    }

    private func handleLoadFailure(_ error: Error) {
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled {
            return
        }
        if nsError.domain == "WebKitErrorDomain" && nsError.code == 102 {
            return
        }

        let portalError = SherlockError.loadFailed(description: error.localizedDescription)
        state = .failed(portalError)
        onError?(portalError)
    }

    private func isPortalURL(_ url: URL) -> Bool {
        url.scheme?.lowercased() == "https"
            && url.host?.lowercased() == "portal.gotsherlock.com"
            && (url.port == nil || url.port == 443)
    }
}

struct SherlockWebView: UIViewRepresentable {
    let session: SherlockWebViewSession
    let onEvent: (@MainActor (SherlockEvent) -> Void)?
    let onError: (@MainActor (SherlockError) -> Void)?

    func makeUIView(context: Context) -> WKWebView {
        session.onEvent = onEvent
        session.onError = onError
        return session.webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        session.onEvent = onEvent
        session.onError = onError
    }
}
