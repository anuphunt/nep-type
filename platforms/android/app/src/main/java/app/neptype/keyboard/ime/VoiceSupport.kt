package app.neptype.keyboard.ime

import android.app.ActivityManager
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.os.Process
import app.neptype.keyboard.BuildConfig
import app.neptype.keyboard.voice.VoiceProcess

/** What this build and this phone say about voice typing. Asked once in each run of the process. */
object VoiceSupport {
    @Volatile private var known: VoiceDevice? = null

    fun device(context: Context): VoiceDevice = known ?: VoiceDevice(
        turnedOn = BuildConfig.VOICE_TYPING_ENABLED,
        realLibrary = abi(Process.is64Bit(), Build.SUPPORTED_64_BIT_ABIS, Build.SUPPORTED_32_BIT_ABIS) in BuildConfig.VOICE_ABIS.split(','),
        model = BuildConfig.VOICE_TYPING_ENABLED && runCatching { context.assets.openFd(VoiceProcess.MODEL).close() }.isSuccess,
        microphone = context.packageManager.hasSystemFeature(PackageManager.FEATURE_MICROPHONE),
        lowMemory = context.getSystemService(ActivityManager::class.java).let {
            VoiceAvailability.lowMemory(it.isLowRamDevice, memory(it).totalMem)
        },
    ).also { known = it }

    /** Android says it is running out of memory at this moment. */
    fun shortOfMemory(context: Context) = memory(context.getSystemService(ActivityManager::class.java)).lowMemory

    private fun memory(manager: ActivityManager) = ActivityManager.MemoryInfo().also(manager::getMemoryInfo)

    /** The kind of processor code this process runs. */
    fun abi(is64Bit: Boolean, abis64: Array<String>, abis32: Array<String>) = (if (is64Bit) abis64 else abis32).firstOrNull()
}
