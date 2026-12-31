package app.neptype.keyboard.app

import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import java.util.concurrent.TimeUnit

/**
 * Looks for word fixes for people who only use the keyboard. It runs more often than the check is
 * due, because a daily job that comes a little early would lose a day.
 */
class WordUpdateJob : JobService() {
    override fun onStartJob(params: JobParameters): Boolean {
        WordUpdates.check(this) { failed -> jobFinished(params, failed) }
        return true
    }

    override fun onStopJob(params: JobParameters) = true

    companion object {
        private const val ID = 2

        /** Safe to call at every process start: a job already waiting is kept. */
        fun schedule(context: Context) {
            val jobs = context.getSystemService(JobScheduler::class.java) ?: return
            if (jobs.getPendingJob(ID) != null) return
            jobs.schedule(JobInfo.Builder(ID, ComponentName(context, WordUpdateJob::class.java))
                .setPeriodic(TimeUnit.HOURS.toMillis(6))
                .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                .setBackoffCriteria(TimeUnit.HOURS.toMillis(1), JobInfo.BACKOFF_POLICY_EXPONENTIAL)
                .build())
        }
    }
}
