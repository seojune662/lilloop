import CensusKit
import CoreGraphics
import Foundation

extension CensusReading {
    /// A window's frame in the global points Accessibility uses: origin at
    /// the top-left of the primary display, y downwards.
    ///
    /// - Parameters:
    ///   - bounds: the window in AppKit screen points.
    ///   - top: the top of the primary display in AppKit points.
    package static func global(_ bounds: CGRect, top: CGFloat) -> CGRect {
        CGRect(x: bounds.minX, y: top - bounds.maxY, width: bounds.width, height: bounds.height)
    }

    /// The parts of a window that cannot be seen, in global points.
    ///
    /// - Parameters:
    ///   - window: the window in global points.
    ///   - regions: what shows, relative to the window's bottom-left corner
    ///     (`WindowExposure.regions`). Nil when all of it shows.
    package static func hidden(_ window: CGRect, visible regions: [CGRect]?) -> [CGRect] {
        guard let regions else { return [] }
        let local = CGRect(origin: .zero, size: window.size)
        let seen = regions.map { CGRect(x: $0.minX, y: window.height - $0.maxY, width: $0.width, height: $0.height) }
        return ScreenCensus.exposed(local, under: seen)
            .filter { $0.width > 0.5 && $0.height > 0.5 }
            .map { $0.offsetBy(dx: window.minX, dy: window.minY) }
    }

    /// What an app listed for one window, with no picture taken.
    ///
    /// 사용자 결정(2026-12-20): 창 안은 기본으로 손쉬운 사용으로 읽는다. Without
    /// pixels nothing is snapped to a drawn edge, so a container counts only
    /// when the app calls it a control; lines of writing are the ones the
    /// app measured.
    ///
    /// - Parameters:
    ///   - census: as `AXCensus.scan` returns it, in global points.
    ///   - bounds: the window in AppKit screen points.
    ///   - top: the top of the primary display in AppKit points.
    ///   - regions: what shows, relative to the window's bottom-left corner.
    package static func listed(_ census: Census, bounds: CGRect, top: CGFloat, visible regions: [CGRect]?)
        -> CensusReading
    {
        var census = census
        let window = global(bounds, top: top)
        let covers = hidden(window, visible: regions)
        if !covers.isEmpty { ScreenCensus.markCovered(&census, covers: covers) }
        return CensusReading(census, bounds: bounds, origin: window.origin)
    }
}
