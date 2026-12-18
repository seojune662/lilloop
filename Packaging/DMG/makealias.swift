// Makes the Applications item of the disk image: a Finder alias to
// /Applications carrying the folder's icon as its own. Finder on macOS 26
// often draws a symlink to /Applications as an empty dashed square, while an
// item with its own icon always shows. The alias still finds /Applications on
// a Mac whose start-up disk has another name, by its path.
// usage: makealias <target> <alias-file>
import AppKit

let target = URL(fileURLWithPath: CommandLine.arguments[1])
let file = URL(fileURLWithPath: CommandLine.arguments[2])
let data = try target.bookmarkData(options: .suitableForBookmarkFile, includingResourceValuesForKeys: nil, relativeTo: nil)
try URL.writeBookmarkData(data, to: file)
guard NSWorkspace.shared.setIcon(NSWorkspace.shared.icon(forFile: target.path), forFile: file.path, options: []) else {
    FileHandle.standardError.write(Data("could not give \(file.path) its icon\n".utf8))
    exit(1)
}
