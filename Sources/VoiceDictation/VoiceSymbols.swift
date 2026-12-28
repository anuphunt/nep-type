import AppKit

/// The drawings shared by the input method's panel and the practice screen, on a 24-point grid.
public enum VoiceSymbol {
    case microphone, stop, busy, warning, lock

    /// `filled`: the microphone while speech is being heard.
    @MainActor public func draw(in rect: NSRect, color: NSColor, line: CGFloat, filled: Bool = false) {
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        // The grid has its origin at the top left.
        let move = NSAffineTransform()
        let flipped = NSGraphicsContext.current?.isFlipped == true
        move.translateX(by: rect.minX, yBy: flipped ? rect.minY : rect.maxY)
        move.scaleX(by: rect.width / 24, yBy: (flipped ? 1 : -1) * rect.height / 24)
        move.concat()
        color.setStroke()
        color.setFill()
        let path = NSBezierPath()
        (path.lineWidth, path.lineCapStyle, path.lineJoinStyle) = (line, .round, .round)
        switch self {
        case .microphone:
            let body = NSBezierPath(roundedRect: NSRect(x: 9, y: 3, width: 6, height: 11), xRadius: 3, yRadius: 3)
            if filled { body.fill() }
            path.append(body)
            path.move(to: NSPoint(x: 5, y: 11.5))
            path.appendArc(withCenter: NSPoint(x: 12, y: 11.5), radius: 7, startAngle: 180, endAngle: 0, clockwise: true)
            path.move(to: NSPoint(x: 12, y: 18.5))
            path.line(to: NSPoint(x: 12, y: 21))
        case .stop:
            NSBezierPath(roundedRect: NSRect(x: 4, y: 4, width: 16, height: 16), xRadius: 3, yRadius: 3).fill()
            return
        case .busy:
            color.withAlphaComponent(0.25).setStroke()
            let ring = NSBezierPath(ovalIn: NSRect(x: 3, y: 3, width: 18, height: 18))
            ring.lineWidth = line
            ring.stroke()
            color.setStroke()
            path.appendArc(withCenter: NSPoint(x: 12, y: 12), radius: 9, startAngle: 270, endAngle: 360)
        case .warning:
            path.appendOval(in: NSRect(x: 3, y: 3, width: 18, height: 18))
            path.move(to: NSPoint(x: 12, y: 7.5))
            path.line(to: NSPoint(x: 12, y: 13))
            path.move(to: NSPoint(x: 12, y: 16.4))
            path.line(to: NSPoint(x: 12, y: 16.5))
        case .lock:
            path.appendRoundedRect(NSRect(x: 5, y: 11, width: 14, height: 9), xRadius: 2, yRadius: 2)
            path.move(to: NSPoint(x: 8, y: 11))
            path.line(to: NSPoint(x: 8, y: 8))
            path.appendArc(withCenter: NSPoint(x: 12, y: 8), radius: 4, startAngle: 180, endAngle: 0)
            path.line(to: NSPoint(x: 16, y: 11))
        }
        path.stroke()
    }
}

extension NSColor {
    public convenience init(voice hex: Int) {
        self.init(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
}
extension NSAttributedString {
    /// One text with the line height of the approved drawings.
    public static func voice(_ text: String, size: CGFloat, line: CGFloat, weight: NSFont.Weight = .regular, color: NSColor,
                             alignment: NSTextAlignment = .left) -> NSAttributedString {
        let font = NSFont.systemFont(ofSize: size, weight: weight), style = NSMutableParagraphStyle()
        (style.minimumLineHeight, style.maximumLineHeight, style.alignment) = (line, line, alignment)
        let offset = (line - (font.ascender - font.descender)) / 2
        return NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color, .paragraphStyle: style, .baselineOffset: offset])
    }
}
