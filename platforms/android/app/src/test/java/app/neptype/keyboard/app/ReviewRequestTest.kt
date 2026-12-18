package app.neptype.keyboard.app

import android.content.SharedPreferences
import java.lang.reflect.Proxy
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ReviewRequestTest {
    private val day = 86_400_000L
    private val stored = mutableMapOf<String, Any?>()
    private var clock = 1_000 * day
    private val prefs = memoryPreferences(stored)

    private fun request(version: String = "1") = ReviewRequest(prefs, version) { clock }
    private fun ready(version: String = "1") = request(version).apply { repeat(2) { recordVisit(); recordSuccess() } }

    @Test
    fun asksAfterTwoSuccessesAndOnlyFromTheSecondVisit() {
        val request = request()
        request.recordVisit()
        repeat(2) { request.recordSuccess() }
        assertFalse(request.isDue)
        request.recordVisit()
        assertTrue(request.isDue)
        stored["neptype.review.successes"] = 1
        assertFalse(request.isDue)
    }

    @Test
    fun laterRequestsNeedTimeANewVersionAndANewSuccess() {
        ready().recordRequest()
        clock += 120 * day - 1
        request("2").recordSuccess()
        assertFalse(request("2").isDue)
        clock += 1
        assertFalse(request("1").isDue)
        assertTrue(request("2").isDue)
        stored["neptype.review.successes"] = 0
        assertFalse(request("2").isDue)
    }

    @Test
    fun stopsAfterThreeRequests() {
        ready()
        for (version in listOf("1", "2", "3")) {
            assertTrue(request(version).isDue)
            request(version).recordRequest()
            request(version).recordSuccess()
            clock += 200 * day
        }
        assertFalse(request("4").isDue)
    }

    @Test
    fun waitsAfterAProblemAndStopsOnceTheStoreWasOpened() {
        val request = ready()
        request.recordProblem()
        clock += 30 * day - 1
        assertFalse(request.isDue)
        clock += 1
        assertTrue(request.isDue)
        request.recordStoreOpened()
        assertFalse(request.isDue)
    }

    @Test
    fun theMomentIsComingBackSoonAfterUsingTheText() {
        val moment = ReviewMoment(request()) { clock }
        moment.opened()
        assertFalse("nobody left", moment.returned())
        moment.left()
        assertFalse("nothing was copied", moment.returned())
        moment.textUsed(); moment.left()
        assertTrue(moment.returned())
        moment.left()
        assertFalse("asked on the first return only", moment.returned())
        moment.textUsed(); moment.edited(); moment.left()
        assertFalse("typed after copying", moment.returned())
        moment.textUsed(); moment.stillWorking(); moment.left()
        assertFalse("opened help after copying", moment.returned())
        moment.textUsed(); moment.left()
        clock += 10 * 60 * 1000
        assertFalse("too long ago", moment.returned())
        assertEquals("a long break starts a new visit", 2, stored["neptype.review.visits"])
    }

    @Test
    fun theSameTextCountsOnce() {
        val moment = ReviewMoment(request()) { clock }
        repeat(3) { moment.textUsed() }
        assertEquals(1, stored["neptype.review.successes"])
        moment.edited(); moment.textUsed()
        assertEquals(2, stored["neptype.review.successes"])
    }

    @Test
    fun anotherPromptBlocksTheVisitAndANewVisitClearsIt() {
        ready()
        val moment = ReviewMoment(request()) { clock }
        assertTrue(moment.isDue)
        moment.block()
        assertFalse(moment.isDue)
        moment.left(); clock += 10 * 60 * 1000; moment.returned()
        assertTrue(moment.isDue)
    }

    @Test
    fun theMomentSurvivesAndroidEndingTheApp() {
        val first = ReviewMoment(request()) { clock }
        first.textUsed(); first.left()
        val second = ReviewMoment(request()) { clock }
        second.restore(first.save())
        assertTrue(second.returned())
        second.textUsed()
        assertEquals("still the same text", 1, stored["neptype.review.successes"])
    }
}

/** Preferences kept in [values]. */
internal fun memoryPreferences(values: MutableMap<String, Any?>): SharedPreferences {
    val loader = SharedPreferences::class.java.classLoader
    lateinit var editor: SharedPreferences.Editor
    editor = Proxy.newProxyInstance(loader, arrayOf(SharedPreferences.Editor::class.java)) { _, method, args ->
        if (method.name.startsWith("put")) { values[args[0] as String] = args[1]; editor } else null
    } as SharedPreferences.Editor
    return Proxy.newProxyInstance(loader, arrayOf(SharedPreferences::class.java)) { _, method, args ->
        when {
            method.name == "edit" -> editor
            method.name == "contains" -> values.containsKey(args[0])
            else -> values[args[0] as String] ?: args[1]
        }
    } as SharedPreferences
}
