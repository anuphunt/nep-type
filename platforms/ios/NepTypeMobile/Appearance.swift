import UIKit

// MARK: - Palettes

/// Resolved colours for one appearance. Values mirror `design.md` in app-light-dark-theme.
struct ThemePalette {
    let isDark: Bool
    let background, surface, surface2, surface3: UIColor
    let ink, muted, faint, line, lineStrong: UIColor
    let accent, onAccent, accentSoft, link, brandBlue, ring: UIColor
    let tint, tintStrong, success, warning: UIColor
    let chipBackground, segmentedTrack, segmentedActive: UIColor
    let crimson, flagBlue, emblem, hairline: UIColor
    let promptBackground, promptBorder, pressHighlight, textHighlight: UIColor

    static let light = ThemePalette(
        isDark: false,
        background: UIColor(hex: 0xF4F4F2), surface: UIColor(hex: 0xFFFFFF), surface2: UIColor(hex: 0xF8F8F6),
        surface3: UIColor(hex: 0xECECE9), ink: UIColor(hex: 0x1D1D1C), muted: UIColor(hex: 0x5F5F5B),
        faint: UIColor(hex: 0x6F6F69), line: UIColor(hex: 0xD9D9D4), lineStrong: UIColor(hex: 0xC6C6C0),
        accent: UIColor(hex: 0x242423), onAccent: UIColor(hex: 0xFBFBF9), accentSoft: UIColor(hex: 0xECECE8),
        link: UIColor(hex: 0x0A5BD7), brandBlue: UIColor(hex: 0x0A63FF), ring: UIColor(hex: 0x0A63FF),
        tint: UIColor(hex: 0xEAF2FF), tintStrong: UIColor(hex: 0xCFE0FF), success: UIColor(hex: 0x1E7A3B),
        warning: UIColor(hex: 0x9A5B00), chipBackground: UIColor(hex: 0xFFFFFF), segmentedTrack: UIColor(hex: 0xEDEDEA),
        segmentedActive: UIColor(hex: 0xFFFFFF), crimson: UIColor(hex: 0xDC143C), flagBlue: UIColor(hex: 0x003893),
        emblem: UIColor(hex: 0xFFFFFF), hairline: UIColor(red: 24/255, green: 24/255, blue: 22/255, alpha: 0.07),
        promptBackground: UIColor(hex: 0xF8F8F6), promptBorder: UIColor(hex: 0xC6C6C0),
        pressHighlight: UIColor(red: 0x1D/255, green: 0x1D/255, blue: 0x1C/255, alpha: 28/255),
        textHighlight: UIColor(red: 0x0A/255, green: 0x63/255, blue: 1, alpha: 64/255))
    static let dark = ThemePalette(
        isDark: true,
        background: UIColor(hex: 0x1E1E1E), surface: UIColor(hex: 0x272727), surface2: UIColor(hex: 0x2E2E2E),
        surface3: UIColor(hex: 0x383838), ink: UIColor(hex: 0xE8E8E8), muted: UIColor(hex: 0xAAAAAA),
        faint: UIColor(hex: 0x9A9A9A), line: UIColor(hex: 0x3D3D3D), lineStrong: UIColor(hex: 0x555555),
        accent: UIColor(hex: 0xD7D7D7), onAccent: UIColor(hex: 0x222222), accentSoft: UIColor(hex: 0x353535),
        link: UIColor(hex: 0x8AB4FF), brandBlue: UIColor(hex: 0x6BA3FF), ring: UIColor(hex: 0x8AB4FF),
        tint: UIColor(hex: 0x1D3157), tintStrong: UIColor(hex: 0x294579), success: UIColor(hex: 0x7AD48B),
        warning: UIColor(hex: 0xF0B45B), chipBackground: UIColor(hex: 0x2B2B2B), segmentedTrack: UIColor(hex: 0x2F2F2F),
        segmentedActive: UIColor(hex: 0x3E3E3E), crimson: UIColor(hex: 0x7A1129), flagBlue: UIColor(hex: 0x003893),
        emblem: UIColor(hex: 0xF3E4E7), hairline: UIColor(red: 1, green: 1, blue: 1, alpha: 0.07),
        promptBackground: UIColor(hex: 0x2E2E2E), promptBorder: UIColor(hex: 0x555555),
        pressHighlight: UIColor(red: 1, green: 1, blue: 1, alpha: 60/255),
        textHighlight: UIColor(red: 0xD7/255, green: 0xD7/255, blue: 0xD7/255, alpha: 90/255))
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
    var rgba: (CGFloat, CGFloat, CGFloat, CGFloat) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        return (r, g, b, a)
    }
    func mixed(with other: UIColor, by t: CGFloat) -> UIColor {
        let a = rgba, b = other.rgba
        let k = min(max(t, 0), 1)
        return UIColor(red: a.0 + (b.0 - a.0) * k, green: a.1 + (b.1 - a.1) * k,
                       blue: a.2 + (b.2 - a.2) * k, alpha: a.3 + (b.3 - a.3) * k)
    }
}

/// Dynamic tokens that resolve from the trait collection, so existing screens repaint when appearance changes.
enum AppTheme {
    static func palette(_ traits: UITraitCollection) -> ThemePalette {
        traits.userInterfaceStyle == .dark ? .dark : .light
    }
    private static func token(_ key: KeyPath<ThemePalette, UIColor>) -> UIColor {
        UIColor { traits in palette(traits)[keyPath: key] }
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
    static let promptBackground = token(\.promptBackground)
    static let promptBorder = token(\.promptBorder)
}

extension UIView {
    /// A layer border colour that follows light/dark changes.
    func themedBorder(_ color: UIColor, width: CGFloat) {
        layer.borderWidth = width
        layer.borderColor = color.resolvedColor(with: traitCollection).cgColor
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: UIView, _) in
            view.layer.borderColor = color.resolvedColor(with: view.traitCollection).cgColor
        }
    }
}

