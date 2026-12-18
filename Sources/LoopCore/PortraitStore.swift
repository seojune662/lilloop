import Foundation

/// Original paths and metadata are never persisted. A photo without desktop
/// permission is only visible inside the game window.
package struct PortraitSelection: Codable, Equatable, Sendable {
    package var ids: [Stage: UUID]
    package var family: [FamilyMoment: UUID]?
    package var fileIDs: [UUID] { Array(ids.values) + Array((family ?? [:]).values) }
    package var desktop: Bool
    package init(ids: [Stage: UUID] = [:], desktop: Bool = false) {
        self.ids = ids
        self.desktop = desktop
    }
}

package extension LocalStore {
    private var portraitsDirectory: URL { directory.appendingPathComponent("Portraits", isDirectory: true) }
    private func portrait(_ id: UUID) -> URL {
        portraitsDirectory.appendingPathComponent(id.uuidString).appendingPathExtension("png")
    }

    func portraitData(_ id: UUID) throws -> Data {
        let url = portrait(id)
        let info = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard info.isRegularFile == true, info.isSymbolicLink != true,
            let size = info.fileSize, (1...6_000_000).contains(size)
        else { throw Failure.invalid }
        return try Data(contentsOf: url)
    }

    /// Write only new opaque identifiers, atomically swap state, then drop
    /// replaced portraits. A failed import cannot overwrite an earlier photo.
    /// Returns false if obsolete local copies could not be removed.
    @discardableResult
    func saveProfile(_ game: Game, replacing old: PortraitSelection?, additions: [UUID: Data]) throws -> Bool {
        let current = Set(game.portraits?.fileIDs ?? [])
        let earlier = Set(old?.fileIDs ?? [])
        let changed = current.subtracting(earlier)
        guard changed == Set(additions.keys), current.count == (game.portraits?.fileIDs.count ?? 0),
            additions.values.allSatisfy({
                (1...6_000_000).contains($0.count) && $0.starts(with: [137, 80, 78, 71, 13, 10, 26, 10])
            })
        else { throw Failure.invalid }
        let fm = FileManager.default
        if !changed.isEmpty {
            try fm.createDirectory(
                at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try fm.createDirectory(
                at: portraitsDirectory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            let attributes = try portraitsDirectory.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            guard attributes.isDirectory == true, attributes.isSymbolicLink != true else { throw Failure.invalid }
        }
        var created: [UUID] = []
        do {
            for (id, bytes) in additions {
                let url = portrait(id)
                try bytes.write(to: url, options: .withoutOverwriting)
                created.append(id)
                try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            }
            try save(game)
        } catch {
            for id in created { try? fm.removeItem(at: portrait(id)) }
            throw error
        }
        var cleaned = true
        for id in earlier.subtracting(current) {
            do { try fm.removeItem(at: portrait(id)) } catch let e as CocoaError where e.code == .fileNoSuchFile {
            } catch { cleaned = false }
        }
        return cleaned
    }
}
