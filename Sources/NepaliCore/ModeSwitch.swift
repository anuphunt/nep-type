/// Typing-mode rules of the Mac input method. The Windows keyboard follows the same
/// rules (platforms/windows/include/input_mode.h), with Ctrl+Shift+Space for Option-Z
/// and Ctrl+Shift+Alt+Space for Option-Shift-Z.
/// - Option-Z turns English on, and back off to the saved Nepali mode.
/// - Option-Shift-Z swaps Nepali + EN and All Nepali; from English it also leaves English.
public enum ModeSwitch {
    public static let englishShortcut = "Option-Z"
    public static let nepaliShortcut = "Option-Shift-Z"

    /// The Nepali mode to come back to: English is never saved for every app.
    public static func saved(_ mode: TypingLanguage) -> TypingLanguage { mode == .allNepali ? .allNepali : .nepali }

    /// Option-Z: English on, or back to the saved Nepali mode.
    public static func toggleEnglish(_ mode: TypingLanguage, saved: TypingLanguage) -> TypingLanguage {
        mode == .english ? Self.saved(saved) : .english
    }

    /// Option-Shift-Z: the other Nepali mode. From English, the other one from the saved mode.
    public static func swapNepali(_ mode: TypingLanguage, saved: TypingLanguage) -> TypingLanguage {
        Self.saved(mode == .english ? saved : mode) == .allNepali ? .nepali : .allNepali
    }

    public static func name(_ mode: TypingLanguage) -> String {
        switch mode { case .nepali: "Nepali + EN"; case .allNepali: "All Nepali"; case .english: "English" }
    }

    /// The input menu line, like the Windows tray menu's.
    public static var hint: String { "\(englishShortcut): English on/off · \(nepaliShortcut): Nepali + EN / All Nepali" }

    /// Shown by the caret for a moment after a switch, like the Windows note.
    public static func notice(_ mode: TypingLanguage) -> String {
        name(mode) + "  ·  " + englishShortcut + (mode == .english ? ": back to Nepali" : ": English")
    }
}
