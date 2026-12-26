import CoreGraphics
import Foundation
import LoopCore
import simd

/// Where the files of the characters received with a code are
/// (LoopCore/Guest.swift). A release has none of them: the app keeps each
/// one's in a folder of its own, one file beside another, and says here
/// which folder that is.
package enum GuestMedia {
    private final class Shelf: @unchecked Sendable {
        let lock = NSLock()
        var folders: [String: URL] = [:]
        /// How often each one's folder has changed, so that nothing read
        /// from the last one is taken for what is in this one.
        var changes: [String: Int] = [:]
    }
    private static let shelf = Shelf()

    /// The folder with the files of `id` from now on, or nil when they are
    /// gone. Told before the character is drawn.
    package static func keep(_ id: String, in folder: URL?) {
        shelf.lock.withLock {
            guard shelf.folders[id]?.standardizedFileURL != folder?.standardizedFileURL else { return }
            shelf.folders[id] = folder
            shelf.changes[id, default: 0] += 1
        }
    }

    /// One of its files, if it is there.
    static func file(_ name: String, of id: String) -> URL? {
        guard let url = shelf.lock.withLock({ shelf.folders[id] })?.appendingPathComponent(name),
            FileManager.default.fileExists(atPath: url.path)
        else { return nil }
        return url
    }

    static func change(_ id: String) -> Int { shelf.lock.withLock { shelf.changes[id] ?? 0 } }

    /// Tells a picture of `actor` in this kit from every other, also from
    /// one drawn before its files changed.
    package static func mark(_ actor: DesktopActor, in kit: SportsKit) -> String { GuestFigure.mark(actor, in: kit) }

    /// The file a received character is drawn with: a model for one of the
    /// app's bodies.
    package static let model = "model.glb"

    /// Whether everything needed to draw `guest` is there and can be read.
    /// It reads the files, so not on the main thread.
    package static func canDraw(_ guest: Guest) -> Bool {
        Kinetic.shared.load(guest.body, stage: .adult, look: .first, kit: guest.attire) != nil
    }
}

/// A received character's own model on one of the app's bodies.
///
/// It is built and posed by the code of that body, which asks for the
/// body's model by its actor in some fifty places (`QuadrupedFigure`,
/// `BirdFigure`, `CastFigure`). `worn` says, for as long as one figure is
/// built or posed, that this body has a received character's model on: those
/// then answer with that one, and what is measured on it is kept apart from
/// the body's own (`mark`).
enum GuestFigure {
    struct Worn: Sendable, Equatable {
        let id: String
        let body: DesktopActor
        /// Which of its files, should they change while the app is open.
        let change: Int
        /// Tells it from the body's own model and from every other.
        let mark: String

        init(_ id: String, on body: DesktopActor) {
            self.id = id
            self.body = body
            change = GuestMedia.change(id)
            mark = "\(body.rawValue)@\(id).\(change)"
        }
    }
    @TaskLocal static var worn: Worn?

    /// Whose model `actor` has on in this kit, if not its own.
    static func worn(_ kit: SportsKit, by actor: DesktopActor) -> Worn? { kit.guest.map { Worn($0, on: actor) } }

    /// Whose model `actor` has on where this is asked.
    static func on(_ actor: DesktopActor) -> Worn? { worn.flatMap { $0.body == actor ? $0 : nil } }

    /// The name under which something measured on `actor`'s model is kept.
    static func mark(_ actor: DesktopActor) -> String { on(actor)?.mark ?? actor.rawValue }

    /// The name under which what `actor` looks like in this kit is kept.
    static func mark(_ actor: DesktopActor, in kit: SportsKit) -> String { worn(kit, by: actor)?.mark ?? actor.rawValue }

    /// Whether the model it came with is there and fits the body. Nothing is
    /// drawn of one that does not: it would be the app's own animal instead.
    static func fits(_ actor: DesktopActor) -> Bool {
        if actor.isBird { return BirdFigure.loaded(actor) != nil }
        return actor.wearsGear ? CastFigure.whole(actor) != nil : QuadrupedFigure.loaded(actor) != nil
    }

    /// Its texture, no larger than the app's own: 1024 across, and up to
    /// twice as tall, since a bird's has its wings under it. It is as big as
    /// it was made, and in memory for as long as it is on the desktop.
    static func page(_ image: CGImage) -> CGImage? {
        let shrink = max(1, CGFloat(image.width) / 1024, CGFloat(image.height) / 2048)
        guard shrink > 1 else { return image }
        return CastFigure.scaled(image, to: Int((CGFloat(max(image.width, image.height)) / shrink).rounded()))
    }

    /// The models read for received characters, one each, a failure too.
    final class Shelf<Model>: @unchecked Sendable {
        private let lock = NSRecursiveLock()
        private var held: [String: (mark: String, model: Model?)] = [:]

        func model(_ worn: Worn, read: (URL) -> Model?) -> Model? {
            lock.lock()
            defer { lock.unlock() }
            if let known = held[worn.id], known.mark == worn.mark { return known.model }
            let model = GuestMedia.file(GuestMedia.model, of: worn.id).flatMap(read)
            held[worn.id] = (worn.mark, model)
            return model
        }
    }
}
