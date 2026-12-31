package app.neptype.keyboard.app

/** Everything that must hold before NepType may end its own process. */
data class RestartGate(
    val phoneIsOn: Boolean,
    val keyboardShowing: Boolean,
    val screenInFront: Boolean,
    val draftUnsaved: Boolean,
    val working: Boolean,
) {
    val allows get() = !phoneIsOn && !keyboardShowing && !screenInFront && !draftUnsaved && !working
}

/**
 * The words are fixed for the life of the process, so saved ones wait for a new one. All of this
 * is only in memory: whatever ends the process, the next one has the words and nothing to wait for.
 */
object WordRestart {
    /** Set when newer words were saved. */
    @Volatile var waiting = false
    /** The pad's text could not be saved and is only in memory. */
    @Volatile var draftUnsaved = false
}

/** What one run of the job does. [kill] ends the process, so it is always the last call. */
class WordRestartRun(private val gate: () -> RestartGate, private val schedule: () -> Unit, private val kill: () -> Unit) {
    private var restarting = false

    /** Whether the job goes on after this call, as `onStartJob` answers. */
    fun start(finish: (again: Boolean) -> Unit): Boolean {
        if (!WordRestart.waiting) return false
        if (gate().allows) { restarting = true; return false }
        finish(true)
        return true
    }

    /** Whether a job that Android stopped early should run again. */
    fun stop() = WordRestart.waiting

    fun destroy() {
        if (!restarting || !WordRestart.waiting) return
        if (gate().allows) kill() else schedule()
    }
}
