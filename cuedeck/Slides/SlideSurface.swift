import CoreGraphics
import Foundation
import SwiftUI

/// What lies under the blocks of a slide: its picture, or its background color if it has none.
nonisolated struct SlideSurface: Equatable {
    /// Path of the picture; the content behind a path never changes.
    var path: String?
    /// nil without a picture, and also if the picture is missing in the file.
    var data: Data?
    /// "#RRGGBB"; nil is black.
    var background: String?

    /// Compares paths instead of megabytes.
    static func == (a: Self, b: Self) -> Bool {
        a.path == b.path && a.background == b.background && (a.data == nil) == (b.data == nil)
    }

    var color: Color { background.flatMap(Color.init(hex:)) ?? .black }

    /// A tiny picture in the background color, so that slides without a picture fade like all others.
    @MainActor var colorImage: CGImage? {
        let size = (width: 16, height: 9)
        guard
            let context = CGContext(
                data: nil, width: size.width, height: size.height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return nil }
        context.setFillColor(NSColor(color).cgColor)
        context.fill(CGRect(x: 0, y: 0, width: size.width, height: size.height))
        return context.makeImage()
    }
}

nonisolated extension CuedeckDocument {
    func surface(of slide: Slide) -> SlideSurface {
        SlideSurface(path: slide.picture, data: picture(of: slide), background: slide.background?.color)
    }

    var surfaces: [SlideSurface] { project.slides.map(surface) }
}
