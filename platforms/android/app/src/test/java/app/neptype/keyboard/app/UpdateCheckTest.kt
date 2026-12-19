package app.neptype.keyboard.app

import app.neptype.keyboard.app.UpdateCheck.Answer
import app.neptype.keyboard.app.UpdateCheck.Phase
import app.neptype.keyboard.core.UpdateNotice
import com.google.android.play.core.install.model.ActivityResult
import com.google.android.play.core.install.model.InstallStatus
import com.google.android.play.core.install.model.UpdateAvailability
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class UpdateCheckTest {
    /** Google Play, answering at once. */
    private class FakeStore : UpdateCheck.Store {
        var answer: Answer? = null
        var starts = true
        val calls = mutableListOf<String>()
        override fun ask(answered: (Answer?) -> Unit) = answered(answer)
        override fun startUpdate(): Boolean { calls += "start"; return starts }
        override fun openListing() { calls += "listing" }
        override fun install() { calls += "install" }
    }

    private var time = 1_800_000_000_000L
    private val store = FakeStore()
    private val prefs = memoryPreferences(mutableMapOf())
    private val notice = UpdateNotice(prefs, installed = 5)
    private val updates = open()

    private fun open(installed: Int = 5, visit: UpdateCheck.Visit = UpdateCheck.Visit()) =
        UpdateCheck(prefs, UpdateNotice(prefs, installed), store, installed, visit, { time }) {}
    private fun answer(availability: Int = UpdateAvailability.UPDATE_AVAILABLE, version: Int = 6, status: Int = InstallStatus.UNKNOWN, flexible: Boolean = true) {
        store.answer = Answer(availability, version, status, flexible)
    }
    private fun check(availability: Int = UpdateAvailability.UPDATE_AVAILABLE, version: Int = 6, status: Int = InstallStatus.UNKNOWN) {
        answer(availability, version, status)
        updates.check()
    }
    private fun assertNotice(shown: Boolean) {
        assertEquals(shown, updates.showsBanner)
        assertEquals(shown, notice.isActive)
    }

    @Test
    fun onlyAHigherSavedVersionIsActive() {
        assertFalse(notice.isActive)
        for ((saved, active) in listOf(4 to false, 5 to false, 6 to true)) {
            notice.save(saved)
            assertEquals("$saved", active, notice.isActive)
        }
    }

    @Test
    fun theNumbersAreGooglePlays() {
        assertEquals(listOf(UpdateAvailability.UPDATE_NOT_AVAILABLE, UpdateAvailability.UPDATE_AVAILABLE, UpdateAvailability.DEVELOPER_TRIGGERED_UPDATE_IN_PROGRESS),
            listOf(UpdateCheck.UPDATE_NOT_AVAILABLE, UpdateCheck.UPDATE_AVAILABLE, UpdateCheck.UPDATE_IN_PROGRESS))
        assertEquals(listOf(InstallStatus.PENDING, InstallStatus.DOWNLOADING, InstallStatus.INSTALLING, InstallStatus.FAILED, InstallStatus.CANCELED, InstallStatus.DOWNLOADED),
            listOf(UpdateCheck.PENDING, UpdateCheck.DOWNLOADING, UpdateCheck.INSTALLING, UpdateCheck.FAILED, UpdateCheck.CANCELED, UpdateCheck.DOWNLOADED))
        assertEquals(ActivityResult.RESULT_IN_APP_UPDATE_FAILED, UpdateCheck.DIALOG_FAILED)
    }

    @Test
    fun anAvailableVersionIsAnnounced() {
        assertNotice(false)
        check()
        assertNotice(true)
        check(UpdateAvailability.UPDATE_NOT_AVAILABLE)
        assertNotice(false)
        check(UpdateAvailability.DEVELOPER_TRIGGERED_UPDATE_IN_PROGRESS)
        assertNotice(true)
        assertEquals(Phase.AVAILABLE, updates.phase)
    }

    @Test
    fun theInstalledVersionIsNotAnnounced() {
        check(version = 5)
        assertNotice(false)
        check(version = 6)
        assertTrue(open().showsBanner)
        assertFalse("updated since", open(installed = 6).showsBanner)
        assertFalse(UpdateNotice(prefs, 6).isActive)
    }

    @Test
    fun aFailedCheckChangesNothing() {
        store.answer = null
        updates.check()
        check(UpdateAvailability.UNKNOWN, version = 0)
        assertNotice(false)
        check()
        store.answer = null
        updates.check()
        assertNotice(true)
        check(UpdateAvailability.UNKNOWN, version = 0)
        assertNotice(true)
    }

    @Test
    fun theDownloadIsFollowed() {
        check()
        for ((status, phase) in listOf(InstallStatus.PENDING to Phase.DOWNLOADING, InstallStatus.DOWNLOADING to Phase.DOWNLOADING,
            InstallStatus.DOWNLOADED to Phase.READY, InstallStatus.INSTALLING to Phase.DOWNLOADING,
            InstallStatus.FAILED to Phase.AVAILABLE, InstallStatus.DOWNLOADED to Phase.READY, InstallStatus.CANCELED to Phase.AVAILABLE)) {
            updates.installStatus(status)
            assertEquals("told $status", phase, updates.phase)
            check(status = status)
            assertEquals("asked $status", phase, updates.phase)
            assertTrue(updates.showsBanner)
        }
    }

    @Test
    fun anUpdateAlreadyDownloadedIsReadyAfterReturning() {
        check(UpdateAvailability.DEVELOPER_TRIGGERED_UPDATE_IN_PROGRESS, status = InstallStatus.DOWNLOADED)
        assertEquals(Phase.READY, updates.phase)
        assertTrue(updates.showsBanner)
    }

    @Test
    fun decliningPlaysDialogKeepsUpdate() {
        check()
        updates.update()
        updates.dialogClosed(android.app.Activity.RESULT_CANCELED)
        assertEquals(Phase.AVAILABLE, updates.phase)
        assertTrue(updates.showsBanner)
        assertEquals(listOf("start"), store.calls)
    }

    @Test
    fun acceptingStaysDownloadingUntilTheNextVisit() {
        check()
        updates.update()
        updates.dialogClosed(android.app.Activity.RESULT_OK)
        assertEquals(Phase.DOWNLOADING, updates.phase)
        check()
        assertEquals("Play has not begun yet", Phase.DOWNLOADING, updates.phase)
        updates.left()
        updates.opened()
        check()
        assertEquals(Phase.AVAILABLE, updates.phase)
    }

    @Test
    fun aDismissedVersionWaitsForTheNextOne() {
        check()
        updates.dismiss()
        assertNotice(false)
        updates.left()
        updates.opened()
        check()
        assertNotice(false)
        assertFalse(open().showsBanner)
        check(version = 7)
        assertNotice(true)
    }

    @Test
    fun aDismissedVersionIsRemindedAfterSevenDays() {
        val day = 24 * 60 * 60 * 1000L
        check()
        updates.dismiss()
        store.answer = null
        time += 7 * day - 1
        updates.check()
        assertNotice(false)
        time += 1
        updates.check()
        assertNotice(true)
        updates.dismiss()
        time += 6 * day
        updates.check()
        assertNotice(false)
        time -= 7 * day
        updates.check()
        assertNotice(true)
    }

    @Test
    fun closingADownloadHidesOnlyTheBannerForThisVisit() {
        for (status in listOf(InstallStatus.DOWNLOADING, InstallStatus.DOWNLOADED)) {
            check(status = status)
            updates.dismiss()
            assertFalse(updates.showsBanner)
            assertTrue("the keyboard still says so", notice.isActive)
            updates.left()
            updates.opened()
            check(status = status)
            assertTrue(updates.showsBanner)
        }
    }

    @Test
    fun aRecreatedScreenIsANewVisitOnlyAfterLeaving() {
        answer(status = InstallStatus.DOWNLOADED)
        val visit = UpdateCheck.Visit()
        open(visit = visit).run { opened(); check(); dismiss() }
        val turned = open(visit = visit).apply { opened(); check() }
        assertFalse("turned while in front", turned.showsBanner)
        turned.left()
        // Recreated in the background, which can start and stop it before the person returns.
        open(visit = visit).run { opened(); left() }
        assertTrue("left, then recreated", open(visit = visit).apply { opened(); check() }.showsBanner)
    }

    @Test
    fun acceptingAgainAfterAFailedDownloadShowsTheBanner() {
        check()
        updates.dialogClosed(UpdateCheck.DIALOG_ACCEPTED)
        updates.dismiss()
        updates.installStatus(InstallStatus.FAILED)
        updates.update()
        updates.dialogClosed(UpdateCheck.DIALOG_ACCEPTED)
        for (status in listOf(InstallStatus.DOWNLOADING, InstallStatus.DOWNLOADED)) {
            updates.installStatus(status)
            assertTrue("$status", updates.showsBanner)
        }
    }

    @Test
    fun theListingOpensWhenPlayCannotStart() {
        check()
        store.answer = null
        updates.update()
        assertEquals("no information", listOf("listing"), store.calls)
        answer(flexible = false)
        updates.update()
        assertEquals("not allowed", listOf("listing", "listing"), store.calls)
        answer()
        store.starts = false
        updates.update()
        assertEquals("not started", listOf("listing", "listing", "start", "listing"), store.calls)
        updates.dialogClosed(UpdateCheck.DIALOG_FAILED)
        assertEquals("failed in the dialog", "listing", store.calls.last())
        assertEquals(5, store.calls.size)
    }

    @Test
    fun restartInstallsOnlyAfterTheTextIsSaved() {
        check(status = InstallStatus.DOWNLOADED)
        assertFalse(updates.restart { store.calls += "save failed"; false })
        assertEquals(listOf("save failed"), store.calls)
        assertEquals(Phase.READY, updates.phase)
        assertTrue(updates.restart { store.calls += "saved"; true })
        assertEquals(listOf("save failed", "saved", "install"), store.calls)
    }

    @Test
    fun restartCanBeTappedAgainWhenInstallingFails() {
        check(status = InstallStatus.DOWNLOADED)
        // Play's failed request leaves the update downloaded and tells nobody.
        repeat(2) {
            assertTrue(updates.restart { true })
            assertEquals(Phase.READY, updates.phase)
            assertTrue(updates.showsBanner)
        }
        assertEquals(listOf("install", "install"), store.calls)
    }

    @Test
    fun theBannerIsCountedOncePerVersion() {
        assertFalse(updates.claimShown())
        check()
        assertTrue(updates.claimShown())
        assertFalse(updates.claimShown())
        assertFalse("another day", open().claimShown())
        check(version = 7)
        assertTrue(updates.claimShown())
    }
}
