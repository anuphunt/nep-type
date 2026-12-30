import AppKit
import NepaliCore

// MARK: - Palettes

/// Resolved colours for one appearance. Values mirror `openspec/changes/app-light-dark-theme/design.md`.
struct ThemePalette {
    let isDark: Bool
    let background, surface, surface2, surface3: NSColor
    let ink, muted, faint, line, lineStrong: NSColor
    let accent, onAccent, accentSoft, link, brandBlue, ring: NSColor
    let tint, tintStrong, success, warning: NSColor
    let chipBackground, segmentedTrack, segmentedActive: NSColor
    let crimson, flagBlue, emblem, hairline: NSColor
    /// Voice practice secondary copy; dark keeps its existing Graphite value.
    let soft: NSColor

    var warningLine: NSColor { warning.withAlphaComponent(0.45) }

    static let light = ThemePalette(
        isDark: false,
        background: NSColor(hex: 0xF4F4F2), surface: NSColor(hex: 0xFFFFFF), surface2: NSColor(hex: 0xF8F8F6),
        surface3: NSColor(hex: 0xECECE9), ink: NSColor(hex: 0x1D1D1C), muted: NSColor(hex: 0x5F5F5B),
        faint: NSColor(hex: 0x6F6F69), line: NSColor(hex: 0xD9D9D4), lineStrong: NSColor(hex: 0xC6C6C0),
        accent: NSColor(hex: 0x242423), onAccent: NSColor(hex: 0xFBFBF9), accentSoft: NSColor(hex: 0xECECE8),
        link: NSColor(hex: 0x0A5BD7), brandBlue: NSColor(hex: 0x0A63FF), ring: NSColor(hex: 0x0A63FF),
        tint: NSColor(hex: 0xEAF2FF), tintStrong: NSColor(hex: 0xCFE0FF), success: NSColor(hex: 0x1E7A3B),
        warning: NSColor(hex: 0x9A5B00), chipBackground: NSColor(hex: 0xFFFFFF), segmentedTrack: NSColor(hex: 0xEDEDEA),
        segmentedActive: NSColor(hex: 0xFFFFFF), crimson: NSColor(hex: 0xDC143C), flagBlue: NSColor(hex: 0x003893),
        emblem: NSColor(hex: 0xFFFFFF), hairline: NSColor(srgbRed: 24/255, green: 24/255, blue: 22/255, alpha: 0.07),
        soft: NSColor(hex: 0x3F3F3B))
    static let dark = ThemePalette(
        isDark: true,
        background: NSColor(hex: 0x1E1E1E), surface: NSColor(hex: 0x272727), surface2: NSColor(hex: 0x2E2E2E),
        surface3: NSColor(hex: 0x383838), ink: NSColor(hex: 0xE8E8E8), muted: NSColor(hex: 0xAAAAAA),
        faint: NSColor(hex: 0x9A9A9A), line: NSColor(hex: 0x3D3D3D), lineStrong: NSColor(hex: 0x555555),
        accent: NSColor(hex: 0xD7D7D7), onAccent: NSColor(hex: 0x222222), accentSoft: NSColor(hex: 0x353535),
        link: NSColor(hex: 0x8AB4FF), brandBlue: NSColor(hex: 0x6BA3FF), ring: NSColor(hex: 0x8AB4FF),
        tint: NSColor(hex: 0x1D3157), tintStrong: NSColor(hex: 0x294579), success: NSColor(hex: 0x7AD48B),
        warning: NSColor(hex: 0xF0B45B), chipBackground: NSColor(hex: 0x2B2B2B), segmentedTrack: NSColor(hex: 0x2F2F2F),
        segmentedActive: NSColor(hex: 0x3E3E3E), crimson: NSColor(hex: 0x7A1129), flagBlue: NSColor(hex: 0x003893),
        emblem: NSColor(hex: 0xF3E4E7), hairline: NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.07),
        soft: NSColor(hex: 0xC8C8C8))
}

extension NSColor {
    convenience init(hex: UInt32) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }

    var rgbComponents: (CGFloat, CGFloat, CGFloat, CGFloat) {
        guard let color = usingColorSpace(.sRGB) else { return (0, 0, 0, 0) }
        return (color.redComponent, color.greenComponent, color.blueComponent, color.alphaComponent)
    }

    func mixed(with other: NSColor, by amount: CGFloat) -> NSColor {
        let a = rgbComponents, b = other.rgbComponents
        let t = min(max(amount, 0), 1)
        return NSColor(srgbRed: a.0 + (b.0 - a.0) * t, green: a.1 + (b.1 - a.1) * t,
                       blue: a.2 + (b.2 - a.2) * t, alpha: a.3 + (b.3 - a.3) * t)
    }

    /// Compares resolved sRGB components; dynamic colours must be resolved first.
    func isSameRGB(_ other: NSColor, accuracy: CGFloat = 0.0005) -> Bool {
        let a = rgbComponents, b = other.rgbComponents
        return abs(a.0 - b.0) <= accuracy && abs(a.1 - b.1) <= accuracy && abs(a.2 - b.2) <= accuracy && abs(a.3 - b.3) <= accuracy
    }

    /// Resolves a dynamic colour under an explicit appearance.
    func resolved(for appearance: NSAppearance) -> NSColor {
        var result = self
        appearance.performAsCurrentDrawingAppearance { result = self.usingColorSpace(.sRGB) ?? self }
        return result
    }
}

/// Dynamic tokens that resolve from the view/window appearance, so standard controls repaint in place.
enum AppTheme {
    static func palette(_ appearance: NSAppearance) -> ThemePalette {
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? .dark : .light
    }

    private static func token(_ key: KeyPath<ThemePalette, NSColor>) -> NSColor {
        NSColor(name: nil) { appearance in palette(appearance)[keyPath: key] }
    }

    static let background = token(\.background)
    static let surface = token(\.surface)
    static let surface2 = token(\.surface2)
    static let surface3 = token(\.surface3)
    static let ink = token(\.ink)
    static let muted = token(\.muted)
    static let faint = token(\.faint)
    static let line = token(\.line)
    static let lineStrong = token(\.lineStrong)
    static let accent = token(\.accent)
    static let onAccent = token(\.onAccent)
    static let accentSoft = token(\.accentSoft)
    static let link = token(\.link)
    static let brandBlue = token(\.brandBlue)
    static let ring = token(\.ring)
    static let tint = token(\.tint)
    static let tintStrong = token(\.tintStrong)
    static let success = token(\.success)
    static let warning = token(\.warning)
    static let chipBackground = token(\.chipBackground)
    static let segmentedTrack = token(\.segmentedTrack)
    static let segmentedActive = token(\.segmentedActive)
    static let crimson = token(\.crimson)
    static let flagBlue = token(\.flagBlue)
    static let emblem = token(\.emblem)
    static let hairline = token(\.hairline)
    static let soft = token(\.soft)
    static let warningLine = token(\.warningLine)
}

// MARK: - Preference and store

enum AppearancePreference: String, CaseIterable {
    case system, light, dark

    var index: Int {
        switch self {
        case .light: return 0
        case .system: return 1
        case .dark: return 2
        }
    }

    init(index: Int) {
        switch index {
        case 0: self = .light
        case 2: self = .dark
        default: self = .system
        }
    }

