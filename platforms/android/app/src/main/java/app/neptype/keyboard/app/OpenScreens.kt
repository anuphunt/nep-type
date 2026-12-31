package app.neptype.keyboard.app

import android.app.Activity
import android.app.Application
import android.os.Bundle

/**
 * Whether one of NepType's screens is in front. Turning the phone's screen off pauses it too, but
 * the person finds it again on waking, so only leaving it while the phone is on counts as leaving.
 */
class OpenScreens(private val phoneIsOn: () -> Boolean) {
    private val front = HashSet<Any>()
    val any get() = front.isNotEmpty()

    fun resumed(screen: Any) { front += screen }
    fun paused(screen: Any) { if (phoneIsOn()) front -= screen }
    fun closed(screen: Any) { front -= screen }

    fun follow(app: Application) = app.registerActivityLifecycleCallbacks(object : Application.ActivityLifecycleCallbacks {
        override fun onActivityResumed(activity: Activity) = resumed(activity)
        override fun onActivityPaused(activity: Activity) = paused(activity)
        override fun onActivityDestroyed(activity: Activity) = closed(activity)
        override fun onActivityCreated(activity: Activity, savedInstanceState: Bundle?) {}
        override fun onActivityStarted(activity: Activity) {}
        override fun onActivityStopped(activity: Activity) {}
        override fun onActivitySaveInstanceState(activity: Activity, outState: Bundle) {}
    })
}
