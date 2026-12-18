import AppKit

struct ShortcutHintRow: Equatable {
    let keys: [String]
    let text: String
}

@MainActor
final class ShortcutHints {
    private static var instance: ShortcutHints?
    static var shared: ShortcutHints {
        if let instance { return instance }
        let created = ShortcutHints()
        instance = created
        return created
    }
    static func hideIfNeeded() { instance?.hide() }
    static func hideHintIfNeeded() { instance?.hideHint() }

    nonisolated static let buttonSide: CGFloat = 22
    nonisolated static let buttonGap: CGFloat = 4
    nonisolated static let edgeMargin: CGFloat = 4
    nonisolated static let hintGap: CGFloat = 8
    nonisolated static let hintMargin: CGFloat = 6

    private let buttonWindow: HintWindow
    private let buttonBackdrop: NSVisualEffectView
    private let button: HintButton
    private let hintWindow: HintWindow
    private let effect: NSVisualEffectView
    private let hintView: HintPanelView
    private var rowFrame = NSRect.zero
    private var currentMode = ""
    private var currentStop = false
    private var hintVisible = false
    private var hideToken = 0

    private init() {
        let side = Self.buttonSide
        buttonWindow = HintWindow(contentRect: NSRect(x: 0, y: 0, width: side, height: side),
                                  styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        buttonWindow.isOpaque = false
        buttonWindow.backgroundColor = .clear
        buttonWindow.hasShadow = false
        buttonWindow.level = .popUpMenu
        buttonWindow.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        buttonWindow.hidesOnDeactivate = false
        buttonBackdrop = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: side, height: side))
        buttonBackdrop.material = .popover
        buttonBackdrop.state = .active
        buttonBackdrop.wantsLayer = true
        buttonBackdrop.layer?.cornerRadius = side / 2
        buttonBackdrop.layer?.masksToBounds = true
        button = HintButton(frame: NSRect(x: 0, y: 0, width: side, height: side))
        button.isBordered = false
        button.imagePosition = .imageOnly
        button.imageScaling = .scaleProportionallyDown
        button.image = NSImage(systemSymbolName: "info.circle", accessibilityDescription: "Shortcut hints")?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 13, weight: .regular))
        button.contentTintColor = .secondaryLabelColor
        button.toolTip = "Shortcut hints"
        button.setAccessibilityLabel("Shortcut hints")
        buttonBackdrop.addSubview(button)
        buttonWindow.contentView = buttonBackdrop

        hintWindow = HintWindow(contentRect: NSRect(x: 0, y: 0, width: 260, height: 120),
                                styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        hintWindow.isOpaque = false
        hintWindow.backgroundColor = .clear
        hintWindow.hasShadow = true
        hintWindow.level = .popUpMenu
        hintWindow.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        hintWindow.ignoresMouseEvents = true
        hintWindow.hidesOnDeactivate = false
        effect = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: 260, height: 120))
        effect.material = .popover
        effect.state = .active
        effect.wantsLayer = true
        effect.layer?.cornerRadius = 12
        effect.layer?.masksToBounds = true
        effect.layer?.borderWidth = 0.5
        hintView = HintPanelView(frame: NSRect(x: 0, y: 0, width: 260, height: 120))
        effect.addSubview(hintView)
        hintWindow.contentView = effect
        button.target = self
        button.action = #selector(toggleHint)
    }

    func update(rowFrame: NSRect, mode: String, stop: Bool, appearance: NSAppearance? = nil) {
        guard rowFrame.width > 0, rowFrame.height > 0,
              let screen = Self.visibleScreen(for: rowFrame) else {
            hide()
            return
        }
        self.rowFrame = rowFrame
        let resolved = appearance ?? NSApp.effectiveAppearance
        buttonWindow.appearance = resolved
        hintWindow.appearance = resolved
        resolved.performAsCurrentDrawingAppearance {
            effect.layer?.borderColor = NSColor.separatorColor.withAlphaComponent(0.35).cgColor
        }
        currentMode = mode
        currentStop = stop
        hideHint()
        buttonWindow.setFrameOrigin(Self.buttonOrigin(rowFrame: rowFrame, screen: screen))
        buttonWindow.orderFrontRegardless()
    }

    func hide() {
        hideHint()
        button.resetHover()
        buttonWindow.orderOut(nil)
    }

    func hideHint() {
        guard hintVisible else { return }
        hintVisible = false
        hideToken &+= 1
        hintWindow.orderOut(nil)
    }

    var isButtonVisible: Bool { buttonWindow.isVisible }
    var isHintVisible: Bool { hintVisible && hintWindow.isVisible }
    var buttonFrame: NSRect { buttonWindow.frame }
    func toggleHintForCheck() { toggleHint() }

    private static func visibleScreen(for rect: NSRect) -> NSRect? {
        let screens = NSScreen.screens
        guard let index = bestScreenIndex(for: rect, frames: screens.map(\.frame)) else { return nil }
        return screens[index].visibleFrame
    }

    nonisolated static func bestScreenIndex(for rect: NSRect, frames: [NSRect]) -> Int? {
        var best: (index: Int, area: CGFloat)?
        for (index, frame) in frames.enumerated() {
            let overlap = frame.intersection(rect)
            guard !overlap.isNull, overlap.width > 0, overlap.height > 0 else { continue }
            let area = overlap.width * overlap.height
            if best == nil || area > best!.area { best = (index, area) }
        }
        return best?.index
    }

    nonisolated static func buttonOrigin(rowFrame: NSRect, screen: NSRect) -> NSPoint {
        let side = buttonSide
        let x: CGFloat
        if rowFrame.maxX + buttonGap + side <= screen.maxX - edgeMargin {
            x = rowFrame.maxX + buttonGap
        } else if rowFrame.minX - buttonGap - side >= screen.minX + edgeMargin {
            x = rowFrame.minX - buttonGap - side
        } else {
            x = min(max(rowFrame.maxX + buttonGap, screen.minX + edgeMargin), screen.maxX - side - edgeMargin)
        }
        let y = min(max(rowFrame.midY - side / 2, screen.minY + edgeMargin), screen.maxY - side - edgeMargin)
        return NSPoint(x: x, y: y)
    }

    nonisolated static func hintOrigin(rowFrame: NSRect, size: NSSize, screen: NSRect) -> NSPoint {
        var origin = NSPoint(x: rowFrame.minX, y: rowFrame.minY - size.height - hintGap)
        if origin.y < screen.minY + hintMargin { origin.y = rowFrame.maxY + hintGap }
        origin.x = min(max(origin.x, screen.minX + hintMargin), screen.maxX - size.width - hintMargin)
        origin.y = min(max(origin.y, screen.minY + hintMargin), screen.maxY - size.height - hintMargin)
        return origin
    }

    @objc private func toggleHint() {
        if hintVisible { hideHint(); return }
        showHint()
    }

    private func showHint() {
        guard rowFrame.width > 0, rowFrame.height > 0,
              let screen = Self.visibleScreen(for: rowFrame) else { return }
        let rows = ShortcutHints.rows(stop: currentStop)
        let size = HintPanelView.panelSize(mode: currentMode, rows: rows)
        hintView.frame = NSRect(origin: .zero, size: size)
        hintView.configure(mode: currentMode, rows: rows)
        hintView.needsDisplay = true
        hintWindow.setContentSize(size)
        effect.frame = NSRect(origin: .zero, size: size)
        hintWindow.setFrameOrigin(Self.hintOrigin(rowFrame: rowFrame, size: size, screen: screen))
        hintWindow.orderFrontRegardless()
        hintVisible = true
        hideToken &+= 1
        let token = hideToken
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in
            MainActor.assumeIsolated { if self?.hideToken == token { self?.hideHint() } }
        }
    }

    nonisolated static func rows(stop: Bool) -> [ShortcutHintRow] {
        if stop {
            return [
                ShortcutHintRow(keys: ["Tab"], text: "Swap । and ."),
                ShortcutHintRow(keys: ["Esc"], text: "Close"),
            ]
        }
        return [
            ShortcutHintRow(keys: ["Tab", "⇧Tab"], text: "Next / previous word"),
            ShortcutHintRow(keys: ["Space", "Return"], text: "Pick highlighted word"),
            ShortcutHintRow(keys: ["Esc"], text: "Keep Roman letters"),
        ]
    }
}