// MARK: - Preference and store

enum AppearancePreference: String, CaseIterable {
    case system, light, dark

    func resolvedDark(systemDark: Bool) -> Bool {
        switch self {
        case .system: return systemDark
        case .light: return false
        case .dark: return true
        }
    }
    /// Tapping the header switch while System (or an explicit choice) is shown sets
    /// the explicit opposite of the resolved appearance.
    static func tapped(resolvedDark: Bool) -> AppearancePreference {
        resolvedDark ? .light : .dark
    }
    var overrideStyle: UIUserInterfaceStyle {
        switch self {
        case .system: return .unspecified
        case .light: return .light
        case .dark: return .dark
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

/// Stored in UserDefaults.standard under `neptypeAppearance`; existing installs keep Dark once.
final class AppearanceStore {
    static let key = "neptypeAppearance"
    private let defaults: UserDefaults
    private let hasLegacyDraft: () -> Bool

    init(defaults: UserDefaults = .standard, hasLegacyDraft: @escaping () -> Bool = AppearanceStore.defaultDraftExists) {
        self.defaults = defaults
        self.hasLegacyDraft = hasLegacyDraft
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
        let keys = defaults.dictionaryRepresentation().keys
        return keys.contains { $0.hasPrefix("neptype.") && $0 != Self.key } || hasLegacyDraft()
    }

    static func defaultDraftExists() -> Bool {
        guard let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return false }
        let folder = support.appendingPathComponent(Bundle.main.bundleIdentifier ?? "app.neptype.pad", isDirectory: true)
        return FileManager.default.fileExists(atPath: folder.appendingPathComponent("draft-v1.json").path)
    }
}

/// Applies the preference to every window and coordinates the cross-fade.
final class AppearanceManager {
    static let shared = AppearanceManager()
    static let changed = Notification.Name("NepTypeAppearanceChanged")

    var store: AppearanceStore
    private(set) var preference: AppearancePreference

    init(store: AppearanceStore = AppearanceStore()) {
        self.store = store
        self.preference = store.read()
    }

    static func systemIsDark() -> Bool {
        UIScreen.main.traitCollection.userInterfaceStyle == .dark
    }

    func reload() { preference = store.read() }

    private func allWindows() -> [UIWindow] {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap { $0.windows }
    }

    func apply(to window: UIWindow? = nil) {
        preference = store.read()
        for item in allWindows() + (window.map { [$0] } ?? []) {
            item.overrideUserInterfaceStyle = preference.overrideStyle
        }
        NotificationCenter.default.post(name: Self.changed, object: self)
    }

    /// Changes preference; fades the window and lifts a live copy of the pressed control above the fade.
    func set(_ next: AppearancePreference, in window: UIWindow?, lifted: UIView? = nil,
             makeLift: ((_ oldDark: Bool, _ newDark: Bool, _ oldPreference: AppearancePreference, _ newPreference: AppearancePreference) -> UIView?)? = nil) {
        let oldPreference = preference
        let oldDark: Bool
        if let style = window?.traitCollection.userInterfaceStyle { oldDark = style == .dark }
        else { oldDark = oldPreference.resolvedDark(systemDark: Self.systemIsDark()) }
        let newDark = next.resolvedDark(systemDark: Self.systemIsDark())
        let animate = !UIAccessibility.isReduceMotionEnabled && oldDark != newDark && window != nil
        var snapshot: UIImage?
        if animate, let window {
            let renderer = UIGraphicsImageRenderer(bounds: window.bounds)
            snapshot = renderer.image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: false) }
        }
        store.write(next)
        preference = next
        for item in allWindows() + (window.map { [$0] } ?? []) {
            item.overrideUserInterfaceStyle = next.overrideStyle
        }
        NotificationCenter.default.post(name: Self.changed, object: self)
        guard animate, let window, let snapshot else {
            lifted?.alpha = 1
            return
        }
        let overlay = UIImageView(image: snapshot)
        overlay.frame = window.bounds
        overlay.isUserInteractionEnabled = false
        let wash = UIView(frame: window.bounds)
        wash.backgroundColor = newDark ? UIColor(red: 0x46/255, green: 0x74/255, blue: 1, alpha: 1)
            : UIColor(red: 1, green: 0xC4/255, blue: 0x5C/255, alpha: 1)
        wash.alpha = newDark ? 0.20 : 0.18
        wash.isUserInteractionEnabled = false
        window.addSubview(overlay)
        window.addSubview(wash)
        var clone: UIView?
        if let lifted, let makeLift {
            let frame = lifted.convert(lifted.bounds, to: window)
            if let copy = makeLift(oldDark, newDark, oldPreference, next), !frame.isEmpty {
                copy.frame = frame
                copy.isUserInteractionEnabled = false
                copy.accessibilityElementsHidden = true
                window.addSubview(copy)
                clone = copy
                lifted.alpha = 0
            }
        }
        UIView.animate(withDuration: 0.6, delay: 0, options: [.curveEaseOut, .allowUserInteraction]) {
            overlay.alpha = 0
            wash.alpha = 0
        } completion: { _ in
            overlay.removeFromSuperview()
            wash.removeFromSuperview()
            clone?.removeFromSuperview()
            lifted?.alpha = 1
        }
    }
}

