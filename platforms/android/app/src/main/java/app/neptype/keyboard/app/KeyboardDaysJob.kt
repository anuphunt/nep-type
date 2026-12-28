package app.neptype.keyboard.app

import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import java.util.concurrent.TimeUnit

/**
 * Sends the days the keyboard was used and the ranges about dictations, about twice a day
 * while there is a connection.
 * It counts people who type in other apps and never open NepType. See [app.neptype.keyboard.core.KeyboardDays].
 */
class KeyboardDaysJob : JobService() {
    override fun onStartJob(params: JobParameters): Boolean {
        Analytics.get(this).sendKeyboardNotes { jobFinished(params, false) }
        return true
    }

    /** Anything unsent stays in the queue for the next run. */
    override fun onStopJob(params: JobParameters) = false

    companion object {
        private const val ID = 1

        /** Safe to call at every process start: a job already waiting is kept. */
        fun schedule(context: Context) {
            val jobs = context.getSystemService(JobScheduler::class.java) ?: return
            if (jobs.getPendingJob(ID) != null) return
            jobs.schedule(JobInfo.Builder(ID, ComponentName(context, KeyboardDaysJob::class.java))
                .setPeriodic(TimeUnit.HOURS.toMillis(12))
                .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                .build())
        }
    }
}
