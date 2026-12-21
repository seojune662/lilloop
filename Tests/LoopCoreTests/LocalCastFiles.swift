import Foundation
import LoopCore

@testable import LoopArt

extension DesktopActor {
    /// Whether this character's own files are here to draw it with. A local
    /// build's character (DesktopActor.localOnly, 감스트) keeps his models
    /// and voice out of the repository, so a clean checkout, like the one a
    /// release is built from, has none of them: checks that draw every
    /// character check him only where they are.
    var hasItsFiles: Bool {
        !localOnly || GamstScooter.bundle.url(forResource: rawValue, withExtension: "glb", subdirectory: "Media/Cast") != nil
    }
}