    func resolvedDark(systemDark: Bool) -> Bool {
        switch self {
        case .system: return systemDark
        case .light: return false
        case .dark: return true
        }
    }

    var title: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    static func stateText(_ preference: AppearancePreference, dark: Bool) -> (String, String) {
        switch preference {
        case .system:
            return ("System", "Following this device (\(dark ? "dark" : "light") now)")
        case .light:
            return ("Light", "Always light on this device")
        case .dark:
            return ("Dark", "Always dark on this device")
        }
    }
}

/// Stored in UserDefaults.standard under `neptypePadAppearance`; existing installs keep Dark once.
final class AppearanceStore {
    static let key = "neptypePadAppearance"
    private let defaults: UserDefaults
    private let sharedDefaults: UserDefaults?
    private let hasLegacyData: () -> Bool

    init(defaults: UserDefaults = .standard, sharedDefaults: UserDefaults? = UserDefaults(suiteName: MacNepaliDigits.domain),
         hasLegacyData: @escaping () -> Bool = AppearanceStore.defaultLegacyDataExists) {
        self.defaults = defaults
        self.sharedDefaults = sharedDefaults
        self.hasLegacyData = hasLegacyData
    }

    func read() -> AppearancePreference {
        if let raw = defaults.string(forKey: Self.key), let saved = AppearancePreference(rawValue: raw) { return saved }
        let fallback: AppearancePreference = isExistingInstall() ? .dark : .system
        defaults.set(fallback.rawValue, forKey: Self.key)
        return fallback
    }

    func write(_ preference: AppearancePreference) {
        defaults.set(preference.rawValue, forKey: Self.key)
    }

    func isExistingInstall() -> Bool {
        let earlierKeys = ["neptypePadTextSize", "neptypePadStartupLanguage", "neptypePadGuideSeen", "neptypePadNepaliDigits"]
        if earlierKeys.contains(where: { defaults.object(forKey: $0) != nil }) { return true }
        if defaults.dictionaryRepresentation().keys.contains(where: { $0.hasPrefix("neptype.experience.v1.") }) { return true }
        if let shared = sharedDefaults, shared.object(forKey: MacNepaliDigits.key) != nil { return true }
        return hasLegacyData()
    }

    static func defaultLegacyDataExists() -> Bool {
        guard let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return false }
        let folder = support.appendingPathComponent(Bundle.main.bundleIdentifier ?? "app.neptype.pad", isDirectory: true)
        let draft = folder.appendingPathComponent("draft-v1.json").path
        let learned = folder.appendingPathComponent("learned.json").path
        return FileManager.default.fileExists(atPath: draft) || FileManager.default.fileExists(atPath: learned)
    }
}

/// Reduced-motion decisions; `overrideForTesting` lets the smoke test cover both paths.
@MainActor
enum AppearanceMotion {
    static var overrideForTesting: Bool?

    static var isReduced: Bool {
        if let overrideForTesting { return overrideForTesting }
        return NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }
}

// MARK: - Manager

@MainActor
final class AppearanceManager: NSObject {
    static let changed = Notification.Name("NepTypeAppearanceChanged")
    static let systemChangeKey = "NepTypeSystemAppearanceChange"
    static let oldDarkKey = "NepTypeOldDark"
    static let newDarkKey = "NepTypeNewDark"
    static var systemDarkOverrideForTesting: Bool?
    let store: AppearanceStore
    private(set) var preference: AppearancePreference
    private(set) var systemDark: Bool

    init(store: AppearanceStore = AppearanceStore(), systemDark: Bool? = nil) {
        self.store = store
        self.systemDark = systemDark ?? Self.currentSystemDark()
        self.preference = store.read()
        super.init()
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(systemThemeChanged(_:)), name: NSNotification.Name("AppleInterfaceThemeChangedNotification"), object: nil)
    }

    deinit {
        DistributedNotificationCenter.default().removeObserver(self)
    }

    static func currentSystemDark() -> Bool {
        if let systemDarkOverrideForTesting { return systemDarkOverrideForTesting }
        return NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    }

    /// The resolved appearance currently in effect for app screens.
    var resolvedDark: Bool { preference.resolvedDark(systemDark: systemDark) }

    var palette: ThemePalette { resolvedDark ? .dark : .light }

    /// nil lets AppKit follow the device appearance for System.
    var windowAppearance: NSAppearance? {
        switch preference {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }

    func apply(to window: NSWindow?) {
        window?.appearance = windowAppearance
    }

    @objc nonisolated private func systemThemeChanged(_ notification: Notification) {
        DispatchQueue.main.async { MainActor.assumeIsolated { self.systemAppearanceMayHaveChanged() } }
    }

    func systemAppearanceMayHaveChanged() {
        refreshSystemAppearance(dark: Self.currentSystemDark())
    }

    /// Updates the cached device appearance; posts when a following-System screen resolves differently.
    func refreshSystemAppearance(dark: Bool) {
        guard dark != systemDark else { return }
        let oldDark = resolvedDark
        systemDark = dark
        let newDark = resolvedDark
        guard preference == .system, oldDark != newDark else { return }
        NotificationCenter.default.post(name: Self.changed, object: self, userInfo: [
            Self.systemChangeKey: true, Self.oldDarkKey: oldDark, Self.newDarkKey: newDark
        ])
    }

    struct FadeSnapshot {
        let window: NSWindow
        let image: NSImage
    }

    /// Writes the preference and paints every window in place. When the resolved theme changes,
    /// cross-fades each supplied window over the old snapshot with a dawn/dusk wash and lifts the pressed control.
    func set(_ next: AppearancePreference, in window: NSWindow? = nil, extraWindows: [NSWindow] = [], lifted: NSView? = nil,
             animated: Bool = true,
             makeLift: ((_ oldDark: Bool, _ newDark: Bool, _ oldPreference: AppearancePreference, _ newPreference: AppearancePreference) -> NSView?)? = nil) {
        let oldPreference = preference
        let oldDark = resolvedDark
        let newDark = next.resolvedDark(systemDark: systemDark)
        let fadeWindows = ([window].compactMap { $0 } + extraWindows)
        let snapshots = animated && oldDark != newDark ? prepareFade(in: fadeWindows) : []
        let preferenceChanged = preference != next
        store.write(next)
        preference = next
        var seenWindows = Set<ObjectIdentifier>()
        for target in fadeWindows + [window].compactMap({ $0 }) where seenWindows.insert(ObjectIdentifier(target)).inserted {
            target.appearance = windowAppearance
        }
        if preferenceChanged || oldDark != newDark {
            NotificationCenter.default.post(name: Self.changed, object: self)
        }
        guard oldDark != newDark, !snapshots.isEmpty else { return }
        let makeLiftView: (() -> NSView?)? = makeLift.map { makeLift in
            { makeLift(oldDark, newDark, oldPreference, next) }
        }
        startFade(snapshots, toDark: newDark, lifted: lifted, makeLift: makeLiftView)
    }

    /// Captures old-theme snapshots and clears any stale transition views before a fade begins.
    func prepareFade(in windows: [NSWindow]) -> [FadeSnapshot] {
        var seen = Set<ObjectIdentifier>()
        var result: [FadeSnapshot] = []
        let reduced = AppearanceMotion.isReduced
        for window in windows {
            guard seen.insert(ObjectIdentifier(window)).inserted, let content = window.contentView else { continue }
            Self.removeTransitionViews(in: content)
            guard !reduced else { continue }
            if let image = Self.snapshot(of: content) { result.append(FadeSnapshot(window: window, image: image)) }
        }
        return result
    }

    /// Fades old snapshots out over the already-repainted windows. Overlays never intercept input.
    func startFade(_ snapshots: [FadeSnapshot], toDark: Bool, lifted: NSView? = nil, makeLift: (() -> NSView?)? = nil) {
        guard !snapshots.isEmpty, !AppearanceMotion.isReduced else { return }
        for snapshot in snapshots {
            guard let content = snapshot.window.contentView else { continue }
            content.layoutSubtreeIfNeeded()
            content.displayIfNeeded()
            let frame = content.bounds
            let overlay = AppearanceFadeOverlay(frame: frame, image: snapshot.image)
            overlay.autoresizingMask = [.width, .height]
            content.addSubview(overlay)
            let washColor = toDark ? NSColor(srgbRed: 0x46/255, green: 0x74/255, blue: 1, alpha: 1)
                : NSColor(srgbRed: 1, green: 0xC4/255, blue: 0x5C/255, alpha: 1)
            let wash = AppearanceWashView(frame: frame, color: washColor)
            wash.autoresizingMask = [.width, .height]
            wash.alphaValue = toDark ? 0.20 : 0.18
            content.addSubview(wash)
            var copyView: NSView?
            if let lifted, lifted.window === snapshot.window, let makeLift, let copy = makeLift() {
                let liftedFrame = lifted.convert(lifted.bounds, to: content)
                if !liftedFrame.isEmpty {
                    copy.frame = liftedFrame
                    copy.wantsLayer = true
                    copy.setAccessibilityElement(false)
                    copy.identifier = Self.liftCloneIdentifier
                    content.addSubview(copy)
                    copyView = copy
                }
            }
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.6
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                context.allowsImplicitAnimation = true
                overlay.animator().alphaValue = 0
                wash.animator().alphaValue = 0
            } completionHandler: { [weak overlay, weak wash] in
                MainActor.assumeIsolated {
                    overlay?.image = nil
                    overlay?.layer?.contents = nil
                    overlay?.removeFromSuperview()
                    wash?.removeFromSuperview()
                    copyView?.removeFromSuperview()
                }
            }
        }
    }

    static let liftCloneIdentifier = NSUserInterfaceItemIdentifier("AppearanceLiftClone")

    private static func removeTransitionViews(in content: NSView) {
        for view in content.subviews where view is AppearanceFadeOverlay || view is AppearanceWashView || view.identifier == liftCloneIdentifier {
            if let overlay = view as? AppearanceFadeOverlay {
                overlay.image = nil
                overlay.layer?.contents = nil
            }
            view.removeFromSuperview()
        }
    }

    /// A 1× snapshot: the fade is washed and softened, and 4× less memory keeps rapid switches cheap.
    private static func snapshot(of view: NSView) -> NSImage? {
        let bounds = view.bounds
        guard bounds.width >= 1, bounds.height >= 1,
              let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(bounds.width.rounded(.up)), pixelsHigh: Int(bounds.height.rounded(.up)),
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                         bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        rep.size = bounds.size
        view.cacheDisplay(in: bounds, to: rep)
        let image = NSImage(size: bounds.size)
        image.addRepresentation(rep)
        return image
    }
}

