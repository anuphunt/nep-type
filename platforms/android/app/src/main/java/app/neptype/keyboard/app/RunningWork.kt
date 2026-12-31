package app.neptype.keyboard.app

import java.util.concurrent.Executor

/**
 * Background work that must not be cut off by a restart. It counts the work itself and not its
 * job: Android can stop a job early while its worker thread goes on.
 */
class RunningWork {
    private var count = 0
    val any: Boolean @Synchronized get() = count > 0

    @Synchronized private fun add(change: Int) { count += change }

    /** Runs [work] on [worker]. [after] follows when the work no longer counts, however it ended. */
    fun on(worker: Executor, after: () -> Unit = {}, work: () -> Unit) {
        add(1)
        try {
            worker.execute { try { try { work() } finally { add(-1) } } finally { after() } }
        } catch (refused: java.util.concurrent.RejectedExecutionException) {
            add(-1)
            throw refused
        }
    }

    companion object { val shared = RunningWork() }
}
