package app.neptype.keyboard.app

import java.util.concurrent.Executor
import java.util.concurrent.RejectedExecutionException
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

class WordRestartTest {
    private val idle = RestartGate(phoneIsOn = false, keyboardShowing = false, screenInFront = false, draftUnsaved = false, working = false)

    @Test fun everyConditionHoldsARestartBack() {
        assertTrue(idle.allows)
        for (gate in listOf(idle.copy(phoneIsOn = true), idle.copy(keyboardShowing = true), idle.copy(screenInFront = true),
            idle.copy(draftUnsaved = true), idle.copy(working = true))) assertFalse("$gate", gate.allows)
    }

    private var gate = idle
    private val calls = mutableListOf<String>()
    private fun run() = WordRestartRun({ gate }, { calls += "schedule" }, { calls += "kill" })
    private fun WordRestartRun.start() = start { again -> calls += "finish, again: $again" }
    @After fun nothingWaits() { WordRestart.waiting = false }

    @Test fun nothingWaitingEndsTheJob() {
        val run = run()
        assertFalse(run.start())
        assertFalse(run.stop())
        run.destroy()
        assertEquals(emptyList<String>(), calls)
    }

    @Test fun aBlockedJobRunsAgainAndThenRestarts() {
        WordRestart.waiting = true
        gate = idle.copy(keyboardShowing = true)
        val blocked = run()
        assertTrue(blocked.start())
        assertEquals(listOf("finish, again: true"), calls)
        gate = idle
        blocked.destroy()
        assertEquals("only an allowed start ends the process", 1, calls.size)
        // Android's next run is a new job. No word check came in between.
        val allowed = run()
        assertFalse(allowed.start())
        assertEquals("not before the job is gone", 1, calls.size)
        allowed.destroy()
        assertEquals(listOf("finish, again: true", "kill"), calls)
    }

    @Test fun aJobStoppedEarlyRunsAgain() {
        WordRestart.waiting = true
        gate = idle.copy(working = true)
        val run = run()
        run.start()
        assertTrue(run.stop())
    }

    @Test fun aRestartBlockedAtTheLastLookIsScheduledAgain() {
        WordRestart.waiting = true
        val run = run()
        assertFalse(run.start())
        gate = idle.copy(phoneIsOn = true)
        run.destroy()
        assertEquals(listOf("schedule"), calls)
    }

    @Test fun aScreenStaysInFrontWhenThePhoneIsLocked() {
        var on = true
        val screens = OpenScreens { on }
        assertFalse(screens.any)
        screens.resumed("pad")
        assertTrue(screens.any)
        // Home, then the phone's screen off.
        screens.paused("pad"); on = false
        assertFalse(screens.any)
        // The phone's screen off with the pad open, then on again.
        on = true; screens.resumed("pad"); on = false; screens.paused("pad")
        assertTrue(screens.any)
        on = true; screens.resumed("pad")
        // Help opens over the pad.
        screens.paused("pad"); screens.resumed("help")
        assertTrue(screens.any)
        screens.paused("help"); screens.closed("help")
        assertFalse(screens.any)
        // Closed while the phone's screen is off.
        screens.resumed("help"); on = false; screens.paused("help")
        assertTrue(screens.any)
        screens.closed("help")
        assertFalse(screens.any)
    }

    @Test fun workCountsUntilItsWorkerEnds() {
        val waiting = ArrayDeque<Runnable>()
        val later = Executor { waiting += it }
        val work = RunningWork()
        val after = mutableListOf<Boolean>()
        work.on(later, { after += work.any }) {}
        work.on(later) { error("broken") }
        assertTrue(work.any)
        waiting.removeFirst().run()
        assertTrue("the second still runs", work.any)
        assertEquals(listOf(true), after)
        assertThrows(IllegalStateException::class.java) { waiting.removeFirst().run() }
        assertFalse(work.any)
        assertThrows(RejectedExecutionException::class.java) { work.on({ throw RejectedExecutionException() }) {} }
        assertFalse(work.any)
    }

    /** The pad's own code is not run here, so its calls are read. */
    @Test fun thePadSaysWhetherItsTextIsSaved() {
        val pad = java.io.File("src/main/java/app/neptype/keyboard/app/MainActivity.kt").readText()
        assertEquals("every save goes through one place", 1, Regex("experience\\.saveDraft\\(").findAll(pad).count())
        assertTrue(pad.contains("experience.saveDraft(state).also { WordRestart.draftUnsaved = !it }"))
        assertTrue(pad.substringAfter("override fun onDestroy()").substringBefore("\n    }").contains("WordRestart.draftUnsaved = false"))
        val notes = listOf("KeyboardDays", "VoiceDictationNotes").map { java.io.File("src/main/java/app/neptype/keyboard/core/$it.kt").readText() }
        for (note in notes) assertTrue("sent notes must be gone from disk", note.substringAfter("fun remove(").substringBefore("\n    }").contains(".commit()"))
    }
}