private final class HintButton: NSButton {
    private var hover = false
    private var hoverArea: NSTrackingArea?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverArea { removeTrackingArea(hoverArea) }
        let area = NSTrackingArea(rect: bounds,
                                  options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        hoverArea = area
    }

    override func viewDidHide() {
        super.viewDidHide()
        resetHover()
    }

    override func mouseEntered(with event: NSEvent) {
        hover = true
        contentTintColor = .labelColor
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        resetHover()
    }

    func resetHover() {
        hover = false
        contentTintColor = .secondaryLabelColor
        needsDisplay = true
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .pointingHand)
    }

    override func draw(_ dirtyRect: NSRect) {
        if hover || isHighlighted {
            NSColor.labelColor.withAlphaComponent(isHighlighted ? 0.12 : 0.07).setFill()
            NSBezierPath(ovalIn: bounds.insetBy(dx: 1, dy: 1)).fill()
        }
        super.draw(dirtyRect)
    }
}

private final class HintWindow: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

private final class HintPanelView: NSView {
    private var mode = ""
    private var rows: [ShortcutHintRow] = []
    private let horizontalPadding: CGFloat = 14
    private let verticalPadding: CGFloat = 12
    private let headerHeight: CGFloat = 16
    private let headerGap: CGFloat = 8
    private let rowHeight: CGFloat = 24
    private let rowSpacing: CGFloat = 4
    private let columnGap: CGFloat = 14
    private let keyHeight: CGFloat = 20
    private let keyGap: CGFloat = 4
    private let keyFont = NSFont.systemFont(ofSize: 11, weight: .medium)
    private let bodyFont = NSFont.systemFont(ofSize: 12)
    private let modeFont = NSFont.systemFont(ofSize: 11)
    private let headerFont = NSFont.systemFont(ofSize: 12, weight: .semibold)

