import AppKit
import SwiftUI
import WebKit
import LoopStore

// 사용자 요청(2026-12-19): “결제 근데 앱에서 안돼? 아님 브라우저 이동 링크가 뜨게”.
// The browser window had opened out of sight, so the purchase looked dead.
// The checkout now opens over the store: the same lilloop.app/pay page and
// Paddle's checkout on it, with the browser one button away. The app is sold
// outside the App Store, so a web checkout in its own window is allowed.
// Nothing here grants a character; the server's word still does.

/// The store page's way of showing the checkout.
struct CheckoutPresenter: ViewModifier {
    @Environment(Model.self) private var model
    func body(content: Content) -> some View {
        content.sheet(
            isPresented: Binding(
                get: { model.showingCheckout && model.checkoutPage != nil },
                set: { if !$0 { model.showingCheckout = false } })
        ) {
            if let page = model.checkoutPage, let site = model.purchases?.site {
                CheckoutSheet(page: page, site: site).environment(model)
            }
        }
    }
}

private struct CheckoutSheet: View {
    @Environment(Model.self) private var model
    let page: URL
    let site: StoreSite
    @State private var phase = CheckoutWebView.Phase.loading
    @State private var attempt = 0

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text("결제").font(.headline)
                Label(page.host ?? "", systemImage: "lock.fill")
                    .font(.callout).foregroundStyle(.secondary).lineLimit(1)
                    .help("LIL LOOP 결제 페이지입니다. 결제는 Paddle이 처리합니다.")
                if phase == .loading { ProgressView().controlSize(.small) }
                Spacer(minLength: 8)
                Button {
                    model.checkoutInBrowser()
                } label: {
                    Label("브라우저에서 열기", systemImage: "safari")
                }
                .help("같은 결제 페이지를 기본 브라우저에서 엽니다.")
                Button("닫기") { model.showingCheckout = false }
                    .help("결제 창을 닫습니다. 스토어에서 다시 열 수 있습니다.")
            }
            .controlSize(.small)
            .padding(.horizontal, 12).padding(.vertical, 9)
            Divider()
            ZStack {
                CheckoutWebView(page: page, site: site, phase: $phase) { model.returnedFromCheckout() }
                    .id(attempt)
                if phase == .failed {
                    VStack(spacing: 10) {
                        Text("결제 페이지를 열 수 없습니다.").font(.headline)
                        Text("네트워크 연결을 확인하십시오.").foregroundStyle(.secondary)
                        HStack {
                            Button("다시 시도") {
                                phase = .loading
                                attempt += 1
                            }
                            .buttonStyle(.borderedProminent)
                            Button("브라우저에서 열기") { model.checkoutInBrowser() }
                        }
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.background)
                }
            }
        }
        .frame(width: 560, height: 680)
    }
}

/// The checkout page in a web view. Links leave for the browser, the page's
/// way back closes the sheet, and the windows the checkout opens itself
/// (PayPal, a card check) open beside it, still in the app.
private struct CheckoutWebView: NSViewRepresentable {
    enum Phase { case loading, ready, failed }
    let page: URL
    let site: StoreSite
    @Binding var phase: Phase
    let back: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> WKWebView {
        let setup = WKWebViewConfiguration()
        // The engine is Safari's: say so, so that no payment page turns away
        // an unknown browser.
        setup.applicationNameForUserAgent = Self.agent
        let view = WKWebView(frame: .zero, configuration: setup)
        view.navigationDelegate = context.coordinator
        view.uiDelegate = context.coordinator
        view.allowsBackForwardNavigationGestures = false
        view.allowsMagnification = false
        context.coordinator.page = view
        view.load(URLRequest(url: page))
        return view
    }

    func updateNSView(_ view: WKWebView, context: Context) { context.coordinator.owner = self }

    static func dismantleNSView(_ view: WKWebView, coordinator: Coordinator) {
        view.stopLoading()
        coordinator.closeWindows()
    }

