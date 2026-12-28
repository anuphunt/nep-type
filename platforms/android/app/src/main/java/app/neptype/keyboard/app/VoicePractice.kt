package app.neptype.keyboard.app

import app.neptype.keyboard.voice.VoiceCapture
import app.neptype.keyboard.voice.VoiceController
import app.neptype.keyboard.voice.VoiceEditor
import app.neptype.keyboard.voice.VoiceLink
import app.neptype.keyboard.voice.VoiceProblem
import app.neptype.keyboard.voice.VoiceState
import app.neptype.keyboard.voice.VoiceSummary

/**
 * One phrase dictated on the practice screen, with what the screen shows at each moment. The text
 * is kept only here, until the next try or until the screen is left. Nothing is counted.
 */
class VoicePractice(
    clock: () -> Long,
    capture: VoiceCapture,
    link: VoiceLink,
    private val host: Host,
) : VoiceEditor, VoiceController.Host {
    enum class Screen(val title: String? = null, val tip: String? = null) {
        START, GETTING_READY, LISTENING, WRITING,
        SUCCESS("success_title"),
        QUIET("quiet_title", "quiet_tip_phone"),
        MIC_OFF("mic_off_title", "mic_off_text"),
        UNAVAILABLE("unavailable_title", "unavailable_text"),
        BUSY("mic_busy_title", "mic_busy_tip"),
        LOW_MEMORY("low_memory_title", "low_memory_tip"),
        FAILED("failed_title");

        /** There is no microphone to tap, so nothing asks for a tap. */
        val noMicrophone get() = this == MIC_OFF || this == UNAVAILABLE
        /** A tap on the microphone starts a try. */
        val starts get() = this == START || this == QUIET || this == BUSY || this == LOW_MEMORY || this == FAILED
    }

    interface Host {
        val permission: Boolean
        val shortOfMemory: Boolean
        /** The model could not be loaded earlier in this run of the app's process. */
        val loadFailed: Boolean
        /** Shows Android's question. Its answer comes to [answered]. */
        fun askPermission()
        /** The text to insert, in Nepali + EN with nothing around it. Null when the engine gives none. */
        fun convert(transcript: String): String?
        fun show(screen: Screen)
    }

    private val controller = VoiceController(clock, capture, link, this, this, onePhrase = true)
    /** What the engine made of the phrase. Only [Screen.SUCCESS] has it. */
    var text = ""
        private set
    val level get() = controller.level
    var screen = if (host.loadFailed) Screen.UNAVAILABLE else Screen.START
        private set
    /** While true, [tick] is wanted several times a second. */
    val running get() = controller.active

    /** The large button. */
    fun tap() {
        when {
            screen == Screen.LISTENING -> controller.done()
            !screen.starts -> Unit
            !host.permission -> host.askPermission()
            else -> start()
        }
    }

    /** Android's answer, or null when its question was closed without one. */
    fun answered(granted: Boolean?) {
        when (granted) {
            true -> if (screen.starts) start()
            false -> move(Screen.MIC_OFF)
            null -> move(Screen.START)
        }
    }

    private fun start() {
        text = ""
        controller.tap(permission = true, lowMemory = host.shortOfMemory)
    }

    fun tryAgain() {
        text = ""
        move(if (host.loadFailed) Screen.UNAVAILABLE else Screen.START)
    }

    /** The screen is in front again. */
    fun returned() { if (screen == Screen.MIC_OFF && host.permission) move(Screen.START) }

    /** The app went to the back, or the screen turned off. The result of a dictation is dropped. */
    fun interrupted() {
        if (!controller.active) return
        controller.leave(interrupted = true)
        move(Screen.START)
    }

    /** The page is gone. */
    fun close() {
        controller.leave()
        text = ""
    }

    fun tick() = controller.tick()

    override fun begin() = Unit

    override fun insert(transcript: String): VoiceEditor.Result {
        text = host.convert(transcript) ?: transcript.trim()
        return if (text.isEmpty()) VoiceEditor.Result.Nothing else VoiceEditor.Result.Inserted(text)
    }

    override val screenReader get() = true // A message stays until the next try.
    override fun finished(summary: VoiceSummary) = Unit

    override fun changed(state: VoiceState) = move(when (state) {
        VoiceState.GettingReady -> Screen.GETTING_READY
        // Listening is promised only once speech is really taken in.
        VoiceState.Listening -> if (controller.sessionReady) Screen.LISTENING else Screen.GETTING_READY
        VoiceState.Writing -> Screen.WRITING
        is VoiceState.Problem -> when (state.problem) {
            VoiceProblem.NOT_AVAILABLE -> Screen.UNAVAILABLE
            VoiceProblem.LOW_MEMORY -> Screen.LOW_MEMORY
            VoiceProblem.MIC_BUSY -> Screen.BUSY
            VoiceProblem.NOT_HEARD, VoiceProblem.MIC_FAILED, VoiceProblem.NOT_WRITTEN -> when {
                controller.micTaken -> Screen.BUSY
                state.problem == VoiceProblem.NOT_HEARD -> Screen.QUIET
                else -> Screen.FAILED
            }
        }
        VoiceState.Idle, VoiceState.Permission -> if (text.isEmpty()) Screen.START else Screen.SUCCESS
    })

    private fun move(next: Screen) {
        screen = next
        host.show(next)
    }
}
