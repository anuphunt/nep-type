// Adapted from Nepali MPP Romanized and Traditional (MIT).
// Visible letter and Shift keys follow the Nepali (Nepal) Gboard 18.6.5
// positions documented in upstream PR #183.
// Copyright © 2026 Language Technology Kendra / Madan Puraskar Pustakalaya.
// See THIRD_PARTY_NOTICES.md for the source and license.

/// The Nepali letter grid, independent of the engine's Roman typing mode.
enum NepaliKeyLayout: String, CaseIterable {
    case roman, phonetic, traditional

    var title: String {
        switch self {
        case .roman: "Roman"
        case .phonetic: "Phonetic"
        case .traditional: "Traditional"
        }
    }

    enum Layer: Hashable { case letters, shifted, symbols, supplemental }

    /// Space separates keys, not characters: a conjunct such as क्ष is one key.
    func rows(for layer: Layer) -> [[String]] {
        let rows: [String]
        switch (self, layer) {
        case (.roman, _): return []
        case (_, .supplemental): return Self.supplementalRows
        case (.phonetic, .letters):
            rows = ["ट ौ े र त य ु ि ो प इ", "ा स द उ ग ह ज क ल ए ॐ", "ष ड च व ब न म ्"]
        case (.phonetic, .shifted):
            rows = ["ठ औ ै ृ थ ञ ू ी ओ फ ई", "आ श ध ऊ घ अ झ ख ॥ ऐ ः", "ऋ ढ छ ँ भ ण ं ङ"]
        case (.phonetic, .symbols), (.traditional, .symbols):
            rows = ["१ २ ३ ४ ५ ६ ७ ८ ९ ०", "@ # रु. _ & - + ( ) /", "* \" ' : ; ! ?"]
        case (.traditional, .letters):
            rows = ["ट ध भ च त थ ग ष य उ इ", "ब क म ा न ज व प ि स ु", "श ह अ ख द ल े ् र"]
        case (.traditional, .shifted):
            rows = ["त्त ड्ढ ऐ द्ध ट्ट ठ ऊ क्ष इ ए ृ", "आ ङ् ड्ड ँ द्द झ ो फ ी ट्ठ ू", "क् ह्म ऋ ॐ ौ द्य ं ङ ै"]
        }
        // A vowel sign or joiner can be part of the space's grapheme cluster.
        return rows.map { row in
            row.unicodeScalars.split(separator: " ").map { String(String.UnicodeScalarView($0)) }
        }
    }

    /// Extra direct keys remain reachable without changing the Gboard grids.
    static let supplementalRows = [
        ["घ", "ञ", "छ", "ड", "ढ", "ण", "ई", "ओ", "औ", "ः"],
        ["़", "।", "॥", ".", ",", "?", "!", ":", ";", "–"],
        ["क्ष", "त्र", "ज्ञ", "—", "…"]
    ]

    func alternates(for layer: Layer, row: Int, column: Int) -> [String] {
        guard self != .roman else { return [] }
        if layer == .letters, row == 0, (0..<10).contains(column) {
            return [String(Array("१२३४५६७८९०")[column]), String((column + 1) % 10)]
        }
        if layer == .letters, row == 2, column == 7 {
            // NepType keeps the invisible joiners on the halant, not as keycaps.
            return ["\u{200D}", "\u{200C}"]
        }
        // Traditional holds observed in Gboard 14.2 on the Android emulator.
        return switch (self, layer, row, column) {
        case (.traditional, .letters, 0, 10): ["औ"]
        case (.traditional, .letters, 2, 6): ["ः", "ऽ"]
        case (.traditional, .letters, 2, 8): ["रु"]
        case (.traditional, .shifted, 0, 0): ["ञ", "ज्ञ", "॥"]
        case (.traditional, .shifted, 0, 1): ["ई"]
        case (.traditional, .shifted, 0, 2): ["घ", "ऍ"]
        case (.traditional, .shifted, 0, 4): ["छ"]
        case (.traditional, .shifted, 0, 5): ["ट"]
        case (.traditional, .shifted, 0, 6): ["ठ"]
        case (.traditional, .shifted, 0, 7): ["ड"]
        case (.traditional, .shifted, 0, 8): ["ढ"]
        case (.traditional, .shifted, 0, 9): ["ण"]
        case (.traditional, .shifted, 0, 10): ["ओ"]
        case (.traditional, .shifted, 2, 6): ["़"]
        case (.traditional, .shifted, 2, 8): ["श्र"]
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
