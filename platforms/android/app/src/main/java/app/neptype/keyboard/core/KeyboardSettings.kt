package app.neptype.keyboard.core

import android.content.SharedPreferences

/** Local keyboard preferences shared by the service and the settings panel. */
object KeyboardSettings {
    /** Absent reads on, so existing and new installs start with automatic English correction. */
    const val AUTO_CORRECT_ENGLISH = "neptype.keyboard.autoCorrectEnglish"

    fun autoCorrectEnglish(prefs: SharedPreferences): Boolean =
        prefs.getBoolean(AUTO_CORRECT_ENGLISH, true)

    fun setAutoCorrectEnglish(prefs: SharedPreferences, on: Boolean) {
        prefs.edit().putBoolean(AUTO_CORRECT_ENGLISH, on).apply()
    }
}