// MARK: - Glyphs (adapted from nepali-theme-toggle, MIT, Copyright (c) 2026 Sanam Pakuwal)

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
        let oval = CGRect(x: cx - rx, y: cy - ry, width: rx * 2, height: ry * 2)
        if rotation == 0 {
            path.addArc(center: CGPoint(x: cx, y: cy), radius: rx, startAngle: theta1, endAngle: theta1 + delta, clockwise: delta < 0)
        } else {
            let arcPath = CGMutablePath()
            arcPath.addArc(center: CGPoint(x: cx, y: cy), radius: rx, startAngle: theta1, endAngle: theta1 + delta, clockwise: delta < 0)
            var transform = CGAffineTransform(translationX: cx, y: cy).rotated(by: phi).translatedBy(x: -cx, y: -cy)
            if let transformed = arcPath.copy(using: &transform) { path.addPath(transformed) }
        }
        _ = oval
    }
}

enum FlagGlyphs {
    private static let sunRays = SVGPath.parse("M2.108 7.866L0 12.84L-2.108 7.866ZM-2.108 7.866L-6.42 11.12L-5.758 5.758ZM-5.758 5.758L-11.12 6.42L-7.866 2.108ZM-7.866 2.108L-12.84 0L-7.866-2.108ZM-7.866-2.108L-11.12-6.42L-5.758-5.758ZM-5.758-5.758L-6.42-11.12L-2.108-7.866ZM-2.108-7.866L0-12.84L2.108-7.866ZM2.108-7.866L6.42-11.12L5.758-5.758ZM5.758-5.758L11.12-6.42L7.866-2.108ZM7.866-2.108L12.84 0L7.866 2.108ZM7.866 2.108L11.12 6.42L5.758 5.758ZM5.758 5.758L6.42 11.12L2.108 7.866Z")
    private static let moonCrescent = SVGPath.parse("M-11.95 23.483A12.84 12.84 0 0 0 11.95 23.483A11.95 11.95 0 0 1-11.95 23.483Z")
    private static let moonRays = SVGPath.parse("M2.128 23.907L1.507 21.47L0 23.484ZM3.932 25.113L4.291 22.623L2.128 23.907ZM5.138 26.917L6.422 24.754L3.932 25.113ZM5.561 29.045L7.575 27.538L5.138 26.917ZM5.138 31.173L7.575 30.552L5.561 29.045ZM3.932 32.977L6.422 33.336L5.138 31.173ZM0 23.484L-1.507 21.47L-2.128 23.907ZM-2.128 23.907L-4.291 22.623L-3.932 25.113ZM-3.932 25.113L-6.422 24.754L-5.138 26.917ZM-5.138 26.917L-7.575 27.538L-5.561 29.045ZM-5.561 29.045L-7.575 30.552L-5.138 31.173ZM-5.138 31.173L-6.422 33.336L-3.932 32.977Z")
    private static let systemHalf = SVGPath.parse("M0-11A11 11 0 0 1 0 11Z")

