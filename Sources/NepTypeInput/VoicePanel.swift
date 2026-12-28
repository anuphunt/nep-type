#if NEPTYPE_VOICE
import AppKit
import VoiceDictation

/// The floating panel of voice typing. It never takes focus or mouse events. The words in it are
/// only shown: nothing here writes to the document.
@MainActor final class VoicePanel: VoiceDisplay {
    /// What a state looks like, apart from the drawing.
    struct Content: Equatable {
        /// The line with the microphone symbol, the Beta tag and the keys.
        var microphone = false, speech = false
        var text = "", pending = "", asHeard = false
        var isEmpty: Bool { !microphone && text.isEmpty && pending.isEmpty && !asHeard }
    }
    nonisolated static func content(_ state: VoicePanelState, asHeard: Bool) -> Content {
        switch state {
        case .hidden: return Content(asHeard: asHeard)
        case .notice(let text): return Content(text: text, asHeard: asHeard)
        case .writing(let microphone): return Content(microphone: microphone, text: VoiceWording.writing, asHeard: asHeard)
        case .listening(let words, let speech):
            let none = words.committed.isEmpty && words.pending.isEmpty
            let joins = !words.committed.isEmpty && !words.pending.isEmpty && words.committed.last != " " && words.pending.first != " "
            return Content(microphone: true, speech: speech, text: none ? VoiceWording.listening : words.committed + (joins ? " " : ""),
                           pending: words.pending, asHeard: asHeard)
        }
    }

    private(set) var content = Content()
    private var window: NSPanel?
    private let view = VoicePanelView()
    private var caret = NSRect.zero
    private weak var host: NepTypeInputController?

    var isVisible: Bool { window?.isVisible ?? false }

    func show(_ state: VoicePanelState, asHeard: Bool, host: VoiceHost?) {
        let next = Self.content(state, asHeard: asHeard)
        guard !next.isEmpty else { close(); return }
        if !SharedPanel.covered { SharedPanel.covered = true; SharedPanel.hide() }
        // The caret moves with each phrase, not with each word shown here.
        let moved = content.isEmpty || next.microphone != content.microphone || (next.text == VoiceWording.writing) != (content.text == VoiceWording.writing)
        if let host = host as? NepTypeInputController { self.host = host }
        if moved { caret = self.host?.voiceCaret ?? .zero }
        guard moved || next != content else { return }
        content = next
        view.content = next
        let window = window ?? makeWindow()
        let size = view.fittingSize
        window.setContentSize(size)
        window.setFrameOrigin(Self.origin(size: size, caret: caret, screens: NSScreen.screens.map(\.visibleFrame),
                                          main: NSScreen.main?.visibleFrame ?? .zero))
        window.orderFrontRegardless()
    }

    private func close() {
        content = Content()
        window?.orderOut(nil)
        guard SharedPanel.covered else { return }
        SharedPanel.covered = false
        host?.voicePanelClosed()
        host = nil
    }

    private func makeWindow() -> NSPanel {
        let panel = NSPanel(contentRect: NSRect(origin: .zero, size: view.fittingSize), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.contentView = view
        window = panel
        return panel
    }

    /// Under the caret, above it without room below, or at the bottom centre of the main screen
    /// when the app does not say where the caret is.
    nonisolated static func origin(size: NSSize, caret: NSRect, screens: [NSRect], main: NSRect) -> NSPoint {
        guard caret != .zero, let screen = screens.first(where: { $0.insetBy(dx: -1, dy: -40).contains(NSPoint(x: caret.minX, y: caret.midY)) }) else {
            return NSPoint(x: main.midX - size.width / 2, y: main.minY + 40)
        }
        var origin = NSPoint(x: caret.minX, y: caret.minY - size.height - 6)
        if origin.y < screen.minY { origin.y = caret.maxY + 6 }
        origin.x = max(screen.minX, min(origin.x, screen.maxX - size.width))
        return origin
    }

    func announce(_ text: String) {
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }
}

/// Draws the panel in the measures of the approved mockup, light and dark.
@MainActor final class VoicePanelView: NSView {
    private enum Paint {
        static func pair(_ light: Int, _ dark: Int) -> NSColor {
            NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? NSColor(voice: dark) : NSColor(voice: light) }
        }
        static let back = pair(0xF4F4F4, 0x323232), border = pair(0xBDBDBD, 0x555555), text = pair(0x1D1D1D, 0xF0F0F0)
        static let dim = pair(0x5F5F5F, 0xB8B8B8), keys = pair(0x555555, 0xB8B8B8), tag = pair(0xD9D9D9, 0x474747), tagText = pair(0x333333, 0xE8E8E8)
    }
    private static let width: CGFloat = 340, side: CGFloat = 11, top: CGFloat = 8, gap: CGFloat = 5
    var content = VoicePanel.Content() { didSet { lines = Self.lines(content); needsDisplay = true } }
    private var lines: [NSAttributedString] = []
    override var isFlipped: Bool { true }

