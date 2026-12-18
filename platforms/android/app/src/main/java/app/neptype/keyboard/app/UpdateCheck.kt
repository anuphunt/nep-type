package app.neptype.keyboard.app

import android.content.SharedPreferences
import app.neptype.keyboard.BuildConfig
import app.neptype.keyboard.core.UpdateNotice

/**
 * Decides what the home screen says about a newer NepType in Google Play. It sees Play's answers
 * as plain numbers, so tests drive it without Play; [PlayUpdates] is the real store.
 */
class UpdateCheck(
    private val prefs: SharedPreferences,
    private val notice: UpdateNotice,
    private val store: Store,
    private val installed: Int = BuildConfig.VERSION_CODE,
    private val visit: Visit = Visit(),
    private val now: () -> Long = System::currentTimeMillis,
    private val onChange: () -> Unit,
) {
    enum class Phase { AVAILABLE, DOWNLOADING, READY }

    /** [availability] and [installStatus] are Play's UpdateAvailability and InstallStatus numbers. */
    class Answer(val availability: Int, val version: Int, val installStatus: Int, val flexibleAllowed: Boolean)

    interface Store {
        /** Null when Play could not answer. */
        fun ask(answered: (Answer?) -> Unit)
        /** Opens Play's dialog for the last answer; false when it could not. */
        fun startUpdate(): Boolean
        fun openListing()
        /** Installs the downloaded update, which restarts NepType. */
        fun install()
    }

    /** What only this visit to the home screen knows. Kept when the phone is turned. */
    class Visit {
        internal var phase = Phase.AVAILABLE
        internal var closed = false
        /** Play's dialog was accepted, and Play may not report the download yet. */
        internal var accepted = false
        internal var left = true
    }

    private var starting = false
    val phase: Phase get() = visit.phase

    init { notice.save(announced) }

    /** The version to announce, or 0: newer than this build, and not one closed in the last seven days. */
    private val announced: Int
        get() = prefs.getInt(KNOWN, 0).takeIf { it > installed && (it > prefs.getInt(DISMISSED, 0) || reminderDue) } ?: 0

    /** A date in the future means the phone's clock was moved back, and does not count. */
    private val reminderDue: Boolean get() = now() - prefs.getLong(DISMISSED_AT, 0) !in 0 until REMINDER_DELAY

    val showsBanner: Boolean get() = if (phase == Phase.AVAILABLE) announced != 0 else !visit.closed

    /** The person left the home screen. Turning the phone while it is in front is not leaving. */
    fun left() { visit.left = true }

    /** The home screen started. A new visit begins only if the person had left. */
    fun opened() {
        if (!visit.left) return
        visit.left = false
        visit.closed = false
        visit.accepted = false
        starting = false
    }

    /** Called each time the home screen comes to the front. */
    fun check() {
        // A reminder can have come due since the last visit, even if Play cannot answer now.
        changed()
        store.ask { receive(it) }
    }

    private fun receive(answer: Answer?) {
        if (answer == null) return
        val phase = phaseOf(answer.installStatus)
        when {
            phase != null -> { know(answer.version); visit.phase = phase }
            answer.availability == UPDATE_AVAILABLE || answer.availability == UPDATE_IN_PROGRESS -> {
                know(answer.version)
                if (answer.installStatus in ENDED) visit.accepted = false
                if (!visit.accepted) visit.phase = Phase.AVAILABLE
            }
            answer.availability == UPDATE_NOT_AVAILABLE -> {
                prefs.edit().putInt(KNOWN, 0).apply()
                visit.accepted = false
                visit.phase = Phase.AVAILABLE
            }
            // Anything else is a failed check, which changes nothing.
            else -> return
        }
        changed()
    }

    private fun know(version: Int) { if (version > 0) prefs.edit().putInt(KNOWN, version).apply() }

    /** Play reported how the download or installation is going. */
    fun installStatus(status: Int) {
        val phase = phaseOf(status) ?: if (status in ENDED) Phase.AVAILABLE else return
        if (status in ENDED) visit.accepted = false
        visit.phase = phase
        changed()
    }

    /** Each answer from Play can start one update, so a tap asks for a fresh one. */
    fun update() {
        if (starting) return
        starting = true
        store.ask { answer ->
            starting = false
            receive(answer)
            if (phase != Phase.AVAILABLE) return@ask
            val offered = answer != null && answer.flexibleAllowed &&
                (answer.availability == UPDATE_AVAILABLE || answer.availability == UPDATE_IN_PROGRESS)
            if (!offered || !store.startUpdate()) store.openListing()
        }
    }

    /** Play's dialog closed. */
    fun dialogClosed(result: Int) {
        when (result) {
            DIALOG_ACCEPTED -> { visit.accepted = true; visit.closed = false; visit.phase = Phase.DOWNLOADING; changed() }
            DIALOG_FAILED -> store.openListing()
        }
    }

    /** Restarting would lose text that could not be saved, so then nothing happens and this is false. */
    fun restart(saveDraft: () -> Boolean): Boolean {
        if (!saveDraft()) return false
        store.install()
        return true
    }

    /** A version waits seven days or for the next one. A download under way only leaves the screen for this visit. */
    fun dismiss() {
        if (phase == Phase.AVAILABLE) prefs.edit().putInt(DISMISSED, announced).putLong(DISMISSED_AT, now()).apply() else visit.closed = true
        changed()
    }

    /** True the first time the banner is seen for a version. */
    fun claimShown(): Boolean {
        val version = announced
        if (version == 0 || prefs.getInt(SHOWN, 0) == version) return false
        prefs.edit().putInt(SHOWN, version).apply()
        return true
    }

    private fun changed() {
        notice.save(announced)
        onChange()
    }

    companion object {
        private const val KNOWN = "neptype.update.known"
        private const val DISMISSED = "neptype.update.dismissed"
        private const val DISMISSED_AT = "neptype.update.dismissedAt"
        private const val SHOWN = "neptype.update.shown"
        private const val REMINDER_DELAY = 7 * 24 * 60 * 60 * 1000L

        // com.google.android.play.core.install.model.UpdateAvailability
        const val UPDATE_NOT_AVAILABLE = 1
        const val UPDATE_AVAILABLE = 2
        const val UPDATE_IN_PROGRESS = 3

        // com.google.android.play.core.install.model.InstallStatus
        const val PENDING = 1
        const val DOWNLOADING = 2
        const val INSTALLING = 3
        const val FAILED = 5
        const val CANCELED = 6
        const val DOWNLOADED = 11
        private val ENDED = setOf(FAILED, CANCELED)

        // Activity.RESULT_OK and ActivityResult.RESULT_IN_APP_UPDATE_FAILED
        const val DIALOG_ACCEPTED = -1
        const val DIALOG_FAILED = 1

        private fun phaseOf(status: Int): Phase? = when (status) {
            DOWNLOADED -> Phase.READY
            PENDING, DOWNLOADING, INSTALLING -> Phase.DOWNLOADING
            else -> null
        }
    }
}
