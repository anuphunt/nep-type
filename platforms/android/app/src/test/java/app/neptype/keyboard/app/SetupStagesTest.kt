package app.neptype.keyboard.app

import app.neptype.keyboard.app.SetupActivity.Stage
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class SetupStagesTest {
    private fun walk(pages: SetupActivity.Pages) = generateSequence(Stage.INVITE, pages::after).toList()

    @Test fun theVoicePageIsTheSixthOfSeven() {
        val pages = SetupActivity.Pages(voice = true)
        assertEquals(7, pages.count)
        assertEquals(listOf(Stage.INVITE, Stage.PRACTICE, Stage.MODES, Stage.CHOICES, Stage.REPORT, Stage.VOICE, Stage.PRIVACY), walk(pages))
        assertEquals((1..7).toList(), walk(pages).map(pages::number))
        assertEquals(Stage.REPORT, pages.before(Stage.VOICE))
        assertEquals(Stage.VOICE, pages.before(Stage.PRIVACY))
    }

    @Test fun withoutVoiceTypingTheGuideIsAsBefore() {
        val pages = SetupActivity.Pages(voice = false)
        assertEquals(6, pages.count)
        assertEquals(listOf(Stage.INVITE, Stage.PRACTICE, Stage.MODES, Stage.CHOICES, Stage.REPORT, Stage.PRIVACY), walk(pages))
        assertEquals(Stage.REPORT, pages.before(Stage.PRIVACY))
    }

    @Test fun pageOneHasTwoLooks() {
        val pages = SetupActivity.Pages(voice = true)
        assertEquals(1, pages.number(Stage.NOT_SEEN))
        assertEquals(Stage.PRACTICE, pages.after(Stage.NOT_SEEN))
        assertNull(pages.before(Stage.NOT_SEEN))
        assertNull(pages.before(Stage.INVITE))
        assertNull(pages.after(Stage.PRIVACY))
    }

    /** What only the running activity could show, read in its source. */
    @Test fun theGuideKeepsVoiceTypingToItsOwnPage() {
        val source = File("src/main/java/app/neptype/keyboard/app/SetupActivity.kt").readText()
        assertTrue("the typing field asks for no microphone key", source.contains("privateImeOptions = VoiceAvailability.NO_MIC"))
        assertTrue("practice from Help leaves setup as it was", source.contains("if (!voiceAlone) setup.refresh()"))
        assertTrue(source.contains("voicePage?.interrupted()\n        super.onPause()"))
    }
}
