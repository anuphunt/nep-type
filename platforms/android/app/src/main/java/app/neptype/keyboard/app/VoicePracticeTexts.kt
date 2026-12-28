package app.neptype.keyboard.app

import android.content.Context
import app.neptype.keyboard.ime.VoiceWords

/**
 * The words of the practice screen and the Help card, by their keys in shared/voice/strings.json.
 * A test compares them, so change them there first.
 */
class VoicePracticeTexts(tablet: Boolean, keyboardOn: Boolean) {
    val device = if (tablet) "tablet" else "phone"
    val trigger = if (keyboardOn) "Tap the microphone on the NepType keyboard." else "Turn on the NepType keyboard, then tap the microphone on it."

    private val all = mapOf(
        "title" to "Try voice typing",
        "beta" to VoiceWords.BETA,
        "instruction" to "Tap the microphone and speak.",
        "say_this" to "Say this",
        "sentence" to "म आज office जान्छु",
        "start" to "Tap to speak",
        "start_label" to "Start voice typing",
        "stop_label" to "Stop voice typing",
        "text_box" to "Your words appear here",
        "getting_ready" to VoiceWords.GETTING_READY,
        "listening" to "Listening. Tap to stop.",
        "writing" to "Writing your words…",
        "privacy" to "Your voice never leaves your $device",
        "not_now" to VoiceWords.NOT_NOW,
        "next" to "Next",
        "done" to VoiceWords.DONE,
        "success_title" to "It works",
        "success_text" to "You just typed with your voice.",
        "try_again" to "Try again",
        "use_title" to "Use it in any app",
        "use_text" to trigger,
        "quiet_title" to "We didn’t hear anything",
        "quiet_tip_phone" to "Hold the $device a little closer and speak normally.",
        "quiet_again" to "Tap to try again",
        "mic_off_title" to "Microphone is off",
        "mic_off_text" to "To use voice typing, turn on Microphone for NepType in Settings > Permissions > Microphone.",
        "open_settings" to VoiceWords.OPEN_SETTINGS,
        "unavailable_title" to "Voice typing isn’t available right now",
        "unavailable_text" to "You can go on. Typing works as usual.",
        "failed_title" to "That didn’t work",
        "mic_busy_title" to "Another app is using the microphone",
        "mic_busy_tip" to "Close that app, then try again.",
        "low_memory_title" to "Not enough free memory",
        "low_memory_tip" to "Close some apps, then try again.",
        "settings_title" to VoiceWords.NAME,
        "settings_text" to trigger,
        "settings_practice" to "Practice voice typing",
        "settings_loanwords" to VoiceWords.LOANWORDS,
        "settings_digits" to VoiceWords.DIGITS,
    )
    val keys get() = all.keys
    operator fun get(key: String) = all.getValue(key)

    companion object {
        fun of(context: Context) =
            VoicePracticeTexts(context.resources.configuration.smallestScreenWidthDp >= 600, KeyboardSetup(context).isEnabled)

        /** The app's lines about privacy speak of voice only where voice typing is offered. */
        fun privacy(voice: Boolean) = if (voice) "Words you type or say never leave your device." else "Words you type never leave your device."
        fun offline(voice: Boolean) = if (voice) "Typing and voice typing (${VoiceWords.BETA}) never use the internet" else "Typing never uses the internet"
        fun analytics(voice: Boolean) =
            if (voice) "What you type or say never leaves your phone, even with this on." else "What you type never leaves your phone, even with this on."
    }
}
