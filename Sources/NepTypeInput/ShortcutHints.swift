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
    /// Tests exercise final layout synchronously; Reduce Motion also turns these off.
    nonisolated(unsafe) static var animationsEnabled = true
    /// Wait for a pause in typing before showing the shortcut chip.
    nonisolated(unsafe) static var idleRevealEnabled = true
    nonisolated static let minimumIdleDelay: Double = 0.5
    nonisolated static let maximumIdleDelay: Double = 1.2
    nonisolated static let idleExpandDelay: Double = 0.06
    private nonisolated static let fastTypingGap: Double = 0.25
    private nonisolated static let activeTypingGap: Double = 0.8
    private nonisolated static let pressureHideThreshold: Double = 0.35

    /// Smoothstep from slow (0 at 0.8s) to fast (1 at 0.25s) typing.
    nonisolated static func typingTarget(for gap: TimeInterval) -> Double {
        if gap <= fastTypingGap { return 1 }
        if gap >= activeTypingGap { return 0 }
        let t = (activeTypingGap - gap) / (activeTypingGap - fastTypingGap)
        return t * t * (3 - 2 * t)
    }

    /// Ease the typing pressure up quickly with quick keys, and let slow keys
    /// cool it down quickly too, so slow and fast typing blend instead of flipping.
    nonisolated static func nextPressure(_ pressure: Double, gap: TimeInterval) -> Double {
        guard gap > 0 else { return pressure }
        if gap >= activeTypingGap { return 0 }
        let target = typingTarget(for: gap)
        let ease = target > pressure ? 0.7 : 0.35
        return pressure + ease * (target - pressure)
    }

    nonisolated static let buttonSide: CGFloat = 26
    nonisolated static let buttonGap: CGFloat = 4
    nonisolated static let badgePadding: CGFloat = 6
    nonisolated static let edgeMargin: CGFloat = 4
    nonisolated static let hintGap: CGFloat = 8
    nonisolated static let hintMargin: CGFloat = 6

    private static var canAnimateNow: Bool {
        animationsEnabled && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    private let buttonWindow: HintWindow
    private let chipContent: NSView
    private let buttonBackdrop: NSVisualEffectView
    private let tintView: NSView
    private let hoverView: NSView
    private let badgeView: BadgeView
    private let button: HintButton
    private let hintWindow: HintWindow
    private let effect: NSVisualEffectView
    private let hintView: HintPanelView
    private var rowFrame = NSRect.zero
    private var currentMode = ""
    private var currentStop = false
    private var currentHidden = 0
    private var currentExpanded = false
    private var badgeWidth: CGFloat = 0
    private var hintVisible = false
    private var hideToken = 0
    private var revealToken = 0
    private var chipAnimationToken = 0
    private var chipShown = false
    private var lastKeyTime: TimeInterval?
    private var lastKeyGap: TimeInterval?
    private var typingPressure = 0.0
    private var hasRevealedInWord = false

    private init() {
        let side = Self.buttonSide
        buttonWindow = HintWindow(contentRect: NSRect(x: 0, y: 0, width: side, height: side),
                                  styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        buttonWindow.isOpaque = false
        buttonWindow.backgroundColor = .clear
        buttonWindow.hasShadow = true
        buttonWindow.level = .popUpMenu
        buttonWindow.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        buttonWindow.hidesOnDeactivate = false
        chipContent = NSView(frame: NSRect(x: 0, y: 0, width: side, height: side))
        buttonWindow.contentView = chipContent

        let frame = NSRect(x: 0, y: 0, width: side, height: side)
        buttonBackdrop = NSVisualEffectView(frame: frame)
        buttonBackdrop.material = .popover
        buttonBackdrop.state = .active
        buttonBackdrop.wantsLayer = true
        buttonBackdrop.layer?.cornerRadius = side / 2
        buttonBackdrop.layer?.masksToBounds = true
        buttonBackdrop.layer?.borderWidth = 0.5
        buttonBackdrop.autoresizingMask = [.width, .height]
        chipContent.addSubview(buttonBackdrop)

        tintView = NSView(frame: frame)
        tintView.wantsLayer = true
        tintView.autoresizingMask = [.width, .height]
        buttonBackdrop.addSubview(tintView)

        hoverView = NSView(frame: frame.insetBy(dx: 1, dy: 1))
        hoverView.wantsLayer = true
        hoverView.layer?.cornerRadius = (side - 2) / 2
        hoverView.layer?.masksToBounds = true
        hoverView.alphaValue = 0
        hoverView.autoresizingMask = [.width, .height]
        buttonBackdrop.addSubview(hoverView)

        badgeView = BadgeView(frame: .zero)
        badgeView.alphaValue = 0
        badgeView.isHidden = true
        badgeView.autoresizingMask = [.height]
        buttonBackdrop.addSubview(badgeView)

        button = HintButton(frame: frame)
        button.isBordered = false
        button.title = ""
        button.toolTip = "Shortcut hints"
        button.setAccessibilityLabel("Shortcut hints")
        button.autoresizingMask = [.width, .height]
        buttonBackdrop.addSubview(button)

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
        button.onIntensityChange = { [weak self] intensity in
            self?.setChipIntensity(intensity)
        }
    }

    func update(rowFrame: NSRect, mode: String, stop: Bool, hidden: Int = 0, expanded: Bool = false,
                appearance: NSAppearance? = nil) {
        guard rowFrame.width > 0, rowFrame.height > 0,
              Self.visibleScreen(for: rowFrame) != nil else {
            hide()
            return
        }
        self.rowFrame = rowFrame
        let resolved = appearance ?? NSApp.effectiveAppearance
        buttonWindow.appearance = resolved
        hintWindow.appearance = resolved
        resolved.performAsCurrentDrawingAppearance {
            effect.layer?.borderColor = NSColor.separatorColor.withAlphaComponent(0.35).cgColor
            buttonBackdrop.layer?.borderColor = NSColor.separatorColor.withAlphaComponent(0.35).cgColor
            tintView.layer?.backgroundColor = NSColor.windowBackgroundColor.withAlphaComponent(0.35).cgColor
            hoverView.layer?.backgroundColor = NSColor.labelColor.cgColor
        }
        currentMode = mode
        currentStop = stop
        currentHidden = expanded ? 0 : max(0, hidden)
        currentExpanded = expanded
        let previousBadgeWidth = badgeWidth
        updateBadgeLayout(hidden: currentHidden)
        hideHint()
        let delay = Self.minimumIdleDelay
            + (Self.maximumIdleDelay - Self.minimumIdleDelay) * min(1, max(0, typingPressure))
        revealToken &+= 1
        if !Self.idleRevealEnabled {
            showSettledChip()
            return
        }
        if chipShown {
            let slowKey = (lastKeyGap ?? .infinity) >= Self.activeTypingGap
            if slowKey || typingPressure < Self.pressureHideThreshold {
                // Slow or isolated keys keep the chip in place; contents refresh.
                showSettledChip(animateWidthChange: abs(previousBadgeWidth - badgeWidth) > 0.5)
                return
            }
            // A fast key resumes active typing: hide right away.
        }
        if chipShown {
            hideChip(animated: true)
        }
        let token = revealToken
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.revealToken == token else { return }
                self.revealAfterIdle()
            }
        }
    }

    private func updateBadgeLayout(hidden: Int) {
        let text = Self.badgeText(hidden: hidden)
        button.setAccessibilityLabel(hidden > 0 ? "Shortcut hints, \(hidden) more suggestions" : "Shortcut hints")
        guard !text.isEmpty else {
            badgeWidth = 0
            return
        }
        let textWidth = ceil((text as NSString).size(withAttributes: [.font: BadgeView.font]).width)
        badgeWidth = max(Self.buttonSide, textWidth + Self.badgePadding * 2)
    }

    private func showSettledChip(animateWidthChange: Bool = false) {
        guard rowFrame.width > 0, rowFrame.height > 0,
              let screen = Self.visibleScreen(for: rowFrame) else { return }
        let size = NSSize(width: Self.buttonSide + badgeWidth, height: Self.buttonSide)
        let origin = Self.chipOrigin(rowFrame: rowFrame, size: size, screen: screen)
        let targetFrame = NSRect(origin: origin, size: size)
        let hasBadge = currentHidden > 0
        let expanding = chipShown && Self.canAnimateNow && buttonWindow.isVisible
            && animateWidthChange && size.width > buttonWindow.frame.width + 0.5
            && (buttonWindow.frame.midX >= rowFrame.midX) == (targetFrame.midX >= rowFrame.midX)
        chipAnimationToken &+= 1
        let token = chipAnimationToken
        badgeView.text = Self.badgeText(hidden: currentHidden)
        if expanding {
            // Grow the capsule around the settled info icon as the count appears.
            badgeView.isHidden = false
            badgeView.alphaValue = 0
            badgeView.frame = NSRect(x: 0, y: 0, width: badgeWidth, height: size.height)
            badgeView.needsDisplay = true
            button.needsDisplay = true
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.16
                context.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.8, 0.2, 1)
                buttonWindow.animator().setFrame(targetFrame, display: true)
                badgeView.animator().alphaValue = 1
            }, completionHandler: { [weak self] in
                MainActor.assumeIsolated {
                    guard let self, self.chipAnimationToken == token, self.chipShown else { return }
                    self.layoutChip(size)
                }
            })
            chipShown = true
            hasRevealedInWord = true
            return
        }
        badgeView.isHidden = !hasBadge
        badgeView.alphaValue = hasBadge ? 1 : 0
        buttonWindow.alphaValue = 1
        buttonWindow.setFrame(targetFrame, display: true)
        layoutChip(size)
        button.needsDisplay = true
        badgeView.needsDisplay = true
        buttonWindow.orderFrontRegardless()
        chipShown = true
        hasRevealedInWord = true
    }

    private func revealAfterIdle() {
        guard rowFrame.width > 0, rowFrame.height > 0,
              let screen = Self.visibleScreen(for: rowFrame) else { return }
        if hasRevealedInWord || !Self.canAnimateNow {
            // Already introduced in this word; return settled with no replay.
            showSettledChip()
            return
        }
        hasRevealedInWord = true
        chipAnimationToken &+= 1
        let hasBadge = currentHidden > 0
        let fullSize = NSSize(width: Self.buttonSide + badgeWidth, height: Self.buttonSide)
        let fullFrame = NSRect(origin: Self.chipOrigin(rowFrame: rowFrame, size: fullSize, screen: screen),
                               size: fullSize)
        let iconOnly = NSSize(width: Self.buttonSide, height: Self.buttonSide)
        // Keep the info icon settled in its final cell; the count grows outward.
        let infoFrame = NSRect(x: fullFrame.maxX - Self.buttonSide, y: fullFrame.minY,
                               width: Self.buttonSide, height: Self.buttonSide)
        let token = revealToken
        badgeView.text = Self.badgeText(hidden: currentHidden)
        badgeView.isHidden = true
        badgeView.alphaValue = 0
        buttonWindow.setFrame(infoFrame, display: true)
        layoutChip(iconOnly)
        button.needsDisplay = true
        buttonWindow.alphaValue = 0
        buttonWindow.orderFrontRegardless()
        chipShown = true
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.12
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            buttonWindow.animator().alphaValue = 1
        }
        guard hasBadge else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.idleExpandDelay) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.revealToken == token, self.currentHidden > 0 else { return }
                self.expandRevealedChip(to: fullFrame, size: fullSize, token: token)
            }
        }
    }

    private func expandRevealedChip(to frame: NSRect, size: NSSize, token: Int) {
        guard Self.canAnimateNow else {
            showSettledChip()
            return
        }
        badgeView.isHidden = false
        badgeView.alphaValue = 0
        badgeView.frame = NSRect(x: 0, y: 0, width: badgeWidth, height: size.height)
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.16
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.8, 0.2, 1)
            buttonWindow.animator().setFrame(frame, display: true)
            badgeView.animator().alphaValue = 1
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.revealToken == token else { return }
                self.layoutChip(size)
            }
        })
    }

    private func hideChip(animated: Bool) {
        chipAnimationToken &+= 1
        let token = chipAnimationToken
        chipShown = false
        button.resetHover()
        if animated && Self.canAnimateNow && buttonWindow.isVisible {
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.08
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                buttonWindow.animator().alphaValue = 0
            }, completionHandler: { [weak self] in
                MainActor.assumeIsolated {
                    guard let self, self.chipAnimationToken == token, !self.chipShown else { return }
                    self.buttonWindow.orderOut(nil)
                    self.buttonWindow.alphaValue = 1
                }
            })
        } else {
            buttonWindow.orderOut(nil)
            buttonWindow.alphaValue = 1
        }
    }

    private func setChipIntensity(_ intensity: CGFloat) {
        let target = max(0, min(0.12, intensity))
        let active = target > 0
        button.active = active
        badgeView.active = active
        if Self.canAnimateNow {
            let growing = target > hoverView.alphaValue
            NSAnimationContext.runAnimationGroup { context in
                context.duration = growing ? 0.10 : 0.22
                context.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.8, 0.2, 1)
                hoverView.animator().alphaValue = target
            }
        } else {
            hoverView.alphaValue = target
        }
    }

    private func layoutChip(_ size: NSSize) {
        chipContent.frame = NSRect(origin: .zero, size: size)
        buttonBackdrop.frame = NSRect(origin: .zero, size: size)
        buttonBackdrop.layer?.cornerRadius = size.height / 2
        tintView.frame = NSRect(origin: .zero, size: size)
        hoverView.frame = NSRect(origin: .zero, size: size).insetBy(dx: 1, dy: 1)
        hoverView.layer?.cornerRadius = (size.height - 2) / 2
        badgeView.frame = NSRect(x: 0, y: 0, width: badgeWidth, height: size.height)
        button.frame = NSRect(origin: .zero, size: size)
    }

    func hide() {
        revealToken &+= 1
        hasRevealedInWord = false
        hideHint()
        button.resetHover()
        hideChip(animated: true)
    }

    /// Called on real key-down events, before conversions finish, so typing
    /// rhythm reflects the keys themselves rather than engine timing.
    static func noteKeypress() {
        shared.noteKeypress()
    }

    private func noteKeypress() {
        let now = ProcessInfo.processInfo.systemUptime
        if let last = lastKeyTime {
            let gap = now - last
            typingPressure = Self.nextPressure(typingPressure, gap: gap)
            lastKeyGap = gap
            if chipShown && gap < Self.activeTypingGap && typingPressure >= Self.pressureHideThreshold {
                hideChip(animated: true)
            }
        } else {
            typingPressure = 0
            lastKeyGap = nil
        }
        lastKeyTime = now
        // Any new key supersedes a pending reveal/expansion until conversion updates.
        revealToken &+= 1
    }

    func hideHint() {
        guard hintVisible else { return }
        hintVisible = false
        hideToken &+= 1
        let token = hideToken
        if Self.canAnimateNow && hintWindow.isVisible {
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.12
                context.timingFunction = CAMediaTimingFunction(name: .easeIn)
                hintWindow.animator().alphaValue = 0
            }, completionHandler: { [weak self] in
                MainActor.assumeIsolated {
                    guard let self, self.hideToken == token else { return }
                    self.hintWindow.orderOut(nil)
                }
            })
        } else {
            hintWindow.alphaValue = 0
            hintWindow.orderOut(nil)
        }
    }

    var isButtonVisible: Bool { buttonWindow.isVisible }
    var isHintVisible: Bool { hintVisible && hintWindow.isVisible }
    var isBadgeVisible: Bool { currentHidden > 0 }
    var badgeText: String { Self.badgeText(hidden: currentHidden) }
    var chipFrame: NSRect { buttonWindow.frame }
    var buttonFrame: NSRect { buttonWindow.frame }
    var hintRows: [ShortcutHintRow] {
        ShortcutHints.rows(stop: currentStop, hidden: currentHidden, expanded: currentExpanded)
    }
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

    nonisolated static func chipOrigin(rowFrame: NSRect, size: NSSize, screen: NSRect) -> NSPoint {
        let x: CGFloat
        if rowFrame.maxX + buttonGap + size.width <= screen.maxX - edgeMargin {
            x = rowFrame.maxX + buttonGap
        } else if rowFrame.minX - buttonGap - size.width >= screen.minX + edgeMargin {
            x = rowFrame.minX - buttonGap - size.width
        } else {
            x = min(max(rowFrame.maxX + buttonGap, screen.minX + edgeMargin),
                    screen.maxX - size.width - edgeMargin)
        }
        let y = min(max(rowFrame.midY - size.height / 2, screen.minY + edgeMargin),
                    screen.maxY - size.height - edgeMargin)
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
        let rows = hintRows
        let size = HintPanelView.panelSize(mode: currentMode, rows: rows)
        hintView.frame = NSRect(origin: .zero, size: size)
        hintView.configure(mode: currentMode, rows: rows)
        hintView.needsDisplay = true
        hintWindow.setContentSize(size)
        effect.frame = NSRect(origin: .zero, size: size)
        let finalOrigin = Self.hintOrigin(rowFrame: rowFrame, size: size, screen: screen)
        if Self.canAnimateNow {
            let slide: CGFloat = finalOrigin.y < rowFrame.minY ? 4 : -4
            hintWindow.alphaValue = 0
            hintWindow.setFrameOrigin(NSPoint(x: finalOrigin.x, y: finalOrigin.y + slide))
            hintWindow.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.18
                context.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.8, 0.2, 1)
                hintWindow.animator().alphaValue = 1
                hintWindow.animator().setFrameOrigin(finalOrigin)
            }
        } else {
            hintWindow.alphaValue = 1
            hintWindow.setFrameOrigin(finalOrigin)
            hintWindow.orderFrontRegardless()
        }
        hintVisible = true
        hideToken &+= 1
        let token = hideToken
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in
            MainActor.assumeIsolated { if self?.hideToken == token { self?.hideHint() } }
        }
    }

    nonisolated static func badgeText(hidden: Int) -> String {
        let count = max(0, hidden)
        return count > 0 ? "+\(count)" : ""
    }

    nonisolated static func rows(stop: Bool, hidden: Int = 0, expanded: Bool = false) -> [ShortcutHintRow] {
        if stop {
            return [
                ShortcutHintRow(keys: ["Tab"], text: "Swap । and ."),
                ShortcutHintRow(keys: ["Esc"], text: "Close"),
            ]
        }
        var rows = [
            ShortcutHintRow(keys: ["Tab", "⇧Tab"], text: "Next / previous word"),
            ShortcutHintRow(keys: ["Space", "Return"], text: "Pick highlighted word"),
            ShortcutHintRow(keys: ["Esc"], text: "Keep Roman letters"),
        ]
        if expanded {
            rows.append(ShortcutHintRow(keys: ["↑"], text: "Show fewer"))
        } else if hidden > 0 {
            rows.append(ShortcutHintRow(keys: ["↓"], text: "Show all \(hidden) more"))
        }
        return rows
    }
}

