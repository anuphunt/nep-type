import Foundation

/// When a second Space tap becomes `। ` or `. `, and when it stays a space.
enum DoubleSpace {
    static let interval: TimeInterval = 0.5

    /// Marks that close a bracket or quote: the letter they follow decides.
    private static let closing: Set<Unicode.Scalar> = [")", "\"", "'", "”", "’"]

    enum Mark { case purnabiram, fullStop }

    /// The mark a second Space writes after `before`, or nil when the tap stays a space.
    /// `elapsed` is the time since the previous Space tap, or a negative value when there was none.
    static func decide(before: String, enabled: Bool, composing: Bool, literalField: Bool, elapsed: TimeInterval) -> Mark? {
        if !enabled || composing || literalField { return nil }
        if elapsed < 0 || elapsed >= interval { return nil }
        guard endsWithSpace(before), let previous = previousScalar(before) else { return nil }
        if isNepaliWord(previous) { return .purnabiram }
        if isEnglishLetter(previous) { return .fullStop }
        return nil
    }

    static func endsWithSpace(_ before: String) -> Bool {
        before.hasSuffix(" ") || before.hasSuffix("\u{a0}")
    }

    /// A Devanagari letter or a mark that belongs to the word. Digits and danda do not count.
    static func isNepaliWord(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x200C, 0x200D: return true
        case 0x0964...0x096F: return false
        case 0x0900...0x097F: return true
        default: return false
        }
    }

    static func isEnglishLetter(_ scalar: Unicode.Scalar) -> Bool {
        (0x41...0x5A).contains(scalar.value) || (0x61...0x7A).contains(scalar.value)
    }

    /// Replace the trailing space with `mark` and an ordinary space.
    static func replaced(_ before: String, mark: String) -> String {
        if !endsWithSpace(before) { return before + mark + " " }
        return String(before.dropLast()) + mark + " "
    }

    /// The character before the trailing space and any closing marks.
    private static func previousScalar(_ before: String) -> Unicode.Scalar? {
        before.unicodeScalars.dropLast().last { !closing.contains($0) }
    }
}
