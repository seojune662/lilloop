import Foundation
import LoopCore

/// The received characters on this Mac, in `Characters` in the save folder.
///
///     Characters/<id>/character.json   what the server last said of it
///     Characters/<id>/<contents>/…     its files, one beside another
///
/// A folder of files gets its name once every file in it has been checked,
/// so one that is there is whole. Its name is made from what is in it: files
/// that changed are in a new folder, and those that did not stay put.
package struct CharacterShelf: Sendable {
    package let folder: URL

    package init(directory: URL) { folder = directory.appendingPathComponent("Characters", isDirectory: true) }

    /// A character that is here, with all its files.
    package struct Item: Equatable, Sendable, Identifiable {
        package let guest: Guest
        package let title: String
        /// Where its files are.
        package let folder: URL
        let gift: Gift
        package var id: String { guest.id }

        init?(_ gift: Gift, in folder: URL) {
            guard let guest = gift.guest else { return nil }
            self.guest = guest
            title = gift.title
            self.folder = folder
            self.gift = gift
        }
    }

    // MARK: What is here

    /// Every character that is here whole and that this version can show,
    /// by name.
    package func items() -> [Item] {
        ids().compactMap { id in noted(id).flatMap(item) }
            .sorted {
                let order = $0.title.localizedStandardCompare($1.title)
                return order == .orderedSame ? $0.id < $1.id : order == .orderedAscending
            }
    }

    /// Every character of which there is anything here. What else may be in
    /// the folder is not ours.
    package func ids() -> [String] { names(in: folder).filter(Guest.names) }

    /// What the server last said of a character, if that can be read.
    private func noted(_ id: String) -> Gift? {
        guard let data = try? Data(contentsOf: note(id)), let gift = try? JSONDecoder().decode(Gift.self, from: data),
            gift.isSound, gift.id == id
        else { return nil }
        return gift
    }

    /// The character with exactly these files, if they are all here. Their
    /// sizes are looked at and not what is in them: that was checked when
    /// they came, and drawing it tells whether they can still be read.
    private func item(_ gift: Gift) -> Item? {
        let place = home(gift.id).appendingPathComponent(gift.contents, isDirectory: true)
        for file in gift.files {
            let found = try? FileManager.default.attributesOfItem(atPath: place.appendingPathComponent(file.name).path)
            guard found?[.type] as? FileAttributeType == .typeRegular, found?[.size] as? Int == file.bytes else { return nil }
        }
        return Item(gift, in: place)
    }

    // MARK: What came

    /// Makes `gift` what is here of this character, and answers with it.
    /// Files that are here already are not fetched again, also those of an
    /// earlier version of it. `piece` gets one part of a file; `progress` is
    /// told how much of the whole is here, from 0 to 1.
    package func take(
        _ gift: Gift, progress: @Sendable (Double) -> Void = { _ in },
        piece: @Sendable (Gift.File, Int) async throws(StoreError) -> Data
    ) async throws(StoreError) -> Item {
        guard gift.isSound, gift.guest != nil else { throw .malformed }
        if let here = item(gift) {
            // Only its name can be news.
            if noted(gift.id) != gift { try write(gift) }
            return here
        }
        let before = noted(gift.id).flatMap { old in
            Dictionary(old.files.map { ($0.sha256, home(old.id).appendingPathComponent(old.contents).appendingPathComponent($0.name)) }) { first, _ in first }
        }
        let draft = home(gift.id).appendingPathComponent(".\(UUID().uuidString)", isDirectory: true)
        defer {
            try? FileManager.default.removeItem(at: draft)
            // Its folder too, if there is nothing in it.
            rmdir(home(gift.id).path)
        }
        try make(draft)
        var have = 0
        progress(0)
        for file in gift.files {
            var data = Data()
            // One of the last version's, if it is still what it was.
            if let kept = before?[file.sha256], let old = try? Data(contentsOf: kept), Gift.hash(old) == file.sha256 {
                data = old
            } else {
                data.reserveCapacity(file.bytes)
                for (index, length) in file.pieces(of: gift.part).enumerated() {
                    guard !Task.isCancelled else { throw .offline }
                    let next = try await piece(file, index)
                    guard next.count == length else { throw .malformed }
                    data.append(next)
                    progress(Double(have + data.count) / Double(gift.size))
                }
                guard Gift.hash(data) == file.sha256 else { throw .malformed }
            }
            guard data.count == file.bytes else { throw .malformed }
            try keep(data, at: draft.appendingPathComponent(file.name))
            have += file.bytes
            progress(Double(have) / Double(gift.size))
        }
        let place = home(gift.id).appendingPathComponent(gift.contents, isDirectory: true)
        // Another download may have been quicker, or one that is not whole
        // may be there.
        if item(gift) == nil {
            try? FileManager.default.removeItem(at: place)
            guard rename(draft.path, place.path) == 0 else { throw .unwritable }
        }
        try write(gift)
        guard let here = item(gift) else { throw .unwritable }
        return here
    }

    /// The character is not this person's any more.
    package func remove(_ id: String) {
        guard ids().contains(id) else { return }
        try? FileManager.default.removeItem(at: home(id))
    }

    /// Throws out what a newer version replaced and downloads that were cut
    /// short. When the app starts, before anything of it is in use.
    package func tidy() {
        for id in ids() {
            guard let gift = noted(id), item(gift) != nil else { continue }
            for name in names(in: home(id)) where name != gift.contents && Self.isOurs(name) {
                try? FileManager.default.removeItem(at: home(id).appendingPathComponent(name))
            }
        }
    }

    // MARK: Names and files

    private func home(_ id: String) -> URL { folder.appendingPathComponent(id, isDirectory: true) }
    private func note(_ id: String) -> URL { home(id).appendingPathComponent("character.json") }

    private func names(in folder: URL) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).sorted()
    }

    /// A folder of files of some version, or one that was being filled.
    private static func isOurs(_ name: String) -> Bool {
        name.first == "." ? UUID(uuidString: String(name.dropFirst())) != nil : name.wholeMatch(of: /[a-f0-9]{32}/) != nil
    }

    private func make(_ folder: URL) throws(StoreError) {
        do {
            try FileManager.default.createDirectory(
                at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        } catch {
            throw .unwritable
        }
    }

    private func keep(_ data: Data, at url: URL) throws(StoreError) {
        guard FileManager.default.createFile(atPath: url.path, contents: data, attributes: [.posixPermissions: 0o600]) else {
            throw .unwritable
        }
    }

    private func write(_ gift: Gift) throws(StoreError) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(gift) else { throw .unwritable }
        let draft = home(gift.id).appendingPathComponent(".\(UUID().uuidString)")
        try keep(data, at: draft)
        guard rename(draft.path, note(gift.id).path) == 0 else {
            try? FileManager.default.removeItem(at: draft)
            throw .unwritable
        }
    }
}
