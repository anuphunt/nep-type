package app.neptype.keyboard.core

import android.content.Context
import android.content.SharedPreferences
import java.time.LocalDate

/**
 * Shortcuts: texts and dates the person types with one tap. The shared engine owns the format,
 * the limits and the calendar: this class only stores the text it returns, on the device.
 * Nothing here is sent anywhere, logged or counted.
 */
class Shortcuts(
    private val prefs: SharedPreferences,
    private val query: (Map<String, Any?>) -> Any? = RustEngine::query,
    /** The phone's own day, always in the Gregorian calendar. */
    private val today: () -> LocalDate = LocalDate::now,
) {
    sealed interface Content {
        data class Text(val text: String) : Content
        /** One of the engine's date formats, by name. */
        data class Date(val format: String) : Content
    }
    data class Item(val label: String, val content: Content)
    /** [now] is what the item types today; null for a date the calendar table does not have. */
    data class Entry(val item: Item, val now: String?)
    /** A date format as it writes today, for the form. */
    data class DateFormat(val name: String, val nepali: Boolean, val now: String?)

    /** Why the list was not changed, and what the page says about it. */
    enum class Problem(val message: String) {
        LABEL("Add a label"), TEXT("Add a text"), LINE("One line only"), LONG("Too long"), FULL("List full"),
        NOT_SAVED("Not saved"),
        /** The list was saved by a newer NepType, so it is left as it is. */
        NEWER("Update NepType"),
    }

    /** In the person's order. */
    var entries: List<Entry> = emptyList(); private set
    /** Why the list cannot be used, as of the last [load]. */
    var problem: Problem? = null; private set
    /** The items the keyboard shows, without those that type nothing today, and their labels. */
    var buttons: List<Item> = emptyList(); private set
    var labels: List<String> = emptyList(); private set
    /** Changes with [buttons], so a tap can tell that the button it was made on is still the same one. */
    var version = 0; private set
    private var day: LocalDate? = null

    /** Reads the list again, with its dates as they are today. */
    fun load() {
        val text = stored()
        if (text == null) use(emptyList(), Problem.NOT_SAVED)
        // Nothing saved yet: no engine call.
        else if (text.isEmpty()) use(emptyList(), null)
        else use(ask(mapOf("table" to text)))
    }

    /** Reads the list again when the phone's day is not the one its dates were asked for. */
    fun followDay() { if (day != null && day != today()) load() }

    fun add(item: Item) = change("add" to json(item))
    fun replace(at: Int, item: Item) = change("replace" to mapOf("at" to at, "item" to json(item)))
    fun remove(at: Int) = change("remove" to at)
    fun move(from: Int, to: Int) = change("move" to mapOf("from" to from, "to" to to))

    /** Null when it is saved. The stored list is read again first. */
    private fun change(change: Pair<String, Any?>): Problem? {
        val text = stored()
        if (text == null) { use(emptyList(), Problem.NOT_SAVED); return Problem.NOT_SAVED }
        val reply = ask(mapOf("table" to text, change))
        if (reply == null) { use(null); return Problem.NEWER }
        val error = reply["error"] as? String
        if (error != null) {
            use(reply)
            return when (error) {
                "label" -> Problem.LABEL
                "text" -> Problem.TEXT
                "line" -> Problem.LINE
                "long" -> Problem.LONG
                "full" -> Problem.FULL
                else -> Problem.NOT_SAVED
            }
        }
        if (!prefs.edit().putString(KEY, reply["table"] as String).commit()) {
            // Android keeps a value it could not write in memory: put back what the phone has.
            prefs.edit().apply { if (text.isEmpty()) remove(KEY) else putString(KEY, text) }.commit()
            return Problem.NOT_SAVED
        }
        use(reply)
        return null
    }

    /** What a tap on [item] types now, whatever day the list was read on. */
    fun text(item: Item): String? = when (val content = item.content) {
        is Content.Text -> content.text
        is Content.Date -> dates().firstOrNull { it.name == content.format }?.now
    }

    /** Every date format, in the order of the form. */
    fun dates(): List<DateFormat> = RustEngine.list(query(mapOf("op" to "shortcutDates", "today" to json(today())))).map {
        val date = RustEngine.obj(it)
        DateFormat(date["date"] as String, date["calendar"] == "nepali", date["text"] as String?)
    }

    @Suppress("UNCHECKED_CAST")
    private fun ask(request: Map<String, Any?>): Map<String, Any?>? {
        val now = today()
        day = now
        return query(request + mapOf("op" to "shortcuts", "today" to json(now))) as Map<String, Any?>?
    }
    private fun json(day: LocalDate) = mapOf("year" to day.year, "month" to day.monthValue, "day" to day.dayOfMonth)
    private fun json(item: Item) = mapOf("label" to item.label, when (val content = item.content) {
        is Content.Text -> "text" to content.text
        is Content.Date -> "date" to content.format
    })
    private fun entry(value: Any?): Entry {
        val map = RustEngine.obj(value)
        val content = (map["text"] as String?)?.let(Content::Text) ?: Content.Date(map["date"] as String)
        return Entry(Item(map["label"] as String, content), map["now"] as String?)
    }
    private fun use(reply: Map<String, Any?>?) =
        if (reply == null) use(emptyList(), Problem.NEWER) else use(RustEngine.list(reply["items"]).map(::entry), null)
    private fun use(entries: List<Entry>, problem: Problem?) {
        this.entries = entries
        this.problem = problem
        val shown = entries.filter { it.now != null }.map { it.item }
        if (shown == buttons) return
        buttons = shown
        labels = shown.map { it.label }
        version++
    }

    /** The stored text; empty when nothing was saved yet, null when it is there but cannot be read. */
    private fun stored(): String? = runCatching { prefs.getString(KEY, null) ?: "" }.getOrNull()

    companion object {
        /** A file of its own, so that Android can leave it out of a copy to a new phone (xml/data_extraction_rules). */
        const val FILE = "neptype.shortcuts"
        const val KEY = "shortcuts"
        fun preferences(context: Context): SharedPreferences =
            context.createDeviceProtectedStorageContext().getSharedPreferences(FILE, Context.MODE_PRIVATE)
    }
}
