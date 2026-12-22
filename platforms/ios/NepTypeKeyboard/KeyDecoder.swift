import CoreGraphics

/// Decides which key a touch meant.
///
/// 1. Thumbs land a little below the point they aim at, so the touch is read `lift` points higher.
///    A touch that starts inside Space, Shift, Delete or another non-letter key stays on that key.
/// 2. A touch near the edge between letter keys goes to the letter that more often comes next in
///    the word being typed, by the given KeyLetterModel. A touch in the middle of a letter key always types it.
/// Only arithmetic and one table lookup per nearby key: no engine call while typing.
enum KeyDecoder {
    struct Key {
        let frame: CGRect
        /// The letter it types, or nil for any other key.
        let letter: Character?
    }

    static var lift: CGFloat = 3
    /// Fraction of a key's half width and half height, around its centre, that always types it.
    static var core: CGFloat = 0.5
    /// How much one bit of letter likelihood counts against distance.
    static var languageWeight: Double = 0.45
    /// Spread of touches around the aimed point, as a fraction of a key's width and height.
    static var spread: Double = 0.4

    /// The index of the key meant, or nil when there are no keys. `context` is the word typed so
    /// far; pass nil where letters are not being typed as words (symbols, literal fields).
    /// `model` is the table of the typing mode (KeyLetterModel.forLanguage).
    static func choose(_ point: CGPoint, keys: [Key], context: Substring?, model: KeyLetterModel) -> Int? {
        guard let raw = nearest(point, keys) else { return nil }
        if keys[raw].letter == nil, keys[raw].frame.contains(point) { return raw }
        let lifted = CGPoint(x: point.x, y: point.y - lift)
        guard let best = nearest(lifted, keys) else { return nil }
        let key = keys[best]
        guard let context, key.letter != nil, languageWeight > 0 else { return best }
        let width = key.frame.width, height = key.frame.height
        if abs(lifted.x - key.frame.midX) <= core * width / 2, abs(lifted.y - key.frame.midY) <= core * height / 2 { return best }
        var choice = best, lowest = Double.infinity
        for (index, candidate) in keys.enumerated() {
            guard let letter = candidate.letter, distance(candidate.frame, lifted) <= 0.5 * width else { continue }
            let dx = Double(lifted.x - candidate.frame.midX) / Double(width)
            let dy = Double(lifted.y - candidate.frame.midY) / Double(height)
            let cost = (dx * dx + dy * dy) / (2 * spread * spread) / 0.693147 + languageWeight * model.bits(letter, after: context)
            if cost < lowest { lowest = cost; choice = index }
        }
        return choice
    }

    static func nearest(_ point: CGPoint, _ keys: [Key]) -> Int? {
        keys.indices.min { distance(keys[$0].frame, point) < distance(keys[$1].frame, point) }
    }

    static func distance(_ rect: CGRect, _ point: CGPoint) -> CGFloat {
        let dx = max(rect.minX - point.x, 0, point.x - rect.maxX)
        let dy = max(rect.minY - point.y, 0, point.y - rect.maxY)
        return (dx * dx + dy * dy).squareRoot()
    }
}
