import UIKit
import CoreText

/// Draws emoji without growing the keyboard's memory.
///
/// The system keeps a bitmap of every color emoji it draws for as long as the
/// font object lives, about 95 MB for the full set at label size, which is more
/// than iOS allows a keyboard. This draws with a private instance of the same
/// system font and replaces it often, which frees those bitmaps. If the font
/// file cannot be opened it draws smaller bitmaps with the shared font instead.
final class EmojiRenderer {
    private static let drawsPerFont = 120
    private var font: CTFont?
    private var draws = 0
    private let provider: CGDataProvider?
    private let scale: CGFloat
    let usesPrivateFont: Bool

    init(scale: CGFloat = UIScreen.main.scale, allowPrivateFont: Bool = true) {
        let shared = CTFontCreateWithName("AppleColorEmoji" as CFString, 32, nil)
        var provider: CGDataProvider?
        if allowPrivateFont, let url = CTFontCopyAttribute(shared, kCTFontURLAttribute) as? URL,
           let data = try? Data(contentsOf: url, options: .alwaysMapped), let opened = CGDataProvider(data: data as CFData),
           let test = CGFont(opened), test.numberOfGlyphs == CTFontGetGlyphCount(shared) {
            provider = opened
        }
        self.provider = provider
        usesPrivateFont = provider != nil
        // The shared font keeps what it draws; its next smaller bitmaps cost a third.
        self.scale = provider == nil ? min(scale, 2) : scale
    }

    private func currentFont() -> CTFont {
        if let font, draws < Self.drawsPerFont || !usesPrivateFont { return font }
        draws = 0
        let size = 31 * scale
        let next: CTFont
        if let provider, let graphics = CGFont(provider) { next = CTFontCreateWithGraphicsFont(graphics, size, nil, nil) }
        else { next = CTFontCreateWithName("AppleColorEmoji" as CFString, size, nil) }
        font = next
        return next
    }

    func image(for emoji: String) -> UIImage? {
        autoreleasepool {
            let font = currentFont()
            draws += 1
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: emoji, attributes: [.font: font]))
            let side = Int(40 * scale)
            guard let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            var ascent: CGFloat = 0, descent: CGFloat = 0
            let width = CTLineGetTypographicBounds(line, &ascent, &descent, nil)
            context.textPosition = CGPoint(x: (CGFloat(side) - CGFloat(width)) / 2, y: (CGFloat(side) - ascent - descent) / 2 + descent)
            CTLineDraw(line, context)
            return context.makeImage().map { UIImage(cgImage: $0, scale: scale, orientation: .up) }
        }
    }
}