/// Full-window old-theme snapshot that fades away to reveal the new appearance.
final class AppearanceFadeOverlay: NSImageView {
    init(frame: NSRect, image: NSImage) {
        super.init(frame: frame)
        self.image = image
        imageScaling = .scaleAxesIndependently
        imageAlignment = .alignCenter
        imageFrameStyle = .none
        isEditable = false
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        setAccessibilityElement(false)
    }
    required init?(coder: NSCoder) { nil }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// Warm amber or cool blue wash over the cross-fade.
final class AppearanceWashView: NSView {
    init(frame: NSRect, color: NSColor) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = color.cgColor
        setAccessibilityElement(false)
    }
    required init?(coder: NSCoder) { nil }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// Layer-backed view whose background/border style follows appearance changes in place.
@MainActor
final class ThemedLayerView: NSView {
    var style: ((ThemePalette, CALayer) -> Void)? { didSet { applyStyle() } }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
    }
    required init?(coder: NSCoder) { nil }

    func applyStyle() {
        guard let layer else { return }
        style?(AppTheme.palette(effectiveAppearance), layer)
    }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        applyStyle()
    }
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyStyle()
    }
}

// MARK: - Glyphs (adapted from nepali-theme-toggle, MIT, Copyright (c) 2026 Sanam Pakuwal)

@MainActor
private enum SVGPath {
    static func parse(_ data: String) -> CGPath {
        let regex = try! NSRegularExpression(pattern: "[MmLlHhVvCcSsQqTtAaZz]|[-+]?(?:\\d*\\.\\d+|\\d+\\.?)(?:[eE][-+]?\\d+)?")
        let ns = data as NSString
        let tokens = regex.matches(in: data, range: NSRange(location: 0, length: ns.length)).map { ns.substring(with: $0.range) }
        let path = CGMutablePath()
        var i = 0, command: Character = " "
        var x: CGFloat = 0, y: CGFloat = 0, sx: CGFloat = 0, sy: CGFloat = 0
        func num() -> CGFloat { let value = CGFloat(Double(tokens[i]) ?? 0); i += 1; return value }
        while i < tokens.count {
            let token = tokens[i]
            if let first = token.first, first.isLetter { command = first; i += 1 }
            switch command {
            case "M":
                x = num(); y = num(); path.move(to: CGPoint(x: x, y: y)); sx = x; sy = y; command = "L"
            case "L":
                x = num(); y = num(); path.addLine(to: CGPoint(x: x, y: y))
            case "A":
                let rx = num(), ry = num(), rotation = num()
                let large = num() != 0, sweep = num() != 0
                let ex = num(), ey = num()
                arc(path, x1: x, y1: y, rxIn: rx, ryIn: ry, rotation: rotation, largeArc: large, sweep: sweep, x2: ex, y2: ey)
                x = ex; y = ey
            case "Z", "z":
                path.closeSubpath(); x = sx; y = sy
            default: i += 1
            }
        }
        return path
    }

