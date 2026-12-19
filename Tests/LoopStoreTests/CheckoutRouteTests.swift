import Foundation
import Testing
@testable import LoopStore

@Suite struct CheckoutRouteTests {
    private let site = StoreSite.production
    private func top(_ text: String, clicked: Bool = true) -> CheckoutRoute {
        CheckoutRoute.navigation(to: URL(string: text), top: true, clicked: clicked, on: site)
    }

    @Test func thePaymentPageStaysInTheWindow() {
        #expect(top("https://www.lilloop.app/pay/?_ptxn=txn_01", clicked: false) == .stay)
        #expect(top("https://www.lilloop.app/pay/#en") == .stay)
        #expect(top("https://www.lilloop.app/pay/sandbox/?_ptxn=txn_01") == .stay)
        #expect(top("about:blank") == .stay)
        #expect(top("javascript:void(0)") == .stay)
    }

    @Test func theWayBackComesToTheApp() {
        #expect(top("lilloop://purchase?t=txn_01") == .back)
        #expect(top("LILLOOP://PURCHASE") == .back)
        #expect(top("lilloop://settings") == .refuse)
        #expect(CheckoutRoute.newWindow(for: URL(string: "lilloop://purchase"), clicked: true) == .back)
    }

    @Test func theRestOfTheSiteOpensInTheBrowser() {
        #expect(top("https://www.lilloop.app/") == .browser)
        #expect(top("https://www.lilloop.app/refund/") == .browser)
        #expect(top("https://www.lilloop.app/payments") == .browser)
        #expect(top("https://www.lilloop.app.evil.example/pay/") == .browser)
        #expect(top("https://www.paddle.com/legal/checkout-buyer-terms") == .browser)
        #expect(top("mailto:hi@playbeastbowl.com") == .browser)
    }

    @Test func thePaymentItselfIsNotInterrupted() {
        // A redirect of the page, a frame of the checkout, a window it opened.
        #expect(top("https://buy.paddle.com/checkout", clicked: false) == .stay)
        #expect(
            CheckoutRoute.navigation(to: URL(string: "https://buy.paddle.com/x"), top: false, clicked: true, on: site)
                == .stay)
        #expect(
            CheckoutRoute.navigation(to: URL(string: "https://www.paypal.com/signin"), top: false, clicked: true, on: site)
                == .stay)
        #expect(CheckoutRoute.newWindow(for: URL(string: "https://www.paypal.com/checkoutnow"), clicked: false) == .stay)
        #expect(CheckoutRoute.newWindow(for: nil, clicked: false) == .stay)
        #expect(CheckoutRoute.newWindow(for: URL(string: "about:blank"), clicked: false) == .stay)
    }

    @Test func aLinkOpenedInANewWindowGoesToTheBrowser() {
        #expect(CheckoutRoute.newWindow(for: URL(string: "https://www.paddle.com/legal/privacy"), clicked: true) == .browser)
        #expect(CheckoutRoute.newWindow(for: URL(string: "mailto:help@paddle.com"), clicked: true) == .browser)
    }

    @Test func otherSchemesAreRefused() {
        #expect(top("file:///Applications") == .refuse)
        #expect(top("x-apple.systempreferences:com.apple.preference.security") == .refuse)
        #expect(CheckoutRoute.newWindow(for: URL(string: "file:///etc/hosts"), clicked: true) == .refuse)
    }
}
