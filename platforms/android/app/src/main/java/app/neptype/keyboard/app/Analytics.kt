package app.neptype.keyboard.app

import android.app.ActivityManager
import android.app.ApplicationExitInfo
import android.content.Context
import android.content.SharedPreferences
import android.os.Build
import app.neptype.keyboard.BuildConfig
import app.neptype.keyboard.core.KeyboardDays
import app.neptype.keyboard.core.VoiceDictationNotes
import java.io.File
import java.net.HttpURLConnection
import java.net.URI
import java.net.URL
import java.time.Instant
import java.util.UUID
import java.util.concurrent.Executors
import org.json.JSONArray
import org.json.JSONObject

/**
 * Typing-pad and setup events for PostHog, matching the iPhone app's events.
 *
 * Only the app calls this. The keyboard (the ime package) never does, so what people type in
 * other apps never leaves the phone. The keyboard only notes which days it was used, in
 * [KeyboardDays], and ranges about each dictation, in [VoiceDictationNotes], and the app sends those. Call sites pass enums and counts, never text,
 * suggestions, clipboard contents or anything about the app being typed in.
 */
class Analytics private constructor(context: Context) {
    enum class Event(val raw: String) {
        APP_OPENED("neptype_android_app_opened"),
        PAD_USED("neptype_android_pad_used"),
        OUTPUT_COPIED("neptype_android_output_copied"),
        SUGGESTION_SELECTED("neptype_android_suggestion_selected"),
        MODE_CHANGED("neptype_android_mode_changed"),
        HELP_OPENED("neptype_android_help_opened"),
        KEYBOARD_SETTINGS_OPENED("neptype_android_keyboard_settings_opened"),
        SETUP_GUIDE_OPENED("neptype_android_setup_guide_opened"),
        SETUP_LATER("neptype_android_setup_later"),
        SETUP_KEYBOARD_SEEN("neptype_android_setup_keyboard_seen"),
        SETUP_KEYBOARD_NOT_SEEN("neptype_android_setup_keyboard_not_seen"),
        COPY_PROMPT_SHOWN("neptype_android_copy_prompt_shown"),
        COPY_PROMPT_ACCEPTED("neptype_android_copy_prompt_accepted"),
        PRACTICE_STARTED("neptype_android_practice_started"),
        PRACTICE_COMPLETED("neptype_android_practice_completed"),
        SHARE_OPENED("neptype_android_share_opened"),
        FEEDBACK_OPENED("neptype_android_feedback_opened"),
        UPDATE_BANNER_SHOWN("neptype_android_update_banner_shown"),
        UPDATE_BANNER_TAPPED("neptype_android_update_banner_tapped"),
        CONVERSION_MEASURED("neptype_android_conversion_measured"),
        EXIT_HEALTH_RECEIVED("neptype_android_exit_health_received"),
        KEYBOARD_STATUS("neptype_android_keyboard_status"),
        WORDS_TYPED("neptype_android_words_typed"),
        /** One per phone and UTC day. Named apart from the app's events so it never counts as an app open. */
        KEYBOARD_DAY("neptype_keyboard_day"),
        /** One per dictation in the keyboard, with only the names and ranges of shared/voice/analytics-schema.json. */
        VOICE_DICTATION("voice_dictation"),
    }
    enum class Mode(val raw: String) { MIXED("nepali_en"), ALL_NEPALI("all_nepali") }
    enum class Choice(val raw: String) { ORIGINAL("original"), SUGGESTION("suggestion") }
    enum class Origin(val raw: String) { EXAMPLE("example"), EDITED("edited") }
    /** Position of the tapped choice in the engine's list; never the word itself. */
    enum class Rank(val raw: String) {
        FIRST("first"), SECOND("second"), THIRD("third"), FOURTH_PLUS("fourth_plus"), ORIGINAL("original");
        companion object {
            fun of(index: Int?) = when (index) { null -> ORIGINAL; 0 -> FIRST; 1 -> SECOND; 2 -> THIRD; else -> FOURTH_PLUS }
        }
    }

    private val app = context.applicationContext
    private val prefs: SharedPreferences = app.getSharedPreferences("neptype.analytics", Context.MODE_PRIVATE)
    private val queueFile = File(app.noBackupFilesDir, "analytics-queue.json")
    private val worker = Executors.newSingleThreadExecutor()
    private val endpoint: URL? = endpoint(BuildConfig.POSTHOG_KEY, BuildConfig.POSTHOG_HOST)
    private var activityDay: Long? = null
    private var padDay: Long? = null
    private var conversions = 0
    private val keyboardDays = KeyboardDays(app)
    private val voiceNotes = VoiceDictationNotes(app)

    init { if (!isEnabled) keyboardDays.setEnabled(false) }

    var isEnabled: Boolean
        get() = prefs.getBoolean(ENABLED, true)
        set(value) {
            prefs.edit().putBoolean(ENABLED, value).remove(PENDING_WORDS).apply()
            keyboardDays.setEnabled(value)
            if (!value) voiceNotes.clear()
            activityDay = null
            padDay = null
            if (value) becameActive() else worker.execute { queueFile.delete() }
        }

