// Key positions adapted from Nepali MPP Romanized and Traditional (MIT).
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

    enum Layer: Hashable { case letters, shifted, symbols }

    /// Space separates keys, not characters: a conjunct such as क्ष is one key.
    func rows(for layer: Layer) -> [[String]] {
        let rows: [String]
        switch (self, layer) {
        case (.roman, _): return []
        case (.phonetic, .letters):
            rows = ["ट ौ े र त य ु ि ो प", "ा स द फ ग ह ज क ल ्", "ँ छ च व ब न म ।"]
        case (.phonetic, .shifted):
            rows = ["ठ औ ै ृ थ ञ ू ी ओ \u{200D}", "आ श ध ऊ घ अ झ ख \u{200C}", "ऋ ढ ष ङ भ ण ं ."]
        case (.phonetic, .symbols):
            rows = ["१ २ ३ ४ ५ ६ ७ ८ ९ ०", "इ ई उ ए ऐ ड ़ ः ॐ ॥", "क्ष त्र ज्ञ , ? ! -"]
        case (.traditional, .letters):
            rows = ["ध भ च त थ ग य ु े ्", "ब क म ा न ज व प ि स", "श ह अ ख द ल । र"]
        case (.traditional, .shifted):
            rows = ["ञ घ ङ छ ट ठ ड ढ ण ं", "आ क् म् ँ न् झ ो फ ी स्", "श् ह् ऋ ॐ ौ ल् श्र ः"]
        case (.traditional, .symbols):
            rows = ["१ २ ३ ४ ५ ६ ७ ८ ९ ०", "इ ई उ ऊ ए ऐ ओ औ ू ै", "ृ क्ष त्र ज्ञ \u{200D} \u{200C} ष ़"]
        }
        // A vowel sign or joiner can be part of the space's grapheme cluster.
        return rows.map { row in
            row.unicodeScalars.split(separator: " ").map { String(String.UnicodeScalarView($0)) }
        }
    }

    /// Dotted circles and joiner labels are keycap text, never inserted.
    static func keycap(for text: String) -> String {
        switch text {
        case "\u{200D}": return "ZWJ"
        case "\u{200C}": return "ZWNJ"
        default: break
        }
        guard let category = text.unicodeScalars.first?.properties.generalCategory,
              [.nonspacingMark, .spacingMark, .enclosingMark].contains(category) else { return text }
        return "◌" + text
    }
}