    static func drawSun(in ctx: CGContext, rect: CGRect, color: UIColor) {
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
    static func drawMoon(in ctx: CGContext, rect: CGRect, color: UIColor) {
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
    static func drawSystem(in ctx: CGContext, rect: CGRect, color: UIColor) {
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

// MARK: - Controls

private func cubic(_ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat, _ x: CGFloat) -> CGFloat {
    let t = min(max(x, 0), 1)
    let inv = 1 - t
    return 3 * inv * inv * t * y1 + 3 * inv * t * t * y2 + t * t * t + 0 * x1
}

private func flagEase(_ t: CGFloat) -> CGFloat {
    // cubic-bezier(.22, 1, .36, 1), solved by Newton iteration
    let x = min(max(t, 0), 1)
    var guess = x
    for _ in 0..<6 {
        let bx = 3 * (1 - guess) * (1 - guess) * guess * 0.22 + 3 * (1 - guess) * guess * guess * 0.36 + guess * guess * guess
        let dx = 3 * (1 - guess) * (1 - guess) * 0.22 + 6 * (1 - guess) * guess * (0.36 - 0.22) + 3 * guess * guess * (1 - 0.36)
        if abs(bx - x) < 0.0001 || dx == 0 { break }
        guess -= (bx - x) / dx
    }
    let t2 = min(max(guess, 0), 1)
    return cubic(0.22, 1, 0.36, 1, t2)
}
private func easeOutCurve(_ t: CGFloat) -> CGFloat {
    let x = min(max(t, 0), 1)
    return 1 - pow(1 - x, 3)
}

/// Reference `switch` variant with the sliding crimson knob and sun/moon rotation.
final class FlagSwitchControl: UIControl {
    private(set) var preference: AppearancePreference
    private(set) var dark: Bool
    private var fromOn: CGFloat
    private var toOn: CGFloat
    private var colorFrom: CGFloat
    private var colorTo: CGFloat
    private var fraction: CGFloat = 1
    private var startedAt: CFTimeInterval = 0
    private var display: CADisplayLink?
    private var pressAmount: CGFloat = 0
    var onToggle: (() -> Void)?

    init(preference: AppearancePreference, dark: Bool, fromDark: Bool? = nil, onToggle: (() -> Void)? = nil) {
        self.preference = preference
        self.dark = dark
        self.fromOn = (fromDark ?? dark) ? 1 : 0
        self.toOn = dark ? 1 : 0
        self.colorFrom = fromOn
        self.colorTo = toOn
        self.fraction = (fromDark != nil && fromDark != dark) ? 0 : 1
        self.onToggle = onToggle
        super.init(frame: .zero)
        backgroundColor = .clear
        isOpaque = false
        clipsToBounds = false
        isAccessibilityElement = true
        accessibilityTraits = [.button, .toggleButton]
        addTarget(self, action: #selector(tapped), for: .touchUpInside)
        updateAccessibility()
        NotificationCenter.default.addObserver(self, selector: #selector(managerChanged), name: AppearanceManager.changed, object: nil)
        if fraction < 1 { postStart() }
    }
    required init?(coder: NSCoder) { fatalError() }
    @objc private func managerChanged() {
        let pref = AppearanceManager.shared.preference
        let dark = pref == .system ? ((window?.traitCollection.userInterfaceStyle == .dark) ?? (traitCollection.userInterfaceStyle == .dark))
            : (pref == .dark)
        if pref != preference || dark != self.dark {
            setState(preference: pref, dark: dark, animated: !UIAccessibility.isReduceMotionEnabled)
        }
    }
    deinit {
        display?.invalidate()
        NotificationCenter.default.removeObserver(self)
    }
    override var intrinsicContentSize: CGSize { CGSize(width: 60, height: 44) }
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        let r = bounds.insetBy(dx: min(0, (bounds.width - 44) / 2), dy: 0)
        return r.contains(point)
    }
    private func updateAccessibility() {
        accessibilityLabel = preference == .system
            ? "Dark theme, following system (\(dark ? "dark" : "light") now)" : "Dark theme"
        accessibilityValue = dark ? "On" : "Off"
    }
    @objc private func tapped() { onToggle?() }
    func setState(preference: AppearancePreference, dark: Bool, animated: Bool) {
        self.preference = preference
        updateAccessibility()
        if self.dark == dark { invalidateIntrinsicContentSize(); setNeedsDisplay(); return }
        let target: CGFloat = dark ? 1 : 0
        let current = fromOn + (toOn - fromOn) * flagEase(fraction)
        let currentColor = colorFrom + (colorTo - colorFrom) * easeOutCurve(fraction)
        self.dark = dark
        fromOn = current; colorFrom = currentColor; toOn = target; colorTo = target
        fraction = 0
        if animated && !UIAccessibility.isReduceMotionEnabled && window != nil {
            startDisplay()
        } else {
            fraction = 1; setNeedsDisplay()
        }
        updateAccessibility()
    }
    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        guard preference == .system else { setNeedsDisplay(); return }
        let nowDark = traitCollection.userInterfaceStyle == .dark
        if nowDark != dark { setState(preference: preference, dark: nowDark, animated: true) } else { setNeedsDisplay() }
    }
    private func postStart() {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.window != nil else { return }
            if UIAccessibility.isReduceMotionEnabled { self.fraction = 1; self.setNeedsDisplay() } else { self.startDisplay() }
        }
    }
    private func startDisplay() {
        display?.invalidate()
        startedAt = CACurrentMediaTime()
        let link = CADisplayLink(target: self, selector: #selector(tick))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        link.add(to: .main, forMode: .common)
        display = link
    }
    @objc private func tick() {
        let elapsed = CACurrentMediaTime() - startedAt
        fraction = min(1, CGFloat(elapsed / 0.45))
        setNeedsDisplay()
        if fraction >= 1 { display?.invalidate(); display = nil }
    }
    override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        UIView.animate(withDuration: 0.2) { self.pressAmount = 1 }
        return super.beginTracking(touch, with: event)
    }
    override func endTracking(_ touch: UITouch?, with event: UIEvent?) {
        UIView.animate(withDuration: 0.2) { self.pressAmount = 0 }
        super.endTracking(touch, with: event)
    }
    override func cancelTracking(with event: UIEvent?) {
        UIView.animate(withDuration: 0.2) { self.pressAmount = 0 }
        super.cancelTracking(with: event)
    }
    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let em: CGFloat = 32
        let trackW = 1.8333 * em, trackH = em
        let left = (bounds.width - trackW) / 2, top = (bounds.height - trackH) / 2
        let border = max(1, 0.0417 * em)
        let t = min(max(fraction, 0), 1)
        let move = t >= 1 ? 1 : flagEase(t)
        let colorT = t >= 1 ? 1 : easeOutCurve(t)
        let fadeT = t >= 1 ? 1 : easeOutCurve(min(1, t / 0.6))
        let on = fromOn + (toOn - fromOn) * move
        let colorOn = colorFrom + (colorTo - colorFrom) * colorT
        let fadeOn = fromOn + (toOn - fromOn) * fadeT
        let light = ThemePalette.light, night = ThemePalette.dark
        let ink = light.ink.mixed(with: night.ink, by: colorOn)
        let trackRect = CGRect(x: left, y: top, width: trackW, height: trackH)
        ctx.setFillColor(ink.withAlphaComponent(0.08).cgColor)
        ctx.addPath(UIBezierPath(roundedRect: trackRect, cornerRadius: trackH / 2).cgPath); ctx.fillPath()
        ctx.setStrokeColor(ink.withAlphaComponent(0.22 + 0.23 * (isHighlighted ? 1 : pressAmount)).cgColor)
        ctx.setLineWidth(border)
        ctx.addPath(UIBezierPath(roundedRect: trackRect.insetBy(dx: border / 2, dy: border / 2), cornerRadius: trackH / 2).cgPath); ctx.strokePath()
        let knobD = 0.75 * em
        let knobX = left + border + 0.0833 * em + on * 0.8333 * em
        let knobY = top + (trackH - knobD) / 2
        let cx = knobX + knobD / 2, cy = knobY + knobD / 2
        ctx.setFillColor(UIColor.black.withAlphaComponent(0.22).cgColor)
        ctx.fillEllipse(in: CGRect(x: cx - knobD / 2, y: cy - knobD / 2 + 1, width: knobD, height: knobD))
        let knob = light.crimson.mixed(with: night.crimson, by: colorOn)
        let mark = light.emblem.mixed(with: night.emblem, by: colorOn)
        ctx.setFillColor(knob.cgColor)
        ctx.fillEllipse(in: CGRect(x: cx - knobD / 2, y: cy - knobD / 2, width: knobD, height: knobD))
        let glyph = 0.58 * em
        let sunOpacity = max(0, 1 - fadeOn)
        if sunOpacity > 0.001 {
            ctx.saveGState()
            ctx.translateBy(x: cx, y: cy); ctx.rotate(by: 90 * .pi / 180 * on)
            let scale = 1 - 0.4 * on; ctx.scaleBy(x: scale, y: scale)
            FlagGlyphs.drawSun(in: ctx, rect: CGRect(x: -glyph / 2, y: -glyph / 2, width: glyph, height: glyph), color: mark.withAlphaComponent(sunOpacity))
            ctx.restoreGState()
        }
        let moonOpacity = min(max(fadeOn, 0), 1)
        if moonOpacity > 0.001 {
            ctx.saveGState()
            ctx.translateBy(x: cx, y: cy); ctx.rotate(by: -90 * .pi / 180 * (1 - on))
            let scale = 0.6 + 0.4 * on; ctx.scaleBy(x: scale, y: scale)
            FlagGlyphs.drawMoon(in: ctx, rect: CGRect(x: -glyph / 2, y: -glyph / 2, width: glyph, height: glyph), color: mark.withAlphaComponent(moonOpacity))
            ctx.restoreGState()
        }
    }
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { display?.invalidate(); display = nil }
    }
}

/// Reference `segmented` variant: Light / System / Dark under one crimson pill.
final class AppearanceSegmentedControl: UIView {
    private let visualSize: CGFloat = 40
    private let interactive: Bool
    private var preference: AppearancePreference
    private var dark: Bool
    private var pick: CGFloat
    private var darkProgress: CGFloat
    private var fromPick: CGFloat
    private var toPick: CGFloat
    private var fromDarkValue: CGFloat
    private var toDarkValue: CGFloat
    private var fraction: CGFloat = 1
    private var startedAt: CFTimeInterval = 0
    private var display: CADisplayLink?
    private var options: [SegmentOption] = []
    var onSelect: ((AppearancePreference) -> Void)?

