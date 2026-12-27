package app.neptype.keyboard.voice

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.ServiceConnection
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.os.RemoteException

/** The voice process as [VoiceController] sees it. Everything here is on the main thread. */
interface VoiceLink {
    interface Events {
        /** The model is loaded. */
        fun loaded()
        /** The voice process takes this dictation's audio. */
        fun started()
        fun progress(state: Int, audioMs: Long, partial: String)
        fun finishing()
        fun result(status: String, code: Int, text: String, speechMs: Long, last: Boolean)
        /** Voice typing cannot work until the app's process restarts. */
        fun unavailable(code: Int)
        /** The voice process ended, or could not be started. */
        fun died()
        /** Another dictation began, on the practice screen or in the keyboard. */
        fun displaced()
    }

    interface Dictation {
        val audio: VoiceAudio
        /** The model has to be loaded first. */
        val cold: Boolean
        /** Nothing of it is wanted any more. [endProcess] when the runtime is at work, which nothing else stops. */
        fun cancel(endProcess: Boolean)
    }

    fun begin(onePhrase: Boolean, events: Events): Dictation?
}

/** The one link of the app's process: the keyboard and the practice screen share it. */
class VoiceProcess private constructor(private val context: Context) : VoiceLink {
    private val main = Handler(Looper.getMainLooper())
    private var connection: Connection? = null
    private var current: Running? = null
    private var number = 0
    private val endIdle = Runnable { if (current == null) disconnect() }

    /** Set by a load failure and kept in memory only, so an update or a restart tries again. */
    var loadFailed = false
        private set
    /** What the voice library called its model, once it has said so. */
    var modelId: String? = null
        private set

    override fun begin(onePhrase: Boolean, events: VoiceLink.Events): VoiceLink.Dictation? {
        current?.let { it.cancel(false); it.events.displaced() }
        main.removeCallbacks(endIdle)
        val pipe = try { ParcelFileDescriptor.createPipe() } catch (_: java.io.IOException) { return null }
        val running = Running(++number, pipe[0], VoicePipe(ParcelFileDescriptor.AutoCloseOutputStream(pipe[1])), events,
            onePhrase, cold = connection?.loaded != true)
        current = running
        val link = connection ?: connect()
        if (link == null) {
            end(running)
            return null
        }
        link.send(running)
        return running
    }

    /** The keyboard is going away or memory is short. A dictation that runs is left alone. */
    fun release() { if (current == null) disconnect() }

    private fun connect(): Connection? {
        val made = Connection()
        val bound = try {
            context.bindService(Intent(context, VoiceService::class.java), made, Context.BIND_AUTO_CREATE)
        } catch (_: SecurityException) { false }
        if (!bound) {
            runCatching { context.unbindService(made) }
            return null
        }
        connection = made
        return made
    }

    private fun disconnect() {
        main.removeCallbacks(endIdle)
        val old = connection ?: return
        connection = null
        runCatching { context.unbindService(old) }
    }

    private fun end(running: Running) {
        running.audio.abort()
        running.closeReader()
        if (current !== running) return
        current = null
        main.removeCallbacks(endIdle)
        main.postDelayed(endIdle, IDLE)
    }

    private inner class Running(
        val number: Int, private var reader: ParcelFileDescriptor?, override val audio: VoicePipe,
        val events: VoiceLink.Events, val onePhrase: Boolean, override val cold: Boolean,
    ) : VoiceLink.Dictation {
        /** Closes this process's copy after handing it over, so that the pipe breaks when the voice process ends. */
        fun handOver(service: IVoiceService) {
            val audio = reader ?: return
            service.begin(number, audio, onePhrase)
            closeReader()
        }

        fun closeReader() { runCatching { reader?.close() }; reader = null }

        override fun cancel(endProcess: Boolean) {
            if (current !== this) return
            connection?.cancel(number)
            end(this)
            if (endProcess) disconnect()
        }
    }

    private inner class Connection : IVoiceClient.Stub(), ServiceConnection {
        private var service: IVoiceService? = null
        var loaded = false
            private set

        override fun onServiceConnected(name: ComponentName, binder: IBinder) {
            if (connection !== this) return
            service = IVoiceService.Stub.asInterface(binder)
            try {
                context.assets.openFd(MODEL).use { service?.prepare(it.parcelFileDescriptor, it.startOffset, it.length, this) }
                current?.handOver(service!!)
            } catch (_: RemoteException) {
                died()
            } catch (_: java.io.IOException) {
                fail(0)
            }
        }

        override fun onServiceDisconnected(name: ComponentName) = died()
        override fun onBindingDied(name: ComponentName) = died()

        fun send(running: Running) {
            try { service?.let(running::handOver) } catch (_: RemoteException) { main.post(::died) }
        }

        fun cancel(number: Int) { try { service?.cancel(number) } catch (_: RemoteException) { } }

        private fun died() {
            if (connection !== this) return
            disconnect()
            current?.let { end(it); it.events.died() }
        }

        private fun fail(code: Int) {
            loadFailed = true
            disconnect()
            current?.let { end(it); it.events.unavailable(code) }
        }

        private fun post(what: () -> Unit) { main.post { if (connection === this) what() } }
        private fun post(number: Int, what: (Running) -> Unit) =
            post { current?.takeIf { it.number == number }?.let(what) }

        override fun ready(supported: Boolean, modelId: String, error: Int) = post {
            if (modelId.isNotEmpty()) this@VoiceProcess.modelId = modelId
            if (!supported || error != 0) fail(error)
            else { loaded = true; current?.events?.loaded() }
        }
        override fun started(dictation: Int) = post(dictation) { it.events.started() }
        override fun progress(dictation: Int, state: Int, audioMs: Long, partial: String) =
            post(dictation) { it.events.progress(state, audioMs, partial) }
        override fun finishing(dictation: Int) = post(dictation) { it.events.finishing() }
        override fun result(dictation: Int, status: String, code: Int, text: String, speechMs: Long, last: Boolean) =
            post(dictation) {
                if (last) end(it)
                it.events.result(status, code, text, speechMs, last)
            }
    }

    companion object {
        const val MODEL = "voice-model.bin"
        /** The voice process stays this long after a dictation, so that a second one starts at once. */
        private const val IDLE = 60_000L
        @Volatile private var shared: VoiceProcess? = null
        fun get(context: Context): VoiceProcess = shared ?: synchronized(this) {
            shared ?: VoiceProcess(context.applicationContext).also { shared = it }
        }
    }
}
