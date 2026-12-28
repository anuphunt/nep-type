package app.neptype.keyboard.voice

/** A microphone, a voice process and a clock that do what a test says. */
class FakeVoice : VoiceCapture, VoiceLink {
    var now = 1_000L
    val clock = { now }

    var focus = true
    var on = false
    var opened = 0
    lateinit var mic: VoiceCapture.Events
    override fun acquire(events: VoiceCapture.Events): Boolean { if (focus) mic = events; return focus }
    override fun start(audio: VoiceAudio) { on = true; opened++ }
    override fun stop() { on = false }

    var available = true
    var cold = false
    var onePhrase = false
    val begun = ArrayList<VoiceLink.Events>()
    val link get() = begun.last()
    /** One for each cancel: whether the process was ended too. */
    val cancelled = ArrayList<Boolean>()
    override fun begin(onePhrase: Boolean, events: VoiceLink.Events): VoiceLink.Dictation? {
        if (!available) return null
        this.onePhrase = onePhrase
        begun += events
        val cold = cold
        return object : VoiceLink.Dictation {
            override val audio = object : VoiceAudio {
                override fun offer(samples: ByteArray, count: Int) = true
                override fun finish() = Unit
                override fun abort() = Unit
            }
            override val cold = cold
            override fun cancel(endProcess: Boolean) { cancelled += endProcess }
        }
    }

    /** The recorder runs and the voice process has a session. */
    fun listen() { mic.recording(); link.started() }
    fun result(text: String, last: Boolean = false, status: String = DictationLoop.OK, code: Int = 0, speechMs: Long = 1_000) {
        link.finishing()
        link.result(status, code, text, speechMs, last)
    }
}
