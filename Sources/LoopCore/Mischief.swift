import CoreGraphics
import Foundation

/// A part of another app's window that really moves when it is pulled: the
/// knob of a scroll bar. Only where it is and where it can go, in desktop
/// points. Nothing here can press, select or type.
package struct Handle: Sendable, Equatable, Identifiable {
    package enum Axis: Sendable { case vertical, horizontal }
    package let id: Int
    package let axis: Axis
    /// The knob where it is drawn now.
    package var knob: CGRect
    /// Everywhere the knob can be.
    package var track: CGRect

    package init(id: Int, axis: Axis, knob: CGRect, track: CGRect) {
        self.id = id
        self.axis = axis
        self.knob = knob
        self.track = track
    }

    /// Along the axis: up for an upright bar, right for one lying down.
    package var place: CGFloat { axis == .vertical ? knob.minY : knob.minX }
    package var length: CGFloat { axis == .vertical ? knob.height : knob.width }
    /// How far the knob can still go, forwards (up or right) and back.
    package var room: (forward: CGFloat, back: CGFloat) {
        axis == .vertical
            ? (max(0, track.maxY - knob.maxY), max(0, knob.minY - track.minY))
            : (max(0, track.maxX - knob.maxX), max(0, knob.minX - track.minX))
    }
    package var usable: Bool {
        let thickness = axis == .vertical ? knob.width : knob.height
        guard knob.minX.isFinite, knob.minY.isFinite, track.minX.isFinite, track.minY.isFinite,
            (2.5...30).contains(thickness), length >= 12, length.isFinite
        else { return false }
        return room.forward + room.back >= 8
    }

    /// The same handle with its knob `travel` points further along, as far
    /// as the track lets it go.
    package func moved(by travel: CGFloat) -> Handle {
        let step = min(room.forward, max(-room.back, travel))
        var next = self
        next.knob = axis == .vertical ? knob.offsetBy(dx: 0, dy: step) : knob.offsetBy(dx: step, dy: 0)
        return next
    }
}

/// What the hand asks of the knob it holds. Whoever owns the real knob
/// moves it by this much from where it was when this grip began.
package struct Tug: Sendable, Equatable {
    package let handle: Int
    /// Counts grips since the session began. A new number is a new grip.
    package let grip: Int
    /// Points along the handle's axis since the grip. Up and right are positive.
    package let travel: CGFloat
}

/// One pull, from the hand going out to the hand coming back.
struct Haul: Sendable {
    enum Step: Sendable { case reach, pull, release }
    let handle: Int
    var grip: Int
    /// +1 pulls the knob up or right, -1 down or left.
    let way: CGFloat
    var step = Step.reach
    var since: Double
    /// Where on the knob the hand closes, from the knob's own corner.
    var hold: CGPoint
    /// How far this pull goes and how long it takes.
    var length: CGFloat
    var seconds: Double
    /// Where the knob was when the hand closed on it.
    var from: CGFloat = 0
    var travel: CGFloat = 0
    /// Since when the knob has not followed the hand.
    var stuck: Double?
    var left: Int
}

package extension PlaySimulation {
    /// Whether the character may really move things in other apps' windows.
    /// Off until the desktop asks for it, like its interest in the screen.
    var isMischievous: Bool {
        get { interest.mischief }
        set { interest.mischief = newValue }
    }
    /// The knobs within sight, as the desktop last measured them. Nothing
    /// is remembered about them beyond the play session.
    var handles: [Handle] {
        get { interest.handles }
        set { interest.handles = newValue }
    }
    /// The pull in progress, for whoever owns the real knob.
    var tug: Tug? { interest.tug }
    /// How many pulls it has begun since the session began.
    var hauls: Int { interest.hauls }
}
