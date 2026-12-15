package app.neptype.keyboard.app

import android.app.Activity
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.net.Uri
import android.os.Build
import app.neptype.keyboard.BuildConfig
import com.google.android.play.core.review.ReviewManagerFactory

/**
 * Decides when to ask for a Google Play rating, with the iPhone app's limits. Keeps counts and
 * dates on this device, never any text. Google decides whether its card appears and does not
 * say, so every request counts as one that was seen.
 */
class ReviewRequest(
    private val prefs: SharedPreferences,
    private val version: String = BuildConfig.VERSION_NAME,
    private val now: () -> Long = System::currentTimeMillis,
) {
    private val requests get() = prefs.getInt(REQUESTS, 0)
    private fun daysSince(key: String): Double =
        if (prefs.contains(key)) (now() - prefs.getLong(key, 0)) / 86_400_000.0 else Double.POSITIVE_INFINITY

    /** The pad was opened, or came back after ten minutes away. */
    fun recordVisit() { prefs.edit().putInt(VISITS, prefs.getInt(VISITS, 0) + 1).apply() }
    /** The person copied or shared Nepali that they typed. */
    fun recordSuccess() { prefs.edit().putInt(SUCCESSES, prefs.getInt(SUCCESSES, 0) + 1).apply() }
    /** They went to the store themselves, so there is nothing left to ask. */
    fun recordStoreOpened() { prefs.edit().putBoolean(RATED, true).apply() }
    fun recordProblem() { prefs.edit().putLong(PROBLEM_AT, now()).apply() }

    val isDue: Boolean get() = prefs.getInt(VISITS, 0) >= 2 && !prefs.getBoolean(RATED, false) && requests < MAXIMUM_REQUESTS &&
        prefs.getInt(SUCCESSES, 0) >= (if (requests == 0) FIRST_SUCCESSES else 1) &&
        daysSince(REQUESTED_AT) >= DAYS_BETWEEN_REQUESTS && daysSince(PROBLEM_AT) >= DAYS_AFTER_PROBLEM &&
        prefs.getString(REQUESTED_VERSION, null) != version

    fun recordRequest() {
        prefs.edit().putInt(REQUESTS, requests + 1).putLong(REQUESTED_AT, now())
            .putString(REQUESTED_VERSION, version).putInt(SUCCESSES, 0).apply()
    }

    companion object {
        const val FIRST_SUCCESSES = 2
        const val MAXIMUM_REQUESTS = 3
        const val DAYS_BETWEEN_REQUESTS = 120.0
        const val DAYS_AFTER_PROBLEM = 30.0

        private const val VISITS = "neptype.review.visits"
        private const val SUCCESSES = "neptype.review.successes"
        private const val REQUESTS = "neptype.review.requests"
        private const val REQUESTED_AT = "neptype.review.requestedAt"
        private const val REQUESTED_VERSION = "neptype.review.requestedVersion"
        private const val RATED = "neptype.review.openedStore"
        private const val PROBLEM_AT = "neptype.review.problemAt"
        private const val PLAY_STORE = "com.android.vending"

        /** Google Play takes ratings only from people who installed the app there. */
        fun installedFromPlay(context: Context): Boolean = runCatching {
            val packages = context.packageManager
            val installer = if (Build.VERSION.SDK_INT >= 30) packages.getInstallSourceInfo(context.packageName).installingPackageName
                else @Suppress("DEPRECATION") packages.getInstallerPackageName(context.packageName)
            installer == PLAY_STORE
        }.getOrDefault(false)

        /** Google's card. [stillQuiet] is asked again once Play answers, which can take a moment. */
        fun showCard(activity: Activity, stillQuiet: () -> Boolean, onShow: () -> Unit) {
            val manager = ReviewManagerFactory.create(activity)
            manager.requestReviewFlow().addOnSuccessListener(activity) { info ->
                if (!stillQuiet()) return@addOnSuccessListener
                onShow()
                manager.launchReviewFlow(activity, info)
            }
        }

        /** Rating by hand, from a tap. Google's card must never be tied to a button. */
        fun openStore(activity: Activity): Boolean = runCatching {
            activity.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("https://play.google.com/store/apps/details?id=${activity.packageName}")).setPackage(PLAY_STORE))
        }.isSuccess
    }
}

/** Finds the moment to ask: the person copied or shared their text, left, and came back soon. */
class ReviewMoment(private val request: ReviewRequest, private val now: () -> Long = System::currentTimeMillis) {
    /** The text in the pad was already counted, so copying it twice is one success. */
    private var counted = false
    /** Copied or shared, with nothing done since: coming back means they used it. */
    private var finished = false
    /** Another prompt or a problem was shown on this visit, so it is not the time to ask. */
    private var blocked = false
    private var leftAt = 0L

    val isDue: Boolean get() = !blocked && request.isDue

    fun opened() { blocked = false; request.recordVisit() }
    fun edited() { counted = false; finished = false }
    fun stillWorking() { finished = false }
    fun block() { blocked = true }
    fun textUsed() {
        finished = true
        if (counted) return
        counted = true
        request.recordSuccess()
    }
    fun left() { leftAt = now() }

    /** True when the person is back from using their text. */
    fun returned(): Boolean {
        if (leftAt == 0L) return false
        val away = now() - leftAt
        val used = finished
        leftAt = 0L
        finished = false
        if (away < NEW_VISIT_AFTER) return used
        opened()
        return false
    }

    /** Android may end the app while the person pastes in another one. */
    fun save(): LongArray = longArrayOf(if (counted) 1 else 0, if (finished) 1 else 0, if (blocked) 1 else 0, leftAt)
    fun restore(saved: LongArray) {
        counted = saved[0] == 1L
        finished = saved[1] == 1L
        blocked = saved[2] == 1L
        leftAt = saved[3]
    }

    private companion object { const val NEW_VISIT_AFTER = 10 * 60 * 1000L }
}

/** Told by Android that an app was picked in the share sheet. Closing the sheet sends nothing. */
class ShareReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) { onShared?.invoke() }
    companion object { var onShared: (() -> Unit)? = null }
}
