package app.neptype.keyboard

import android.app.Application
import android.os.PowerManager
import android.os.Process
import app.neptype.keyboard.app.KeyboardDaysJob
import app.neptype.keyboard.app.OpenScreens
import app.neptype.keyboard.app.WordUpdateJob
import app.neptype.keyboard.app.WordUpdates
import app.neptype.keyboard.core.SharedEngine

/**
 * Maps the dictionary before the app or the keyboard makes its first engine call. The pack
 * comes from the install-time asset pack (in debug APKs, from the app's own assets). APK
 * assets are readable before the first unlock, so the keyboard works in direct boot too.
 */
class NepTypeApplication : Application() {
    val screens = OpenScreens { getSystemService(PowerManager::class.java).isInteractive }

    override fun onCreate() {
        super.onCreate()
        // Voice typing's process is given nothing but sound and its model. See VoiceService.
        if (Process.isIsolated()) return
        val ready = runCatching {
            assets.openFd(PACK).use { SharedEngine.loadPack(it.parcelFileDescriptor.fd, it.startOffset, it.length) }
        }
        check(ready.getOrDefault(false)) {
            "NepType's dictionary is missing or damaged. Reinstall NepType from Google Play."
        }
        // The engine's first answer settles the words for the life of the process. Without a saved
        // word update, or with a damaged one, it uses its own.
        runCatching { SharedEngine.wordsLoad(WordUpdates.folder(this)) }
        screens.follow(this)
        runCatching { KeyboardDaysJob.schedule(this) }
        runCatching { WordUpdateJob.schedule(this) }
    }

    private companion object { const val PACK = "neptype.pack" }
}
