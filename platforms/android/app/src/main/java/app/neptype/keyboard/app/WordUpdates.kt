package app.neptype.keyboard.app

import android.annotation.SuppressLint
import android.content.Context
import android.content.SharedPreferences
import app.neptype.keyboard.BuildConfig
import app.neptype.keyboard.core.SharedEngine
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.Executor
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

/**
 * Fetches reviewed word fixes from neptype.com, about once a day. The engine checks each file's
 * signature and keeps it for the next process. Only the app does this. The keyboard reads what was
 * saved, and the request says nothing about the person, the phone or the app's version.
 */
class WordUpdates internal constructor(
    private val times: Times,
    private val engine: Engine,
    private val fetch: (address: String, limit: Int) -> ByteArray?,
    private val now: () -> Long,
) {
    /** When the last check succeeded and failed, in milliseconds. */
    interface Times { var succeeded: Long?; var failed: Long? }
    interface Engine {
        val compatibility: Int
        fun wanted(latest: ByteArray): Long
        fun save(file: ByteArray): Int
    }
    enum class Result { NOT_DUE, NOTHING_NEW, SAVED, FAILED }

    /** A time later than now comes from a clock that was wrong, and is not counted. */
    private fun within(time: Long?, span: Long): Boolean = time != null && now() - time in 0 until span

    @Synchronized fun check(): Result {
        if (within(times.succeeded, DAY) || within(times.failed, HOUR)) return Result.NOT_DUE
        val result = runCatching(::look).getOrDefault(Result.FAILED)
        if (result == Result.FAILED) times.failed = now() else times.succeeded = now()
        return result
    }

    private fun look(): Result {
        val folder = "${BuildConfig.WORDS_SERVER}/updates/words/v${engine.compatibility}"
        val latest = fetch("$folder/latest.json", MOST_LATEST_BYTES) ?: return Result.FAILED
        val revision = engine.wanted(latest)
        if (revision == 0L) return Result.NOTHING_NEW
        if (revision < 0) return Result.FAILED
        val file = fetch("$folder/words-$revision.txt", MOST_BYTES) ?: return Result.FAILED
        return if (engine.save(file) == SharedEngine.WORDS_SAVED) Result.SAVED else Result.FAILED
    }

    private class SavedTimes(private val prefs: SharedPreferences) : Times {
        override var succeeded by Time("succeeded")
        override var failed by Time("failed")
        private inner class Time(private val key: String) {
            operator fun getValue(times: SavedTimes, property: Any?): Long? = if (prefs.contains(key)) prefs.getLong(key, 0) else null
            // On disk before the process may end.
            @SuppressLint("ApplySharedPref")
            operator fun setValue(times: SavedTimes, property: Any?, value: Long?) {
                prefs.edit().apply { if (value == null) remove(key) else putLong(key, value) }.commit()
            }
        }
    }

    companion object {
        private val HOUR = TimeUnit.HOURS.toMillis(1)
        private val DAY = TimeUnit.HOURS.toMillis(24)
        /** The largest answers the engine reads. */
        const val MOST_LATEST_BYTES = 1024
        const val MOST_BYTES = 2 * 1024 * 1024
        private val worker = Executors.newSingleThreadExecutor()

        /** Device storage: the keyboard can start before the first unlock and must find the words then. */
        fun folder(context: Context): String = File(context.createDeviceProtectedStorageContext().noBackupFilesDir, "words").path

        /** Checks if a check is due, away from the main thread. [done] hears whether to try again. */
        fun check(context: Context, done: (failed: Boolean) -> Unit = {}) {
            val app = context.applicationContext
            run(worker, RunningWork.shared, { of(app).check() }, done) { WordRestartJob.schedule(app) }
        }

        internal fun run(worker: Executor, work: RunningWork, check: () -> Result, done: (failed: Boolean) -> Unit, planRestart: () -> Unit) {
            var result = Result.FAILED
            // Planned only when the check no longer counts as work: on an idle phone the job starts at once.
            work.on(worker, after = { done(result == Result.FAILED); if (result == Result.SAVED) planRestart() }) {
                result = check()
                if (result == Result.SAVED) WordRestart.waiting = true
            }
        }

        private fun of(app: Context): WordUpdates {
            val prefs = app.createDeviceProtectedStorageContext().getSharedPreferences("neptype.words", Context.MODE_PRIVATE)
            val folder = folder(app)
            return WordUpdates(SavedTimes(prefs), object : Engine {
                override val compatibility get() = SharedEngine.wordsCompatibility()
                override fun wanted(latest: ByteArray) = SharedEngine.wordsWanted(folder, latest)
                override fun save(file: ByteArray) = SharedEngine.wordsSave(folder, file)
            }, ::download, System::currentTimeMillis)
        }

        /** The answer, or null when it is not a plain 200 or is larger than [limit]. */
        internal fun download(address: String, limit: Int): ByteArray? = runCatching {
            val connection = URL(address).openConnection() as HttpURLConnection
            try {
                connection.connectTimeout = 10_000
                connection.readTimeout = 10_000
                connection.instanceFollowRedirects = false
                // Android's own names the phone's model.
                connection.setRequestProperty("User-Agent", "NepType")
                if (connection.responseCode != 200) return null
                // One byte more than allowed is enough to refuse it.
                val answer = ByteArray(limit + 1)
                var size = 0
                connection.inputStream.use { stream ->
                    while (size < answer.size) {
                        val read = stream.read(answer, size, answer.size - size)
                        if (read < 0) break
                        size += read
                    }
                }
                if (size > limit) null else answer.copyOf(size)
            } finally {
                connection.disconnect()
            }
        }.getOrNull()
    }
}