    override var isFlipped: Bool { true }

    func configure(mode: String, rows: [ShortcutHintRow]) {
        self.mode = mode
        self.rows = rows
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("Shortcut keys")
        setAccessibilityValue(rows.map { "\($0.keys.joined(separator: " ")): \($0.text)" }.joined(separator: ", "))
    }

    private func keyTextWidth(_ key: String) -> CGFloat {
        ceil((key as NSString).size(withAttributes: [.font: keyFont]).width) + 12
    }

    private func keyAreaWidth(_ row: ShortcutHintRow) -> CGFloat {
        let widths = row.keys.map(keyTextWidth)
        return widths.reduce(0, +) + CGFloat(max(0, widths.count - 1)) * keyGap
    }

    private func metrics() -> (width: CGFloat, height: CGFloat, keyColumn: CGFloat) {
        let bodyWidth = rows.map { ceil(($0.text as NSString).size(withAttributes: [.font: bodyFont]).width) }.max() ?? 0
        let keyColumn = rows.map(keyAreaWidth).max() ?? 0
        let headerText = "Shortcut keys"
        let headerWidth = ceil((headerText as NSString).size(withAttributes: [.font: headerFont]).width)
        let modeWidth = mode.isEmpty ? 0 : ceil((mode as NSString).size(withAttributes: [.font: modeFont]).width)
        let headerRowWidth = headerWidth + (mode.isEmpty ? 0 : columnGap + modeWidth)
        let contentWidth = max(keyColumn + columnGap + bodyWidth, headerRowWidth)
        let rowsHeight = CGFloat(rows.count) * rowHeight + CGFloat(max(0, rows.count - 1)) * rowSpacing
        let height = verticalPadding * 2 + headerHeight + headerGap + rowsHeight
        return (contentWidth + horizontalPadding * 2, height, keyColumn)
    }

    static func panelSize(mode: String, rows: [ShortcutHintRow]) -> NSSize {
        let probe = HintPanelView(frame: .zero)
        probe.mode = mode
        probe.rows = rows
        let size = probe.metrics()
        return NSSize(width: ceil(size.width), height: ceil(size.height))
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let metrics = metrics()
        var y = verticalPadding
        let headerAttrs: [NSAttributedString.Key: Any] = [.font: headerFont, .foregroundColor: NSColor.labelColor]
        let header = "Shortcut keys" as NSString
        let headerSize = header.size(withAttributes: headerAttrs)
        header.draw(at: NSPoint(x: horizontalPadding, y: y + (headerHeight - headerSize.height) / 2), withAttributes: headerAttrs)
        if !mode.isEmpty {
            let attrs: [NSAttributedString.Key: Any] = [.font: modeFont, .foregroundColor: NSColor.secondaryLabelColor]
            let size = (mode as NSString).size(withAttributes: attrs)
            (mode as NSString).draw(at: NSPoint(x: bounds.width - horizontalPadding - size.width, y: y + (headerHeight - size.height) / 2), withAttributes: attrs)
        }
        y += headerHeight + headerGap
        for row in rows {
            var x = horizontalPadding
            let chipY = y + (rowHeight - keyHeight) / 2
            for key in row.keys {
                let width = keyTextWidth(key)
                let rect = NSRect(x: x, y: chipY, width: width, height: keyHeight)
                let path = NSBezierPath(roundedRect: rect, xRadius: 5, yRadius: 5)
                NSColor.labelColor.withAlphaComponent(0.07).setFill()
                path.fill()
                NSColor.separatorColor.withAlphaComponent(0.55).setStroke()
                path.lineWidth = 0.5
                path.stroke()
                let attrs: [NSAttributedString.Key: Any] = [.font: keyFont, .foregroundColor: NSColor.labelColor]
                let size = (key as NSString).size(withAttributes: attrs)
                (key as NSString).draw(at: NSPoint(x: x + (width - size.width) / 2, y: chipY + (keyHeight - size.height) / 2), withAttributes: attrs)
                x += width + keyGap
            }
            let textAttrs: [NSAttributedString.Key: Any] = [.font: bodyFont, .foregroundColor: NSColor.labelColor]
            let size = (row.text as NSString).size(withAttributes: textAttrs)
            (row.text as NSString).draw(at: NSPoint(x: horizontalPadding + metrics.keyColumn + columnGap, y: y + (rowHeight - size.height) / 2), withAttributes: textAttrs)
            y += rowHeight + rowSpacing
        }
    }
}