    init(preference: AppearancePreference, fromPreference: AppearancePreference? = nil, initialDark: Bool? = nil,
         fromDark: Bool? = nil, interactive: Bool = true, onSelect: ((AppearancePreference) -> Void)? = nil) {
        let dark = initialDark ?? (AppearanceManager.shared.preference.resolvedDark(systemDark: AppearanceManager.systemIsDark()))
        self.preference = preference
        self.dark = dark
        self.interactive = interactive
        self.onSelect = onSelect
        let from = fromPreference ?? preference
        self.fromPick = CGFloat(from.index)
        self.toPick = CGFloat(preference.index)
        self.pick = fromPick
        self.fromDarkValue = (fromDark ?? dark) ? 1 : 0
        self.toDarkValue = dark ? 1 : 0
        self.darkProgress = fromDarkValue
        self.fraction = (fromPreference != nil && fromPreference != preference) || (fromDark != nil && fromDark != dark) ? 0 : 1
        super.init(frame: .zero)
        backgroundColor = .clear
        isOpaque = false
        clipsToBounds = false
        layer.masksToBounds = false
        setContentCompressionResistancePriority(.required, for: .horizontal)
        setContentHuggingPriority(.required, for: .horizontal)
        for index in 0..<3 {
            let option = SegmentOption(index: index, parent: self)
            addSubview(option)
            options.append(option)
        }
        isAccessibilityElement = false
        accessibilityLabel = "Appearance"
        accessibilityContainerType = interactive ? .semanticGroup : .none
        accessibilityElements = interactive ? options : nil
        NotificationCenter.default.addObserver(self, selector: #selector(managerChanged), name: AppearanceManager.changed, object: nil)
        updateAccessibility()
        apply()
        if fraction < 1 { postStart() }
    }
    required init?(coder: NSCoder) { fatalError() }
    @objc private func managerChanged() {
        let pref = AppearanceManager.shared.preference
        let dark = pref == .system ? ((window?.traitCollection.userInterfaceStyle == .dark) ?? (traitCollection.userInterfaceStyle == .dark))
            : (pref == .dark)
        if pref != preference || dark != self.dark {
            setState(preference: pref, dark: dark, animated: !UIAccessibility.isReduceMotionEnabled)
        }
    }
    override var intrinsicContentSize: CGSize { CGSize(width: 132, height: 48) }
    override func layoutSubviews() {
        super.layoutSubviews()
        let cell = bounds.width / 3
        for (i, option) in options.enumerated() {
            option.frame = CGRect(x: CGFloat(i) * cell, y: 0, width: cell, height: bounds.height)
        }
    }
    func setState(preference: AppearancePreference, dark: Bool, animated: Bool) {
        if preference == self.preference && dark == self.dark { return }
        let oldDark = self.dark
        self.preference = preference
        self.dark = dark
        fromPick = currentPick
        toPick = CGFloat(preference.index)
        fromDarkValue = darkProgress
        toDarkValue = dark ? 1 : 0
        fraction = 0
        updateAccessibility()
        if animated && !UIAccessibility.isReduceMotionEnabled && window != nil && (fromPick != toPick || oldDark != dark) {
            startDisplay()
        } else {
            fraction = 1
            apply()
        }
    }
    private var currentPick: CGFloat {
        fraction >= 1 ? toPick : fromPick + (toPick - fromPick) * flagEase(fraction)
    }
    private func postStart() {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.window != nil else { return }
            if UIAccessibility.isReduceMotionEnabled { self.fraction = 1; self.apply() } else { self.startDisplay() }
        }
    }
    private func startDisplay() {
        display?.invalidate()
        startedAt = CACurrentMediaTime()
        let link = CADisplayLink(target: self, selector: #selector(tick))
        link.add(to: .main, forMode: .common)
        display = link
    }
    @objc private func tick() {
        fraction = min(1, CGFloat((CACurrentMediaTime() - startedAt) / 0.45))
        apply()
        if fraction >= 1 { display?.invalidate(); display = nil }
    }
    private func apply() {
        let t = min(max(fraction, 0), 1)
        let eased = t >= 1 ? 1 : flagEase(t)
        pick = fromPick + (toPick - fromPick) * eased
        darkProgress = fromDarkValue + (toDarkValue - fromDarkValue) * easeOutCurve(t)
        let optionFraction = easeOutCurve(min(1, t * 1.8))
        let toIndex = Int(toPick.rounded()), fromIndex = Int(fromPick.rounded())
        for (index, option) in options.enumerated() {
            if index == toIndex && index == fromIndex { option.selectedFraction = 1 }
            else if index == toIndex { option.selectedFraction = optionFraction }
            else if index == fromIndex { option.selectedFraction = 1 - optionFraction }
            else { option.selectedFraction = 0 }
            option.setNeedsDisplay()
        }
        setNeedsDisplay()
    }
    private func updateAccessibility() {
        for (index, option) in options.enumerated() {
            option.accessibilityTraits = index == preference.index ? [.button, .selected] : .button
        }
    }
    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        guard preference == .system else { setNeedsDisplay(); return }
        let nowDark = traitCollection.userInterfaceStyle == .dark
        if nowDark != dark { setState(preference: preference, dark: nowDark, animated: true) } else { setNeedsDisplay() }
    }
    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let em = visualSize
        let trackW = 3 * em, trackH = em
        let left = (bounds.width - trackW) / 2, top = (bounds.height - trackH) / 2
        let border = max(1, 0.0417 * em)
        let trackRect = CGRect(x: left, y: top, width: trackW, height: trackH)
        let ink = ThemePalette.light.ink.mixed(with: ThemePalette.dark.ink, by: darkProgress)
        let light = ThemePalette.light, night = ThemePalette.dark
        ctx.setFillColor(ink.withAlphaComponent(0.08).cgColor)
        ctx.addPath(UIBezierPath(roundedRect: trackRect, cornerRadius: trackH / 2).cgPath); ctx.fillPath()
        ctx.setStrokeColor(ink.withAlphaComponent(0.22).cgColor)
        ctx.setLineWidth(border)
        ctx.addPath(UIBezierPath(roundedRect: trackRect.insetBy(dx: border / 2, dy: border / 2), cornerRadius: trackH / 2).cgPath); ctx.strokePath()
        let pillD = 0.8333 * em
        let pillLeft = left + border + 0.125 * em + currentPick * 0.9167 * em
        let pillTop = top + (trackH - pillD) / 2
        ctx.setFillColor(UIColor.black.withAlphaComponent(0.22).cgColor)
        ctx.fillEllipse(in: CGRect(x: pillLeft, y: pillTop + 1, width: pillD, height: pillD))
        let pill = light.crimson.mixed(with: night.crimson, by: darkProgress)
        ctx.setFillColor(pill.cgColor)
        ctx.fillEllipse(in: CGRect(x: pillLeft, y: pillTop, width: pillD, height: pillD))
        let pad = 0.0833 * em
        let contentLeft = left + border + pad
        let cellW = (trackW - 2 * (border + pad)) / 3
        let cy = top + trackH / 2
        let glyph = 0.48 * em
        for (index, option) in options.enumerated() {
            let x = contentLeft + cellW * (CGFloat(index) + 0.5)
            let ink = light.ink.mixed(with: night.ink, by: darkProgress)
            let emblem = light.emblem.mixed(with: night.emblem, by: darkProgress)
            let color = ink.withAlphaComponent(0.62).mixed(with: emblem, by: option.selectedFraction)
            let r = CGRect(x: x - glyph / 2, y: cy - glyph / 2, width: glyph, height: glyph)
            switch index {
            case 0: FlagGlyphs.drawSun(in: ctx, rect: r, color: color)
            case 1: FlagGlyphs.drawSystem(in: ctx, rect: r, color: color)
            default: FlagGlyphs.drawMoon(in: ctx, rect: r, color: color)
            }
        }
    }
    deinit {
        display?.invalidate()
        NotificationCenter.default.removeObserver(self)
    }

