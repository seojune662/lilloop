import Foundation

/// Where a link goes while the checkout page is shown in the app's own
/// window (사용자 요청 2026-12-19: 결제를 앱 안에서, 브라우저는 한 번 더 누르면).
/// The payment page and Paddle's checkout stay in the window, the page's way
/// back comes to the app, and the rest of the site goes to the browser. The
/// window grants nothing: as before, only the server's word does.
package enum CheckoutRoute: Equatable, Sendable {
    /// Load it here.
    case stay
    /// Hand it to the default browser (or the mail app) and stay put.
    case browser
    /// `lilloop://purchase`: the page's way back to the app.
    case back
    /// Neither here nor anywhere else.
    case refuse

    /// A navigation in the checkout window. `top` is the window's own page,
    /// not a frame in it and not a window the checkout opened; `clicked` is a
    /// link the buyer followed rather than a redirect.
    package static func navigation(to url: URL?, top: Bool, clicked: Bool, on site: StoreSite) -> CheckoutRoute {
        guard let url, let scheme = url.scheme?.lowercased() else { return .stay }
        switch scheme {
        case "lilloop":
            return url.host?.lowercased() == "purchase" ? .back : .refuse
        case "https", "http":
            // Redirects, frames and the checkout's own windows are the
            // payment going on. Only the buyer leaving the page is sent away.
            guard top, clicked else { return .stay }
            return site.trusts(url) && isPayPage(url) ? .stay : .browser
        case "about", "blob", "data", "javascript":
            // Already the page's own doing, in the page.
            return .stay
        case "mailto":
            return .browser
        default:
            return .refuse
        }
    }

    /// A page asking for a new window. A link the buyer opened in one goes to
    /// the browser; a window the checkout opens by itself (PayPal, a card
    /// check) is kept beside it, because it reports back to the page.
    package static func newWindow(for url: URL?, clicked: Bool) -> CheckoutRoute {
        switch url?.scheme?.lowercased() {
        case "lilloop": return url?.host?.lowercased() == "purchase" ? .back : .refuse
        case "https", "http": return clicked ? .browser : .stay
        case "mailto": return .browser
        case nil, "about", "blob": return .stay
        default: return .refuse
        }
    }

    /// `/pay/` and the pages under it (`/pay/sandbox/`).
    private static func isPayPage(_ url: URL) -> Bool {
        let path = url.path.lowercased()
        return path == "/pay" || path.hasPrefix("/pay/")
    }
}
