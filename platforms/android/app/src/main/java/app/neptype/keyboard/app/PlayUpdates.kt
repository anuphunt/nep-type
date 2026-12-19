package app.neptype.keyboard.app

import android.app.Activity
import com.google.android.play.core.appupdate.AppUpdateInfo
import com.google.android.play.core.appupdate.AppUpdateManagerFactory
import com.google.android.play.core.appupdate.AppUpdateOptions
import com.google.android.play.core.install.InstallStateUpdatedListener
import com.google.android.play.core.install.model.AppUpdateType

/**
 * Google Play's in-app updates. Play looks for the update, downloads it in the background and
 * installs it; NepType makes no request of its own.
 */
class PlayUpdates(private val activity: Activity, private val requestCode: Int) : UpdateCheck.Store {
    private val manager = AppUpdateManagerFactory.create(activity)
    private val listener = InstallStateUpdatedListener { onInstallStatus(it.installStatus()) }
    private var info: AppUpdateInfo? = null
    var onInstallStatus: (Int) -> Unit = {}

    /** Between the activity's start and stop. */
    fun listen(on: Boolean) = if (on) manager.registerListener(listener) else manager.unregisterListener(listener)

    /** An answer that comes after the activity stopped is dropped; the next visit asks again. */
    override fun ask(answered: (UpdateCheck.Answer?) -> Unit) {
        manager.appUpdateInfo.addOnCompleteListener(activity) { task ->
            info = if (task.isSuccessful) task.result else null
            answered(info?.let {
                UpdateCheck.Answer(it.updateAvailability(), it.availableVersionCode(), it.installStatus(), it.isUpdateTypeAllowed(AppUpdateType.FLEXIBLE))
            })
        }
    }

    override fun startUpdate(): Boolean {
        val info = info ?: return false
        this.info = null
        return runCatching {
            manager.startUpdateFlowForResult(info, activity, AppUpdateOptions.defaultOptions(AppUpdateType.FLEXIBLE), requestCode)
        }.getOrDefault(false)
    }

    override fun openListing() { ReviewRequest.openStore(activity) }

    /** If this fails the update stays downloaded, and Restart can be tapped again. */
    override fun install() { manager.completeUpdate() }
}