    func focusSelected() {
        UIAccessibility.post(notification: .layoutChanged, argument: options[preference.index])
    }

    private final class SegmentOption: UIView {
        let index: Int
        weak var parent: AppearanceSegmentedControl?
        var selectedFraction: CGFloat = 0
        private var label: String { ["Light", "System", "Dark"][index] }

        init(index: Int, parent: AppearanceSegmentedControl) {
            self.index = index
            self.parent = parent
            super.init(frame: .zero)
            isAccessibilityElement = parent.interactive
            accessibilityLabel = label
            accessibilityTraits = .button
            backgroundColor = .clear
            if parent.interactive { addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped))) }
        }
        required init?(coder: NSCoder) { fatalError() }
        @objc private func tapped() {
            guard let parent, parent.interactive else { return }
            let next = [AppearancePreference.light, .system, .dark][index]
            if next != parent.preference { parent.onSelect?(next) }
        }

    }
}

extension AppearancePreference {
    var index: Int {
        switch self {
        case .light: return 0
        case .system: return 1
        case .dark: return 2
        }
    }
}

// MARK: - Appearance card

final class AppearanceCardView: UIView {
    private let manager: AppearanceManager
    private let control: AppearanceSegmentedControl
    private let stateTitle = UILabel()
    private let stateDetail = UILabel()
    private let onRequest: (AppearancePreference, UIView) -> Void

