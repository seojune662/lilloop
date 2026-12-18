import Foundation
import CoreGraphics
import ImageIO
import Testing
import LoopCore
import LoopArt

@Suite struct PortraitTests {
    let art = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().appendingPathComponent("Artwork/Media")
    let start = Date(timeIntervalSince1970: 1_700_000_000)
    private func isolate(_ test: (LocalStore) throws -> Void) throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        try test(LocalStore(directory: folder))
    }

    @Test func importNeverTouchesTheSourceAndRequiresConfirmationToPersist() throws {
        try isolate { store in
            let source = art.appendingPathComponent("Baby.png")
            let original = try Data(contentsOf: source)
            var album = PersonalAlbum()
            let photo = try PersonalPortrait.read(source)
            #expect(photo.image.height <= 960 && photo.image.width <= 960)
            album.set(photo, at: .baby)
            #expect(album.desktop(.baby) == nil)
            #expect(album.index?.ids[.baby] == photo.id)
            #expect(!FileManager.default.fileExists(atPath: store.directory.path))
            var game = Game(now: start)
            game.portraits = album.index
            let saved = try album.commit(game: game, to: store, replacing: nil)
            #expect(saved)
            let reopened = try store.load(now: start)
            var restored = PersonalAlbum(saved: reopened.portraits, store: store)
            #expect(restored.pictures[.baby]?.png == photo.png)
            #expect(restored.desktop(.baby) == nil)
            restored.selection.desktop = true
            #expect(restored.desktop(.baby)?.height == photo.image.height)
            #expect(restored.desktop(.adult) == nil)
            #expect(!String(decoding: try Data(contentsOf: store.file), as: UTF8.self).contains(source.path))
            #expect(try Data(contentsOf: source) == original)
            let file = store.directory.appendingPathComponent("Portraits/\(photo.id.uuidString).png")
            let attrs = try FileManager.default.attributesOfItem(atPath: file.path)
            #expect(attrs[.posixPermissions] as? Int == 0o600)
            let image = try #require(CGImageSourceCreateWithData(photo.png as CFData, nil))
            let fields = CGImageSourceCopyPropertiesAtIndex(image, 0, nil) as? [String: Any]
            #expect(fields?[kCGImagePropertyGPSDictionary as String] == nil)
            // ImageIO synthesises dimensions and a colour space for PNG.
            let exif = fields?[kCGImagePropertyExifDictionary as String] as? [String: Any] ?? [:]
            #expect(Set(exif.keys).isSubset(of: ["ColorSpace", "PixelXDimension", "PixelYDimension"]))
        }
    }

    @Test func replacementAndRemovalOnlyTouchProfileOwnedCopies() throws {
        try isolate { store in
            var game = Game(now: start)
            var album = PersonalAlbum()
            let source = art.appendingPathComponent("Baby.png")
            let first = try PersonalPortrait.read(source)
            let second = try PersonalPortrait.read(source)
            album.set(first, at: .baby)
            game.portraits = album.index
            try album.commit(game: game, to: store, replacing: nil)
            let extra = store.directory.appendingPathComponent("Portraits/unrelated.txt")
            try Data("keep".utf8).write(to: extra)
            let old = game.portraits
            album.set(second, at: .baby)
            album.selection.desktop = true
            game.portraits = album.index
            try album.commit(game: game, to: store, replacing: old)
            #expect(throws: (any Error).self) { try store.portraitData(first.id) }
            let reopened = try store.load(now: start)
            #expect(PersonalAlbum(saved: reopened.portraits, store: store).desktop(.baby) != nil)
            album.set(nil, at: .baby)
            game.portraits = album.index
            try album.commit(game: game, to: store, replacing: reopened.portraits)
            #expect(try store.load(now: start).portraits == nil)
            #expect(throws: (any Error).self) { try store.portraitData(second.id) }
            #expect(try Data(contentsOf: extra) == Data("keep".utf8))
        }
    }

    @Test func badInputLeavesExistingRecordAndFileAlone() throws {
        try isolate { store in
            var game = Game(now: start)
            try store.save(game)
            let before = try Data(contentsOf: store.file)
            #expect(throws: (any Error).self) { try PersonalPortrait.read(store.file) }
            let id = UUID()
            game.portraits = PortraitSelection(ids: [.baby: id])
            #expect(throws: LocalStore.Failure.self) {
                try store.saveProfile(game, replacing: nil, additions: [id: Data([1, 2, 3])])
            }
            #expect(try Data(contentsOf: store.file) == before)
            #expect(PersonalAlbum(saved: game.portraits, store: store).pictures.isEmpty)
            #expect(throws: (any Error).self) { try PersonalPortrait.restore(id: id, png: Data([1, 2])) }
        }
    }

    @Test func opaquePhotoCanBeSeparatedOnThisMac() throws {
        // A generated album scene exercises Vision without accessing user photos.
        let scene = try #require(Art.image(.family(3), look: .first))
        let target = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".jpg")
        defer { try? FileManager.default.removeItem(at: target) }
        let destination = try #require(
            CGImageDestinationCreateWithURL(target as CFURL, "public.jpeg" as CFString, 1, nil))
        let metadata: [CFString: Any] = [
            kCGImagePropertyExifDictionary: [
                kCGImagePropertyExifUserComment: "private-caption",
                kCGImagePropertyExifDateTimeOriginal: "2020:03:02 12:00:00",
            ],
            kCGImagePropertyGPSDictionary: [
                kCGImagePropertyGPSLatitude: 10.2, kCGImagePropertyGPSLatitudeRef: "N",
                kCGImagePropertyGPSLongitude: 24.5, kCGImagePropertyGPSLongitudeRef: "W",
            ],
        ]
        CGImageDestinationAddImage(destination, scene, metadata as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
        let source = try #require(CGImageSourceCreateWithURL(target as CFURL, nil))
        let original = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any])
        #expect(original[kCGImagePropertyGPSDictionary as String] != nil)
        let family = try PersonalPortrait.read(target, removeBackground: false)
        #expect(family.image.width == scene.width && family.image.height == scene.height)
        let sceneData = try #require(CGImageSourceCreateWithData(family.png as CFData, nil))
        let sanitized = try #require(CGImageSourceCopyPropertiesAtIndex(sceneData, 0, nil) as? [String: Any])
        #expect(sanitized[kCGImagePropertyGPSDictionary as String] == nil)
        let comments = sanitized[kCGImagePropertyExifDictionary as String] as? [String: Any]
        #expect(comments?[kCGImagePropertyExifUserComment as String] == nil)
        #expect(comments?[kCGImagePropertyExifDateTimeOriginal as String] == nil)
        let portrait = try PersonalPortrait.read(target)
        #expect(portrait.image.alphaInfo == .premultipliedLast)
        #expect(portrait.image.width > 60 && portrait.image.height > 60)
        let converted = try #require(CGImageSourceCreateWithData(portrait.png as CFData, nil))
        let clean = try #require(CGImageSourceCopyPropertiesAtIndex(converted, 0, nil) as? [String: Any])
        #expect(clean[kCGImagePropertyGPSDictionary as String] == nil)
        let exif = clean[kCGImagePropertyExifDictionary as String] as? [String: Any]
        #expect(exif?[kCGImagePropertyExifUserComment as String] == nil)
        #expect(exif?[kCGImagePropertyExifDateTimeOriginal as String] == nil)
    }

    @Test func familyPicturesStayInTheAlbumAndDeleteIndependently() throws {
        try isolate { store in
            var game = Game(now: start)
            var album = PersonalAlbum()
            let baby = try PersonalPortrait.read(art.appendingPathComponent("Baby.png"))
            album.set(baby, at: .baby)
            album.selection.desktop = true
            var originals = [FamilyMoment: UUID]()
            for moment in FamilyMoment.allCases {
                let family = try PersonalPortrait.read(
                    art.appendingPathComponent("ReadingNook.png"), removeBackground: false)
                originals[moment] = family.id
                album.setSnapshot(family, for: moment)
            }
            game.portraits = album.index
            #expect(game.portraits?.fileIDs.count == 5)
            try album.commit(game: game, to: store, replacing: nil)
            let saved = try store.load(now: start)
            var restored = PersonalAlbum(saved: saved.portraits, store: store)
            #expect(restored.snapshots.mapValues(\.id) == originals)
            #expect(restored.desktop(.baby)?.width == baby.image.width)
            #expect(restored.desktop(.adult) == nil)
            restored.set(nil, at: .baby)
            #expect(!restored.selection.desktop && restored.index?.fileIDs.count == 4)
            let obsolete = try #require(originals[.picnic])
            originals[.picnic] = nil
            restored.setSnapshot(nil, for: .picnic)
            game.portraits = restored.index
            try restored.commit(game: game, to: store, replacing: saved.portraits)
            #expect(throws: (any Error).self) { try store.portraitData(baby.id) }
            #expect(throws: (any Error).self) { try store.portraitData(obsolete) }
            let latest = try store.load(now: start)
            #expect(latest.portraits?.family == originals)
            for id in originals.values { #expect(try !store.portraitData(id).isEmpty) }
            game.portraits = nil
            try PersonalAlbum().commit(game: game, to: store, replacing: latest.portraits)
            #expect(try store.load(now: start).portraits == nil)
            for id in originals.values { #expect(throws: (any Error).self) { try store.portraitData(id) } }
        }
    }

    @Test func conflictingPortraitAndFamilyFileReferencesAreRejected() throws {
        try isolate { store in
            var game = Game(now: start)
            let id = UUID()
            game.portraits = PortraitSelection(ids: [.adult: id])
            game.portraits?.family = [.birth: id]
            #expect(throws: LocalStore.Failure.self) {
                try store.saveProfile(game, replacing: nil, additions: [id: Data([137, 80, 78, 71, 13, 10, 26, 10])])
            }
            try store.save(game)
            #expect(throws: LocalStore.Failure.self) { try store.load(now: start) }
        }
    }
}
