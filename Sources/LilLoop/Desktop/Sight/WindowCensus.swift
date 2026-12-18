import AppKit
import LoopCensus
import LoopCore
@preconcurrency import ScreenCaptureKit

/// One picture of one window, read two ways.
///
/// The contrast detector looks at a reduced copy and finds filled shapes,
/// photographs and regions of writing. The census looks at every pixel of
/// the display's own resolution and measures each drawn side, each rule
/// and each line of writing. Their findings are joined; where both found
/// the same thing the measured edge is the one that is kept.
///
/// The picture stays in memory for the length of this call. Nothing in it
/// is recognized as a character, and only rectangles are returned.
enum WindowCensus {
    struct Geometry: Sendable {
        let layout: ScreenLayout
        let reading: CensusReading?
        /// Seconds spent measuring, without the capture.
        var seconds = 0.0

        func landmarks(source: Int32 = 0, number: UInt32? = nil) -> Landmarks {
            reading?.landmarks(joining: layout, source: source, number: number)
                ?? layout.landmarks(source: source, number: number)
        }
    }

    enum Failure: Error { case changed }

    /// The most pixels along one side of a capture.
    static let longest: CGFloat = 4096

    /// Both readings of a picture that is already at hand.
    static func read(_ image: CGImage, bounds: CGRect, exposure: WindowExposure? = nil) throws -> Geometry {
        let began = ProcessInfo.processInfo.systemUptime
        let layout = try SurfaceDetector.read(image, bounds: bounds, platforms: true, exposure: exposure)
        try Task.checkCancellation()
        let reading = CensusReading.pixels(image, bounds: bounds, visible: exposure?.regions)
        return Geometry(layout: layout, reading: reading, seconds: ProcessInfo.processInfo.systemUptime - began)
    }

    /// Capture the window at the resolution of its display and read it.
    @available(macOS 15.2, *)
    static func scan(_ filter: SCContentFilter, rect: CGRect, exposure: WindowExposure? = nil) async throws
        -> Geometry
    {
        let configuration = SCStreamConfiguration()
        configuration.showsCursor = false
        configuration.includeChildWindows = false
        configuration.ignoreShadowsSingleWindow = true
        configuration.capturesAudio = false
        let native = max(1, min(3, CGFloat(filter.pointPixelScale)))
        let k = min(native, longest / max(rect.width, rect.height))
        configuration.width = Int((rect.width * k).rounded())
        configuration.height = Int((rect.height * k).rounded())
        guard configuration.width >= 60, configuration.height >= 60 else { throw Failure.changed }
        let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration)
        try Task.checkCancellation()
        guard image.width == configuration.width, image.height == configuration.height else { throw Failure.changed }
        // The two readings do not wait for each other: a character let go
        // over a window that has not been read yet is held for a third of
        // a second at most.
        let surface = Task.detached(priority: .userInitiated) {
            try SurfaceDetector.read(image, bounds: rect, platforms: true, exposure: exposure)
        }
        let census = Task.detached(priority: .userInitiated) {
            CensusReading.pixels(image, bounds: rect, visible: exposure?.regions)
        }
        let began = ProcessInfo.processInfo.systemUptime
        return try await withTaskCancellationHandler {
            let layout = try await surface.value
            let reading = await census.value
            try Task.checkCancellation()
            return Geometry(layout: layout, reading: reading, seconds: ProcessInfo.processInfo.systemUptime - began)
        } onCancel: {
            surface.cancel()
            census.cancel()
        }
    }
}