    private static func arc(_ path: CGMutablePath, x1: CGFloat, y1: CGFloat, rxIn: CGFloat, ryIn: CGFloat, rotation: CGFloat,
                            largeArc: Bool, sweep: Bool, x2: CGFloat, y2: CGFloat) {
        var rx = abs(rxIn), ry = abs(ryIn)
        if rx == 0 || ry == 0 || (x1 == x2 && y1 == y2) { path.addLine(to: CGPoint(x: x2, y: y2)); return }
        let phi = rotation * .pi / 180
        let cosPhi = cos(phi), sinPhi = sin(phi)
        let dx = (x1 - x2) / 2, dy = (y1 - y2) / 2
        let x1p = cosPhi * dx + sinPhi * dy
        let y1p = -sinPhi * dx + cosPhi * dy
        let lambda = x1p * x1p / (rx * rx) + y1p * y1p / (ry * ry)
        if lambda > 1 { let f = sqrt(lambda); rx *= f; ry *= f }
        let rx2 = rx * rx, ry2 = ry * ry, x1p2 = x1p * x1p, y1p2 = y1p * y1p
        let numerator = max(0, rx2 * ry2 - rx2 * y1p2 - ry2 * x1p2)
        let denominator = rx2 * y1p2 + ry2 * x1p2
        let coefficient = (largeArc == sweep ? -1.0 : 1.0) * sqrt(numerator / denominator)
        let cxp = coefficient * rx * y1p / ry
        let cyp = -coefficient * ry * x1p / rx
        let cx = cosPhi * cxp - sinPhi * cyp + (x1 + x2) / 2
        let cy = sinPhi * cxp + cosPhi * cyp + (y1 + y2) / 2
        func angle(_ ux: CGFloat, _ uy: CGFloat, _ vx: CGFloat, _ vy: CGFloat) -> CGFloat {
            atan2(ux * vy - uy * vx, ux * vx + uy * vy)
        }
        let ux = (x1p - cxp) / rx, uy = (y1p - cyp) / ry
        let vx = (-x1p - cxp) / rx, vy = (-y1p - cyp) / ry
        let theta1 = angle(1, 0, ux, uy)
        var delta = angle(ux, uy, vx, vy)
        if !sweep && delta > 0 { delta -= 2 * .pi }
        if sweep && delta < 0 { delta += 2 * .pi }
        if rotation == 0 {
            path.addArc(center: CGPoint(x: cx, y: cy), radius: rx, startAngle: theta1, endAngle: theta1 + delta, clockwise: delta < 0)
        } else {
            let arcPath = CGMutablePath()
            arcPath.addArc(center: CGPoint(x: cx, y: cy), radius: rx, startAngle: theta1, endAngle: theta1 + delta, clockwise: delta < 0)
            var transform = CGAffineTransform(translationX: cx, y: cy).rotated(by: phi).translatedBy(x: -cx, y: -cy)
            if let transformed = arcPath.copy(using: &transform) { path.addPath(transformed) }
        }
    }
}

@MainActor
enum FlagGlyphs {
    private static let sunRays = SVGPath.parse("M2.108 7.866L0 12.84L-2.108 7.866ZM-2.108 7.866L-6.42 11.12L-5.758 5.758ZM-5.758 5.758L-11.12 6.42L-7.866 2.108ZM-7.866 2.108L-12.84 0L-7.866-2.108ZM-7.866-2.108L-11.12-6.42L-5.758-5.758ZM-5.758-5.758L-6.42-11.12L-2.108-7.866ZM-2.108-7.866L0-12.84L2.108-7.866ZM2.108-7.866L6.42-11.12L5.758-5.758ZM5.758-5.758L11.12-6.42L7.866-2.108ZM7.866-2.108L12.84 0L7.866 2.108ZM7.866 2.108L11.12 6.42L5.758 5.758ZM5.758 5.758L6.42 11.12L2.108 7.866Z")
    private static let moonCrescent = SVGPath.parse("M-11.95 23.483A12.84 12.84 0 0 0 11.95 23.483A11.95 11.95 0 0 1-11.95 23.483Z")
    private static let moonRays = SVGPath.parse("M2.128 23.907L1.507 21.47L0 23.484ZM3.932 25.113L4.291 22.623L2.128 23.907ZM5.138 26.917L6.422 24.754L3.932 25.113ZM5.561 29.045L7.575 27.538L5.138 26.917ZM5.138 31.173L7.575 30.552L5.561 29.045ZM3.932 32.977L6.422 33.336L5.138 31.173ZM0 23.484L-1.507 21.47L-2.128 23.907ZM-2.128 23.907L-4.291 22.623L-3.932 25.113ZM-3.932 25.113L-6.422 24.754L-5.138 26.917ZM-5.138 26.917L-7.575 27.538L-5.561 29.045ZM-5.561 29.045L-7.575 30.552L-5.138 31.173ZM-5.138 31.173L-6.422 33.336L-3.932 32.977Z")
    private static let systemHalf = SVGPath.parse("M0-11A11 11 0 0 1 0 11Z")

    static func drawSun(in ctx: CGContext, rect: CGRect, color: NSColor) {
        let s = rect.width / 26
        ctx.saveGState()
        ctx.translateBy(x: rect.minX, y: rect.minY)
        ctx.scaleBy(x: s, y: s)
        ctx.translateBy(x: 13, y: 13)
        ctx.setFillColor(color.cgColor)
        ctx.fillEllipse(in: CGRect(x: -8.143, y: -8.143, width: 16.286, height: 16.286))
        ctx.addPath(sunRays); ctx.fillPath()
        ctx.restoreGState()
    }
    static func drawMoon(in ctx: CGContext, rect: CGRect, color: NSColor) {
        let s = rect.width / 25
        ctx.saveGState()
        ctx.translateBy(x: rect.minX, y: rect.minY)
        ctx.scaleBy(x: s, y: s)
        ctx.translateBy(x: 12.5, y: -15.95)
        ctx.setFillColor(color.cgColor)
        ctx.addPath(moonCrescent); ctx.fillPath()
        ctx.fillEllipse(in: CGRect(x: -5.561, y: 29.045 - 5.561, width: 11.122, height: 11.122))
        ctx.addPath(moonRays); ctx.fillPath()
        ctx.restoreGState()
    }
    static func drawSystem(in ctx: CGContext, rect: CGRect, color: NSColor) {
        let s = rect.width / 26
        ctx.saveGState()
        ctx.translateBy(x: rect.minX, y: rect.minY)
        ctx.scaleBy(x: s, y: s)
        ctx.translateBy(x: 13, y: 13)
        ctx.setFillColor(color.cgColor)
        ctx.addPath(systemHalf); ctx.fillPath()
        ctx.setStrokeColor(color.cgColor)
        ctx.setLineWidth(2.8)
        ctx.strokeEllipse(in: CGRect(x: -9.6, y: -9.6, width: 19.2, height: 19.2))
        ctx.restoreGState()
    }
}

// MARK: - Reference easing

private func flagEase(_ t: CGFloat) -> CGFloat {
    let x = min(max(t, 0), 1)
    var guess = x
    for _ in 0..<6 {
        let bx = 3 * (1 - guess) * (1 - guess) * guess * 0.22 + 3 * (1 - guess) * guess * guess * 0.36 + guess * guess * guess
        let dx = 3 * (1 - guess) * (1 - guess) * 0.22 + 6 * (1 - guess) * guess * (0.36 - 0.22) + 3 * guess * guess * (1 - 0.36)
        if abs(bx - x) < 0.0001 || dx == 0 { break }
        guess -= (bx - x) / dx
    }
    let t2 = min(max(guess, 0), 1)
    return 3 * (1 - t2) * (1 - t2) * t2 * 1 + 3 * (1 - t2) * t2 * t2 * 1 + t2 * t2 * t2
}

private func fadeEase(_ t: CGFloat) -> CGFloat {
    let x = min(max(t, 0), 1)
    return 1 - pow(1 - x, 3)
}

