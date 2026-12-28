package app.neptype.keyboard.voice

import android.app.Service
import android.content.Intent
import android.os.IBinder
import android.os.ParcelFileDescriptor
import android.os.Process
import android.os.RemoteException
import android.os.SystemClock
import java.util.concurrent.Executors

/**
 * Turns sound into text in a process that Android gives nothing: no permissions, no network, no
 * files. It is bound around a dictation and ends with it, because the speech runtime cannot give
 * its memory back in any other way.
 */
class VoiceService : Service() {
    private val reader = Executors.newSingleThreadExecutor { Thread(it, "voice") }
    @Volatile private var client: IVoiceClient? = null
    private var loaded = false

    private val loop by lazy {
        DictationLoop(VoiceBinding, object : DictationLoop.Events {
            override fun started(dictation: Int) = tell { it.started(dictation) }
            override fun progress(dictation: Int, state: Int, audioMs: Long, partial: String) =
                tell { it.progress(dictation, state, audioMs, partial) }
            override fun finishing(dictation: Int) = tell { it.finishing(dictation) }
            override fun result(dictation: Int, status: String, code: Int, text: String, speechMs: Long, last: Boolean) =
                tell { it.result(dictation, status, code, text, speechMs, last) }
        }, SystemClock::elapsedRealtime)
    }

    private val binder = object : IVoiceService.Stub() {
        override fun prepare(model: ParcelFileDescriptor, offset: Long, length: Long, client: IVoiceClient) {
            this@VoiceService.client = client
            reader.execute { load(model, offset, length) }
        }

        override fun begin(dictation: Int, audio: ParcelFileDescriptor, onePhrase: Boolean) {
            reader.execute {
                ParcelFileDescriptor.AutoCloseInputStream(audio).use { if (loaded) loop.run(dictation, it, onePhrase) }
            }
        }

        override fun cancel(dictation: Int) = loop.cancel(dictation)
    }

    private fun load(model: ParcelFileDescriptor, offset: Long, length: Long) {
        model.use {
            var id = ""
            val error = try {
                if (!VoiceBinding.supported()) {
                    tell { it.ready(false, "", 0) }
                    return
                }
                id = VoiceBinding.modelId()
                VoiceBinding.load(it.fd, offset, length)
            } catch (_: LinkageError) {
                tell { it.ready(false, "", 0) }
                return
            }
            loaded = error == 0
            tell { it.ready(true, id, error) }
        }
    }

    private inline fun tell(what: (IVoiceClient) -> Unit) {
        try { client?.let(what) } catch (_: RemoteException) { } // The keyboard is gone, and this process with it.
    }

    override fun onBind(intent: Intent): IBinder = binder

    /** Nothing is bound any more. Ending the process is what returns the model's memory. */
    override fun onDestroy() = Process.killProcess(Process.myPid())
}
