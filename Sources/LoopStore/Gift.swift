import CryptoKit
import Foundation
import LoopCore

/// A character made for someone, as the server tells of it: what it is, and
/// which files to fetch. What it says is checked before any of it is used,
/// since the names of the files become names in a folder on this Mac.
package struct Gift: Codable, Equatable, Sendable {
    package struct File: Codable, Equatable, Sendable {
        package let name: String
        /// Of its contents, as 64 lower-case digits. Also its address.
        package let sha256: String
        package let bytes: Int
    }

    package let id: String
    /// Counts the owner's changes to the files. Nothing here goes by it: the
    /// files are told apart by what is in them (`contents`).
    package let version: Int
    /// The name its owner gave it.
    package let title: String
    /// Whose body it is drawn on (`Guest.bodies`).
    package let body: String
    /// What the app has to understand to show it (`Guest.understood`).
    package let needs: Int
    /// A file is fetched in pieces of this many bytes.
    package let part: Int
    package let files: [File]

    /// No more than this is fetched, whatever the server says. The owner's
    /// desk (Site/api/_dev/gifts.js) takes no more either.
    package static let limit = (file: 24 * 1_048_576, all: 64 * 1_048_576, files: 64, part: 4_500_000)

    /// The character, or nil when this version of the app cannot show it.
    package var guest: Guest? {
        guard needs <= Guest.understood else { return nil }
        return DesktopActor(rawValue: body).flatMap { Guest(id: id, body: $0) }
    }

    /// How much there is to fetch in all.
    package var size: Int { files.reduce(0) { $0 + $1.bytes } }

    /// One name for exactly these files, whatever order they are listed in.
    var contents: String {
        let lines = files.map { "\($0.name)\t\($0.sha256)\t\($0.bytes)\n" }.sorted().joined()
        return String(Self.hash(Data(lines.utf8)).prefix(32))
    }

    static func hash(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    /// Whether it is what the server agreed to say. The body and what it
    /// needs may be news to this version; that is for `guest` to tell.
    var isSound: Bool {
        Guest.names(id) && version >= 1 && needs >= 1 && (1...Self.limit.part).contains(part)
            && (1...60).contains(title.unicodeScalars.count)
            && !title.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
            && !title.allSatisfy(\.isWhitespace)
            && (1...Self.limit.files).contains(files.count) && files.allSatisfy(\.isSound)
            && Set(files.map { $0.name.lowercased() }).count == files.count && size <= Self.limit.all
    }
}

extension Gift.File {
    /// How long each of its pieces is.
    func pieces(of part: Int) -> [Int] {
        stride(from: 0, to: bytes, by: part).map { min(part, bytes - $0) }
    }

    /// A plain name, without folders and not hidden, for a file that is no
    /// larger than agreed.
    fileprivate var isSound: Bool {
        name.wholeMatch(of: /[A-Za-z0-9][A-Za-z0-9._\-]{0,63}/) != nil && sha256.wholeMatch(of: /[a-f0-9]{64}/) != nil
            && (1...Gift.limit.file).contains(bytes)
    }
}