// MARK: - Segmented appearance control

/// Reference `segmented` variant: Light / System / Dark under one crimson pill.
@MainActor
final class AppearanceSegmentedControl: NSControl {
    private let visualSize: CGFloat
    private let manager: AppearanceManager?
    private let interactive: Bool
    private(set) var preference: AppearancePreference
    private(set) var dark: Bool
    private var pick: CGFloat
    private var darkProgress: CGFloat
    private var fromPick: CGFloat
    private var toPick: CGFloat
    private var fromDarkValue: CGFloat
    private var toDarkValue: CGFloat
    private var fraction: CGFloat = 1
    private var startedAt: CFTimeInterval = 0
    private var timer: Timer?
    private var options: [SegmentOptionView] = []
    var onSelect: ((AppearancePreference) -> Void)?
    var showsFocusRingForTesting = false

    init(manager: AppearanceManager? = nil, preference: AppearancePreference, fromPreference: AppearancePreference? = nil,
         initialDark: Bool? = nil, fromDark: Bool? = nil, interactive: Bool = true, visualSize: CGFloat = 32) {
        self.manager = manager
        self.visualSize = visualSize
        self.preference = preference
        let dark = initialDark ?? manager?.resolvedDark ?? false
        self.dark = dark
        self.interactive = interactive
        let from = fromPreference ?? preference
        self.fromPick = CGFloat(from.index)
        self.toPick = CGFloat(preference.index)
        self.pick = fromPick
        self.fromDarkValue = (fromDark ?? dark) ? 1 : 0
        self.toDarkValue = dark ? 1 : 0
        self.darkProgress = fromDarkValue
        self.fraction = (fromPreference != nil && fromPreference != preference) || (fromDark != nil && fromDark != dark) ? 0 : 1
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        focusRingType = .none
        setAccessibilityElement(interactive)
        setAccessibilityRole(.radioGroup)
        setAccessibilityLabel("Appearance")
        for index in 0..<3 {
            let option = SegmentOptionView(index: index, parent: self)
            option.setAccessibilityElement(interactive)
            addSubview(option)
            options.append(option)
        }
        if let manager, manager.preference != preference || manager.resolvedDark != dark {
            setState(preference: manager.preference, dark: manager.resolvedDark, animated: false)
        }
        if let manager {
            NotificationCenter.default.addObserver(self, selector: #selector(managerChanged(_:)), name: AppearanceManager.changed, object: manager)
        }
        updateAccessibility()
        applyAnimated()
        if fraction < 1 { postStart() }
    }
    required init?(coder: NSCoder) { nil }
    deinit { NotificationCenter.default.removeObserver(self) }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { interactive }
    var isAnimationSettled: Bool { fraction >= 1 && timer == nil }
    var selectedFractionsForTesting: [CGFloat] { options.map(\.selectedFraction) }
    var selectedIndexForTesting: Int { preference.index }
    override func hitTest(_ point: NSPoint) -> NSView? { interactive ? super.hitTest(point) : nil }
    override func becomeFirstResponder() -> Bool {
        needsDisplay = true
        return true
    }
    override func resignFirstResponder() -> Bool {
        needsDisplay = true
        return true
    }
    override var intrinsicContentSize: NSSize { NSSize(width: 3 * visualSize + 12, height: visualSize) }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func accessibilityChildren() -> [Any]? { interactive ? options : [] }

    override func layout() {
        super.layout()
        let cell = bounds.width / 3
        for (index, option) in options.enumerated() {
            option.frame = NSRect(x: CGFloat(index) * cell, y: 0, width: cell, height: bounds.height)
        }
    }

    @objc private func managerChanged(_ note: Notification) {
        guard let manager else { return }
        let pref = manager.preference
        let dark = manager.resolvedDark
        if pref != preference || dark != self.dark {
            setState(preference: pref, dark: dark, animated: !AppearanceMotion.isReduced)
        }
    }

    private var currentPick: CGFloat {
        fraction >= 1 ? toPick : fromPick + (toPick - fromPick) * flagEase(fraction)
    }

    func setState(preference: AppearancePreference, dark: Bool, animated: Bool) {
        if preference == self.preference && dark == self.dark { return }
        self.preference = preference
        self.dark = dark
        fromPick = currentPick
        toPick = CGFloat(preference.index)
        fromDarkValue = darkProgress
        toDarkValue = dark ? 1 : 0
        fraction = 0
        updateAccessibility()
        if animated && !AppearanceMotion.isReduced && window != nil && (fromPick != toPick || fromDarkValue != toDarkValue) {
            startAnimation()
        } else {
            timer?.invalidate(); timer = nil
            fraction = 1
            applyAnimated()
        }
    }

    private func postStart() {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.window != nil else { return }
            if AppearanceMotion.isReduced { self.fraction = 1; self.applyAnimated() } else { self.startAnimation() }
        }
    }

