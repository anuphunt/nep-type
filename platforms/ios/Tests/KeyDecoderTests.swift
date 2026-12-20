import CoreGraphics

/// The two letter tables, the mode that picks each, and taps that the tables settle differently.
func checkKeyDecoder() {
    require(KeyLetterModel.nepali.costs.count == 27 * 27 * 26, "Nepali letter table size")
    require(KeyLetterModel.english.costs.count == 27 * 27 * 26, "English letter table size")
    require(KeyLetterModel.forLanguage(.english).costs == KeyLetterModel.english.costs, "English mode uses the English table")
    require(KeyLetterModel.forLanguage(.nepali).costs == KeyLetterModel.nepali.costs, "Nepali + EN uses the Nepali table")
    require(KeyLetterModel.forLanguage(.allNepali).costs == KeyLetterModel.nepali.costs, "All Nepali uses the Nepali table")

    // A and S side by side, as on the letter page.
    let width: CGFloat = 34, height: CGFloat = 43, gap: CGFloat = 6
    let keys = [KeyDecoder.Key(frame: CGRect(x: 0, y: 0, width: width, height: height), letter: "a"),
                KeyDecoder.Key(frame: CGRect(x: width + gap, y: 0, width: width, height: height), letter: "s")]
    let lifted = height / 2 + KeyDecoder.lift
    for model in [KeyLetterModel.nepali, .english] {
        for context in ["", "ma", "th", "q", "zz"] {
            for key in keys {
                let centre = CGPoint(x: key.frame.midX, y: lifted)
                let index = KeyDecoder.choose(centre, keys: keys, context: Substring(context), model: model)
                require(index.map { keys[$0].letter } == key.letter, "centre tap on \(key.letter!) after \"\(context)\"")
            }
        }
    }
    // A tap on the gap after "ma": Roman Nepali goes on with "a" (maa), English with "s" (mas).
    let edge = CGPoint(x: width + gap / 2, y: lifted)
    require(KeyDecoder.choose(edge, keys: keys, context: "ma", model: .nepali) == 0, "Nepali table: edge tap after ma types a")
    require(KeyDecoder.choose(edge, keys: keys, context: "ma", model: .english) == 1, "English table: edge tap after ma types s")
    print("PASS: English mode settles edge taps with the English letter table, the Nepali modes with the Nepali one")
}
