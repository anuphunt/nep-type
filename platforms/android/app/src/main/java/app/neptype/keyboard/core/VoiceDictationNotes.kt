package app.neptype.keyboard.core

import android.annotation.SuppressLint
import android.content.Context
import android.content.SharedPreferences

/**
 * One note per dictation, made only of names and ranges such as "4-10" words. The app sends the
 * notes and removes them, unless the person turned that off. No word, sound, exact number, time
 * of day or name of an app is ever noted. The names are those of the schema in shared/voice.
 */
class VoiceDictationNotes(context: Context) {
    private val storage = context.createDeviceProtectedStorageContext()
    private val prefs: SharedPreferences = storage.getSharedPreferences("neptype.voicenotes", Context.MODE_PRIVATE)
    /** The switch [KeyboardDays] already keeps, so that turning it off before voice typing came counts too. */
    private val days: SharedPreferences = storage.getSharedPreferences(KeyboardDays.FILE, Context.MODE_PRIVATE)

    fun note(record: Map<String, String>) = synchronized(LOCK) {
        if (!days.getBoolean(KeyboardDays.ENABLED, true)) return
        prefs.edit().putString(WAITING, adding(record, prefs.getString(WAITING, "").orEmpty())).apply()
    }

    /** Notes that have not been sent yet, the oldest first. */
    val waiting: List<Map<String, String>> get() = parse(prefs.getString(WAITING, "").orEmpty())

    /** On disk when it returns, as in [KeyboardDays.remove]. */
    @SuppressLint("ApplySharedPref")
    fun remove(sent: List<Map<String, String>>) = synchronized(LOCK) {
        val left = waiting.toMutableList()
        sent.forEach(left::remove)
        prefs.edit().putString(WAITING, left.joinToString("\n", transform = ::line)).commit()
    }

    fun clear() = synchronized(LOCK) { prefs.edit().clear().apply() }

    companion object {
        private val LOCK = Any()
        private const val WAITING = "waiting"
        const val LIMIT = 200
        val FIELDS = listOf("model_id", "ended_by", "error_code", "mode", "phrases", "speech_seconds", "words", "wait",
            "first_use_load", "outcome", "edited_share", "transcript_restored", "rules_enabled")

        private fun line(record: Map<String, String>) = FIELDS.joinToString("|") { record.getValue(it) }
        fun parse(value: String): List<Map<String, String>> = value.split('\n').map { it.split('|') }
            .filter { it.size == FIELDS.size }.map { FIELDS.zip(it).toMap() }
        fun adding(record: Map<String, String>, waiting: String): String =
            (parse(waiting) + record).takeLast(LIMIT).joinToString("\n", transform = ::line)

        fun phrases(count: Int) = when { count <= 0 -> "0"; count == 1 -> "1"; count <= 5 -> "2-5"; count <= 20 -> "6-20"; else -> "21+" }
        fun words(count: Int) = when { count <= 0 -> "0"; count <= 3 -> "1-3"; count <= 10 -> "4-10"; count <= 30 -> "11-30"; else -> "31+" }
        fun speechSeconds(ms: Long) = when { ms < 2_000 -> "0-2"; ms < 5_000 -> "2-5"; ms < 15_000 -> "5-15"; ms < 60_000 -> "15-60"; else -> "60+" }
        fun wait(ms: Long?) = when { ms == null -> "none"; ms < 500 -> "under 0.5 s"; ms < 1_500 -> "0.5-1.5 s"; else -> "over 1.5 s" }
        fun load(ms: Long?) = when { ms == null -> "not a first use"; ms < 2_000 -> "under 2 s"; ms < 4_000 -> "2-4 s"; else -> "over 4 s" }
        /** [lost] of [all] inserted characters are gone. */
        fun editedShare(lost: Int, all: Int): String {
            if (lost <= 0) return "0"
            val percent = 100.0 * lost / all
            return when { percent < 10.5 -> "1-10%"; percent < 30.5 -> "11-30%"; percent <= 60 -> "31-60%"; else -> "over 60%" }
        }
        fun rules(loanwords: Boolean, digits: Boolean) =
            when { loanwords && digits -> "both"; loanwords -> "loanwords"; digits -> "digits"; else -> "none" }
        /** The voice library's codes are -1 to -8. */
        fun errorCode(code: Int) = if (code in -8..-1) "$code" else "none"
    }
}
