import Foundation

// 사용자 결정(2026-12-18): 성장은 아기에게만 있는 선택 기능이고, 모드는 켜고 끄는
// 스위치로 보인다. What the screen shows of both is worked out here, where it
// can be tested without a window.

package extension Game {
    /// The character on the desktop.
    var actor: DesktopActor { preferences.desktop.character }

    /// Growing up is the baby's. Any other character keeps the size the
    /// player gave it, whatever age the baby has reached meanwhile.
    func stature(at now: Date) -> Double {
        actor == .original ? companion.clock.stature(now) : 1
    }

    /// A new stage is announced while the baby is the one on screen. The
    /// day itself is recorded either way, so nothing of its life is lost.
    var announcesGrowth: Bool { actor == .original }

    /// Where growing is switched on and off has to be reachable for as long
    /// as the clock runs, also while another character is in use.
    var offersGrowth: Bool { actor == .original || (companion.clock.isGrowing && owns(.original)) }
}

package extension Preferences {
    /// 돌아다니기: it moves about on its own, wherever it is allowed to go.
    /// A pinned character stays where it was put, so the switch reads off.
    var roams: Bool { roaming != .still && !desktop.pin }

    /// The switch changes that one thing. Turning it on lets go of the pin
    /// and goes back to where it roamed before; the camera, click-through,
    /// footholds and whether it is shown stay as the player left them.
    mutating func setRoams(_ on: Bool) {
        guard on != roams else { return }
        if on {
            if roaming == .still { roaming = resumes == .corner ? .corner : .wander }
            // Written only when it changes: an untouched save has no desktop options yet.
            if desktop.pin { desktop.pin = false }
        } else {
            roaming = .still
        }
    }

    /// Running and jumping between footholds, which is also what following
    /// the pointer needs: the whole screen, with windows to stand on.
    var explores: Bool { roams && roaming == .wander && desktop.usesPlatforms }
}
