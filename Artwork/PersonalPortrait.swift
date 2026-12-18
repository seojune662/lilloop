import Foundation
import CoreGraphics
import CoreImage
import UniformTypeIdentifiers
import ImageIO
import Vision
import LoopCore

/// A still frame from a file explicitly chosen through the file importer.
/// The source path and EXIF are discarded. Family scenes retain the setting.
package struct PersonalPortrait: Sendable {
    package let id: UUID
    package let image: CGImage
    package let png: Data

    package enum Error: LocalizedError {
        case invalid, noSubject, tooSmall
        package var errorDescription: String? {
            switch self {
            case .invalid: "사진을 열 수 없어요. JPEG, HEIC 또는 투명 PNG를 골라 주세요."
            case .noSubject: "배경을 분리하기 어려워요. 한 사람이 잘 보이는 사진이나 투명 PNG를 골라 주세요."
            case .tooSmall: "인물이 너무 작아요. 더 크게 찍힌 사진을 골라 주세요."
            }
        }
    }

    package static func restore(id: UUID, png: Data) throws -> Self {
        guard let source = CGImageSourceCreateWithData(png as CFData, nil),
            let type = CGImageSourceGetType(source), type as String == UTType.png.identifier,
            let image = thumbnail(source)
        else { throw Error.invalid }
        return Self(id: id, image: image, png: png)
    }

    private static func thumbnail(_ source: CGImageSource) -> CGImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 960,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    /// Called off the main thread. A transparent cutout needs no recognition.
    package static func read(_ url: URL, removeBackground: Bool = true) throws -> Self {
        guard url.isFileURL, let input = CGImageSourceCreateWithURL(url as CFURL, nil),
            let original = thumbnail(input)
        else { throw Error.invalid }
        guard min(original.width, original.height) >= 48 else { throw Error.tooSmall }
        let picture: CGImage
        if !removeBackground {
            picture = original
        } else if let existing = try transparentSubject(original) {
            picture = existing
        } else {
            try Task.checkCancellation()
            let handler = VNImageRequestHandler(cgImage: original, options: [:])
            let request = VNGenerateForegroundInstanceMaskRequest()
            do {
                try handler.perform([request])
                guard let result = request.results?.first, !result.allInstances.isEmpty else { throw Error.noSubject }
                let buffer = try result.generateMaskedImage(
                    ofInstances: result.allInstances, from: handler, croppedToInstancesExtent: true)
                let input = CIImage(cvPixelBuffer: buffer)
                guard
                    let cutout = CIContext(options: [.cacheIntermediates: false]).createCGImage(
                        input, from: input.extent),
                    let subject = try transparentSubject(cutout)
                else { throw Error.noSubject }
                picture = subject
            } catch { throw Error.noSubject }
        }
        try Task.checkCancellation()
        guard min(picture.width, picture.height) >= 48 else { throw Error.tooSmall }
        // Redraw to a clean surface so invisible source pixels, orientation
        // and embedded metadata cannot survive the PNG encoding.
        guard
            let surface = CGContext(
                data: nil, width: picture.width, height: picture.height, bitsPerComponent: 8,
                bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw Error.invalid }
        surface.draw(picture, in: CGRect(x: 0, y: 0, width: picture.width, height: picture.height))
        let bytes = NSMutableData()
        guard let clean = surface.makeImage(),
            let output = CGImageDestinationCreateWithData(bytes, UTType.png.identifier as CFString, 1, nil)
        else { throw Error.invalid }
        CGImageDestinationAddImage(output, clean, nil)
        guard CGImageDestinationFinalize(output) else { throw Error.invalid }
        return Self(id: UUID(), image: clean, png: bytes as Data)
    }

    private static func transparentSubject(_ image: CGImage) throws -> CGImage? {
        guard [.first, .last, .premultipliedFirst, .premultipliedLast, .alphaOnly].contains(image.alphaInfo)
        else { return nil }
        let w = image.width, h = image.height
        guard
            let context = CGContext(
                data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: nil,
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.alphaOnly.rawValue)),
            let pointer = context.data?.assumingMemoryBound(to: UInt8.self)
        else { throw Error.invalid }
        context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        var transparent = 0, left = w, top = h, right = 0, bottom = 0
        for y in 0..<h {
            for x in 0..<w {
                let alpha = pointer[y * w + x]
                if alpha < 16 { transparent += 1 }
                if alpha > 30 { left = min(x, left); right = max(x, right); top = min(y, top); bottom = max(y, bottom) }
            }
        }
        if transparent < w * h / 100 { return nil }
        guard left < right, top < bottom else { throw Error.noSubject }
        return image.cropping(to: CGRect(x: left, y: top, width: right - left + 1, height: bottom - top + 1))
    }
}

package struct PersonalAlbum: Sendable {
    package var selection: PortraitSelection
    package private(set) var pictures: [Stage: PersonalPortrait] = [:]
    package private(set) var snapshots: [FamilyMoment: PersonalPortrait] = [:]

    package init(saved: PortraitSelection? = nil, store: LocalStore? = nil) {
        selection = saved ?? PortraitSelection()
        guard let store else { return }
        for (stage, id) in selection.ids {
            pictures[stage] = try? PersonalPortrait.restore(id: id, png: store.portraitData(id))
        }
        for (event, id) in selection.family ?? [:] {
            snapshots[event] = try? PersonalPortrait.restore(id: id, png: store.portraitData(id))
        }
    }
    package var index: PortraitSelection? { selection.fileIDs.isEmpty ? nil : selection }
    package func desktop(_ stage: Stage) -> CGImage? { selection.desktop ? pictures[stage]?.image : nil }
    package mutating func set(_ picture: PersonalPortrait?, at stage: Stage) {
        selection.ids[stage] = picture?.id
        pictures[stage] = picture
        if selection.ids.isEmpty { selection.desktop = false }
    }
    package mutating func setSnapshot(_ picture: PersonalPortrait?, for event: FamilyMoment) {
        var ids = selection.family ?? [:]
        ids[event] = picture?.id
        selection.family = ids.isEmpty ? nil : ids
        snapshots[event] = picture
    }

    @discardableResult
    package func commit(game: Game, to store: LocalStore, replacing old: PortraitSelection?) throws -> Bool {
        let existing = Set(old?.fileIDs ?? [])
        var data: [UUID: Data] = [:]
        let images = Array(pictures.values) + Array(snapshots.values)
        for image in images where !existing.contains(image.id) { data[image.id] = image.png }
        return try store.saveProfile(game, replacing: old, additions: data)
    }
}