    init(manager: AppearanceManager = .shared, onRequest: @escaping (AppearancePreference, UIView) -> Void) {
        self.manager = manager
        self.onRequest = onRequest
        let dark = manager.preference.resolvedDark(systemDark: AppearanceManager.systemIsDark())
        self.control = AppearanceSegmentedControl(preference: manager.preference, initialDark: dark)
        super.init(frame: .zero)
        backgroundColor = AppTheme.surface
        layer.cornerRadius = 16
        layer.borderWidth = 1
        themedBorder(AppTheme.line, width: 1)
        let title = UILabel()
        title.text = "Appearance"
        title.font = .preferredFont(forTextStyle: .headline)
        title.textColor = AppTheme.ink
        title.adjustsFontForContentSizeCategory = true
        let subtitle = UILabel()
        subtitle.text = "Choose Light, Dark, or follow this device."
        subtitle.font = .preferredFont(forTextStyle: .footnote)
        subtitle.textColor = AppTheme.muted
        subtitle.numberOfLines = 0
        subtitle.adjustsFontForContentSizeCategory = true
        stateTitle.font = .preferredFont(forTextStyle: .subheadline)
        stateTitle.textColor = AppTheme.ink
        stateTitle.adjustsFontForContentSizeCategory = true
        stateDetail.font = .preferredFont(forTextStyle: .footnote)
        stateDetail.textColor = AppTheme.muted
        stateDetail.numberOfLines = 0
        stateDetail.adjustsFontForContentSizeCategory = true
        let state = UIStackView(arrangedSubviews: [stateTitle, stateDetail])
        state.axis = .vertical
        state.spacing = 2
        let row = UIStackView(arrangedSubviews: [state, control])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 8
        let divider = UIView()
        divider.backgroundColor = AppTheme.hairline
        divider.heightAnchor.constraint(equalToConstant: 1).isActive = true
        let icon = UIImageView(image: UIImage(systemName: "keyboard"))
        icon.tintColor = AppTheme.muted
        icon.contentMode = .center
        icon.widthAnchor.constraint(equalToConstant: 18).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 18).isActive = true
        let note = UILabel()
        note.text = "App screens only. Your keyboard keeps following the device."
        note.font = .preferredFont(forTextStyle: .caption1)
        note.textColor = AppTheme.muted
        note.numberOfLines = 0
        note.adjustsFontForContentSizeCategory = true
        let noteRow = UIStackView(arrangedSubviews: [icon, note])
        noteRow.axis = .horizontal
        noteRow.alignment = .top
        noteRow.spacing = 8
        let stack = UIStackView(arrangedSubviews: [title, subtitle, row, divider, noteRow])
        stack.axis = .vertical
        stack.spacing = 10
        stack.setCustomSpacing(2, after: title)
        stack.setCustomSpacing(2, after: subtitle)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 14),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -14)
        ])
        control.onSelect = { [weak self] next in
            guard let self else { return }
            self.onRequest(next, self.control)
        }
        updateState()
        NotificationCenter.default.addObserver(self, selector: #selector(updateState), name: AppearanceManager.changed, object: manager)
    }
    required init?(coder: NSCoder) { fatalError() }
    deinit { NotificationCenter.default.removeObserver(self) }
    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        updateState()
    }
    @objc private func updateState() {
        let preference = manager.preference
        let dark = traitCollection.userInterfaceStyle == .dark
        let (title, detail) = AppearancePreference.stateText(preference, dark: dark)
        stateTitle.text = title
        stateDetail.text = detail
    }
}

// MARK: - Ambient background

