package app.neptype.keyboard.voice

import android.annotation.SuppressLint
import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioRecord
import android.media.AudioRecordingConfiguration
import android.media.MediaRecorder
import android.os.Build
import android.os.Handler
import android.os.Looper
import kotlin.math.log10
import kotlin.math.sqrt

/** The microphone as [VoiceController] sees it. Events come on the main thread. */
interface VoiceCapture {
    enum class End {
        /** The recorder could not be opened or started. */
        FAILED,
        /** The same, while another app is recording. */
        BUSY,
        /** Audio focus went to a call, an alarm or another app, or a read failed. */
        LOST,
        /** Android gives this app silence, because another one has the microphone. */
        SILENCED,
        /** The voice process does not take the audio. */
        STUCK,
    }

    interface Events {
        fun recording()
        /** Loudness from 0 to 1. */
        fun level(value: Float)
        fun ended(why: End)
    }

    /** Asks for the sound of the phone. Without it nothing is opened. */
    fun acquire(events: Events): Boolean
    fun start(audio: VoiceAudio)
    /** Turns the microphone off. What was captured still goes to [VoiceAudio], which is then finished. */
    fun stop()
}

class MicCapture(context: Context) : VoiceCapture {
    private val audioManager = context.getSystemService(AudioManager::class.java)
    private val main = Handler(Looper.getMainLooper())
    private var run: Run? = null
    private var focus: AudioFocusRequest? = null
    private var events: VoiceCapture.Events? = null

    override fun acquire(events: VoiceCapture.Events): Boolean {
        stop()
        val request = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_EXCLUSIVE)
            .setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ASSISTANT)
                .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH).build())
            .setOnAudioFocusChangeListener({ change ->
                if (change < 0 && this.events === events) events.ended(VoiceCapture.End.LOST)
            }, main)
            .build()
        if (audioManager.requestAudioFocus(request) != AudioManager.AUDIOFOCUS_REQUEST_GRANTED) return false
        focus = request
        this.events = events
        return true
    }

    override fun start(audio: VoiceAudio) {
        val events = events ?: return
        run = Run(audio, events).also { Thread(it, "voice microphone").start() }
    }

    override fun stop() {
        run?.on = false
        run = null
        events = null
        focus?.let(audioManager::abandonAudioFocusRequest)
        focus = null
    }

    /** One time the microphone is on. Its own thread opens, reads and releases the recorder. */
    private inner class Run(private val audio: VoiceAudio, private val events: VoiceCapture.Events) : Runnable {
        @Volatile var on = true

        private fun tell(what: (VoiceCapture.Events) -> Unit) { main.post { if (run === this) what(events) } }

        @SuppressLint("MissingPermission") // Checked at the tap. Without it the recorder does not start.
        override fun run() {
            var recorder: AudioRecord? = null
            var watcher: AudioManager.AudioRecordingCallback? = null
            try {
                recorder = try {
                    AudioRecord(SOURCE, RATE, CHANNEL, ENCODING,
                        maxOf(2 * AudioRecord.getMinBufferSize(RATE, CHANNEL, ENCODING), 4 * CHUNK))
                } catch (_: IllegalArgumentException) { null }
                val started = recorder != null && recorder.state == AudioRecord.STATE_INITIALIZED &&
                    runCatching { recorder.startRecording() }.isSuccess &&
                    recorder.recordingState == AudioRecord.RECORDSTATE_RECORDING
                if (!started || recorder == null) {
                    val taken = audioManager.activeRecordingConfigurations.isNotEmpty()
                    tell { it.ended(if (taken) VoiceCapture.End.BUSY else VoiceCapture.End.FAILED) }
                    return
                }
                watcher = watch(recorder)
                tell { it.recording() }
                read(recorder)
            } finally {
                // Android keeps a thread and this object for a callback that is not taken back.
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) watcher?.let { recorder?.unregisterAudioRecordingCallback(it) }
                runCatching { recorder?.stop() }
                recorder?.release()
                audio.finish()
            }
        }

        private fun read(recorder: AudioRecord) {
            val chunk = ByteArray(CHUNK)
            while (on) {
                val count = recorder.read(chunk, 0, chunk.size)
                if (count < 0) return tell { it.ended(VoiceCapture.End.LOST) }
                if (!audio.offer(chunk, count)) return tell { it.ended(VoiceCapture.End.STUCK) }
                val level = level(chunk, count)
                tell { it.level(level) }
            }
        }

        private fun watch(recorder: AudioRecord): AudioManager.AudioRecordingCallback? {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return null
            val watcher = object : AudioManager.AudioRecordingCallback() {
                override fun onRecordingConfigChanged(configs: List<AudioRecordingConfiguration>) {
                    if (run === this@Run && configs.any { it.isClientSilenced }) events.ended(VoiceCapture.End.SILENCED)
                }
            }
            recorder.registerAudioRecordingCallback(main::post, watcher)
            return watcher
        }
    }

    companion object {
        const val SOURCE = MediaRecorder.AudioSource.VOICE_RECOGNITION
        const val RATE = 16_000
        const val CHANNEL = AudioFormat.CHANNEL_IN_MONO
        const val ENCODING = AudioFormat.ENCODING_PCM_16BIT
        /** 1,600 samples: 100 ms. */
        const val CHUNK = 3_200

        /** From a quiet room (0) to a voice close to the phone (1). */
        fun level(samples: ByteArray, count: Int): Float {
            var sum = 0.0
            var i = 0
            while (i + 1 < count) {
                val sample = (samples[i].toInt() and 255) or (samples[i + 1].toInt() shl 8)
                sum += sample.toDouble() * sample
                i += 2
            }
            if (sum == 0.0) return 0f
            val decibels = 20 * log10(sqrt(sum / (count / 2)) / 32_768)
            return ((decibels + 55) / 40).coerceIn(0.0, 1.0).toFloat()
        }
    }
}
