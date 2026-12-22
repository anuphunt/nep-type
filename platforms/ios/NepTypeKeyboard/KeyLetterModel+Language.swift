extension KeyLetterModel {
    /// The table that settles taps between letter keys in `language`: English letter patterns in
    /// English mode, the Roman Nepali table in Nepali + EN and All Nepali.
    static func forLanguage(_ language: TypingLanguage) -> KeyLetterModel {
        language == .english ? .english : .nepali
    }
}
