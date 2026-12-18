import CoreGraphics
import Foundation
@preconcurrency import ScreenCaptureKit

/// One still, measured in memory and dropped. No stream is kept open and no
/// image is written anywhere.
public enum Capture {
    public enum Failure: Error { case permission, window, image }

    public struct Timing: Sendable {
        public var list = 0.0
        public var shot = 0.0
        public var grey = 0.0
    }

    private static func configuration(width: CGFloat, height: CGFloat, scale: CGFloat) -> SCStreamConfiguration {
        let configuration = SCStreamConfiguration()
        configuration.showsCursor = false
        configuration.ignoreShadowsSingleWindow = true
        configuration.capturesAudio = false
        configuration.width = Int((width * scale).rounded())
        configuration.height = Int((height * scale).rounded())
        return configuration
    }

    /// One window, whether or not something lies over it.
    public static func window(_ number: CGWindowID, frame: CGRect) async throws -> (Raster, Timing) {
        guard CGPreflightScreenCaptureAccess() else { throw Failure.permission }
        var timing = Timing()
        var mark = ProcessInfo.processInfo.systemUptime
        let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
        guard let window = content.windows.first(where: { $0.windowID == number }) else { throw Failure.window }
        timing.list = ProcessInfo.processInfo.systemUptime - mark
        mark = ProcessInfo.processInfo.systemUptime
        let filter = SCContentFilter(desktopIndependentWindow: window)
        let image = try await SCScreenshotManager.captureImage(
            contentFilter: filter,
            configuration: configuration(
                width: frame.width, height: frame.height, scale: CGFloat(filter.pointPixelScale)))
        timing.shot = ProcessInfo.processInfo.systemUptime - mark
        mark = ProcessInfo.processInfo.systemUptime
        guard let raster = Raster(image, frame: frame) else { throw Failure.image }
        timing.grey = ProcessInfo.processInfo.systemUptime - mark
        return (raster, timing)
    }

    /// The whole main display as it is composited, without the windows of
    /// `excluding` (the character's own panel, for one). With `part`, only
    /// that much of it: the one window that changed, say.
    public static func display(excluding pids: Set<pid_t> = [], part: CGRect? = nil) async throws -> (Raster, Timing) {
        guard CGPreflightScreenCaptureAccess() else { throw Failure.permission }
        var timing = Timing()
        var mark = ProcessInfo.processInfo.systemUptime
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        let main = CGMainDisplayID()
        guard let display = content.displays.first(where: { $0.displayID == main }) ?? content.displays.first else {
            throw Failure.window
        }
        timing.list = ProcessInfo.processInfo.systemUptime - mark
        mark = ProcessInfo.processInfo.systemUptime
        let hidden = content.windows.filter { pids.contains($0.owningApplication?.processID ?? -1) }
        let filter = SCContentFilter(display: display, excludingWindows: hidden)
        let whole = CGDisplayBounds(display.displayID)
        let frame = part.map { $0.intersection(whole).integral } ?? whole
        guard !frame.isNull, frame.width >= 4, frame.height >= 4 else { throw Failure.window }
        let setup = configuration(width: frame.width, height: frame.height, scale: CGFloat(filter.pointPixelScale))
        if part != nil {
            // The source rectangle is in the display's own points.
            setup.sourceRect = frame.offsetBy(dx: -whole.minX, dy: -whole.minY)
        }
        let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: setup)
        timing.shot = ProcessInfo.processInfo.systemUptime - mark
        mark = ProcessInfo.processInfo.systemUptime
        guard let raster = Raster(image, frame: frame) else { throw Failure.image }
        timing.grey = ProcessInfo.processInfo.systemUptime - mark
        return (raster, timing)
    }
}
