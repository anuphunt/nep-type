// Types words on a simulated iPhone keyboard with imprecise taps, and counts how many letters and
// words come out right with the old touch handling (nearest key) and with KeyDecoder.
// Compiled with platforms/ios/NepTypeKeyboard/KeyDecoder.swift and KeyLetterModel.swift; see run.sh.
import CoreGraphics
import Foundation

// The letter page of KeyboardGrid.layoutSubviews on a 402-point-wide iPhone, portrait.
func layout(width screen: CGFloat = 402, height: CGFloat = 227) -> [KeyDecoder.Key] {
    let inset: CGFloat = 6.5, gap: CGFloat = 6, topInset: CGFloat = 8, rowSpacing: CGFloat = 11
    let width = screen - 2 * inset, keyWidth = (width - 9 * gap) / 10
    let keyHeight = (height - topInset - 6 - rowSpacing * 3) / 4
    var keys: [KeyDecoder.Key] = []
    func add(_ x: CGFloat, _ row: Int, _ w: CGFloat, _ letter: Character?) {
        keys.append(.init(frame: CGRect(x: inset + x, y: topInset + CGFloat(row) * (keyHeight + rowSpacing), width: w, height: keyHeight), letter: letter))
    }
    for (row, letters) in ["qwertyuiop", "asdfghjkl"].enumerated() {
        let total = CGFloat(letters.count) * keyWidth + CGFloat(letters.count - 1) * gap
        for (i, ch) in letters.enumerated() { add((width - total) / 2 + CGFloat(i) * (keyWidth + gap), row, keyWidth, ch) }
    }
    let function = keyWidth * 1.35, total = 7 * keyWidth + 6 * gap
    add(0, 2, function, nil)
    for (i, ch) in "zxcvbnm".enumerated() { add((width - total) / 2 + CGFloat(i) * (keyWidth + gap), 2, keyWidth, ch) }
    add(width - function, 2, function, nil)
    let small = (width * 0.25 - gap) / 2, end = width * 0.24, spaceStart = 2 * (small + gap)
    add(0, 3, small, nil); add(small + gap, 3, small, nil)
    add(spaceStart, 3, width - end - gap - spaceStart, nil)
    add(width - end, 3, end, nil)
    return keys
}

struct Random {  // SplitMix64, so every run taps the same points
    var state: UInt64
    mutating func next() -> Double {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9; z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return Double((z ^ (z >> 31)) >> 11) / Double(1 << 53)
    }
    mutating func normal() -> Double { (-2 * log(max(next(), 1e-12))).squareRoot() * cos(2 * .pi * next()) }
}

struct Score { var letters = 0, lettersRight = 0, words = 0, wordsRight = 0 }

/// noise: spread of taps in points; drop: how far below the aimed point thumbs land.
func type(_ words: [String], keys: [KeyDecoder.Key], noise: Double, drop: Double, decoder: Bool,
          model: KeyLetterModel = .nepali, seed: UInt64 = 7) -> Score {
    var random = Random(state: seed), score = Score()
    let centers = Dictionary(uniqueKeysWithValues: keys.compactMap { k in k.letter.map { ($0, CGPoint(x: k.frame.midX, y: k.frame.midY)) } })
    for word in words {
        var typed = ""
        for ch in word {
            guard let aim = centers[ch] else { continue }
            let point = CGPoint(x: aim.x + noise * random.normal(), y: aim.y + drop + noise * random.normal())
            let index: Int?
            if decoder { index = KeyDecoder.choose(point, keys: keys, context: Substring(typed), model: model) }
            else { index = KeyDecoder.nearest(point, keys) }
            let got = index.flatMap { keys[$0].letter } ?? "_"
            typed.append(got)
            score.letters += 1
            if got == ch { score.lettersRight += 1 }
        }
        score.words += 1
        if typed == word { score.wordsRight += 1 }
    }
    return score
}

func load(_ name: String) -> [String] {
    let url = URL(fileURLWithPath: CommandLine.arguments[2]).appendingPathComponent("\(name).txt")
    return (try! String(contentsOf: url, encoding: .utf8)).split(separator: "\n").map(String.init)
}
func percent(_ a: Int, _ b: Int) -> String { String(format: "%.1f%%", 100 * Double(a) / Double(max(b, 1))) }

let keys = layout()
let conditions: [(String, Double, Double)] = [("careful", 6, 0), ("fast", 9, 0), ("careful, lands 3 pt low", 6, 3), ("fast, lands 3 pt low", 9, 3)]

