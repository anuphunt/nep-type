import CoreGraphics

/// Where the key rows go, so each letter sits where it does on Apple's English keyboard (#260).
///
/// iOS gives a keyboard no way to read Apple's layout, so the upright sizes were measured from
/// screenshots of both keyboards. Tests/KeyLayoutTests.swift holds those measurements.
/// Rows are placed up from the bottom edge, which is at the same height on screen for both keyboards.
struct KeyLayout: Equatable {
    /// The suggestion bar, and the space between it and the first row.
    var bar: CGFloat = 40, underBar: CGFloat = 8
    var key: CGFloat, gap: CGFloat
    /// From the bottom of Apple's last row up from the bottom of this keyboard. Negative when
    /// Apple's row ends lower than iOS lets this keyboard draw; the last row is then shorter.
    var bottom: CGFloat
    /// The rows share whatever height iOS gives, instead of keeping their size and place from the bottom.
    var stretches = false

    /// The whole keyboard, with its four rows.
    var height: CGFloat { bar + underBar + bottom + 4 * key + 3 * gap }
    /// Extra height for a number row: one key and one gap, so the letter keys keep their size.
    var numberRowExtra: CGFloat { key + gap }
    func height(showingNumberRow: Bool) -> CGFloat { height + (showingNumberRow ? numberRowExtra : 0) }

    /// iPad.
    static let standard = KeyLayout(key: 43, gap: 11, bottom: 0, stretches: true)
    /// iPhone on its side; not yet matched to Apple's.
    static let landscape = KeyLayout(bar: 36, underBar: 6, key: 38, gap: 6, bottom: 6, stretches: true)

    /// Sizes not measured use the nearest group. iOS 25 and older use the iOS 26 numbers.
    static func portrait(screen: CGSize, iOS: Int) -> KeyLayout {
        let width = min(screen.width, screen.height), height = max(screen.width, screen.height)
        // iPhones with a home button have no strip with the globe below the keyboard. They are narrow;
        // a folding iPhone's screen is as short for its width, but has the strip.
        if height < 2 * width, width < 400 { return KeyLayout(key: 42, gap: 12, bottom: 4) }
        let new = iOS >= 27
        if width >= 408 { return KeyLayout(key: 45, gap: 11, bottom: new ? 7 : 5) }
        if width < 382 { return KeyLayout(key: 45, gap: 11, bottom: new ? -3.5 : 3.5) }
        return KeyLayout(key: 43, gap: 11, bottom: new ? -4 : 3)
    }

    /// The top and height of each row, first row first, in a key grid this tall.
    func rows(_ count: Int, in space: CGFloat) -> [(y: CGFloat, height: CGFloat)] {
        guard count > 0, space > 0 else { return Array(repeating: (0, 1), count: count) }
        if stretches {
            let height = max(1, (space - underBar - bottom - CGFloat(count - 1) * gap) / CGFloat(count))
            return (0..<count).map { (underBar + CGFloat($0) * (height + gap), height) }
        }
        // iOS can briefly give less room than asked for: shrink the rows to fit.
        let needed = bottom + CGFloat(count) * key + CGFloat(count - 1) * gap
        let scale = min(1, space / needed)
        return (0..<count).map { index in
            let below = bottom + CGFloat(count - 1 - index) * (key + gap)
            let y = space - (below + key) * scale
            return (y, max(1, min(key * scale, space - y)))
        }
    }
}
