import Foundation

/// Who is buying or receiving: this copy of the app, and nothing about the
/// person. Made when the first checkout is opened or the first code is
/// entered, kept in the save folder, sent to the store's server and nowhere
/// else. It never appears in a description.
package struct InstallSecret: Equatable, Sendable, CustomStringConvertible, CustomDebugStringConvertible,
    CustomReflectable
{
    let value: String

    /// 32 bytes as base64url without padding.
    package init?(_ text: String) {
        guard text.utf8.count == 43, text.utf8.allSatisfy(Self.alphabet.contains) else { return nil }
        value = text
    }

    package static func make() -> InstallSecret {
        var generator = SystemRandomNumberGenerator()
        return make(using: &generator)
    }

    package static func make(using generator: inout some RandomNumberGenerator) -> InstallSecret {
        var bytes = [UInt8](repeating: 0, count: 32)
        for i in bytes.indices { bytes[i] = UInt8.random(in: .min ... .max, using: &generator) }
        let text = Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        return InstallSecret(text)!
    }

    private static let alphabet = Set("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_".utf8)
    package var description: String { "InstallSecret" }
    package var debugDescription: String { "InstallSecret" }
    package var customMirror: Mirror { Mirror(self, children: []) }
}

/// What is remembered between launches: the secret, and the checkouts that
/// were opened and not yet settled.
struct PurchaseRecord: Codable, Equatable, Sendable {
    struct Pending: Codable, Equatable, Sendable {
        let transaction: String
        let opened: Date
    }
    var version = 1
    var secret: String?
    var pending: [Pending] = []
    /// The last time the server said what was bought.
    var checked: Date?

    var key: InstallSecret? { secret.flatMap(InstallSecret.init) }
    var isValid: Bool {
        version == 1 && (secret == nil || key != nil) && pending.allSatisfy { Identifier.isTransaction($0.transaction) }
    }
}

enum Identifier {
    /// A payment provider's transaction: `txn_` and 26 lower-case letters or digits.
    static func isTransaction(_ text: String) -> Bool {
        let bytes = Array(text.utf8)
        guard bytes.count == 30, text.hasPrefix("txn_") else { return false }
        return bytes.dropFirst(4).allSatisfy { (0x30...0x39).contains($0) || (0x61...0x7A).contains($0) }
    }
}

/// `purchases.json` in the save folder, readable by the owner only.
package struct PurchaseFile: Sendable {
    package let url: URL

    package init(directory: URL, environment: StoreSite.Environment) {
        url = directory.appendingPathComponent(environment == .live ? "purchases.json" : "purchases-sandbox.json")
    }

    /// A missing file is a copy that has bought nothing. A file that is
    /// there and cannot be read is left alone: a new secret in its place
    /// would lose what the old one bought.
    func load() throws(StoreError) -> PurchaseRecord {
        let bytes: Data
        do {
            bytes = try Data(contentsOf: url)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return PurchaseRecord()
        } catch {
            throw .unreadableRecord
        }
        guard let record = try? JSONDecoder().decode(PurchaseRecord.self, from: bytes), record.isValid else {
            throw .unreadableRecord
        }
        return record
    }

    func save(_ record: PurchaseRecord) throws(StoreError) {
        let fm = FileManager.default
        let folder = url.deletingLastPathComponent()
        let draft = folder.appendingPathComponent(".\(url.lastPathComponent).\(UUID().uuidString)")
        do {
            try fm.createDirectory(
                at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            let data = try encoder.encode(record)
            // Never on disk with wider permissions, not even for a moment.
            guard fm.createFile(atPath: draft.path, contents: data, attributes: [.posixPermissions: 0o600]) else {
                throw StoreError.unreadableRecord
            }
            guard rename(draft.path, url.path) == 0 else { throw StoreError.unreadableRecord }
        } catch {
            try? fm.removeItem(at: draft)
            throw .unreadableRecord
        }
    }
}