    private static let agent: String = {
        let safari = Bundle(path: "/Applications/Safari.app")?.infoDictionary?["CFBundleShortVersionString"] as? String
        return "Version/\(safari ?? "17.0") Safari/605.1.15"
    }()

    @MainActor final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, NSWindowDelegate {
        var owner: CheckoutWebView
        weak var page: WKWebView?
        /// Windows the checkout opened, with the views that live in them.
        private var windows: [(view: WKWebView, window: NSWindow)] = []

        init(_ owner: CheckoutWebView) { self.owner = owner }

        // MARK: Where links go

        func webView(
            _ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
            decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void
        ) {
            let top = webView === page && action.targetFrame?.isMainFrame != false
            let route = CheckoutRoute.navigation(
                to: action.request.url, top: top, clicked: action.navigationType == .linkActivated, on: owner.site)
            decisionHandler(follow(route, action.request.url) ? .allow : .cancel)
        }

        func webView(
            _ webView: WKWebView, createWebViewWith setup: WKWebViewConfiguration, for action: WKNavigationAction,
            windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            let url = action.request.url
            let route = CheckoutRoute.newWindow(for: url, clicked: action.navigationType == .linkActivated)
            guard follow(route, url) else { return nil }
            let child = WKWebView(frame: .zero, configuration: setup)
            child.navigationDelegate = self
            child.uiDelegate = self
            let size = NSSize(
                width: min(max(windowFeatures.width?.doubleValue ?? 480, 360), 900),
                height: min(max(windowFeatures.height?.doubleValue ?? 640, 420), 900))
            let window = NSWindow(
                contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled, .closable, .resizable],
                backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.title = "결제"
            window.contentView = child
            window.delegate = self
            if let parent = webView.window {
                window.setFrameOrigin(
                    NSPoint(x: parent.frame.midX - size.width / 2, y: parent.frame.midY - size.height / 2))
            } else {
                window.center()
            }
            windows.append((child, window))
            window.makeKeyAndOrderFront(nil)
            return child
        }

        /// Whether to go ahead here.
        private func follow(_ route: CheckoutRoute, _ url: URL?) -> Bool {
            switch route {
            case .stay: return true
            case .browser:
                if let url { NSWorkspace.shared.open(url) }
            case .back:
                owner.back()
            case .refuse: break
            }
            return false
        }

        // MARK: The checkout's own windows

        func webViewDidClose(_ webView: WKWebView) {
            windows.first { $0.view === webView }?.window.close()
        }

        func windowWillClose(_ notification: Notification) {
            guard let window = notification.object as? NSWindow else { return }
            windows.first { $0.window === window }?.view.stopLoading()
            windows.removeAll { $0.window === window }
        }

        func closeWindows() {
            for entry in windows {
                entry.window.delegate = nil
                entry.view.stopLoading()
                entry.window.close()
            }
            windows.removeAll()
        }

        func webView(
            _ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
            initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping @MainActor () -> Void
        ) {
            let alert = NSAlert()
            alert.messageText = message
            alert.runModal()
            completionHandler()
        }

        func webView(
            _ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
            initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping @MainActor (Bool) -> Void
        ) {
            let alert = NSAlert()
            alert.messageText = message
            alert.addButton(withTitle: "확인")
            alert.addButton(withTitle: "취소")
            completionHandler(alert.runModal() == .alertFirstButtonReturn)
        }

        // MARK: Loading

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            if webView === page { owner.phase = .loading }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            if webView === page { owner.phase = .ready }
        }

        func webView(
            _ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error
        ) {
            failed(webView, error)
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
            failed(webView, error)
        }

        private func failed(_ webView: WKWebView, _ error: any Error) {
            guard webView === page else { return }
            let error = error as NSError
            // A load the page replaced, or one turned away above.
            let interrupted =
                (error.domain == NSURLErrorDomain && error.code == NSURLErrorCancelled)
                || (error.domain == "WebKitErrorDomain" && error.code == 102)
            owner.phase = interrupted ? (webView.isLoading ? .loading : .ready) : .failed
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            if webView === page { webView.reload() }
        }
    }
}
