import UIKit

/// The texts of the practice page and the voice typing card, as in shared/voice/strings.json, with
/// the parts for this device filled in. shared/voice/check.py compares them.
struct VoiceTexts {
    let device: String
    init(pad: Bool = UIDevice.current.userInterfaceIdiom == .pad) { device = pad ? "iPad" : "phone" }

    static let beta = "Beta"
    static let practiceTrigger = "Tap the microphone on the NepType keyboard."
    static let accessTrigger = practiceTrigger + " It needs Allow Full Access, which you turn on in Settings."
    static let settingsTrigger = "Tap the microphone on the NepType keyboard and speak."
    /// Shared texts for situations that iOS does not have.
    static let unused = ["no_mic_title", "no_mic_tip", "mic_lost_title", "mic_lost_tip", "secure_title", "secure_tip", "keyboard_title", "keyboard_tip",
                         "settings_loanwords", "settings_digits"]

    var texts: [String: String] {
        ["title": "Try voice typing", "beta": Self.beta, "instruction": "Tap the microphone and speak.", "say_this": "Say this", "sentence": "म आज office जान्छु",
         "start": "Tap to speak", "start_label": "Start voice typing", "stop_label": "Stop voice typing", "text_box": "Your words appear here",
         "getting_ready": "Getting ready…", "listening": "Listening. Tap to stop.", "writing": "Writing your words…",
         "privacy": "Your voice never leaves your \(device)", "not_now": "Not now", "next": "Next", "done": "Done",
         "success_title": "It works", "success_text": "You just typed with your voice.", "try_again": "Try again",
         "use_title": "Use it in any app", "use_text": Self.practiceTrigger,
         "quiet_title": "We didn’t hear anything", "quiet_tip_phone": "Hold the \(device) a little closer and speak normally.", "quiet_again": "Tap to try again",
         "mic_off_title": "Microphone is off", "mic_off_text": "To use voice typing, turn on Microphone for NepType in Settings.", "open_settings": "Open Settings",
         "unavailable_title": "Voice typing isn’t available right now", "unavailable_text": "You can go on. Typing works as usual.",
         "failed_title": "That didn’t work", "mic_busy_title": "Another app is using the microphone", "mic_busy_tip": "Close that app, then try again.",
         "no_sound_title": "The sound system can’t be reached", "no_sound_tip": "Check your \(device)’s sound settings, then try again.",
         "low_memory_title": "Not enough free memory", "low_memory_tip": "Close some apps, then try again.",
         "settings_title": "Voice typing", "settings_text": Self.settingsTrigger, "settings_practice": "Practice voice typing"]
    }
    subscript(_ key: String) -> String { texts[key]! }
}
