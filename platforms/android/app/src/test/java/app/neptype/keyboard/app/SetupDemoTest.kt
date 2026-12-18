package app.neptype.keyboard.app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class SetupDemoTest {
    private val scripts = listOf(DemoScript.switch, DemoScript.modes, DemoScript.choices, DemoScript.report)

    @Test
    fun theGuideHasSixPagesInOrder() {
        assertEquals(6, SetupActivity.PAGES)
        assertEquals(listOf(1, 1, 2, 3, 4, 5, 6), SetupActivity.Stage.values().map { it.page })
    }

    @Test
    fun everyDemoHasFramesAStillAndWordsForTalkBack() {
        for (script in scripts) {
            assertTrue(script.frames.isNotEmpty())
            assertTrue(script.still in script.frames.indices)
            assertTrue(script.summary.isNotBlank())
            assertTrue(script.frames.all { it.millis in 200..3000 })
        }
    }

    @Test
    fun switchingEndsOnTheNepTypeKeyboard() {
        val frames = DemoScript.switch.frames
        assertTrue(frames.first().otherKeyboard)
        assertTrue(frames.any { it.picker && !it.pickerChosen })
        assertTrue(DemoScript.switch.frames[DemoScript.switch.still].pickerChosen)
        assertFalse(frames.last().otherKeyboard)
        assertFalse(frames.last().picker)
    }

    @Test
    fun modesShowTheSameSentenceThreeWays() {
        val shown = DemoScript.modes.frames.filter { !it.modePressed }.map { it.mode to it.field }
        assertEquals(listOf(0 to "आज meeting छ", 1 to "आज मिटिङ छ", 2 to "aaja meeting chha"), shown)
        assertEquals(3, DemoScript.modes.frames.count { it.modePressed && it.finger == "mode" })
    }

    @Test
    fun choicesOpenTheListAndKeepThePickedWord() {
        val frames = DemoScript.choices.frames
        val still = frames[DemoScript.choices.still]
        assertEquals(listOf("“bhetau”", "भेटौँ", "भेटौ", "भेटाऊ", "भिटो", "भेतौ", "भेटौँला"), still.list)
        assertNull(still.finger)
        assertTrue(frames.any { it.listPicked == "भेटाऊ" && it.finger == "word:भेटाऊ" })
        assertEquals("भोलि भेटाऊ ", frames.last().field)
        // The Roman word stays first in the list, so what was typed is never lost.
        assertTrue(frames.filter { it.list != null }.all { it.list!!.first() == "“bhetau”" })
    }

    @Test
    fun reportGoesFromTheBoxedRowToTheFormAndThanks() {
        val frames = DemoScript.report.frames
        val still = frames[DemoScript.report.still]
        assertTrue(still.reportRowBoxed)
        assertNotNull(still.list)
        assertNull(still.form)
        val form = frames.first { it.form != null }
        assertEquals(listOf("साठी", "सतही", "सथि", "None of these"), form.form)
        assertEquals("sathi", form.typing)
        assertTrue(frames.indexOfFirst { it.finger == "reportRow" } < frames.indexOf(form))
        assertTrue(frames.any { it.formPicked == "None of these" && it.finger == "send" })
        assertTrue(frames.last().thanks)
    }

    @Test
    fun typingFramesUnderlineTheWordBeingTyped() {
        for (frame in DemoScript.choices.frames + DemoScript.report.frames) {
            val typing = frame.typing ?: continue
            assertTrue(frame.field.endsWith(typing))
            // The web form covers the keyboard, so it has no suggestions.
            if (frame.form == null) assertTrue(frame.suggestions!!.any { it == "“$typing”" })
        }
    }
}