    private val active get() = isEnabled && endpoint != null

    /** The pad came to the front. */
    fun becameActive() {
        activityDay = utcDay
        padDay = null
        capture(Event.APP_OPENED)
        flushWords()
        reportExits()
        sendKeyboardNotes()
    }

    /** Sends one event for each noted keyboard day and dictation, then anything still queued. */
    fun sendKeyboardNotes(done: () -> Unit = {}) = RunningWork.shared.on(worker) {
        try {
            if (active) {
                val days = keyboardDays.waiting
                if (days.isNotEmpty()) {
                    // Midnight, so the event holds the day and not the time.
                    for (day in days) enqueue(item(Event.KEYBOARD_DAY, Instant.ofEpochSecond(day * 86_400), surface = "keyboard"))
                    keyboardDays.remove(days)
                }
                val dictations = voiceNotes.waiting
                if (dictations.isNotEmpty()) {
                    // The day of sending, as nothing about when a dictation happened is noted.
                    for (note in dictations) enqueue(dictation(note, Instant.ofEpochSecond(utcDay * 86_400)))
                    voiceNotes.remove(dictations)
                }
                send()
            }
        } finally {
            done()
        }
    }

    /** The pad went to the background. */
    fun backgrounded() {
        flushWords()
        flush()
    }

    /** At most one editing event per foreground and day, whatever the number of keystrokes. */
    fun usedPad(mode: Mode) {
        if (!active) return
        ensureActiveDay()
        if (padDay == utcDay) return
        padDay = utcDay
        capture(Event.PAD_USED, mode = mode)
    }

    /** Counts one finished word in the pad. Only the number is kept. */
    fun wordFinished() {
        if (!active) return
        prefs.edit().putInt(PENDING_WORDS, (prefs.getInt(PENDING_WORDS, 0) + 1).coerceAtMost(100_000)).apply()
    }

    /** One yes/no per UTC day: whether NepType is turned on as a keyboard. */
    fun keyboardStatus(enabled: Boolean) {
        if (!active || prefs.getLong(STATUS_DAY, -1) == utcDay) return
        prefs.edit().putLong(STATUS_DAY, utcDay).apply()
        capture(Event.KEYBOARD_STATUS, keyboardEnabled = enabled)
    }

    fun conversionCompleted(milliseconds: Double) {
        if (!milliseconds.isFinite() || milliseconds < 0) return
        conversions++
        if (conversions % 20 != 1) return
        val bucket = when {
            milliseconds < 16 -> "under_16ms"
            milliseconds < 50 -> "16_to_49ms"
            milliseconds < 150 -> "50_to_149ms"
            else -> "150ms_plus"
        }
        capture(Event.CONVERSION_MEASURED, latencyBucket = bucket)
    }

    fun capture(
        event: Event, mode: Mode? = null, choice: Choice? = null, rank: Rank? = null, changed: Boolean? = null,
        origin: Origin? = null, keyboardEnabled: Boolean? = null, measurements: Map<String, Int> = emptyMap(),
        latencyBucket: String? = null,
    ) {
        if (!active) return
        if (event != Event.APP_OPENED) ensureActiveDay()
        val item = item(event, Instant.now())
        val properties = item.getJSONObject("properties")
        mode?.let { properties.put("mode", it.raw) }
        choice?.let { properties.put("choice_kind", it.raw) }
        rank?.let { properties.put("choice_rank", it.raw) }
        changed?.let { properties.put("choice_changed", it) }
        origin?.let { properties.put("content_origin", it.raw) }
        keyboardEnabled?.let { properties.put("keyboard_enabled", it) }
        for ((key, value) in measurements) if (key in MEASUREMENTS && value in 0..1_000_000_000) properties.put(key, value)
        if (latencyBucket in LATENCY) properties.put("latency_bucket", latencyBucket)
        worker.execute { if (enqueue(item) >= 20) send() }
    }

    /** An event with only the properties every event carries. */
    private fun item(event: Event, at: Instant, surface: String = "companion_app"): JSONObject = JSONObject()
        .put("event", event.raw)
        .put("timestamp", at.toString())
        .put("properties", JSONObject()
            .put("distinct_id", installId)
            .put("app", "neptype").put("platform", "android").put("surface", surface).put("schema_version", 1)
            .put("app_version", BuildConfig.VERSION_NAME).put("app_build", BuildConfig.VERSION_CODE.toString())
            .put("is_test", isTest)
            .put("\$process_person_profile", false).put("\$geoip_disable", true).put("\$ip", ""))

    private fun dictation(note: Map<String, String>, at: Instant): JSONObject = item(Event.VOICE_DICTATION, at, surface = "keyboard").also {
        val properties = it.getJSONObject("properties")
        for ((field, value) in note) properties.put(field, value)
    }

    /** Adds to the queue on the worker thread and returns its length. */
    private fun enqueue(item: JSONObject): Int {
        val queue = readQueue()
        queue.put(item)
        while (queue.length() > MAX_QUEUE) queue.remove(0)
        writeQueue(queue)
        return queue.length()
    }