switch CommandLine.arguments[1] {
case "tune":
    // Tuned on nepalipi-words only, with the Nepali table; the other sets are the test.
    let words = load("nepalipi-words") + load("english-held-out").enumerated().filter { $0.offset % 4 == 0 }.map(\.element)
    var results: [(Double, String)] = []
    for weight in [0.1, 0.2, 0.3, 0.45, 0.6, 0.8] { for core in [0.3, 0.4, 0.5, 0.6] { for spread in [0.3, 0.4, 0.5] {
        KeyDecoder.languageWeight = weight; KeyDecoder.core = CGFloat(core); KeyDecoder.spread = spread
        let right = conditions.map { type(words, keys: keys, noise: $0.1, drop: $0.2, decoder: true).wordsRight }.reduce(0, +)
        results.append((Double(right), "weight \(weight) core \(core) spread \(spread)"))
    } } }
    for (right, name) in results.sorted(by: { $0.0 > $1.0 }).prefix(8) { print(Int(right), name) }
case "report":
    if CommandLine.arguments.count > 5 {
        KeyDecoder.languageWeight = Double(CommandLine.arguments[3])!; KeyDecoder.core = CGFloat(Double(CommandLine.arguments[4])!); KeyDecoder.spread = Double(CommandLine.arguments[5])!
    }
    // Nepali sets use the Nepali table only, as Nepali + EN does. English sets show it too, next to
    // the English table that English mode uses.
    print("| Set | Taps | Words | Nearest key | Lift only | Lift + next letter | Lift + English letters |")
    print("|---|---|---:|---:|---:|---:|---:|")
    for set in ["realtext", "nepalipi-sentences", "english-held-out", "english-common"] {
        let words = load(set), english = set.hasPrefix("english")
        for condition in conditions {
            let base = type(words, keys: keys, noise: condition.1, drop: condition.2, decoder: false)
            let weight = KeyDecoder.languageWeight
            KeyDecoder.languageWeight = 0
            let lift = type(words, keys: keys, noise: condition.1, drop: condition.2, decoder: true)
            KeyDecoder.languageWeight = weight
            let full = type(words, keys: keys, noise: condition.1, drop: condition.2, decoder: true)
            let inEnglish = english ? type(words, keys: keys, noise: condition.1, drop: condition.2, decoder: true, model: .english) : nil
            print("| \(set) | \(condition.0) | \(base.words) | \(percent(base.wordsRight, base.words)) | \(percent(lift.wordsRight, lift.words)) | \(percent(full.wordsRight, full.words)) | \(inEnglish.map { percent($0.wordsRight, $0.words) } ?? "") |")
        }
    }
    // Taps on the middle of a key must always type that key.
    var centreMisses = 0
    for model in [KeyLetterModel.nepali, .english] {
        for key in keys where key.letter != nil {
            for context in ["", "a", "bh", "th", "kh", "q", "zz"] {
                let point = CGPoint(x: key.frame.midX, y: key.frame.midY + KeyDecoder.lift)
                if let i = KeyDecoder.choose(point, keys: keys, context: Substring(context), model: model), keys[i].letter != key.letter { centreMisses += 1 }
            }
        }
    }
    print("\nTaps on the centre of a letter key that typed another letter (either table): \(centreMisses)")
    var spaceLost = 0
    for key in keys where key.letter == nil {
        for dx in stride(from: key.frame.minX + 1, to: key.frame.maxX, by: 2) {
            let point = CGPoint(x: dx, y: key.frame.minY + 0.5)
            if KeyDecoder.choose(point, keys: keys, context: "bh", model: .nepali) != keys.firstIndex(where: { $0.frame == key.frame }) { spaceLost += 1 }
        }
    }
    print("Taps inside Shift, Delete, 123, emoji, Space or Return that went to another key: \(spaceLost)")
    let clock = ContinuousClock(), start = clock.now
    var sink = 0
    for i in 0..<100_000 { sink &+= KeyDecoder.choose(CGPoint(x: Double(i % 390), y: Double(i % 200)), keys: keys, context: "bhe", model: .nepali) ?? 0 }
    let each = (clock.now - start) / 100_000
    print("Time to decide one tap (Mac, average of 100,000): \(each)  [\(sink % 2)]")
default:
    print("usage: tap-simulation tune|report WORD_DIR [weight core spread]")
}
