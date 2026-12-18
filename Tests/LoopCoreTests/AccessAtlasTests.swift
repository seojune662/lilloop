import CoreGraphics
import Foundation
import Testing
import LoopCore

@Suite struct AccessAtlasTests {
    private let editor = Pane(number: 11, source: 400, frame: CGRect(x: 120, y: 180, width: 800, height: 600))
    private let palette = Pane(number: 12, source: 400, frame: CGRect(x: 960, y: 300, width: 260, height: 420))
    private let notes = Pane(number: 31, source: 700, frame: CGRect(x: 300, y: 90, width: 520, height: 380))
    private let card = CGRect(x: 180, y: 520, width: 300, height: 80)
    private let field = CGRect(x: 200, y: 700, width: 240, height: 24)

    private func reading(_ pane: Pane, boxes: [CGRect], blocked: [CGRect] = []) -> Landmarks {
        Landmarks(window: pane.frame, boxes: boxes, blocked: blocked, source: pane.source, number: pane.number)
    }

    @Test func movedWindowCarriesItsBoxesAndResizedWindowDropsThem() throws {
        let map = reading(editor, boxes: [card], blocked: [field])
        #expect(map.aligned(to: editor.frame) == map)
        let moved = try #require(map.aligned(to: editor.frame.offsetBy(dx: -37, dy: 22)))
        #expect(moved.window == editor.frame.offsetBy(dx: -37, dy: 22))
        #expect(moved.boxes == [card.offsetBy(dx: -37, dy: 22)])
        #expect(moved.blocked == [field.offsetBy(dx: -37, dy: 22)])
        #expect(moved.number == 11 && moved.source == 400)
        // AppKit grows a window downwards from a fixed top edge.
        var taller = editor.frame
        taller.origin.y -= 40
        taller.size.height += 40
        #expect(map.aligned(to: taller) == nil)
        #expect(map.aligned(to: editor.frame.insetBy(dx: 0.5, dy: 0)) != nil)
    }