    private func startAnimation() {
        timer?.invalidate()
        startedAt = CACurrentMediaTime()
        let next = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] timer in
            let alive = MainActor.assumeIsolated { self != nil }
            guard alive else { timer.invalidate(); return }
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(next, forMode: .common)
        timer = next
    }

    private func tick() {
        fraction = min(1, CGFloat(CACurrentMediaTime() - startedAt) / 0.45)
        applyAnimated()
        if fraction >= 1 { timer?.invalidate(); timer = nil }
    }

    private func applyAnimated() {
        let t = min(max(fraction, 0), 1)
        let eased = t >= 1 ? 1 : flagEase(t)
        pick = fromPick + (toPick - fromPick) * eased
        darkProgress = fromDarkValue + (toDarkValue - fromDarkValue) * fadeEase(t)
        for (index, option) in options.enumerated() {
            let toIndex = Int(toPick.rounded()), fromIndex = Int(fromPick.rounded())
            let optionFraction = fadeEase(min(1, t * 1.8))
            if index == toIndex && index == fromIndex { option.selectedFraction = 1 }
            else if index == toIndex { option.selectedFraction = optionFraction }
            else if index == fromIndex { option.selectedFraction = 1 - optionFraction }
            else { option.selectedFraction = 0 }
            option.needsDisplay = true
        }
        needsDisplay = true
    }

    private func updateAccessibility() {
        for (index, option) in options.enumerated() {
            option.isSelectedOption = index == preference.index
            option.setAccessibilityValue(index == preference.index ? 1 : 0)
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            timer?.invalidate(); timer = nil
            if fraction < 1 { fraction = 1; applyAnimated() }
        }
        updateAccessibility()
    }

    func select(index: Int, fromUser: Bool = true) {
        guard interactive else { return }
        let next = AppearancePreference(index: index)
        if next == preference { return }
        if fromUser, let onSelect { onSelect(next) }
    }

    override func mouseDown(with event: NSEvent) {
        guard interactive, bounds.width > 0 else { return }
        let point = convert(event.locationInWindow, from: nil)
        let em = visualSize, trackW = 3 * em
        let left = (bounds.width - trackW) / 2
        let index = Int((point.x - left) / em)
        guard (0..<3).contains(index) else { return }
        // Do not steal the editor's focus just because the control was clicked.
        select(index: index)
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        if interactive { addCursorRect(bounds, cursor: .pointingHand) }
    }

    override func keyDown(with event: NSEvent) {
        guard interactive else { super.keyDown(with: event); return }
        let current = preference.index
        var next: Int?
        switch event.keyCode {
        case 123, 126: next = max(0, current - 1) // left, up
        case 124, 125: next = min(2, current + 1) // right, down
        case 115: next = 0 // home
        case 119: next = 2 // end
        case 49, 36, 76: // space, return, enter
            select(index: current)
            return
        case 53: // escape
            window?.makeFirstResponder(nil)
            return
        default:
            super.keyDown(with: event)
            return
        }
        if let next, next != current { select(index: next) }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let em = visualSize
        let trackW = 3 * em, trackH = em
        let left = (bounds.width - trackW) / 2, top = (bounds.height - trackH) / 2
        let border = max(1, 0.0417 * em)
        let trackRect = CGRect(x: left, y: top, width: trackW, height: trackH)
        let light = ThemePalette.light, night = ThemePalette.dark
        let ink = light.ink.mixed(with: night.ink, by: darkProgress)
        ctx.setFillColor(ink.withAlphaComponent(0.08).cgColor)
        ctx.addPath(CGPath(roundedRect: trackRect, cornerWidth: trackH / 2, cornerHeight: trackH / 2, transform: nil)); ctx.fillPath()
        ctx.setStrokeColor(ink.withAlphaComponent(0.22).cgColor)
        ctx.setLineWidth(border)
        let outline = trackRect.insetBy(dx: border / 2, dy: border / 2)
        ctx.addPath(CGPath(roundedRect: outline, cornerWidth: trackH / 2, cornerHeight: trackH / 2, transform: nil)); ctx.strokePath()
        let pillD = 0.8333 * em
        let pillLeft = left + border + 0.125 * em + currentPick * 0.9167 * em
        let pillTop = top + (trackH - pillD) / 2
        ctx.setFillColor(NSColor.black.withAlphaComponent(0.22).cgColor)
        ctx.fillEllipse(in: CGRect(x: pillLeft, y: pillTop + 1, width: pillD, height: pillD))
        let pill = light.crimson.mixed(with: night.crimson, by: darkProgress)
        ctx.setFillColor(pill.cgColor)
        ctx.fillEllipse(in: CGRect(x: pillLeft, y: pillTop, width: pillD, height: pillD))
        let pad = 0.0833 * em
        let contentLeft = left + border + pad
        let cellW = (trackW - 2 * (border + pad)) / 3
        let cy = top + trackH / 2
        let glyph = 0.48 * em
        let emblem = light.emblem.mixed(with: night.emblem, by: darkProgress)
        for (index, option) in options.enumerated() {
            let x = contentLeft + cellW * (CGFloat(index) + 0.5)
            let color = ink.withAlphaComponent(0.62).mixed(with: emblem, by: option.selectedFraction)
            let r = CGRect(x: x - glyph / 2, y: cy - glyph / 2, width: glyph, height: glyph)
            switch index {
            case 0: FlagGlyphs.drawSun(in: ctx, rect: r, color: color)
            case 1: FlagGlyphs.drawSystem(in: ctx, rect: r, color: color)
            default: FlagGlyphs.drawMoon(in: ctx, rect: r, color: color)
            }
            let focused = window?.firstResponder === self && index == preference.index
            if focused || (showsFocusRingForTesting && index == preference.index) {
                let ring = light.ring.mixed(with: night.ring, by: darkProgress)
                let radius = 0.46 * em
                ctx.setStrokeColor(ring.withAlphaComponent(0.95).cgColor)
                ctx.setLineWidth(2)
                ctx.strokeEllipse(in: CGRect(x: x - radius, y: cy - radius, width: radius * 2, height: radius * 2))
            }
        }
    }

    private final class SegmentOptionView: NSView {
        let index: Int
        weak var parent: AppearanceSegmentedControl?
        var selectedFraction: CGFloat = 0
        var isSelectedOption = false
        override var isFlipped: Bool { true }

        init(index: Int, parent: AppearanceSegmentedControl) {
            self.index = index
            self.parent = parent
            super.init(frame: .zero)
            setAccessibilityElement(true)
            setAccessibilityRole(.radioButton)
            setAccessibilityLabel(["Light", "System", "Dark"][index])
            setAccessibilityValue(0)
            setAccessibilityParent(parent)
        }
        required init?(coder: NSCoder) { nil }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func accessibilityPerformPress() -> Bool {
            guard let parent else { return false }
            parent.select(index: index)
            return true
        }
    }
}

// MARK: - Settings appearance row

@MainActor
final class AppearanceSettingsEntry: NSView {
    let control: AppearanceSegmentedControl
    private let manager: AppearanceManager
    private let stateTitle = NSTextField(labelWithString: "")
    private let stateDetail = NSTextField(labelWithString: "")
    private let titleLabel = NSTextField(labelWithString: "Appearance")

    init(manager: AppearanceManager, width: CGFloat, onSelect: @escaping (AppearanceSegmentedControl, AppearancePreference) -> Void) {
        self.manager = manager
        let control = AppearanceSegmentedControl(manager: manager, preference: manager.preference, initialDark: manager.resolvedDark, visualSize: 40)
        self.control = control
        let controlSize = control.intrinsicContentSize
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = .systemFont(ofSize: 13, weight: .medium)
        titleLabel.textColor = AppTheme.ink
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        stateTitle.font = .systemFont(ofSize: 12, weight: .semibold)
        stateTitle.textColor = AppTheme.ink
        stateTitle.maximumNumberOfLines = 1
        stateTitle.lineBreakMode = .byTruncatingTail
        stateTitle.translatesAutoresizingMaskIntoConstraints = false
        stateDetail.font = .systemFont(ofSize: 12)
        stateDetail.textColor = AppTheme.muted
        stateDetail.maximumNumberOfLines = 2
        stateDetail.lineBreakMode = .byWordWrapping
        stateDetail.cell?.wraps = true
        stateDetail.preferredMaxLayoutWidth = max(40, width - controlSize.width - 8)
        stateDetail.translatesAutoresizingMaskIntoConstraints = false
        stateDetail.heightAnchor.constraint(greaterThanOrEqualToConstant: 30).isActive = true
        control.onSelect = { [weak self] next in
            guard let self else { return }
            onSelect(self.control, next)
        }
        addSubview(titleLabel)
        addSubview(stateTitle)
        addSubview(stateDetail)
        addSubview(control)
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: width),
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor),
            titleLabel.topAnchor.constraint(equalTo: topAnchor, constant: 10),
            control.trailingAnchor.constraint(equalTo: trailingAnchor),
            control.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 4),
            control.widthAnchor.constraint(equalToConstant: controlSize.width),
            control.heightAnchor.constraint(equalToConstant: controlSize.height),
            stateTitle.leadingAnchor.constraint(equalTo: leadingAnchor),
            stateTitle.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 6),
            stateTitle.trailingAnchor.constraint(lessThanOrEqualTo: control.leadingAnchor, constant: -8),
            stateDetail.leadingAnchor.constraint(equalTo: leadingAnchor),
            stateDetail.topAnchor.constraint(equalTo: stateTitle.bottomAnchor, constant: 1),
            stateDetail.trailingAnchor.constraint(lessThanOrEqualTo: control.leadingAnchor, constant: -8),
            stateDetail.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor, constant: -10)
        ])
        addConstraint(stateDetail.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10).withPriority(.defaultHigh))
        updateState()
        NotificationCenter.default.addObserver(self, selector: #selector(managerChanged(_:)), name: AppearanceManager.changed, object: manager)
    }
    required init?(coder: NSCoder) { nil }
    deinit { NotificationCenter.default.removeObserver(self) }

    @objc private func managerChanged(_ note: Notification) {
        updateState()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateState()
        needsDisplay = true
        subviews.forEach { $0.needsDisplay = true }
    }

    func updateState() {
        let (title, detail) = AppearancePreference.stateText(manager.preference, dark: manager.resolvedDark)
        stateTitle.stringValue = title
        stateDetail.stringValue = detail
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        AppTheme.hairline.setFill()
        NSRect(x: 0, y: 0, width: bounds.width, height: 1).fill()
        NSRect(x: 0, y: bounds.height - 1, width: bounds.width, height: 1).fill()
    }
}