final class AmbientView: UIView {
    private let baseLayer = CALayer()
    private let glowLayer = CALayer()
    private let raysLayer = CALayer()
    private let starsLayer = CALayer()
    private var starLayers: [CALayer] = []
    private var builtSize = CGSize.zero
    private var builtDark: Bool?
    private var hasAnimations = false
    private let imageScale: CGFloat = 2

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        backgroundColor = .clear
        isOpaque = false
        clipsToBounds = true
        layer.masksToBounds = true
        for item in [baseLayer, glowLayer, raysLayer, starsLayer] {
            item.masksToBounds = false
            layer.addSublayer(item)
        }
    }
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        buildIfNeeded()
    }
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            buildIfNeeded(force: true)
            updateAnimations()
        } else {
            stopAnimations()
        }
    }
    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        guard previous?.userInterfaceStyle != traitCollection.userInterfaceStyle else { return }
        buildIfNeeded(force: true)
        updateAnimations()
    }

    private func render(_ size: CGSize, opaque: Bool, draw: (CGContext, CGSize) -> Void) -> CGImage? {
        guard size.width > 0, size.height > 0 else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = imageScale
        format.opaque = opaque
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.image { context in draw(context.cgContext, size) }.cgImage
    }

    private func buildIfNeeded(force: Bool = false) {
        let size = bounds.size
        let palette = AppTheme.palette(traitCollection)
        guard size.width > 0, size.height > 0 else { return }
        if !force, size == builtSize, builtDark == palette.isDark, baseLayer.contents != nil { return }
        builtSize = size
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

        // Static sky wash, rendered once at 1x and stretched smoothly.
        baseLayer.contents = render(size, opaque: true) { ctx, size in
            let space = CGColorSpaceCreateDeviceRGB()
            let colors = palette.isDark
                ? [UIColor(red: 150/255, green: 185/255, blue: 1, alpha: 22/255).cgColor,
                   UIColor(red: 150/255, green: 185/255, blue: 1, alpha: 0).cgColor]
                : [UIColor(red: 1, green: 252/255, blue: 244/255, alpha: 34/255).cgColor,
                   UIColor(red: 1, green: 252/255, blue: 244/255, alpha: 0).cgColor,
                   UIColor(red: 1, green: 224/255, blue: 180/255, alpha: 10/255).cgColor]
            let locations: [CGFloat] = palette.isDark ? [0, 0.55] : [0, 0.42, 1]
            ctx.setFillColor(palette.background.cgColor)
            ctx.fill(CGRect(origin: .zero, size: size))
            if let gradient = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: locations) {
                ctx.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
            }
        }

        let ox = size.width * 0.80, oy = -size.height * 0.08
        let radius = max(size.width, size.height) * 0.72
        glowLayer.contents = render(size, opaque: false) { ctx, size in
            let colors = palette.isDark
                ? [UIColor(red: 190/255, green: 210/255, blue: 1, alpha: 33/255).cgColor,
                   UIColor(red: 190/255, green: 210/255, blue: 1, alpha: 10/255).cgColor,
                   UIColor(red: 190/255, green: 210/255, blue: 1, alpha: 0).cgColor]
                : [UIColor(red: 1, green: 196/255, blue: 92/255, alpha: 66/255).cgColor,
                   UIColor(red: 1, green: 196/255, blue: 92/255, alpha: 20/255).cgColor,
                   UIColor(red: 1, green: 196/255, blue: 92/255, alpha: 0).cgColor]
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 0.47, 0.78]) {
                ctx.drawRadialGradient(gradient, startCenter: CGPoint(x: ox, y: oy), startRadius: 0,
                                       endCenter: CGPoint(x: ox, y: oy), endRadius: radius, options: [])
            }
            _ = size
        }

        if !palette.isDark {
            raysLayer.contents = render(size, opaque: false) { ctx, size in
                let rx = size.width * 0.72, ry = size.height * 0.62
                ctx.saveGState()
                UIBezierPath(ovalIn: CGRect(x: ox - rx, y: oy - ry, width: rx * 2, height: ry * 2)).addClip()
                ctx.translateBy(x: ox, y: oy)
                ctx.setFillColor(UIColor(red: 1, green: 184/255, blue: 76/255, alpha: 18/255).cgColor)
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
                // Soft elliptical mask baked into the cached image.
                ctx.saveGState()
                ctx.translateBy(x: ox, y: oy)
                ctx.scaleBy(x: rx, y: ry)
                let clear = palette.background.withAlphaComponent(0).cgColor
                let bg = palette.background.cgColor
                if let mask = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                         colors: [clear, clear, bg, bg] as CFArray, locations: [0, 0.18, 0.78, 1]) {
                    ctx.drawRadialGradient(mask, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 1, options: [])
                }
                ctx.restoreGState()
            }
            raysLayer.anchorPoint = CGPoint(x: 0.80, y: -0.08)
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
                    for (i, star) in pattern.enumerated() {
                        let x = xBase + star.0, y = CGFloat(row + 1) * stepY + star.1
                        if x > size.width || y > field { continue }
                        let mask = min(max((field - y) / (field * 0.72), 0), 1)
                        let baseAlpha = 92.0 / 255.0 * mask * mask
                        let layer = CALayer()
                        let r = star.2
                        layer.frame = CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)
                        layer.cornerRadius = r
                        layer.backgroundColor = UIColor.white.cgColor
                        layer.opacity = Float(baseAlpha)
                        starsLayer.addSublayer(layer)
                        starLayers.append(layer)
                        _ = i
                    }
                    xBase += stepX
                }
                row += 1
                yBase += stepY
            }
        }
        CATransaction.commit()
    }

    private func updateAnimations() {
        guard window != nil, !UIAccessibility.isReduceMotionEnabled else {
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
        if let palette = builtDark, !palette {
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

extension UIView {
    /// Adds an ambient wash behind the existing subviews, filling this view.
    @discardableResult
    func addAmbientBackground() -> AmbientView {
        let ambient = AmbientView(frame: bounds)
        ambient.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        insertSubview(ambient, at: 0)
        return ambient
    }
}

// MARK: - Pressure helper for buttons

final class PressableButton: UIButton {
    override var isHighlighted: Bool {
        didSet { UIView.animate(withDuration: 0.12) { self.alpha = self.isHighlighted ? 0.7 : 1 } }
    }
}


/// Changes appearance from a card's segmented control, lifting a live copy above the fade.
func requestAppearanceChange(_ next: AppearancePreference, from control: UIView, in window: UIWindow?) {
    let manager = AppearanceManager.shared
    let oldPreference = manager.preference
    let oldDark: Bool
    if let style = window?.traitCollection.userInterfaceStyle { oldDark = style == .dark }
    else { oldDark = oldPreference.resolvedDark(systemDark: AppearanceManager.systemIsDark()) }
    let newDark = next.resolvedDark(systemDark: AppearanceManager.systemIsDark())
    if oldDark == newDark {
        manager.set(next, in: window)
        if let segmented = control as? AppearanceSegmentedControl {
            segmented.setState(preference: next, dark: newDark, animated: !UIAccessibility.isReduceMotionEnabled)
        }
        return
    }
    manager.set(next, in: window, lifted: control) { oldDark, newDark, oldPref, newPref in
        AppearanceSegmentedControl(preference: newPref, fromPreference: oldPref, initialDark: newDark, fromDark: oldDark,
                                   interactive: false, onSelect: nil)
    }
    if let segmented = control as? AppearanceSegmentedControl {
        segmented.setState(preference: next, dark: newDark, animated: false)
    }
}
