package app.neptype.keyboard.core

import android.content.Context
import android.content.SharedPreferences

/** Which side the bar and keys sit against, or neither. */
enum class OneHanded(val title: String, val saved: String?) {
    LEFT("Left", "left"), OFF("Off", null), RIGHT("Right", "right");

    val other get() = when (this) { LEFT -> RIGHT; RIGHT -> LEFT; OFF -> OFF }
}

/** Local keyboard preferences shared by the service and the settings panel. */
object KeyboardSettings {
    /** Absent reads on, so existing and new installs start with automatic English correction. */
    const val AUTO_CORRECT_ENGLISH = "neptype.keyboard.autoCorrectEnglish"
    const val SWIPE_TYPING = "neptype.keyboard.swipeTyping"

    /** Number row above the letters. Absent reads on, so new installs show it. */
    const val NUMBER_ROW = "neptype.keyboard.numberRow"

    fun numberRow(prefs: SharedPreferences): Boolean =
        prefs.getBoolean(NUMBER_ROW, true)

    fun setNumberRow(prefs: SharedPreferences, on: Boolean) {
        prefs.edit().putBoolean(NUMBER_ROW, on).apply()
    }

    const val PURNABIRAM_SPACE = "neptype.keyboard.purnabiramSpace"
    const val DOUBLE_SPACE_PURNABIRAM = "neptype.keyboard.doubleSpacePurnabiram"

    fun autoCorrectEnglish(prefs: SharedPreferences): Boolean =
        prefs.getBoolean(AUTO_CORRECT_ENGLISH, true)

    fun setAutoCorrectEnglish(prefs: SharedPreferences, on: Boolean) {
        prefs.edit().putBoolean(AUTO_CORRECT_ENGLISH, on).apply()
    }

    /** Local glide-typing switch for every mode except Traditional, on by default. */
    fun swipeTyping(prefs: SharedPreferences): Boolean =
        prefs.getBoolean(SWIPE_TYPING, true)

    fun setSwipeTyping(prefs: SharedPreferences, on: Boolean) {
        prefs.edit().putBoolean(SWIPE_TYPING, on).apply()
    }

    /** "Space before ।", off until the person turns it on. */
    fun purnabiramSpace(prefs: SharedPreferences): Boolean =
        prefs.getBoolean(PURNABIRAM_SPACE, false)

    fun setPurnabiramSpace(prefs: SharedPreferences, on: Boolean) {
        prefs.edit().putBoolean(PURNABIRAM_SPACE, on).apply()
    }

    /** "Double-space ।", on until the person turns it off. */
    fun doubleSpacePurnabiram(prefs: SharedPreferences): Boolean =
        prefs.getBoolean(DOUBLE_SPACE_PURNABIRAM, true)

    fun setDoubleSpacePurnabiram(prefs: SharedPreferences, on: Boolean) {
        prefs.edit().putBoolean(DOUBLE_SPACE_PURNABIRAM, on).apply()
    }

    /** The same key and values as on iPhone. Absent or unknown reads Off. */
    const val ONE_HANDED = "neptype.keyboard.oneHanded"

    fun oneHanded(prefs: SharedPreferences): OneHanded {
        val saved = prefs.getString(ONE_HANDED, null)
        return OneHanded.entries.firstOrNull { it.saved == saved } ?: OneHanded.OFF
    }

    fun setOneHanded(prefs: SharedPreferences, side: OneHanded) {
        val editor = prefs.edit()
        if (side.saved == null) editor.remove(ONE_HANDED) else editor.putString(ONE_HANDED, side.saved)
        editor.apply()
    }

    /** The keyboard's preferences, readable before the first unlock. The app's Help shares [VOICE_TYPING]. */
    const val FILE = "neptype.keyboard"
    fun preferences(context: Context): SharedPreferences =
        context.createDeviceProtectedStorageContext().getSharedPreferences(FILE, Context.MODE_PRIVATE)

    /** Voice typing and its two word rules, all on until the person turns them off. */
    const val VOICE_TYPING = "neptype.keyboard.voiceTyping"
    const val VOICE_LOANWORDS = "neptype.keyboard.voiceLoanwords"
    const val VOICE_DIGITS = "neptype.keyboard.voiceDigits"

    fun voiceTyping(prefs: SharedPreferences) = prefs.getBoolean(VOICE_TYPING, true)
    fun voiceLoanwords(prefs: SharedPreferences) = prefs.getBoolean(VOICE_LOANWORDS, true)
    fun voiceDigits(prefs: SharedPreferences) = prefs.getBoolean(VOICE_DIGITS, true)
    fun setVoice(prefs: SharedPreferences, key: String, on: Boolean) = prefs.edit().putBoolean(key, on).apply()

    /** The saved Nepali digits choice. All Nepali only: Nepali + EN always types 0-9. */
    const val DEVANAGARI_DIGITS = "neptype.keyboard.devanagariDigits"
}
