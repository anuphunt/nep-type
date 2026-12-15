import AppKit
import NepaliCore

/// Opens the "Wrong word?" form on neptype.com with the word filled in. The details go after #,
/// which a browser never sends to the website, and nothing is sent until the person presses Send.
/// The input source uses this file too, through a link in Sources/NepTypeInput.
struct WordReport: Equatable {
    var typed = ""
    var gave = ""
    var choices: [String] = []
    /// The form offers this, but leaves it out until the person adds it.
    var sentence = ""

    func link(language: TypingLanguage, version: String) -> URL {
        var items = [("platform", "mac"), ("mode", language == .nepali ? "mixed" : language == .allNepali ? "all" : "english"), ("version", version)]
        if !typed.isEmpty { items.append(("typed", typed)) }
        if !gave.isEmpty { items.append(("gave", gave)) }
        var seen: Set = [typed, gave]
        items += choices.filter { seen.insert($0).inserted }.prefix(5).map { ("choice", $0) }
        if !sentence.isEmpty { items.append(("sentence", sentence)) }
        let plain = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        let details = items.map { $0 + "=" + ($1.addingPercentEncoding(withAllowedCharacters: plain) ?? "") }.joined(separator: "&")
        return URL(string: "https://neptype.com/report/#" + details)!
    }

    func open(language: TypingLanguage) {
        NSWorkspace.shared.open(link(language: language, version: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""))
    }

    /// The sentence around a word, so a long draft is never offered whole. Empty when it is too long to send.
    static func sentence(in text: String, around word: NSRange) -> String {
        let source = text as NSString
        let end = try! NSRegularExpression(pattern: "[।?!\\n]|\\.(?=\\s|$)")
        let from = end.matches(in: text, range: NSRange(location: 0, length: word.location)).last.map { NSMaxRange($0.range) } ?? 0
        let after = NSRange(location: NSMaxRange(word), length: source.length - NSMaxRange(word))
        let to = end.firstMatch(in: text, range: after)?.range.location ?? source.length
        let sentence = source.substring(with: NSRange(location: from, length: max(0, to - from))).trimmingCharacters(in: .whitespacesAndNewlines)
        return sentence.unicodeScalars.count <= 300 ? sentence : ""
    }
}