    @Test func frontWindowIsReadFirstAndOneAppIsReadTogether() {
        var atlas = AccessAtlas()
        let order = [notes, editor, palette]
        #expect(atlas.next(order, now: 10) == AccessAtlas.Job(source: 700, panes: [notes]))
        #expect(
            atlas.next([editor, notes, palette], now: 10) == AccessAtlas.Job(source: 400, panes: [editor, palette]))
        let job = AccessAtlas.Job(source: 700, panes: [notes])
        atlas.begin(job, now: 10)
        atlas.store([reading(notes, boxes: [])], for: job, now: 10.1)
        #expect(atlas.next(order, now: 10.2)?.source == 400)
        #expect(atlas.maps(for: order).map(\.number) == [31])
    }

    @Test func nothingIsReadAgainWhileNothingChanges() {
        var atlas = AccessAtlas()
        let job = AccessAtlas.Job(source: 400, panes: [editor, palette])
        atlas.begin(job, now: 5)
        atlas.store([reading(editor, boxes: [card]), reading(palette, boxes: [])], for: job, now: 5.1)
        #expect(atlas.maps(for: [editor, palette]).map(\.boxes) == [[card], []])
        for time in stride(from: 5.2, to: 5.1 + AccessAtlas.keep, by: 0.9) {
            #expect(atlas.next([editor, palette], now: time) == nil)
        }
        #expect(atlas.soonest([editor, palette], now: 6) == 5.1 + AccessAtlas.keep)
        #expect(atlas.next([editor, palette], now: 5.1 + AccessAtlas.keep) == job)
    }

    @Test func unreadableWindowIsAskedLessAndLessOften() {
        var atlas = AccessAtlas()
        let both = AccessAtlas.Job(source: 400, panes: [editor, palette])
        let alone = AccessAtlas.Job(source: 400, panes: [palette])
        // The palette could not be read: caught opening, a busy app, or not
        // a window the app lists. It is remembered, never served.
        atlas.begin(both, now: 0)
        atlas.store([reading(editor, boxes: [card])], for: both, now: 0)
        #expect(atlas.maps(for: [editor, palette]) == [reading(editor, boxes: [card])])
        var time = 0.0
        var waits = [Double]()
        for _ in 0..<7 {
            let due = atlas.soonest([palette], now: time) ?? .nan
            #expect(atlas.next([palette], now: due - 0.01) == nil)
            #expect(atlas.next([palette], now: due) == alone)
            waits.append(due - time)
            time = due
            atlas.begin(alone, now: time)
            atlas.store([], for: alone, now: time)
        }
        #expect(waits == [1.5, 3, 6, 12, 24, AccessAtlas.keep, AccessAtlas.keep])
        // Once it can be read, the count starts over.
        atlas.begin(alone, now: 200)
        atlas.store([reading(palette, boxes: [card])], for: alone, now: 200)
        atlas.note(400, now: 300, settle: 0)
        atlas.begin(both, now: 300)
        atlas.store([reading(editor, boxes: [card])], for: both, now: 300)
        #expect(atlas.maps(for: [editor, palette]).map(\.number) == [11])
        #expect(atlas.soonest([palette], now: 300) == 300 + AccessAtlas.retry)
    }

    @Test func notificationWaitsForTheWindowToSettle() {
        var atlas = AccessAtlas()
        let job = AccessAtlas.Job(source: 400, panes: [editor])
        atlas.begin(job, now: 0)
        atlas.store([reading(editor, boxes: [card])], for: job, now: 0.1)
        // A drag reports a move many times a second.
        var last = 2.0
        for step in 0..<20 {
            last = 2 + Double(step) * 0.05
            atlas.note(400, now: last, settle: 0.4)
        }
        #expect(atlas.next([editor], now: 3.2) == nil)
        #expect(atlas.soonest([editor], now: 3.0) == last + 0.4)
        #expect(atlas.next([editor], now: last + 0.41) == job)
        // Another app's windows are not held back.
        #expect(atlas.next([notes, editor], now: 2.5)?.source == 700)
    }

    @Test func changeDuringAReadIsNotLost() {
        var atlas = AccessAtlas()
        let job = AccessAtlas.Job(source: 400, panes: [editor])
        atlas.begin(job, now: 1)
        atlas.note(400, now: 1.05, settle: 0.25)
        atlas.store([reading(editor, boxes: [card])], for: job, now: 1.1)
        #expect(atlas.next([editor], now: 1.2) == nil)
        #expect(atlas.next([editor], now: 1.51) == job)
        atlas.begin(job, now: 1.51)
        atlas.store([reading(editor, boxes: [card])], for: job, now: 1.6)
        #expect(atlas.next([editor], now: 9) == nil)
    }

    @Test func inputAndSeatsShortenTheWaitWithoutFlooding() {
        var atlas = AccessAtlas()
        let job = AccessAtlas.Job(source: 400, panes: [editor, palette])
        atlas.begin(job, now: 0)
        atlas.store([reading(editor, boxes: [card]), reading(palette, boxes: [])], for: job, now: 0)
        atlas.touch(editor.number, now: 1)
        #expect(atlas.next([editor, palette], now: 2.9) == nil)
        #expect(atlas.next([editor, palette], now: 3) == AccessAtlas.Job(source: 400, panes: [editor]))
        atlas.hasten(palette.number, within: AccessAtlas.seated, now: 0.2)
        #expect(atlas.next([editor, palette], now: 0.79) == nil)
        #expect(atlas.next([editor, palette], now: 0.8)?.panes == [palette])
        // Unknown windows are simply due; hastening one changes nothing.
        atlas.hasten(notes.number, within: 0, now: 1)
        atlas.expedite([editor, palette], now: 0.5)
        #expect(atlas.next([editor, palette], now: 1)?.panes == [editor, palette])
        // One app is never asked twice within the minimum pause.
        atlas.begin(job, now: 1)
        atlas.store([reading(editor, boxes: []), reading(palette, boxes: [])], for: job, now: 1.02)
        atlas.note(400, now: 1.03, settle: 0)
        #expect(atlas.next([editor, palette], now: 1.2) == nil)
        #expect(atlas.next([editor, palette], now: 1 + AccessAtlas.gap) != nil)
        // A read under the hand does not hold the regular one back.
        atlas.begin(AccessAtlas.Job(source: 400, panes: [editor]), now: 1.6, paced: false)
        #expect(atlas.next([editor, palette], now: 1.7) != nil)
    }

    @Test func lastInputIsFollowedByExactlyOneMoreRead() {
        var atlas = AccessAtlas()
        let job = AccessAtlas.Job(source: 400, panes: [editor])
        atlas.begin(job, now: 0)
        atlas.store([reading(editor, boxes: [card])], for: job, now: 0)
        // A click after a long pause is read at once, possibly mid-change.
        atlas.touch(editor.number, now: 20)
        #expect(atlas.next([editor], now: 20) == job)
        atlas.begin(job, now: 20)
        atlas.store([reading(editor, boxes: [])], for: job, now: 20.1)
        #expect(atlas.next([editor], now: 23) == nil)
        #expect(atlas.next([editor], now: 20.1 + AccessAtlas.active) == job)
        atlas.begin(job, now: 23.1)
        atlas.store([reading(editor, boxes: [card])], for: job, now: 23.2)
        #expect(atlas.soonest([editor], now: 24) == 23.2 + AccessAtlas.keep)
    }

    @Test func closedAndResizedWindowsAreHandledFromTheWindowList() {
        var atlas = AccessAtlas()
        let first = AccessAtlas.Job(source: 400, panes: [editor, palette])
        atlas.begin(first, now: 0)
        atlas.store([reading(editor, boxes: [card]), reading(palette, boxes: [card])], for: first, now: 0)
        atlas.sync([editor], now: 4)
        #expect(atlas.maps(for: [editor, palette]).map(\.number) == [11])
        let wider = Pane(
            number: 11, source: 400, frame: CGRect(x: 120, y: 180, width: 910, height: 600))
        #expect(atlas.next([wider], now: 4) == nil)
        atlas.sync([wider], now: 4)
        #expect(atlas.next([wider], now: 4) == AccessAtlas.Job(source: 400, panes: [wider]))
        #expect(atlas.maps(for: [wider]).first?.aligned(to: wider.frame) == nil)
        // A window number can never be answered with another app's rectangles.
        let reused = Pane(number: 11, source: 990, frame: editor.frame)
        #expect(atlas.maps(for: [reused]).isEmpty)
        atlas.sync([], now: 5)
        #expect(atlas.isEmpty)
    }

    @Test func positionComesFromTheReadAndSizeFromTheWindowList() throws {
        var atlas = AccessAtlas()
        let job = AccessAtlas.Job(source: 400, panes: [editor])
        atlas.begin(job, now: 0)
        // The window moved two points between the list and the read, and
        // the app reports a frame one point narrower than the window server.
        let seen = Landmarks(
            window: CGRect(x: 122, y: 181, width: 799, height: 599), boxes: [card.offsetBy(dx: 2, dy: 0)],
            source: 400, number: 11)
        atlas.store([seen], for: job, now: 0.05)
        let stored = try #require(atlas.maps(for: [editor]).first)
        #expect(stored.window == CGRect(x: 122, y: 180, width: 800, height: 600))
        let now = try #require(stored.aligned(to: editor.frame.offsetBy(dx: 52, dy: -10)))
        #expect(now.boxes == [card.offsetBy(dx: 52, dy: -10)])
    }
}