    private static func height(_ line: NSAttributedString) -> CGFloat {
        ceil(line.boundingRect(with: NSSize(width: width - 2 * side, height: 10_000), options: [.usesLineFragmentOrigin]).height)
    }
    /// Words so far keep their last two lines; a notice is shown whole.
    static func lines(_ content: VoicePanel.Content) -> [NSAttributedString] {
        var result: [NSAttributedString] = []
        if !(content.text + content.pending).isEmpty {
            func line(_ text: String, _ pending: String) -> NSAttributedString {
                let line = NSMutableAttributedString(attributedString: .voice(text, size: 13, line: 20, color: Paint.text))
                line.append(.voice(pending, size: 13, line: 20, color: Paint.dim))
                return line
            }
            var text = content.text, pending = content.pending
            if content.microphone {
                func cut(_ value: String) -> String { value.firstIndex(of: " ").map { String(value[value.index(after: $0)...]) } ?? "" }
                if text.count > 200 { text = cut(String(text.suffix(200))) }
                while height(line(text, pending)) > 40, !(text + pending).isEmpty { if text.isEmpty { pending = cut(pending) } else { text = cut(text) } }
            }
            result.append(line(text, pending))
        }
        if content.asHeard { result.append(.voice(VoiceWording.asHeard, size: 13, line: 20, color: Paint.text)) }
        return result
    }

    override var fittingSize: NSSize {
        let heights = (content.microphone ? [16] : []) + lines.map(Self.height)
        return NSSize(width: Self.width, height: heights.reduce(0, +) + Self.gap * CGFloat(max(0, heights.count - 1)) + 2 * Self.top)
    }

    override func draw(_ dirtyRect: NSRect) {
        let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 6, yRadius: 6)
        Paint.back.setFill()
        shape.fill()
        Paint.border.setStroke()
        shape.stroke()
        var y = Self.top
        if content.microphone {
            VoiceSymbol.microphone.draw(in: NSRect(x: Self.side, y: y + 1, width: 14, height: 14), color: Paint.text, line: 2, filled: content.speech)
            let beta = NSAttributedString.voice(VoiceWording.beta, size: 11, line: 16, weight: .semibold, color: Paint.tagText)
            let tag = NSRect(x: Self.side + 22, y: y, width: ceil(beta.size().width) + 12, height: 16)
            Paint.tag.setFill()
            NSBezierPath(roundedRect: tag, xRadius: 4, yRadius: 4).fill()
            beta.draw(in: tag.insetBy(dx: 6, dy: 0))
            let keys = NSAttributedString.voice(VoiceWording.keys, size: 11, line: 16, color: Paint.keys)
            let width = ceil(keys.size().width)
            keys.draw(in: NSRect(x: bounds.maxX - Self.side - width, y: y, width: width, height: 16))
            y += 16 + Self.gap
        }
        for line in lines {
            let height = Self.height(line)
            line.draw(with: NSRect(x: Self.side, y: y, width: Self.width - 2 * Self.side, height: height), options: [.usesLineFragmentOrigin])
            y += height + Self.gap
        }
    }
}
#endif
