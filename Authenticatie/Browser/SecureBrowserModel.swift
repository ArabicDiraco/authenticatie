import Foundation
import Observation
import UIKit
import WebKit

/// One private browsing session for the Secure Browser.
///
/// - **Private:** a non-persistent website data store, made new for every session. Cookies, cache,
///   local storage and history are gone when the browser closes. No history is written anywhere.
/// - **Sandboxed:** WebKit's own process sandbox, plus `GovBrowserPolicy` on every navigation and
///   every sub-resource. No pop-up windows, downloads, camera/microphone, AirPlay, picture-in-picture,
///   fullscreen, link previews, data detectors or injected scripts. iOS WebKit has no plug-ins.
/// - **Fails closed:** if the content rules can't be compiled, nothing loads.
@Observable
@MainActor
final class SecureBrowserModel: NSObject {
    private(set) var webView: WKWebView?
    private(set) var currentURL: URL?
    private(set) var title = ""
    private(set) var isLoading = false
    private(set) var progress = 0.0
    private(set) var canGoBack = false
    private(set) var canGoForward = false
    /// Shown as a banner when something was blocked.
    var notice: String?
    private(set) var setupFailed = false
    /// An app link from a government page (e.g. "open the DigiD app"); the view asks before opening it.
    var pendingAppLink: URL?

    private var observations: [NSKeyValueObservation] = []
    private var pending: URL?

    /// Compiles the content rules and builds the web view. Must finish before anything loads.
    func prepare() async {
        guard webView == nil, !setupFailed else { return }
        let identifier = "authentic.secure-browser.v1"
        let rules: WKContentRuleList?
        do {
            rules = try await WKContentRuleListStore.default()
                .compileContentRuleList(forIdentifier: identifier, encodedContentRuleList: GovBrowserPolicy.contentRuleListJSON)
        } catch {
            rules = nil
        }
        guard let rules else { setupFailed = true; return }

        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.userContentController.add(rules)
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        configuration.preferences.isFraudulentWebsiteWarningEnabled = true
        configuration.preferences.isElementFullscreenEnabled = false
        configuration.defaultWebpagePreferences.preferredContentMode = .mobile
        configuration.allowsInlineMediaPlayback = false
        configuration.allowsAirPlayForMediaPlayback = false
        configuration.allowsPictureInPictureMediaPlayback = false
        configuration.mediaTypesRequiringUserActionForPlayback = .all
        configuration.dataDetectorTypes = []
        configuration.upgradeKnownHostsToHTTPS = true

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsLinkPreview = false
        webView.allowsBackForwardNavigationGestures = true
        webView.isInspectable = false

        observations = [
            webView.observe(\.url, options: [.new]) { [weak self] view, _ in
                MainActor.assumeIsolated { self?.currentURL = view.url }
            },
            webView.observe(\.title, options: [.new]) { [weak self] view, _ in
                MainActor.assumeIsolated { self?.title = view.title ?? "" }
            },
            webView.observe(\.estimatedProgress, options: [.new]) { [weak self] view, _ in
                MainActor.assumeIsolated { self?.progress = view.estimatedProgress }
            },
            webView.observe(\.isLoading, options: [.new]) { [weak self] view, _ in
                MainActor.assumeIsolated { self?.isLoading = view.isLoading }
            },
            webView.observe(\.canGoBack, options: [.new]) { [weak self] view, _ in
                MainActor.assumeIsolated { self?.canGoBack = view.canGoBack }
            },
            webView.observe(\.canGoForward, options: [.new]) { [weak self] view, _ in
                MainActor.assumeIsolated { self?.canGoForward = view.canGoForward }
            },
        ]
        self.webView = webView
        if let pending { self.pending = nil; open(pending) }
    }

    func open(_ url: URL) {
        guard GovBrowserPolicy.isAllowed(url) else {
            notice = "Only government sign-in sites can be opened here."
            return
        }
        notice = nil
        guard let webView else { pending = url; return }
        webView.load(URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData))
    }

    /// Opens the confirmed app link with iOS. Nothing is passed besides the link the page created.
    func openPendingAppLink() {
        guard let url = pendingAppLink else { return }
        pendingAppLink = nil
        UIApplication.shared.open(url, options: [:]) { [weak self] opened in
            guard !opened else { return }
            Task { @MainActor in self?.notice = "The app for this sign-in isn't installed on this iPhone." }
        }
    }

    func goBack() { webView?.goBack() }
    func goForward() { webView?.goForward() }
    func reload() { webView?.reload() }

    /// Back to the start page: stop and forget the page.
    func showStartPage() {
        webView?.stopLoading()
        webView?.loadHTMLString("", baseURL: nil)
        currentURL = nil
        title = ""
    }

    /// Wipes the session. Also happens when the model is released (non-persistent store).
    func close() {
        webView?.stopLoading()
        observations.removeAll()
        if let store = webView?.configuration.websiteDataStore {
            store.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast) {}
        }
        webView = nil
    }

    var isOnStartPage: Bool { currentURL.map { !GovBrowserPolicy.isAllowed($0) } ?? true }
}

extension SecureBrowserModel: WKNavigationDelegate, WKUIDelegate {
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 preferences: WKWebpagePreferences) async -> (WKNavigationActionPolicy, WKWebpagePreferences) {
        guard let url = action.request.url else { return (.cancel, preferences) }
        // The empty start page.
        if url.absoluteString == "about:blank" { return (.allow, preferences) }
        if GovBrowserPolicy.isAllowed(url) {
            if action.shouldPerformDownload { notice = "Downloads are blocked in the Secure Browser."; return (.cancel, preferences) }
            return (.allow, preferences)
        }
        // A government page handing sign-in to an ID app: only from an allowed page, and the user confirms.
        if GovBrowserPolicy.isAppLink(url), let source = action.sourceFrame.request.url ?? webView.url,
           GovBrowserPolicy.isAllowed(source) {
            pendingAppLink = url
            return (.cancel, preferences)
        }
        if action.targetFrame?.isMainFrame ?? true {
            notice = "Blocked: \(url.host ?? url.scheme ?? "this link") is not a government sign-in site."
        }
        return (.cancel, preferences)
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        guard response.canShowMIMEType else {
            notice = "Downloads are blocked in the Secure Browser."
            return .cancel
        }
        if let url = response.response.url, url.absoluteString != "about:blank", !GovBrowserPolicy.isAllowed(url) {
            return .cancel
        }
        return .allow
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        report(error)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        report(error)
    }

    private func report(_ error: Error) {
        let error = error as NSError
        // Our own cancellations (blocked links) are not errors.
        if error.domain == NSURLErrorDomain && error.code == NSURLErrorCancelled { return }
        if error.domain == "WebKitErrorDomain" && error.code == 102 { return } // frame load interrupted
        if notice == nil { notice = error.localizedDescription }
    }

    /// `target="_blank"` and `window.open`: no new windows; an allowed link opens in this view.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = action.request.url { open(url) }
        return nil
    }

    /// No camera or microphone for web pages.
    func webView(_ webView: WKWebView, decideMediaCapturePermissionsFor origin: WKSecurityOrigin,
                 initiatedBy frame: WKFrameInfo, type: WKMediaCaptureType) async -> WKPermissionDecision {
        .deny
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo) async {
        notice = message
    }
}
