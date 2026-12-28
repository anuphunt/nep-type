package app.neptype.keyboard.voice

/** The voice library's C calls (shared/include/neptype_voice.h). Only the voice process may use this. */
internal object VoiceBinding : VoiceLibrary {
    init { System.loadLibrary("neptype_voice_jni") }

    external override fun supported(): Boolean
    external override fun modelId(): String
    external override fun load(fd: Int, offset: Long, length: Long): Int
    external override fun start(rate: Int): Long
    external override fun lastError(): Int
    external override fun feed(session: Long, audio: ByteArray, samples: Int): Int
    external override fun partial(session: Long): ByteArray?
    external override fun finish(session: Long): ByteArray?
    external override fun cancel(session: Long)
    external override fun destroy(session: Long)
}
