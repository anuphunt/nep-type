package app.neptype.keyboard.core

import android.content.Context
import android.content.SharedPreferences

/**
 * My words: the person's own Roman spellings and what NepType writes for them. The shared
 * engine owns the format, the limits and the matching: this class only stores the text it
 * returns, on the device. Nothing here is sent anywhere.
 */
class MyWords(
    private val prefs: SharedPreferences,
    private val query: (Map<String, Any?>) -> Any? = RustEngine::query,
) {
    data class Entry(val roman: String, val word: String)

    /** Why the list was not changed, and what the screen says about it. */
    sealed class Problem(val message: String) {
        data object Spelling : Problem("English letters only")
        data object Long : Problem("Too long")
        data object Full : Problem("List full")
        data object NotSaved : Problem("Not saved")
        /** The list was saved by a newer NepType, so it is left as it is. */
        data object Newer : Problem("Update NepType")
        /** The spelling has another saved word: a question on the form instead of a message. */
        data class Exists(val present: String) : Problem("Not saved")
    }

    private var table = ""
    /** In alphabetical order of their spellings. */
    var entries: List<Entry> = emptyList(); private set
    /** Why the list cannot be used, as of the last [load]. */
    var problem: Problem? = null; private set

    /** Reads the list again and makes it the one this process types with. */
    fun load() {
        val text = stored()
        if (text == null) forget(Problem.NotSaved)
        // Nothing saved yet: no engine call.
        else if (text.isEmpty()) { forget(null) }
        else use(ask(mapOf("table" to text)))
    }

    /**
     * Removes the entry [removing] and saves [saving], as one change. The stored list is read
     * again first, so a word saved elsewhere in the meantime is kept. Null when it is saved.
     */
    fun change(removing: String? = null, saving: Entry? = null, replacing: Boolean = false): Problem? {
        val text = stored()
        if (text == null) { forget(Problem.NotSaved); return Problem.NotSaved }
        val reply = ask(buildMap {
            put("table", text)
            if (removing != null) put("remove", removing)
            if (saving != null) put("set", mapOf("roman" to saving.roman, "value" to saving.word, "replace" to replacing))
        })
        if (reply == null) { use(null); return Problem.Newer }
        val error = reply["error"] as? String
        if (error != null) {
            use(reply)
            return when (error) {
                "spelling" -> Problem.Spelling
                "long" -> Problem.Long
                "full" -> Problem.Full
                "exists" -> Problem.Exists(reply["present"] as? String ?: "")
                else -> Problem.NotSaved
            }
        }
        if (!prefs.edit().putString(KEY, reply["table"] as String).commit()) {
            // Android keeps a value it could not write in memory: put back what the phone has.
            prefs.edit().apply { if (text.isEmpty()) remove(KEY) else putString(KEY, text) }.commit()
            return Problem.NotSaved
        }
        use(reply)
        return null
    }

    /** The entry a word comes from: [roman] as typed, or [written] as it stands in the text. Either may be empty. */
    fun entry(roman: String, written: String, language: TypingLanguage): Entry? {
        if (entries.isEmpty()) return null
        val reply = ask(mapOf("table" to table, "mode" to language.mode, "find" to mapOf("roman" to roman, "written" to written)))
        return (reply?.get("found") as? Map<*, *>)?.let(::entry)
    }

    @Suppress("UNCHECKED_CAST")
    private fun ask(request: Map<String, Any?>) = query(request + mapOf("op" to "myWords")) as Map<String, Any?>?
    private fun entry(value: Map<*, *>) = Entry(value["roman"] as String, value["word"] as String)
    private fun use(reply: Map<String, Any?>?) {
        if (reply == null) { forget(Problem.Newer); return }
        problem = null
        table = reply["table"] as String
        entries = (reply["entries"] as List<*>).map { entry(it as Map<*, *>) }
        current = (reply["words"] as Map<*, *>).entries.associate { (k, v) -> k as String to v as String }
    }
    private fun forget(problem: Problem?) {
        this.problem = problem
        table = ""
        entries = emptyList()
        current = emptyMap()
    }

    /** The stored text; empty when nothing was saved yet, null when it is there but cannot be read. */
    private fun stored(): String? = runCatching { prefs.getString(KEY, null) ?: "" }.getOrNull()

    companion object {
        /** A file of its own, so that Android can leave it out of a copy to a new phone (xml/data_extraction_rules). */
        const val FILE = "neptype.mywords"
        const val KEY = "words"
        fun preferences(context: Context): SharedPreferences =
            context.createDeviceProtectedStorageContext().getSharedPreferences(FILE, Context.MODE_PRIVATE)

        /**
         * The saved words of this process, for [InputSession], [LearnedChoices] and
         * [Transliterator]. Read on conversion threads, set on the main one.
         */
        @Volatile var current: Map<String, String> = emptyMap(); internal set
    }
}