private extension NSLayoutConstraint {
    func withPriority(_ priority: NSLayoutConstraint.Priority) -> NSLayoutConstraint {
        self.priority = priority
        return self
    }
}

// MARK: - Ambient background

/// Quiet day/night wash: warm glow and rays at the top-right in light, cool glow and sparse stars in dark.
@MainActor
final class AmbientView: NSView {
    private let baseLayer = CALayer()
    private let glowLayer = CALayer()
    private let raysLayer = CALayer()
    private let starsLayer = CALayer()
    private var starLayers: [CALayer] = []
    private var builtSize = CGSize.zero
    private var builtDark: Bool?
    private var hasAnimations = false
    private var resizeWork: DispatchWorkItem?
    private var pendingSize: CGSize?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.masksToBounds = true
        layer?.backgroundColor = NSColor.clear.cgColor
        setAccessibilityElement(false)
        for item in [baseLayer, glowLayer, raysLayer, starsLayer] {
            item.masksToBounds = false
            layer?.addSublayer(item)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(appearanceChanged(_:)), name: AppearanceManager.changed, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(accessibilityDisplayOptionsChanged),
                                                          name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
    }
    required init?(coder: NSCoder) { nil }
    deinit {
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }
    @objc nonisolated private func accessibilityDisplayOptionsChanged(_ notification: Notification) {
        DispatchQueue.main.async { MainActor.assumeIsolated { self.updateAnimations() } }
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        guard newSize.width > 0, newSize.height > 0 else { return }
        requestResize(to: newSize)
    }
    override func layout() {
        super.layout()
        let size = bounds.size
        guard size.width > 0, size.height > 0 else { return }
        requestResize(to: size)
    }
    private func requestResize(to size: CGSize) {
        if size == builtSize {
            resizeWork?.cancel(); resizeWork = nil; pendingSize = nil
            stretchLayers(to: size)
            return
        }
        if pendingSize == size { return }
        if builtSize == .zero || baseLayer.contents == nil {
            buildIfNeeded()
        } else {
            // Stretch the cached layers while resizing, then rebuild once the drag pauses.
            pendingSize = size
            stretchLayers(to: size)
            scheduleRebuild()
        }
    }
    private func stretchLayers(to size: CGSize) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let full = CGRect(origin: .zero, size: size)
        for item in [baseLayer, glowLayer, raysLayer, starsLayer] { item.frame = full }
        if builtDark == false {
            let ox = size.width * 0.80, oy = size.height * 1.08
            raysLayer.anchorPoint = CGPoint(x: ox / max(size.width, 1), y: oy / max(size.height, 1))
            raysLayer.position = CGPoint(x: ox, y: oy)
            raysLayer.bounds = full
        }
        CATransaction.commit()
    }
    private func scheduleRebuild() {
        guard window?.isVisible == true, window?.occlusionState.contains(.visible) == true else { return }
        resizeWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.resizeWork = nil
                self.pendingSize = nil
                self.buildIfNeeded()
            }
        }
        resizeWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1, execute: work)
    }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        if let window {
            for name in [NSWindow.didMiniaturizeNotification, NSWindow.didDeminiaturizeNotification,
                         NSWindow.didChangeOcclusionStateNotification, NSWindow.willCloseNotification] {
                NotificationCenter.default.removeObserver(self, name: name, object: window)
            }
        }
    }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let window {
            for name in [NSWindow.didMiniaturizeNotification, NSWindow.didDeminiaturizeNotification,
                         NSWindow.didChangeOcclusionStateNotification, NSWindow.willCloseNotification] {
                NotificationCenter.default.addObserver(self, selector: #selector(windowVisibilityChanged(_:)), name: name, object: window)
            }
            buildIfNeeded()
            updateAnimations()
        } else {
            resizeWork?.cancel(); resizeWork = nil; pendingSize = nil
            stopAnimations()
        }
    }
    @objc private func windowVisibilityChanged(_ note: Notification) {
        updateAnimations()
    }
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        buildIfNeeded()
        updateAnimations()
    }
    @objc private func appearanceChanged(_ note: Notification) {
        buildIfNeeded()
        updateAnimations()
    }

    var isAnimatingForTesting: Bool { hasAnimations && glowLayer.animation(forKey: "glow") != nil }

    private func render(_ size: CGSize, opaque: Bool, draw: (CGContext, CGSize) -> Void) -> CGImage? {
        guard size.width > 0, size.height > 0 else { return nil }
        // Soft gradients and low-opacity art stay smooth at half resolution and keep window memory small.
        let scale: CGFloat = 0.5
        let w = Int(ceil(size.width * scale)), h = Int(ceil(size.height * scale))
        let space = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.scaleBy(x: scale, y: scale)
        // The cached image and layer use the same bottom-left origin.
        draw(ctx, size)
        return ctx.makeImage()
    }

    private func buildIfNeeded(force: Bool = false) {
        let size = bounds.size
        let palette = AppTheme.palette(effectiveAppearance)
        guard size.width > 0, size.height > 0 else { return }
        if !force, size == builtSize, builtDark == palette.isDark, baseLayer.contents != nil { return }
        builtSize = size
        pendingSize = nil
        builtDark = palette.isDark
        stopAnimations()
        for star in starLayers { star.removeFromSuperlayer() }
        starLayers = []
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let full = CGRect(origin: .zero, size: size)
        baseLayer.frame = full
        glowLayer.frame = full
        raysLayer.frame = full
        starsLayer.frame = full
        raysLayer.isHidden = palette.isDark
        raysLayer.removeAllAnimations()
        glowLayer.removeAllAnimations()

        baseLayer.contents = render(size, opaque: true) { ctx, size in
            let space = CGColorSpaceCreateDeviceRGB()
            let colors = palette.isDark
                ? [NSColor(srgbRed: 150/255, green: 185/255, blue: 1, alpha: 22/255).cgColor,
                   NSColor(srgbRed: 150/255, green: 185/255, blue: 1, alpha: 0).cgColor]
                : [NSColor(srgbRed: 1, green: 252/255, blue: 244/255, alpha: 34/255).cgColor,
                   NSColor(srgbRed: 1, green: 252/255, blue: 244/255, alpha: 0).cgColor,
                   NSColor(srgbRed: 1, green: 224/255, blue: 180/255, alpha: 10/255).cgColor]
            let locations: [CGFloat] = palette.isDark ? [0, 0.55] : [0, 0.42, 1]
            ctx.setFillColor(palette.background.cgColor)
            ctx.fill(CGRect(origin: .zero, size: size))
            if let gradient = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: locations) {
                ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: size.height), end: .zero, options: [])
            }
        }

        let ox = size.width * 0.80, oy = size.height * 1.08
        let radius = max(size.width, size.height) * 0.72
        glowLayer.contents = render(size, opaque: false) { ctx, _ in
            let colors = palette.isDark
                ? [NSColor(srgbRed: 190/255, green: 210/255, blue: 1, alpha: 33/255).cgColor,
                   NSColor(srgbRed: 190/255, green: 210/255, blue: 1, alpha: 10/255).cgColor,
                   NSColor(srgbRed: 190/255, green: 210/255, blue: 1, alpha: 0).cgColor]
                : [NSColor(srgbRed: 1, green: 196/255, blue: 92/255, alpha: 66/255).cgColor,
                   NSColor(srgbRed: 1, green: 196/255, blue: 92/255, alpha: 20/255).cgColor,
                   NSColor(srgbRed: 1, green: 196/255, blue: 92/255, alpha: 0).cgColor]
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 0.47, 0.78]) {
                ctx.drawRadialGradient(gradient, startCenter: CGPoint(x: ox, y: oy), startRadius: 0,
                                       endCenter: CGPoint(x: ox, y: oy), endRadius: radius, options: [])
            }
        }

        if !palette.isDark {
            raysLayer.contents = render(size, opaque: false) { ctx, size in
                let rx = size.width * 0.72, ry = size.height * 0.62
                ctx.saveGState()
                let oval = CGPath(ellipseIn: CGRect(x: ox - rx, y: oy - ry, width: rx * 2, height: ry * 2), transform: nil)
                ctx.addPath(oval); ctx.clip()
                ctx.translateBy(x: ox, y: oy)
                ctx.setFillColor(NSColor(srgbRed: 1, green: 184/255, blue: 76/255, alpha: 18/255).cgColor)
                let reach = max(size.width, size.height) * 2
                var angle: CGFloat = 0
                while angle < 360 {
                    let a1 = (angle - 1.2) * .pi / 180, a2 = (angle + 1.2) * .pi / 180
                    let path = CGMutablePath()
                    path.move(to: .zero)
                    path.addLine(to: CGPoint(x: cos(a1) * reach, y: sin(a1) * reach))
                    path.addLine(to: CGPoint(x: cos(a2) * reach, y: sin(a2) * reach))
                    path.closeSubpath()
                    ctx.addPath(path); ctx.fillPath()
                    angle += 12
                }
                ctx.restoreGState()
                // Soft elliptical fade so the rays melt away near the corner.
                ctx.saveGState()
                ctx.translateBy(x: ox, y: oy)
                ctx.scaleBy(x: rx, y: ry)
                let clear = palette.background.withAlphaComponent(0).cgColor
                let bg = palette.background.cgColor
                if let mask = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                         colors: [clear, bg, bg] as CFArray, locations: [0, 0.82, 1]) {
                    ctx.drawRadialGradient(mask, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 1, options: [])
                }
                ctx.restoreGState()
            }
            raysLayer.anchorPoint = CGPoint(x: ox / max(size.width, 1), y: oy / max(size.height, 1))
            raysLayer.position = CGPoint(x: ox, y: oy)
            raysLayer.bounds = full
        } else {
            raysLayer.contents = nil
            let field = size.height * 0.56
            let stepX: CGFloat = 280, stepY: CGFloat = 260
            let pattern: [(CGFloat, CGFloat, CGFloat)] = [(24, 40, 0.55), (130, 92, 0.40), (210, 18, 0.48),
                                                          (76, 170, 0.38), (250, 140, 0.62), (180, 230, 0.38)]
            var row = -1
            var yBase: CGFloat = 0
            while yBase < field {
                var xBase: CGFloat = 0
                while xBase < size.width {
                    for star in pattern {
                        let x = xBase + star.0
                        let iosY = CGFloat(row + 1) * stepY + star.1
                        if x > size.width || iosY > field { continue }
                        let mask = min(max((field - iosY) / (field * 0.72), 0), 1)
                        let baseAlpha = 92.0 / 255.0 * mask * mask
                        let layer = CALayer()
                        let r = star.2
                        layer.frame = CGRect(x: x - r, y: size.height - iosY - r, width: r * 2, height: r * 2)
                        layer.cornerRadius = r
                        layer.backgroundColor = NSColor.white.cgColor
                        layer.opacity = Float(baseAlpha)
                        starsLayer.addSublayer(layer)
                        starLayers.append(layer)
                    }
                    xBase += stepX
                }
                row += 1
                yBase += stepY
            }
        }
        CATransaction.commit()
        if window != nil { updateAnimations() }
    }

    private func updateAnimations() {
        guard let window, window.isVisible, window.occlusionState.contains(.visible), !AppearanceMotion.isReduced else {
            resizeWork?.cancel(); resizeWork = nil; pendingSize = nil
            stopAnimations()
            return
        }
        guard !hasAnimations else { return }
        hasAnimations = true
        let breathing = CABasicAnimation(keyPath: "opacity")
        breathing.fromValue = 0.90
        breathing.toValue = 1.0
        breathing.duration = 7
        breathing.autoreverses = true
        breathing.repeatCount = .infinity
        breathing.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        glowLayer.add(breathing, forKey: "glow")
        if let dark = builtDark, !dark {
            let sway = CABasicAnimation(keyPath: "transform.rotation.z")
            sway.fromValue = -3.5 * .pi / 180
            sway.toValue = 3.5 * .pi / 180
            sway.duration = 35
            sway.autoreverses = true
            sway.repeatCount = .infinity
            sway.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            raysLayer.add(sway, forKey: "sway")
            let pulse = CABasicAnimation(keyPath: "opacity")
            pulse.fromValue = 0.85
            pulse.toValue = 1.0
            pulse.duration = 8
            pulse.autoreverses = true
            pulse.repeatCount = .infinity
            pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            raysLayer.add(pulse, forKey: "pulse")
        } else if !starLayers.isEmpty {
            let now = CACurrentMediaTime()
            for (index, star) in starLayers.enumerated() {
                let base = star.opacity
                let twinkle = CABasicAnimation(keyPath: "opacity")
                twinkle.fromValue = base
                twinkle.toValue = base * 0.32
                twinkle.duration = 4.5 + Double(index % 5) * 0.6
                twinkle.autoreverses = true
                twinkle.repeatCount = .infinity
                twinkle.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                twinkle.beginTime = now + Double((index * 37) % 50) / 10
                twinkle.fillMode = .both
                star.add(twinkle, forKey: "twinkle")
            }
        }
    }

    private func stopAnimations() {
        hasAnimations = false
        glowLayer.removeAllAnimations()
        raysLayer.removeAllAnimations()
        for star in starLayers { star.removeAllAnimations() }
    }
}
