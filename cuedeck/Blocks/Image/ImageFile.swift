import AppKit
import ImageIO
import UniformTypeIdentifiers

/// A picture for an image block: SVG, PNG or JPEG. Other formats are converted, because browsers cannot show them all.
nonisolated struct ImageFile {
    let data: Data
    let ending: String
    /// In pixels, upright.
    let size: CGSize

    static let types: [UTType] = [.svg, .png, .jpeg, .heic, .tiff, .gif, .webP]

    init?(_ data: Data) {
        if let format = SlideFormat(data) {
            self.data = data
            ending = format.rawValue
        } else if data.starts(with: [0xFF, 0xD8, 0xFF]) {
            self.data = data
            ending = "jpg"
        } else if let (converted, ending) = Self.convert(data) {
            self.data = converted
            self.ending = ending
        } else {
            return nil
        }
        guard let size = Self.size(of: self.data), size.width > 0, size.height > 0 else { return nil }
        self.size = size
    }

    init?(url: URL) {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { return nil }
        self.init(data)
    }

    var path: String { MediaPath.path(for: data, ending: ending) }

    /// Large pictures are shown smaller, so that they fit on the slide.
    var defaultSize: CGSize {
        let slide = BlockFrame.slideSize
        let scale = min(slide.width * 0.8 / size.width, slide.height * 0.8 / size.height, 1)
        return CGSize(width: size.width * scale, height: size.height * scale)
    }

    static func size(of data: Data) -> CGSize? {
        if SlideFormat(data) == .svg { return NSImage(data: data)?.size }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let width = properties[kCGImagePropertyPixelWidth] as? Int,
            let height = properties[kCGImagePropertyPixelHeight] as? Int
        else { return nil }
        // Orientations from 5 on are turned by 90 degrees.
        let isTurned = (properties[kCGImagePropertyOrientation] as? Int ?? 1) >= 5
        return isTurned ? CGSize(width: height, height: width) : CGSize(width: width, height: height)
    }

    private static func convert(_ data: Data) -> (Data, String)? {
        guard let image = MediaImages.decode(data) else { return nil }
        let isOpaque = [.none, .noneSkipFirst, .noneSkipLast].contains(image.alphaInfo)
        let isPhoto = isOpaque && image.width * image.height > 1_000_000
        let type: UTType = isPhoto ? .jpeg : .png
        let result = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(result, type.identifier as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(
            destination, image, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        return CGImageDestinationFinalize(destination) ? (result as Data, isPhoto ? "jpg" : "png") : nil
    }
}

nonisolated extension ImageFile {
    /// Picture files, or a picture that was copied in another app.
    static func read(from pasteboard: NSPasteboard) -> [ImageFile] {
        let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]
        if let urls, !urls.isEmpty { return urls.compactMap(ImageFile.init(url:)) }
        let types = [NSPasteboard.PasteboardType(UTType.svg.identifier), .png, .init(UTType.jpeg.identifier), .tiff]
        return types.lazy.compactMap { pasteboard.data(forType: $0) }.compactMap { ImageFile($0) }.prefix(1).map { $0 }
    }
}
