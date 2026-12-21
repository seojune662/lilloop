import AppKit
import Foundation
import ImageIO
import QuartzCore
import LoopArt
import LoopCore

/// 감스트 belongs to a local build for now (DesktopActor.localOnly). A debug
/// build run with LILLOOP_LOCAL_CAST=1 shows him in the store, puts him on
/// the desktop and keeps its save in LilLoop-Local beside the real one. The
/// real save is only read, once, to start the local one from a copy of it:
/// an installed release could not open a save that names him.
enum LocalCast {
    static var enabled: Bool {
        #if DEBUG
        ProcessInfo.processInfo.environment["LILLOOP_LOCAL_CAST"] == "1"
        #else
        false
        #endif
    }

    /// Who the store shows.
    static var shown: [DesktopActor] { enabled ? DesktopActor.allCases : DesktopActor.released }

    /// The local save, started from a copy of the real one the first time.
    static func store(beside live: LocalStore) -> LocalStore {
        let directory = live.directory.deletingLastPathComponent()
            .appendingPathComponent("LilLoop-Local", isDirectory: true)
        let local = LocalStore(directory: directory)
        let files = FileManager.default
        if !files.fileExists(atPath: local.file.path), files.fileExists(atPath: live.file.path) {
            try? files.createDirectory(
                at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try? files.copyItem(at: live.file, to: local.file)
        }
        return local
    }

    /// He is had for nothing and goes on the desktop, shown, since that is
    /// what this run is for. The first time, with sounds on, so that his
    /// recorded lines are heard.
    static func seat(_ game: inout Game, first: Bool) {
        guard game.isSetUp else { return }
        game.acquire(.gamst)
        game.use(.gamst)
        game.preferences.showCompanion = true
        if first { game.preferences.desktop.sounds = true }
    }

    /// LILLOOP_GAMST_SWEAR=1: his crash ends in "아유 씨발" whatever 설정 says
    /// of rude turns (거친 장난 허용), to hear it in a check.
    static var swears: Bool {
        #if DEBUG
        enabled && ProcessInfo.processInfo.environment["LILLOOP_GAMST_SWEAR"] == "1"
        #else
        false
        #endif
    }

    #if DEBUG
    /// LILLOOP_GAMST_DEMO="dismount,shotgun,peach,crash": his turns one after
    /// another, asked for as the 개인기 menu asks, each when the last is over
    /// and a few seconds have gone by ("ride30" in the list: half a minute of
    /// riding about first). LILLOOP_QUIT_AFTER=seconds: the app
    /// quits itself (as its menu's 종료 does) that long after it started.
    @MainActor final class Demo {
        static let shared = Demo()
        private var queue: [String]
        private var asked: String?
        private var next = 0.0
        private let started = CACurrentMediaTime()

        init() {
            let list = ProcessInfo.processInfo.environment["LILLOOP_GAMST_DEMO"] ?? ""
            queue = LocalCast.enabled ? list.split(separator: ",").map { String($0).trimmingCharacters(in: .whitespaces) } : []
            Ledge.show()
        }

        func step(_ body: inout PlaySimulation, at time: Double) {
            guard !queue.isEmpty, time - started > 6, queue[0] != "perch" else { return }
            if let antic = body.antic {
                if antic.name == asked {
                    queue.removeFirst()
                    asked = nil
                    next = time + antic.seconds.upperBound + 4
                }
                return
            }
            guard time >= next else { return }
            // "ride30": thirty seconds of riding about before the next.
            if queue[0].hasPrefix("ride"), let seconds = Double(queue[0].dropFirst(4)) {
                queue.removeFirst()
                next = time + seconds
                return
            }
            asked = queue[0]
            // Asked again if it has not begun in a while (no room, or in the air).
            next = time + 3
            _ = body.play(.turn(queue[0]))
        }

        /// "perch" in the list: whether its time has come, he being on
        /// something and between turns. He is then put on top of the highest
        /// window there is to ride off (`Director.perchForDemo`) and left to
        /// himself: whether he rides off it, and how he lands, is his own.
        func perchDue(_ body: PlaySimulation, at time: Double) -> Bool {
            guard queue.first == "perch", time - started > 6, time >= next, body.antic == nil, body.support != nil
            else { return false }
            queue.removeFirst()
            next = time + 1
            return true
        }

        static func quitLater() {
            guard LocalCast.enabled, let text = ProcessInfo.processInfo.environment["LILLOOP_QUIT_AFTER"],
                let seconds = Double(text), seconds > 0
            else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { NSApp.terminate(nil) }
        }
    }

    /// LILLOOP_GAMST_LEDGE="x,top,width": a plain window of the app's own,
    /// borderless and at the normal level, its middle at x and its top at
    /// `top` (points on the main screen, from its bottom left), 60 deep:
    /// a ledge with a drop and room at both ends, which the demo's "perch"
    /// puts him on before any other, so that a run shows whether riding off
    /// it ends in a crash by itself. It takes no clicks and is never key,
    /// and goes when the app quits.
    @MainActor enum Ledge {
        private(set) static var window: NSWindow?
        static var frame: CGRect? { window?.frame }

        static func show() {
            guard window == nil, LocalCast.enabled,
                let text = ProcessInfo.processInfo.environment["LILLOOP_GAMST_LEDGE"]
            else { return }
            let n = text.split(separator: ",").compactMap { Double($0) }
            guard n.count == 3, n[2] >= 60 else { return }
            let w = NSWindow(
                contentRect: CGRect(x: n[0] - n[2] / 2, y: n[1] - 60, width: n[2], height: 60),
                styleMask: .borderless, backing: .buffered, defer: false)
            w.isReleasedWhenClosed = false
            w.level = .normal
            w.ignoresMouseEvents = true
            w.hasShadow = true
            w.backgroundColor = NSColor(white: 0.85, alpha: 1)
            let label = NSTextField(labelWithString: "LIL LOOP 시험용 선반 · 끝나면 저절로 사라집니다")
            label.font = .systemFont(ofSize: 12)
            label.textColor = .secondaryLabelColor
            label.frame = CGRect(x: 14, y: 21, width: n[2] - 28, height: 18)
            w.contentView?.addSubview(label)
            w.orderFrontRegardless()
            window = w
            Recorder.shared.mark(String(format: "ledge %.0f %.0f %.0f %.0f", w.frame.minX, w.frame.minY, w.frame.width, w.frame.height))
        }
    }

    /// LILLOOP_GAMST_RECORD=folder: his frames as the app draws them in free
    /// play, each to folder/f000001.png, with a line for each in
    /// folder/frames.txt on the voice log's clock (CACurrentMediaTime): when
    /// the frame was made and the time it was drawn for, the turn and how far
    /// into it, whether he stands on something, his foot and the panel on
    /// the screen, the picture's size and where it goes about his foot (in
    /// body heights). Every frame while a turn is on or he is in the air and
    /// for three seconds after; otherwise one in six.
    @MainActor final class Recorder {
        static let shared = Recorder()
        private let folder: URL?
        private let file: FileHandle?
        private var count = 0, drawn = 0
        private var aloftUntil = 0.0
        private let queue = DispatchQueue(label: "lilloop.gamst.record", qos: .utility)
        private struct Shot: @unchecked Sendable { let image: CGImage; let url: URL }

        init() {
            let path = LocalCast.enabled ? ProcessInfo.processInfo.environment["LILLOOP_GAMST_RECORD"] : nil
            guard let path, !path.isEmpty else {
                folder = nil; file = nil
                return
            }
            let url = URL(fileURLWithPath: path, isDirectory: true)
            try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            let list = url.appendingPathComponent("frames.txt")
            FileManager.default.createFile(atPath: list.path, contents: nil)
            folder = url
            file = FileHandle(forWritingAtPath: list.path)
            file?.write(Data(("# made drawnFor turn turnTime supported footX footY panelX panelY panelW panelH"
                + " pixelsW pixelsH rectX rectY rectW rectH file\n").utf8))
        }

        func note(
            _ figure: RenderedFigure?, motion: LiveMotion?, supported: Bool, foot: CGPoint, panel: CGRect, at time: Double
        ) {
            guard let folder, let file else { return }
            drawn += 1
            if !supported { aloftUntil = time + 3 }
            guard motion?.act != nil || time < aloftUntil || drawn % 6 == 0 else { return }
            count += 1
            let name = figure == nil ? "-" : String(format: "f%06d.png", count)
            let act = motion?.act
            var line = String(
                format: "%.4f %.4f %@ %.4f %d %.1f %.1f %.0f %.0f %.0f %.0f", CACurrentMediaTime(), time,
                act?.name ?? "-", Double(act?.time ?? -1), supported ? 1 : 0, foot.x, foot.y,
                panel.minX, panel.minY, panel.width, panel.height)
            if let figure {
                let r = figure.rect
                line += String(format: " %d %d %.4f %.4f %.4f %.4f", figure.image.width, figure.image.height,
                               r.minX, r.minY, r.width, r.height)
            } else {
                line += " 0 0 0 0 0 0"
            }
            file.write(Data((line + " " + name + "\n").utf8))
            guard let image = figure?.image else { return }
            let shot = Shot(image: image, url: folder.appendingPathComponent(name))
            queue.async {
                guard let out = CGImageDestinationCreateWithURL(shot.url as CFURL, "public.png" as CFString, 1, nil)
                else { return }
                CGImageDestinationAddImage(out, shot.image, nil)
                CGImageDestinationFinalize(out)
            }
        }

        /// A line of its own in frames.txt (a demo step, say).
        func mark(_ text: String) {
            file?.write(Data(String(format: "# %.4f %@\n", CACurrentMediaTime(), text).utf8))
        }

        private var aloft = false, down: CGFloat = 0, from: CGFloat = 0
        private var turn: String?

        /// Marks each turn as it begins, and each landing: how fast he came
        /// down (body heights a second; a crash takes more than
        /// GamstCues.crashImpact), from how high, which way he faces and
        /// how much of what he lands on is ahead of him and behind.
        func watch(_ body: PlaySimulation, act: String?, facesRight: Bool, height h: CGFloat) {
            guard file != nil else { return }
            if act != turn {
                if let act { mark(String(format: "turn %@ begins at %.0f %.0f", act, body.foot.x, body.foot.y)) }
                turn = act
            }
            guard let edge = body.support else {
                if !aloft { aloft = true; from = body.foot.y; down = 0 }
                down = max(down, -body.velocity.y / h)
                return
            }
            guard aloft else { return }
            aloft = false
            let x = body.foot.x
            let ahead = facesRight ? edge.high - x : x - edge.low, behind = facesRight ? x - edge.low : edge.high - x
            mark(String(format: "landed at %.0f %.0f from %.0f (%.2f of him), down at %.1f a second (a crash takes %.1f), facing %@, %.2f ahead and %.2f behind on %.0f…%.0f",
                        x, body.foot.y, from, (from - body.foot.y) / h, down, Double(GamstCues.crashImpact),
                        facesRight ? "right" : "left", ahead / h, behind / h, edge.low, edge.high))
        }
    }
    #endif
}
