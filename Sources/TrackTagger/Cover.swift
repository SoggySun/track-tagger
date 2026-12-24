import AppKit
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

/// Cover pictures, always decoded no larger than they're needed.
enum Cover {
    static func image(_ data: Data, fitting size: Int) -> CGImage? {
        CGImageSourceCreateWithData(data as CFData, nil).flatMap { image($0, fitting: size) }
    }

    private static func image(_ source: CGImageSource, fitting size: Int) -> CGImage? {
        CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: size, kCGImageSourceShouldCacheImmediately: true,
        ] as CFDictionary)
    }

    /// Any picture macOS can read, as a JPEG of at most 1400 pixels. nil if it isn't a picture.
    static func prepare(_ data: Data, square: Bool = false) -> Data? {
        guard var picture = image(data, fitting: 1400) else { return nil }
        if square, picture.width != picture.height {
            let side = min(picture.width, picture.height)
            picture = picture.cropping(to: CGRect(x: (picture.width - side) / 2, y: (picture.height - side) / 2, width: side, height: side)) ?? picture
        }
        // JPEG has no transparency: without a white page behind it, clear areas turn black.
        guard let page = CGContext(data: nil, width: picture.width, height: picture.height, bitsPerComponent: 8, bytesPerRow: 0,
                                   space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        let frame = CGRect(x: 0, y: 0, width: picture.width, height: picture.height)
        page.setFillColor(.white)
        page.fill(frame)
        page.draw(picture, in: frame)
        let result = NSMutableData()
        guard let flat = page.makeImage(),
              let file = CGImageDestinationCreateWithData(result, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(file, flat, [kCGImageDestinationLossyCompressionQuality: 0.92] as CFDictionary)
        return CGImageDestinationFinalize(file) ? result as Data : nil
    }

    /// Nine colours, from the picture's top left to its bottom right, a little richer than they are.
    static func palette(_ picture: CGImage) -> [Color]? {
        guard let page = CGContext(data: nil, width: 3, height: 3, bitsPerComponent: 8, bytesPerRow: 12,
                                   space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        page.interpolationQuality = .high
        page.draw(picture, in: CGRect(x: 0, y: 0, width: 3, height: 3))
        guard let bytes = page.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        return (0..<9).map { i in
            let color = NSColor(srgbRed: Double(bytes[i * 4]) / 255, green: Double(bytes[i * 4 + 1]) / 255, blue: Double(bytes[i * 4 + 2]) / 255, alpha: 1)
            return Color(hue: color.hueComponent, saturation: min(color.saturationComponent * 1.3, 0.95), brightness: min(max(color.brightnessComponent, 0.22), 0.96))
        }
    }

    /// The sleeve of a song without a cover. Each song keeps its own colours.
    static func sleeve(_ name: String) -> [Color] {
        sleeve(name.utf8.reduce(7) { ($0 &* 31 &+ Int($1)) & 0xFFFF } / 7)
    }

    static func sleeve(_ number: Int) -> [Color] {
        let hues = [(0.04, 0.95), (0.58, 0.72), (0.45, 0.55), (0.92, 0.80), (0.12, 0.02), (0.70, 0.60), (0.35, 0.48), (0.99, 0.08)]
        let (from, to) = hues[number % hues.count]
        return (0..<9).map { i in
            let step = Double(i / 3 + i % 3) / 4
            return Color(hue: step < 0.5 ? from : to, saturation: 0.62 + 0.2 * step, brightness: 0.96 - 0.3 * step)
        }
    }
}
