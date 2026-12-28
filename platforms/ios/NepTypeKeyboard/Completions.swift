import Foundation

/// A completion the user tapped, and the letters typed for it, to bring them back after a wrong tap.
struct TappedCompletion {
    let value: String
    let typed: String

    private static func inWord(_ scalar: Unicode.Scalar) -> Bool {
        scalar.properties.isAlphabetic || (0x0900...0x0963).contains(scalar.value)
    }
    /// What to take out to go back to the letters; nil when the caret is no longer beside the word.
    /// An optional trailing boundary character (space, newline or closing punctuation) anchors
    /// the corrected word with at most one boundary before the caret.
    func written(before: String?, after: String?, boundary: String? = nil) -> String? {
        if let next = after?.unicodeScalars.first, Self.inWord(next) { return nil }
        let context = Array((before ?? "").unicodeScalars)
        var texts = [value + " ", value]
        if let boundary, !boundary.isEmpty, boundary != " " {
            texts.insert(value + boundary, at: 0)
        }
        var seen = Set<String>()
        for text in texts where seen.insert(text).inserted {
            let scalars = Array(text.unicodeScalars)
            guard context.count >= scalars.count, context.suffix(scalars.count).elementsEqual(scalars) else { continue }
            if let previous = context.dropLast(scalars.count).last, Self.inWord(previous) { return nil }
            return text
        }
        return nil
    }
}

/// Where whole words from the engine go among the spellings of the typed letters.
enum Completions {
    /// The typed word, the first spelling and the best completion; the other spellings follow on the next pages.
    static func page(_ roman: String, spellings: [String], completions: [String], page: Int) -> [String] {
        guard let best = completions.first else { return [roman] + spellings.dropFirst(page * 2).prefix(2) }
        return page == 0 ? [roman] + spellings.prefix(1) + [best] : [roman] + spellings.dropFirst(page * 2 - 1).prefix(2)
    }

    static func pageCount(spellings: Int, completions: Int) -> Int { max(1, (spellings + min(completions, 1) + 1) / 2) }

    /// English suggestions the Nepali + EN bar offers for the typed word: never the word itself,
    /// a choice the bar lists already, or a repeat.
    static func englishOffers(_ suggestions: [String], roman: String, listed: [String]) -> [String] {
        var seen = Set(listed + [roman, ""])
        return suggestions.filter { seen.insert($0).inserted }
    }

    /// Nepali choices after the first Nepali + EN page with an English suggestion: the completion
    /// that suggestion took the place of, then the other spellings. Never an English suggestion.
    static func englishRemainder(spellings: [String], completions: [String]) -> [String] {
        var seen = Set<String>()
        return (completions.prefix(1) + spellings.dropFirst()).filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    /// Nepali + EN page with an English suggestion, before centring: the typed word, the first Nepali
    /// spelling and the best English suggestion; later pages are the typed word and two Nepali choices.
    static func englishPage(_ roman: String, spellings: [String], completions: [String], offers: [String], page: Int) -> [String] {
        guard page > 0 else { return [roman] + spellings.prefix(1) + offers.prefix(1) }
        return [roman] + englishRemainder(spellings: spellings, completions: completions).dropFirst((page - 1) * 2).prefix(2)
    }

    static func englishPageCount(spellings: [String], completions: [String]) -> Int {
        1 + (englishRemainder(spellings: spellings, completions: completions).count + 1) / 2
    }

    /// Keeps `selected` in the centre slot and drops duplicate choices.
    static func centered(_ values: [String], selected: String) -> [String] {
        var seen = Set<String>()
        let unique = values.filter { seen.insert($0).inserted }
        guard let index = unique.firstIndex(of: selected), index != 1, unique.count > 1 else { return unique }
        var rest = unique
        rest.remove(at: index)
        return [rest[0], selected] + rest.dropFirst()
    }

    /// Which value belongs in a three-slot prediction row; one value occupies the centre slot.
    static func valueIndex(at slot: Int, count: Int) -> Int? {
        if count == 1 { return slot == 1 ? 0 : nil }
        return slot < count ? slot : nil
    }

    /// The start of `value` that the spellings of the typed letters already show, in whole written letters.
    static func typedPart(of value: String, spellings: [String]) -> String {
        let longest = spellings.map { zip($0, value).prefix { $0 == $1 }.count }.max() ?? 0
        var part = value.prefix(longest)
        // A half letter is drawn together with the next one, so never cut between them.
        while let last = part.unicodeScalars.last, [0x094D, 0x200C, 0x200D].contains(last.value) { part.removeLast() }
        return String(part)
    }
}
