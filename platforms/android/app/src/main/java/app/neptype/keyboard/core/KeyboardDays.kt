package app.neptype.keyboard.core

import android.annotation.SuppressLint
import android.content.Context
import android.content.SharedPreferences

/**
 * The days the keyboard was used, as UTC day numbers and nothing else.
 *
 * The keyboard writes a day here on its first typed key and never sends anything. The app
 * sends the noted days as a usage count and removes them, unless the person turned that off.
 * What was typed, how much, at what time and in which app is never noted.
 */
class KeyboardDays(context: Context) {
    // Device storage, like the keyboard's settings: the keyboard can run before the first unlock.
    private val prefs: SharedPreferences =
        context.createDeviceProtectedStorageContext().getSharedPreferences(FILE, Context.MODE_PRIVATE)
    private var noted = Long.MIN_VALUE

    /** Called on every typed key, so all but the first each day cost one comparison. */
    fun note(today: Long = today()) {
        if (today == noted) return
        noted = today
        if (!prefs.getBoolean(ENABLED, true) || prefs.getLong(LAST, Long.MIN_VALUE) == today) return
        prefs.edit().putString(WAITING, adding(today, prefs.getString(WAITING, "").orEmpty())).putLong(LAST, today).apply()
    }

    /** Noted days that have not been sent yet. */
    val waiting: List<Long> get() = parse(prefs.getString(WAITING, "").orEmpty())

    /** On disk when it returns, so that days are not sent twice if the process ends then. Not for the main thread. */
    @SuppressLint("ApplySharedPref")
    fun remove(days: List<Long>) {
        prefs.edit().putString(WAITING, (waiting - days.toSet()).joinToString(",")).commit()
    }

    /** Follows the app's usage switch. Off also deletes the days still waiting. */
    fun setEnabled(enabled: Boolean) {
        val edit = prefs.edit().putBoolean(ENABLED, enabled)
        if (!enabled) edit.remove(WAITING)
        edit.apply()
    }

    companion object {
        internal const val FILE = "neptype.keyboarddays"
        internal const val ENABLED = "enabled"
        private const val WAITING = "waiting"
        private const val LAST = "last"
        /** Days kept while the phone is offline. */
        const val LIMIT = 60

        fun today() = System.currentTimeMillis() / 86_400_000
        fun parse(value: String): List<Long> = value.split(",").mapNotNull { it.toLongOrNull() }
        fun adding(day: Long, waiting: String): String = (parse(waiting) + day).distinct().takeLast(LIMIT).joinToString(",")
    }
}
