import AppKit
import SwiftUI

/// Lines of a text block in slide pixels, independent of the size it is drawn at. Editor, projector, thumbnails and the
/// stored line breaks all use this.
struct TextLayout {
    private struct Line {
        var text: CTLine?
        var bullet: CTLine?
        var x: CGFloat
        var bulletX: CGFloat
        var baseline: CGFloat
        /// Counts the paragraphs with text.
        var part: Int
    }

    private var lines: [Line] = []
    private(set) var breaks: [Int] = []
    let size: CGSize
    /// Height of the text, which can be larger than the block.
    let textHeight: CGFloat

    static let defaultSize = 48.0
    static let defaultLineHeight = 120.0
    /// Distance from a bullet to its text, in font sizes.
    static let bulletIndent = 0.9

    init(_ block: Block) {
        // Only set while a text moves from one slide to another.
        let wrap = block[TextProperties.self].wrap
        let fixedBreaks = wrap?.isFixed == true ? wrap?.breaks : nil
        let properties = block[TextProperties.self]
        let style = properties.style
        let metrics = Metrics(style)
        size = CGSize(
            width: block.w / 100 * BlockFrame.slideSize.width, height: block.h / 100 * BlockFrame.slideSize.height)
        var top: CGFloat = 0
        var offset = 0
        var part = -1
        for paragraph in RichText(markup: properties.text ?? "").paragraphs {
            let text = NSMutableAttributedString()
            for run in paragraph.runs {
                text.append(NSAttributedString(string: run.text, attributes: metrics.attributes(run.style)))
            }
            if text.length > 0 { part += 1 }
            let indent = paragraph.isBullet ? metrics.indent : 0
            // Without the tolerance, rounding in the stored percentages could wrap a text that just fits.
            let available = max(size.width - indent, 1) + 0.01
            let typesetter = CTTypesetterCreateWithAttributedString(text)
            var start = 0
            repeat {
                var line = Line(x: indent, bulletX: 0, baseline: top + metrics.baseline, part: part)
                let isFirst = start == 0
                if text.length > 0 {
                    let count =
                        if let fixedBreaks {
                            (fixedBreaks.first { $0 > offset + start && $0 < offset + text.length }
                                ?? offset + text.length) - offset - start
                        } else {
                            max(CTTypesetterSuggestLineBreak(typesetter, start, available), 1)
                        }
                    let content = CTTypesetterCreateLine(typesetter, CFRange(location: start, length: count))
                    let width =
                        CTLineGetTypographicBounds(content, nil, nil, nil) - CTLineGetTrailingWhitespaceWidth(content)
                    line.text = content
                    line.x += Self.alignment(style.align) * (available - width)
                    if !isFirst { breaks.append(offset + start) }
                    start += count
                }
                if isFirst, paragraph.isBullet {
                    line.bullet = CTLineCreateWithAttributedString(
                        NSAttributedString(string: "•", attributes: metrics.attributes(RichText.Style())))
                    line.bulletX = line.x - indent
                }
                lines.append(line)
                top += metrics.lineHeight
            } while start < text.length
            offset += text.length + 1
        }
        textHeight = top
        let shift = Self.top(of: style, textHeight: textHeight, height: size.height)
        for index in lines.indices { lines[index].baseline += shift }
    }

    /// Where the text starts in the block.
    static func top(of style: TextStyle, textHeight: CGFloat, height: CGFloat) -> CGFloat {
        switch style.verticalAlign {
        case "middle": (height - textHeight) / 2
        case "bottom": height - textHeight
        default: 0
        }
    }

    private static func alignment(_ name: String?) -> CGFloat {
        switch name {
        case "center": 0.5
        case "right": 1
        default: 0
        }
    }

    /// Draws into a context whose origin is the block's top left corner, y going down.
    func draw(in context: CGContext, scale: CGFloat, part: Int? = nil) {
        context.saveGState()
        context.scaleBy(x: scale, y: scale)
        context.textMatrix = .identity
        for line in lines where part == nil || line.part == part {
            if let bullet = line.bullet { Self.draw(bullet, x: line.bulletX, baseline: line.baseline, in: context) }
            if let text = line.text { Self.draw(text, x: line.x, baseline: line.baseline, in: context) }
        }
        context.restoreGState()
    }

    /// Flips the context and not the text matrix, which would slant italic text the wrong way.
    private static func draw(_ line: CTLine, x: CGFloat, baseline: CGFloat, in context: CGContext) {
        context.saveGState()
        context.translateBy(x: x, y: baseline)
        context.scaleBy(x: 1, y: -1)
        context.textPosition = .zero
        CTLineDraw(line, context)
        context.restoreGState()
    }

    /// Measures of a text style, shared with the text editor on the slide.
    struct Metrics {
        let style: TextStyle
        let size: CGFloat
        let lineHeight: CGFloat
        /// From the top of a line; the font sits in the middle of the line, as in browsers.
        let baseline: CGFloat
        /// How far the font moves up compared to a line that puts all extra space above it.
        let baselineOffset: CGFloat
        var indent: CGFloat { size * TextLayout.bulletIndent }
        var kerning: CGFloat { size * (style.letterSpacing ?? 0) / 100 }

        init(_ style: TextStyle) {
            self.style = style
            size = max(style.size ?? TextLayout.defaultSize, 1)
            lineHeight = max(size * (style.lineHeight ?? TextLayout.defaultLineHeight) / 100, 1)
            let font = BlockFont.resolve(family: style.font, weight: style.weight, size: size)
            let (ascent, descent) = (CTFontGetAscent(font), CTFontGetDescent(font))
            baselineOffset = (lineHeight - ascent - descent) / 2
            baseline = baselineOffset + ascent
        }

        func font(_ run: RichText.Style) -> NSFont {
            let weight = run.isBold ? BlockFont.bolder(style.weight) : style.weight
            let font = BlockFont.resolve(family: style.font, weight: weight, size: size)
            return run.isItalic ? BlockFont.italic(font) : font
        }

        func color(_ run: RichText.Style) -> NSColor {
            NSColor((run.color ?? style.color).flatMap(Color.init(hex:)) ?? .white)
        }

        func attributes(_ run: RichText.Style) -> [NSAttributedString.Key: Any] {
            var attributes: [NSAttributedString.Key: Any] = [
                .font: font(run),
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): color(run).cgColor,
            ]
            // A spacing of 0 would turn off the font's own kerning.
            if kerning != 0 { attributes[.kern] = kerning }
            return attributes
        }
    }
}
