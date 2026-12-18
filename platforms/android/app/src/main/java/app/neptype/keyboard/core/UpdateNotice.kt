package app.neptype.keyboard.core

import android.content.Context
import android.content.SharedPreferences
import app.neptype.keyboard.BuildConfig

/**
 * The version code of the newer NepType the app is announcing, or nothing.
 *
 * The app writes it; the keyboard only reads it, to show a dot on its gear and a row in its
 * settings. A value that cannot be read counts as no update.
 */
class UpdateNotice(private val prefs: SharedPreferences, private val installed: Int = BuildConfig.VERSION_CODE) {
    // Device storage, like the keyboard's settings: the keyboard can run before the first unlock.
    constructor(context: Context) : this(
        context.createDeviceProtectedStorageContext().getSharedPreferences("neptype.updatenotice", Context.MODE_PRIVATE))

    /** False once this build is the announced version or a later one, even before the app is opened. */
    val isActive: Boolean get() = runCatching { prefs.getInt(VERSION, 0) > installed }.getOrDefault(false)

    /** 0 announces nothing. */
    fun save(version: Int) { prefs.edit().putInt(VERSION, version).apply() }

    private companion object { const val VERSION = "version" }
}
