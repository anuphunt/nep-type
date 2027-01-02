// Adapted from Nepali MPP Traditional (MIT).
// Visible letter and Shift keys follow the Nepali (Nepal) Gboard 18.6.5
// positions documented in upstream PR #183.
// Copyright © 2026 Language Technology Kendra / Madan Puraskar Pustakalaya.
// See THIRD_PARTY_NOTICES.md for the source and license.

/// The typing modes, in the order the mode button steps through them.
enum TypingMode: String, CaseIterable {
    case english, nepali, allNepali, traditional

    var name: String {
        switch self {
        case .english: "English"
        case .nepali: "Nepali + EN"
        case .allNepali: "All Nepali"
        case .traditional: "Traditional"
        }
    }
    /// Shown on Space, and in the bar while it has words.
    var shortName: String {
        switch self {
        case .english: "EN"
        case .nepali: "ने+EN"
        case .allNepali: "ने"
        case .traditional: "कख"
        }
    }
    /// What the engine works in. Traditional never converts, but its marks and digits follow All Nepali.
    var language: TypingLanguage {
        switch self {
        case .english: .english
        case .nepali: .nepali
        case .allNepali, .traditional: .allNepali
        }
    }
    var next: TypingMode {
        switch self {
        case .english: .nepali
        case .nepali: .allNepali
        case .allNepali: .traditional
        case .traditional: .english
        }
    }
}

/// The keys of the Traditional mode, which type Nepali letters directly.
enum NepaliKeyLayout {
    enum Layer: Hashable { case letters, shifted, symbols, supplemental }

    /// Space separates keys, not characters: a conjunct such as क्ष is one key.
    static func rows(for layer: Layer) -> [[String]] {
        let rows: [String]
        switch layer {
        case .supplemental: return supplementalRows
        case .symbols:
            rows = ["१ २ ३ ४ ५ ६ ७ ८ ९ ०", "@ # रु. _ & - + ( ) /", "* \" ' : ; ! ?"]
        case .letters:
            rows = ["ट ध भ च त थ ग ष य उ इ", "ब क म ा न ज व प ि स ु", "श ह अ ख द ल े ् र"]
        case .shifted:
            rows = ["त्त ड्ढ ऐ द्ध ट्ट ठ ऊ क्ष इ ए ृ", "आ ङ् ड्ड ँ द्द झ ो फ ी ट्ठ ू", "क् ह्म ऋ ॐ ौ द्य ं ङ ै"]
        }
        // A vowel sign or joiner can be part of the space's grapheme cluster.
        return rows.map { row in
            row.unicodeScalars.split(separator: " ").map { String(String.UnicodeScalarView($0)) }
        }
    }

    /// Extra direct keys remain reachable without changing the Gboard grid.
    static let supplementalRows = [
        ["घ", "ञ", "छ", "ड", "ढ", "ण", "ई", "ओ", "औ", "ः"],
        ["़", "।", "॥", ".", ",", "?", "!", ":", ";", "–"],
        ["क्ष", "त्र", "ज्ञ", "—", "…"]
    ]

    static func alternates(for layer: Layer, row: Int, column: Int, numberRowShown: Bool = false) -> [String] {
        if layer == .letters, row == 0, (0..<10).contains(column) {
            return numberRowShown ? [] : [String(Array("१२३४५६७८९०")[column]), String((column + 1) % 10)]
        }
        if layer == .letters, row == 2, column == 7 {
            // NepType keeps the invisible joiners on the halant, not as keycaps.
            return ["\u{200D}", "\u{200C}"]
        }
        // Holds observed in Gboard 14.2 on the Android emulator.
        return switch (layer, row, column) {
        case (.letters, 0, 10): ["औ"]
        case (.letters, 2, 6): ["ः", "ऽ"]
        case (.letters, 2, 8): ["रु"]
        case (.shifted, 0, 0): ["ञ", "ज्ञ", "॥"]
        case (.shifted, 0, 1): ["ई"]
        case (.shifted, 0, 2): ["घ", "ऍ"]
        case (.shifted, 0, 4): ["छ"]
        case (.shifted, 0, 5): ["ट"]
        case (.shifted, 0, 6): ["ठ"]
        case (.shifted, 0, 7): ["ड"]
        case (.shifted, 0, 8): ["ढ"]
        case (.shifted, 0, 9): ["ण"]
        case (.shifted, 0, 10): ["ओ"]
        case (.shifted, 2, 6): ["़"]
        case (.shifted, 2, 8): ["श्र"]
        default: []
        }
    }

    static func accessibilityName(for text: String) -> String {
        switch text {
        case "\u{200D}": "Zero-width joiner"
        case "\u{200C}": "Zero-width non-joiner"
        default: keycap(for: text)
        }
    }

    /// Dotted circles and joiner labels are keycap text, never inserted.
    static func keycap(for text: String) -> String {
        switch text {
        case "\u{200D}": return "Join"
        case "\u{200C}": return "Split"
        default: break
        }
        guard let category = text.unicodeScalars.first?.properties.generalCategory,
              [.nonspacingMark, .spacingMark, .enclosingMark].contains(category) else { return text }
        return "◌" + text
    }
}