private final class HintButton: NSButton {
    private var hovered = false
    private var pressed = false
    private var lastIntensity: CGFloat = 0
    private var hoverArea: NSTrackingArea?
    var active = false {
        didSet {
            guard active != oldValue else { return }
            needsDisplay = true
        }
    }
    var onIntensityChange: ((CGFloat) -> Void)?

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
        hovered = true
        publishIntensity()
    }

    override func mouseExited(with event: NSEvent) {
        hovered = false
        publishIntensity()
    }

    override func mouseDown(with event: NSEvent) {
        pressed = true
        publishIntensity()
        super.mouseDown(with: event)
        pressed = false
        publishIntensity()
    }

    func resetHover() {
        hovered = false
        pressed = false
        publishIntensity()
    }

    private func publishIntensity() {
        let value: CGFloat = pressed ? 0.12 : (hovered ? 0.07 : 0)
        guard value != lastIntensity else { return }
        lastIntensity = value
        onIntensityChange?(value)
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .pointingHand)
    }

    override func draw(_ dirtyRect: NSRect) {
        let color: NSColor = active ? .labelColor : .secondaryLabelColor
        // The count sits before the divider; the info icon is always the right cell.
        let iconSide = bounds.height
        let iconArea = NSRect(x: bounds.width - iconSide, y: 0, width: iconSide, height: iconSide)
        let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
            .applying(NSImage.SymbolConfiguration(paletteColors: [color]))
        if let icon = NSImage(systemSymbolName: "info.circle", accessibilityDescription: nil)?
            .withSymbolConfiguration(config) {
            let size = icon.size
            icon.draw(in: NSRect(x: iconArea.midX - size.width / 2, y: iconArea.midY - size.height / 2,
                                 width: size.width, height: size.height),
                      from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        }
    }
}

private final class BadgeView: NSView {
    static let font = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .medium)
    var text = "" {
        didSet {
            guard text != oldValue else { return }
            needsDisplay = true
        }
    }
    var active = false {
        didSet {
            guard active != oldValue else { return }
            needsDisplay = true
        }
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        guard !text.isEmpty else { return }
        let dividerHeight = max(10, bounds.height - 12)
        NSColor.labelColor.withAlphaComponent(active ? 0.48 : 0.36).setFill()
        NSRect(x: bounds.width - 1, y: (bounds.height - dividerHeight) / 2,
               width: 1, height: dividerHeight).fill()
        let color: NSColor = active ? .labelColor : .secondaryLabelColor
        let attrs: [NSAttributedString.Key: Any] = [.font: Self.font, .foregroundColor: color]
        let value = text as NSString
        let size = value.size(withAttributes: attrs)
        value.draw(at: NSPoint(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2),
                   withAttributes: attrs)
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
