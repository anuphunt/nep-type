package app.neptype.keyboard.app

import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.os.PowerManager
import android.os.Process
import app.neptype.keyboard.NepTypeApplication
import app.neptype.keyboard.core.KeyboardUse

/**
 * Ends the process once while the phone lies unused, so that saved words are used. Android starts
 * the chosen keyboard again by itself.
 */
class WordRestartJob : JobService() {
    // By signal: no exit handler runs, and it counts neither as a crash nor as a normal exit.
    private val run = WordRestartRun(::gate, { schedule(applicationContext) }, { Process.killProcess(Process.myPid()) })

    override fun onStartJob(params: JobParameters) = run.start { again -> jobFinished(params, again) }

    override fun onStopJob(params: JobParameters) = run.stop()

    /**
     * The process ends when Android is done with the job. While the job was still running, Android
     * took ten seconds longer to bring the keyboard back. This is on the main thread, as the
     * keyboard's own callbacks are, so no key press falls between this last look and the end.
     */
    override fun onDestroy() {
        super.onDestroy()
        run.destroy()
    }

    private fun gate() = RestartGate(
        phoneIsOn = getSystemService(PowerManager::class.java).isInteractive,
        keyboardShowing = KeyboardUse.isShowing,
        screenInFront = (application as NepTypeApplication).screens.any,
        draftUnsaved = WordRestart.draftUnsaved,
        working = RunningWork.shared.any,
    )

    companion object {
        private const val ID = 3

        /** Replaces a job that is already waiting. */
        fun schedule(context: Context) {
            context.getSystemService(JobScheduler::class.java)?.schedule(
                JobInfo.Builder(ID, ComponentName(context, WordRestartJob::class.java)).setRequiresDeviceIdle(true).build())
        }
    }
}
