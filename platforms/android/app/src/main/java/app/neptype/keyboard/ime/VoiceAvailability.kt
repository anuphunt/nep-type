package app.neptype.keyboard.ime

import app.neptype.keyboard.core.TypingLanguage

/** What decides whether the mic key is shown. A missing microphone permission is not here: it never hides the key. */
data class VoiceFacts(
    /** The person's "Voice typing" switch. */
    val switchedOn: Boolean,
    val device: VoiceDevice,
    val unlocked: Boolean,
    val screenLocked: Boolean,
    val literalField: Boolean,
    /** The field's `privateImeOptions`. */
    val imeOptions: String?,
    val language: TypingLanguage,
    /** The model could not be loaded earlier in this run of the app's process. */
    val loadFailed: Boolean,
)

/** The part that stays the same for as long as the process runs. */
data class VoiceDevice(
    /** Turned on in this build, with a real voice library for this ABI and the model in the app. */
    val turnedOn: Boolean,
    val realLibrary: Boolean,
    val model: Boolean,
    val microphone: Boolean,
    val lowMemory: Boolean,
) {
    val built get() = turnedOn && realLibrary && model
    /** Voice typing can run here. Its settings, practice screen and wording show only then. */
    val offered get() = built && microphone && !lowMemory
}

object VoiceAvailability {
    /** Android reports less than the phone is sold with: a 3 GB phone reports more than this. */
    const val MIN_MEMORY = 5L shl 29 // 2.5 GiB

    enum class Reason { SWITCHED_OFF, NOT_BUILT, NO_MICROPHONE, LOW_MEMORY, NOT_UNLOCKED, SCREEN_LOCKED, LITERAL_FIELD, HOST_OPTED_OUT, ENGLISH, LOAD_FAILED }

    /** The first reason voice typing cannot be used, or null when it can. */
    fun reason(facts: VoiceFacts): Reason? = when {
        !facts.switchedOn -> Reason.SWITCHED_OFF
        !facts.device.built -> Reason.NOT_BUILT
        !facts.device.microphone -> Reason.NO_MICROPHONE
        facts.device.lowMemory -> Reason.LOW_MEMORY
        !facts.unlocked -> Reason.NOT_UNLOCKED
        facts.screenLocked -> Reason.SCREEN_LOCKED
        facts.literalField -> Reason.LITERAL_FIELD
        hostOptsOut(facts.imeOptions) -> Reason.HOST_OPTED_OUT
        facts.language == TypingLanguage.ENGLISH -> Reason.ENGLISH
        facts.loadFailed -> Reason.LOAD_FAILED
        else -> null
    }

    fun lowMemory(lowRamDevice: Boolean, totalMemory: Long) = lowRamDevice || totalMemory < MIN_MEMORY

    /** The options apps already set to ask AOSP's keyboard and Gboard for no microphone key. */
    const val NO_MIC = "nm"
    private val OPT_OUT = setOf(NO_MIC, "com.google.android.inputmethod.latin.noMicrophoneKey")
    fun hostOptsOut(options: String?): Boolean = options != null && options.split(',').any { it.trim() in OPT_OUT }
}
