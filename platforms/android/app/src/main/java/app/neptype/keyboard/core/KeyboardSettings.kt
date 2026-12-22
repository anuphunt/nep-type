package app.neptype.keyboard.core

import android.content.SharedPreferences

/** Local keyboard preferences shared by the service and the settings panel. */
object KeyboardSettings {
    /** Absent reads on, so existing and new installs start with automatic English correction. */
    const val AUTO_CORRECT_ENGLISH = "neptype.keyboard.autoCorrectEnglish"
    const val SWIPE_TYPING = "neptype.keyboard.swipeTyping"

    fun autoCorrectEnglish(prefs: SharedPreferences): Boolean =
        prefs.getBoolean(AUTO_CORRECT_ENGLISH, true)

    fun setAutoCorrectEnglish(prefs: SharedPreferences, on: Boolean) {
        prefs.edit().putBoolean(AUTO_CORRECT_ENGLISH, on).apply()
    }

    /** Local English glide-typing switch, on by default. */
    fun swipeTyping(prefs: SharedPreferences): Boolean =
        prefs.getBoolean(SWIPE_TYPING, true)

    fun setSwipeTyping(prefs: SharedPreferences, on: Boolean) {
        prefs.edit().putBoolean(SWIPE_TYPING, on).apply()
    }
}
