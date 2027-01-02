import AppKit
import ImageIO

/// Decoded pictures of image blocks. The content behind a media path never changes, so the path is the key.
nonisolated enum MediaImages {
    /// Enough for a picture that fills a 4K projector.
    private static let maxPixels = 3840

    nonisolated(unsafe) private static let cache: NSCache<NSString, CGImage> = {
        let cache = NSCache<NSString, CGImage>()
        cache.totalCostLimit = 800_000_000
        return cache
    }()

    static func image(_ path: String, data: Data?) -> CGImage? {
        if let image = cache.object(forKey: path as NSString) { return image }
        guard let data, let image = decode(data) else { return nil }
        cache.setObject(image, forKey: path as NSString, cost: image.width * image.height * 4)
        return image
    }

    /// Decodes a picture before it is shown.
    static func prepare(_ path: String, media: [String: Data]) {
        guard cache.object(forKey: path as NSString) == nil, let data = media[path] else { return }
        Task.detached(priority: .userInitiated) { _ = image(path, data: data) }
    }

    static func decode(_ data: Data) -> CGImage? {
        if SlideFormat(data) == .svg { return drawSVG(data) }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        // The thumbnail function also turns photos upright.
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true, kCGImageSourceThumbnailMaxPixelSize: maxPixels,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    private static func drawSVG(_ data: Data) -> CGImage? {
        guard let image = NSImage(data: data), image.size.width > 0, image.size.height > 0 else { return nil }
        let scale = min(CGFloat(maxPixels) / max(image.size.width, image.size.height), 8)
        let size = CGSize(width: (image.size.width * scale).rounded(), height: (image.size.height * scale).rounded())
        guard
            let context = CGContext(
                data: nil, width: max(Int(size.width), 1), height: max(Int(size.height), 1), bitsPerComponent: 8,
                bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        image.draw(in: CGRect(origin: .zero, size: size))
        NSGraphicsContext.restoreGraphicsState()
        return context.makeImage()
    }
}