    private fun flush() = worker.execute { send() }

    private fun flushWords() {
        val pending = prefs.getInt(PENDING_WORDS, 0)
        prefs.edit().remove(PENDING_WORDS).apply()
        if (pending > 0) capture(Event.WORDS_TYPED, measurements = mapOf("word_count" to pending))
    }

    /** Counts of how the app's process ended since the last look. Reasons and stack traces stay on the phone. */
    private fun reportExits() {
        if (!active || Build.VERSION.SDK_INT < 30) return
        val since = prefs.getLong(EXITS_SEEN, 0)
        val now = System.currentTimeMillis()
        prefs.edit().putLong(EXITS_SEEN, now).apply()
        if (since == 0L) return // The first look only sets the starting point.
        val exits = runCatching {
            app.getSystemService(ActivityManager::class.java).getHistoricalProcessExitReasons(null, 0, 0)
        }.getOrDefault(emptyList()).filter { it.timestamp in (since + 1)..now }
        if (exits.isEmpty()) return
        fun count(vararg reasons: Int) = exits.count { it.reason in reasons }
        capture(Event.EXIT_HEALTH_RECEIVED, measurements = mapOf(
            "normal_exits" to count(ApplicationExitInfo.REASON_EXIT_SELF, ApplicationExitInfo.REASON_USER_REQUESTED),
            "crash_exits" to count(ApplicationExitInfo.REASON_CRASH, ApplicationExitInfo.REASON_CRASH_NATIVE),
            "watchdog_exits" to count(ApplicationExitInfo.REASON_ANR),
            "memory_exits" to count(ApplicationExitInfo.REASON_LOW_MEMORY),
        ))
    }

    private fun send() {
        val url = endpoint ?: return
        if (!isEnabled) { queueFile.delete(); return }
        val queue = readQueue()
        if (queue.length() == 0) return
        val body = JSONObject().put("api_key", BuildConfig.POSTHOG_KEY).put("batch", queue).toString().toByteArray()
        val sent = runCatching {
            val connection = url.openConnection() as HttpURLConnection
            try {
                connection.requestMethod = "POST"
                connection.connectTimeout = 10_000
                connection.readTimeout = 10_000
                connection.doOutput = true
                connection.setRequestProperty("Content-Type", "application/json")
                connection.outputStream.use { it.write(body) }
                connection.responseCode in 200..299
            } finally {
                connection.disconnect()
            }
        }.getOrDefault(false)
        // Unsent events wait for the next try; the queue stays capped.
        if (sent) {
            val rest = readQueue()
            val remaining = JSONArray()
            for (i in queue.length() until rest.length()) remaining.put(rest.get(i))
            writeQueue(remaining)
        }
    }

    private fun readQueue(): JSONArray = runCatching { JSONArray(queueFile.readText()) }.getOrDefault(JSONArray())

    private fun writeQueue(queue: JSONArray) {
        runCatching {
            val temp = File(queueFile.path + ".tmp")
            temp.writeText(queue.toString())
            temp.renameTo(queueFile)
        }
    }

    private fun ensureActiveDay() {
        if (activityDay == utcDay) return
        activityDay = utcDay
        capture(Event.APP_OPENED)
    }

    private val utcDay get() = System.currentTimeMillis() / 86_400_000

    /** A random ID for this installation, so events from one phone group together. */
    private val installId: String
        @Synchronized get() = prefs.getString(INSTALL_ID, null) ?: UUID.randomUUID().toString().also {
            prefs.edit().putString(INSTALL_ID, it).apply()
        }

    private val isTest: Boolean
        get() = BuildConfig.DEBUG || Build.FINGERPRINT.contains("generic") || Build.PRODUCT.contains("sdk")

    companion object {
        private const val ENABLED = "neptype.usageAnalyticsEnabled"
        private const val INSTALL_ID = "neptype.analytics.installId"
        private const val PENDING_WORDS = "neptype.analytics.pendingWords"
        private const val STATUS_DAY = "neptype.analytics.keyboardStatusDay"
        private const val EXITS_SEEN = "neptype.analytics.exitsSeen"
        private const val MAX_QUEUE = 250
        private val MEASUREMENTS = setOf("normal_exits", "crash_exits", "watchdog_exits", "memory_exits", "word_count")
        private val LATENCY = setOf("under_16ms", "16_to_49ms", "50_to_149ms", "150ms_plus")

        @Volatile private var shared: Analytics? = null
        fun get(context: Context): Analytics = shared ?: synchronized(this) {
            shared ?: Analytics(context).also { shared = it }
        }

        /** The batch endpoint, or null unless the key and host look like a PostHog project. */
        fun endpoint(key: String, host: String): URL? {
            if (!key.startsWith("phc_")) return null
            val uri = runCatching { URI(host) }.getOrNull() ?: return null
            if (uri.scheme != "https" || uri.host.isNullOrEmpty() || uri.userInfo != null || uri.query != null || uri.fragment != null) return null
            return runCatching { URI("https", null, uri.host, uri.port, "/batch/", null, null).toURL() }.getOrNull()
        }
    }
}
