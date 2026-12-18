import CoreGraphics
import Foundation
import LoopCore

/// Only a fixed number of scalars survive a sample. No event queue or path.
package struct Invitation: Sendable {
    package enum Signal: Equatable, Sendable { case hover, wave }
    private var base: CGPoint?
    private var since = 0.0
    private var last = -1.0
    private var extreme: CGFloat = 0
    private var sign = 0
    private var turns = 0
    private var waveStart = 0.0
    private var waveY: CGFloat = 0
    private var quietUntil = 0.0
    private var fired = false

    package init() {}

    package mutating func sample(_ p: CGPoint, time: Double, busy: Bool = false) -> Signal? {
        guard p.x.isFinite, p.y.isFinite, time.isFinite, !busy else {
            self = Invitation()
            return nil
        }
        if last < 0 || time - last > 0.24 || time < last || time < quietUntil {
            base = p
            since = time
            fired = false
            startWave(p, time)
        }
        last = time
        if time < quietUntil { return nil }
        // Time the gesture from the first substantial move, so resting
        // before a wave cannot consume its recognition window.
        if (sign != 0 && time - waveStart > 1.1) || abs(p.y - waveY) > 36 || abs(p.x - extreme) > 165 {
            startWave(p, time)
        }
        let dx = p.x - extreme
        if sign != 0 && dx * CGFloat(sign) > 0 {
            extreme = p.x
        } else if abs(dx) >= 30 {
            if sign != 0 { turns += 1 } else { waveStart = time }
            sign = dx < 0 ? -1 : 1
            extreme = p.x
            if turns >= 3 {
                quietUntil = time + 1.2
                return .wave
            }
        }
        if let base, base.distance(to: p) > 7 {
            self.base = p
            since = time
            fired = false
        }
        guard time - since >= 0.42, !fired else { return nil }
        fired = true
        return .hover
    }

    private mutating func startWave(_ p: CGPoint, _ time: Double) {
        extreme = p.x
        waveY = p.y
        waveStart = time
        turns = 0
        sign = 0
    }
}

package enum Action: Equatable, Sendable {
    case hover, click, slide, scroll, wave, move
    package var duration: Double {
        switch self {
        case .hover: 2.0
        case .click: 1.6
        case .slide, .scroll, .move: 1.55
        case .wave: 1.65
        }
    }
}

/// An action is attached to one particular object. Keeping a relative
/// coordinate avoids playing at an old desktop point after resize/scroll.
package struct Visit: Equatable, Sendable {
    package let action: Action
    package let token: Int
    package let kind: Surface
    package let local: CGPoint
    package let start: Double
    package private(set) var last: Double

    package init?(_ action: Action, mark: Mark, at pointer: CGPoint, time: Double) {
        guard mark.rect.validBox, mark.visible.validBox, pointer.x.isFinite, pointer.y.isFinite, time.isFinite
        else { return nil }
        if action == .click || action == .hover {
            guard mark.visible.insetBy(dx: -0.01, dy: -0.01).contains(pointer) else { return nil }
        }
        self.action = action
        token = mark.token
        kind = mark.kind
        local = mark.rect.unitPoint(pointer)
        start = time
        last = time
    }
    package func active(_ mark: Mark, at now: Double) -> Bool {
        token == mark.token && kind == mark.kind && mark.visible.validBox && now >= start
            && now < last + action.duration
    }
    package func point(on mark: Mark) -> CGPoint {
        mark.rect.at(local.x, local.y)
    }
    package mutating func extend(to now: Double) { last = now }
}

/// Do not let a delayed reply replace a more recent intent or appear after
/// a screen, foreground process, permission or session change.
package struct Tickets: Sendable {
    private var id: UInt64 = 0
    package init() {}
    package mutating func advance() -> UInt64 {
        id &+= 1
        return id
    }
    package func valid(_ ticket: UInt64, started: Double, now: Double) -> Bool {
        ticket == id && now >= started && now - started <= 0.18
    }
}
