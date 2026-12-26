import Foundation

/// When the app asks the server what was bought or received. A copy that
/// never opened a checkout and never entered a code has no secret and never
/// asks.
package enum RefreshPolicy {
    /// While a checkout is open in the browser.
    package static let interval: TimeInterval = 3
    /// How long an opened checkout is followed that closely.
    package static let watch: TimeInterval = 600
    /// After this an unsettled checkout is forgotten here. The server still
    /// has it, and the next launch finds whatever came of it.
    package static let keep: TimeInterval = 3 * 86_400
    /// A refund, or a character taken back, has to reach a menu bar app that
    /// is never quit.
    package static let routine: TimeInterval = 86_400
    /// Coming to the front or opening the store, not more often than this.
    package static let pause: TimeInterval = 5
    package static let visit: TimeInterval = 60

    package enum Occasion: Equatable, Sendable {
        /// The app started.
        case launch
        /// The three-second look while a checkout is open.
        case timer
        /// The app came to the front.
        case activation
        /// The checkout page sent the buyer back: `lilloop://purchase`.
        case link
        /// The store page came up.
        case visit
        /// The refresh button.
        case manual
        /// The hourly wake-up of a long-running app.
        case routine
    }

    package static func asks(
        on occasion: Occasion, hasSecret: Bool, opened: [Date], checked: Date?, now: Date
    ) -> Bool {
        guard hasSecret else { return false }
        let since = checked.map { now.timeIntervalSince($0) } ?? .infinity
        switch occasion {
        case .launch, .link, .manual: return true
        case .timer: return watching(opened, now: now)
        case .activation: return !opened.isEmpty && since >= pause
        case .visit: return since >= (opened.isEmpty ? visit : pause)
        case .routine: return since >= routine
        }
    }

    /// Whether some checkout was opened recently enough to keep looking
    /// every few seconds.
    package static func watching(_ opened: [Date], now: Date) -> Bool {
        opened.contains { now.timeIntervalSince($0) < watch }
    }

    /// Whether a checkout is still remembered at all.
    package static func keeps(_ opened: Date, now: Date) -> Bool { now.timeIntervalSince(opened) < keep }
}
