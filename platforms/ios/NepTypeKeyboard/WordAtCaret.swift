import Foundation

/// The word the caret touches, and other ways to write it.
struct WordAtCaret: Equatable {
    let before: String
    let after: String
    var text: String { before + after }

    private static func belongs(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x41...0x5A, 0x61...0x7A: return true
        case 0x0964...0x096F: return false // danda and digits end a word
        case 0x0900...0x097F, 0x200C, 0x200D: return true
        default: return false
        }
    }
    /// Nil between words, in mixed-script words, and in anything too long to be a word.
    init?(contextBefore: String?, contextAfter: String?) {
        var left = String.UnicodeScalarView(), right = String.UnicodeScalarView()
        for scalar in (contextBefore ?? "").unicodeScalars.reversed() { guard Self.belongs(scalar) else { break }; left.append(scalar) }
        for scalar in (contextAfter ?? "").unicodeScalars { guard Self.belongs(scalar) else { break }; right.append(scalar) }
        before = String(String.UnicodeScalarView(left.reversed()))
        after = String(right)
        let scalars = (before + after).unicodeScalars
        guard !scalars.isEmpty, scalars.count <= 40 else { return nil }
        let roman = scalars.filter(\.isASCII).count
        guard roman == 0 || roman == scalars.count else { return nil }
    }
    var isRoman: Bool { text.unicodeScalars.allSatisfy(\.isASCII) }

    /// A casual Roman spelling of a Nepali word, only used to look up alternatives.
    static func romanize(_ word: String) -> String {
        let consonants: [Unicode.Scalar: String] = ["क":"k","ख":"kh","ग":"g","घ":"gh","ङ":"ng","च":"ch","छ":"chh","ज":"j","झ":"jh","ञ":"n","ट":"t","ठ":"th","ड":"d","ढ":"dh","ण":"n","त":"t","थ":"th","द":"d","ध":"dh","न":"n","प":"p","फ":"ph","ब":"b","भ":"bh","म":"m","य":"y","र":"r","ल":"l","व":"w","श":"sh","ष":"sh","स":"s","ह":"h"]
        let vowels: [Unicode.Scalar: String] = ["अ":"a","आ":"aa","इ":"i","ई":"i","उ":"u","ऊ":"u","ऋ":"ri","ए":"e","ऐ":"ai","ओ":"o","औ":"au"]
        let signs: [Unicode.Scalar: String] = ["ा":"a","ि":"i","ी":"i","ु":"u","ू":"u","ृ":"ri","े":"e","ै":"ai","ो":"o","ौ":"au"]
        let scalars = Array(word.unicodeScalars)
        var result = ""
        for (index, scalar) in scalars.enumerated() {
            if let letter = consonants[scalar] {
                result += letter
                let next = index + 1 < scalars.count ? scalars[index + 1] : nil
                // An inherent vowel is written except at the end or before a sign or virama.
                if let next, signs[next] == nil, next != "\u{094D}", next != "\u{200D}", next != "\u{200C}" { result += "a" }
            } else if let vowel = vowels[scalar] { result += vowel }
            else if let sign = signs[scalar] { result += sign }
            else if scalar == "ं" { result += "n" }
        }
        return result
    }
}
