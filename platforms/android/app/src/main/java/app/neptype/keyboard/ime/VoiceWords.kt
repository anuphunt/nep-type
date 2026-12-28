package app.neptype.keyboard.ime

import app.neptype.keyboard.voice.VoiceProblem

/** The keyboard's own words for voice typing. The practice screen's come from shared/voice/strings.json. */
object VoiceWords {
    const val BETA = "Beta"
    const val NAME = "Voice typing"
    const val MIC_KEY = "$NAME, $BETA"
    const val RESTORE = "Restore what you said"
    const val RESTORE_SHORT = "Restore"

    const val PERMISSION_TITLE = "Type by speaking"
    const val PERMISSION_TEXT = "NepType needs the microphone to write what you say. Sound is turned into text on this phone and is never saved or sent."
    const val ALLOW = "Allow microphone"
    const val NOT_NOW = "Not now"
    const val MIC_OFF_TITLE = "Microphone is off for NepType"
    const val MIC_OFF_TEXT = "Open Settings, then Permissions, then Microphone, and choose Allow."
    const val OPEN_SETTINGS = "Open Settings"

    const val GETTING_READY = "Getting ready…"
    const val LISTENING = "Listening…"
    const val WRITING = "Writing…"
    const val CANCEL = "Cancel"
    const val DONE = "Done"
    const val CLOSE = "Close"
    const val FINISHED = "Voice typing finished"
    const val CANCELLED = "Voice typing cancelled"

    fun problem(problem: VoiceProblem) = when (problem) {
        VoiceProblem.NOT_HEARD -> "Didn't hear anything"
        VoiceProblem.MIC_FAILED -> "Microphone couldn't start"
        VoiceProblem.MIC_BUSY -> "Microphone is busy right now"
        VoiceProblem.LOW_MEMORY -> "Not enough memory right now"
        VoiceProblem.NOT_WRITTEN -> "Couldn't write that. Try again."
        VoiceProblem.NOT_AVAILABLE -> "Voice typing isn't available right now"
    }

    const val LOANWORDS = "English words in English"
    const val DIGITS = "Numbers as digits"
    const val NOT_AVAILABLE = "Voice typing ($BETA) is not available on this device."
}
