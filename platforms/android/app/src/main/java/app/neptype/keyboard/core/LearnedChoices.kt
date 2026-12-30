package app.neptype.keyboard.core

import android.content.SharedPreferences
import android.view.inputmethod.EditorInfo
import org.json.JSONObject

/**
 * The learned word choices of one keyboard or typing pad. The shared engine owns the
 * rule: this class only keeps the table text on the device and hands it to the engine
 * with the current time. Nothing here is sent anywhere.
 *
 * [savedKey] and [pendingKey] name the maps an earlier version stored: spellings that
 * came first, and the keyboard's spellings waiting for a second pick. They are handed
 * to the engine once and removed after the new table is stored.
 */
class LearnedChoices(
    private val prefs: SharedPreferences,
    private val key: String,
    private val savedKey: String? = null,
    private val pendingKey: String? = null,
    private val query: (Map<String, Any?>) -> Any? = RustEngine::query,
    private val clock: () -> Long = { System.currentTimeMillis() / 1000 },
) {
    private var table = prefs.getString(key, null) ?: ""
    /** False when the stored table was saved by a newer NepType: it is left as it is and nothing is learned. */
    var usable = true; private set
    /** The learned word that comes first for a Roman spelling (lower case). */
    var preferences: Map<String, String> = emptyMap(); private set

    init {
        val earlier = listOfNotNull(savedKey, pendingKey).filter { prefs.contains(it) }
        // A new person has nothing stored: no engine call and nothing written.
        if (table.isNotEmpty() || earlier.isNotEmpty()) {
            val request = if (earlier.isEmpty()) emptyMap()
                else mapOf("import" to mapOf("saved" to earlierMap(savedKey), "pending" to earlierMap(pendingKey)))
            if (ask(request) && earlier.isNotEmpty()) prefs.edit().apply { earlier.forEach { remove(it) } }.apply()
        }
    }

    private fun earlierMap(name: String?): Map<String, String> = runCatching {
        val json = JSONObject(prefs.getString(name ?: return emptyMap(), null) ?: return emptyMap())
        json.keys().asSequence().mapNotNull { k -> (json.opt(k) as? String)?.let { k to it } }.toMap()
    }.getOrDefault(emptyMap())

    private fun ask(request: Map<String, Any?>): Boolean {
        val reply = runCatching { query(request + mapOf("op" to "learned", "table" to table, "now" to clock(),
            // A spelling whose saved word comes first learns nothing.
            "myWords" to MyWords.current)) }.getOrNull() as? Map<*, *>
        val text = reply?.get("table") as? String
        if (text == null) {
            usable = false
            preferences = emptyMap()
            return false
        }
        preferences = (reply?.get("preferences") as? Map<*, *>).orEmpty()
            .mapNotNull { (k, v) -> if (k is String && v is String) k to v else null }.toMap()
        if (text != table) {
            table = text
            prefs.edit().putString(key, text).apply()
        }
        return true
    }

    /**
     * The person chose [value] from the suggestions for [roman] while typing in [language].
     * Never call this where [mayLearn] is false. The keyboard passes [keyboard]: there a tap
     * on the Roman word counts only against a learned word, so keeping one word as typed
     * teaches nothing.
     */
    fun pick(roman: String, value: String, language: TypingLanguage, keyboard: Boolean = false) {
        if (!usable || language == TypingLanguage.ENGLISH) return
        if (keyboard && value == roman && spelling(roman) !in preferences) return
        ask(mapOf("pick" to mapOf("roman" to roman, "value" to value, "mode" to language.mode, "picked" to true)))
    }

    /**
     * [value], the first suggestion for [roman], was written without a pick. Only a spelling
     * with a learned word reaches the engine, which counts the use if that word was written,
     * so ordinary typing costs no call and no write.
     */
    fun use(roman: String, value: String, language: TypingLanguage) {
        if (!usable || language == TypingLanguage.ENGLISH) return
        if (spelling(roman) !in preferences) return
        ask(mapOf("pick" to mapOf("roman" to roman, "value" to value, "mode" to language.mode, "picked" to false)))
    }

    /** Forgets every learned word, including any left by an earlier version. */
    fun reset() {
        prefs.edit().apply { (listOf(key) + listOfNotNull(savedKey, pendingKey)).forEach { remove(it) } }.apply()
        table = ""
        preferences = emptyMap()
        usable = true
    }

    companion object {
        /**
         * The key a learned word is listed under: the letters of what was typed, without marks
         * typed around them (`pani,`). A word with a capital after its first letter and at least
         * one small letter (`guNa`) keeps those capitals; any other is lower case. The engine
         * forms the same key for itself.
         */
        fun spelling(roman: String): String {
            val word = roman.trim { !it.isLetter() }
            if (word.drop(1).none { it.isUpperCase() } || word.none { it.isLowerCase() }) return word.lowercase()
            return word.take(1).lowercase() + word.drop(1)
        }

        /**
         * Whether the keyboard may report a pick or a use from the field it is typing in:
         * never from a literal field (passwords among them), and never where the app asked
         * keyboards not to learn, as private browsing does.
         */
        fun mayLearn(literal: Boolean, imeOptions: Int) =
            !literal && imeOptions and EditorInfo.IME_FLAG_NO_PERSONALIZED_LEARNING == 0
    }
}
