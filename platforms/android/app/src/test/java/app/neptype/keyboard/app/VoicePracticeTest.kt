package app.neptype.keyboard.app

import app.neptype.keyboard.app.VoicePractice.Screen
import app.neptype.keyboard.voice.DictationLoop
import app.neptype.keyboard.voice.FakeVoice
import app.neptype.keyboard.voice.VoiceCapture
import app.neptype.keyboard.voice.VoiceController
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class VoicePracticeTest {
    private val voice = FakeVoice()
    private var allowed = true
    private var short = false
    private var failed = false
    private var asked = 0
    private var engine: (String) -> String? = { it }
    private val shown = ArrayList<Screen>()
    private fun practice() = VoicePractice(voice.clock, voice, voice, object : VoicePractice.Host {
        override val permission get() = allowed
        override val shortOfMemory get() = short
        override val loadFailed get() = failed
        override fun askPermission() { asked++ }
        override fun convert(transcript: String) = engine(transcript)
        override fun show(screen: Screen) { if (shown.lastOrNull() != screen) shown += screen }
    })
    private val practice = practice()
    private fun listen() { practice.tap(); voice.listen() }

    @Test fun lookingStartsNothing() {
        assertEquals(Screen.START, practice.screen)
        practice.close()
        assertTrue(voice.begun.isEmpty() && voice.opened == 0 && asked == 0)
    }

    @Test fun onePhraseIsShownAsTheEngineWroteIt() {
        engine = { "म आज अफिस जान्छु" }
        listen()
        assertTrue(voice.onePhrase)
        voice.link.finishing()
        voice.link.result(DictationLoop.OK, 0, "म आज अफिस जान्छु।", 900, true)
        assertEquals(Screen.SUCCESS, practice.screen)
        assertEquals("म आज अफिस जान्छु", practice.text)
        assertFalse(voice.on)
        assertEquals(listOf(Screen.GETTING_READY, Screen.LISTENING, Screen.SUCCESS), shown)
        practice.tryAgain()
        assertEquals(Screen.START to "", practice.screen to practice.text)
        assertFalse(voice.on)
    }

    @Test fun stopWritesAndASecondTapDoesNothing() {
        listen()
        practice.tap()
        assertEquals(Screen.WRITING, practice.screen)
        assertFalse(voice.on)
        practice.tap()
        assertEquals(1, voice.begun.size)
        voice.result("घर", last = true)
        assertEquals("घर", practice.text)
    }

    @Test fun listeningIsPromisedOnlyOnceSpeechIsTakenIn() {
        voice.cold = true
        practice.tap()
        voice.mic.recording()
        assertEquals(Screen.GETTING_READY, practice.screen)
        assertTrue("early speech is captured", voice.on)
        voice.link.loaded()
        voice.link.started()
        assertEquals(Screen.LISTENING, practice.screen)
    }

    @Test fun permissionAnswers() {
        allowed = false
        practice.tap()
        assertEquals(1, asked)
        assertEquals(0, voice.opened)
        practice.answered(null)
        assertEquals(Screen.START, practice.screen)
        practice.answered(false)
        assertEquals(Screen.MIC_OFF, practice.screen)
        practice.tap()
        assertEquals("there is no microphone to tap", 1, asked)
        practice.returned()
        assertEquals("still off", Screen.MIC_OFF, practice.screen)
        allowed = true
        practice.returned()
        assertEquals(Screen.START, practice.screen)
        assertEquals("coming back does not listen", 0, voice.opened)
        practice.answered(true)
        assertEquals(Screen.GETTING_READY, practice.screen)
    }

    @Test fun nothingHeard() {
        listen()
        voice.link.progress(DictationLoop.WAITING, 8_000, "")
        assertEquals(Screen.QUIET, practice.screen)
        listen()
        voice.result("", last = true, status = DictationLoop.NO_SPEECH)
        assertEquals(Screen.QUIET, practice.screen)
        engine = { "" }
        listen()
        voice.result("अँ", last = true)
        assertEquals(Screen.QUIET, practice.screen)
        engine = { null }
        listen()
        voice.result("घर", last = true)
        assertEquals(Screen.SUCCESS, practice.screen)
    }

    @Test fun anotherAppHasTheMicrophone() {
        voice.focus = false
        practice.tap()
        assertEquals(Screen.BUSY, practice.screen)
        voice.focus = true
        practice.tap()
        voice.mic.ended(VoiceCapture.End.BUSY)
        assertEquals(Screen.BUSY, practice.screen)
        listen()
        voice.mic.ended(VoiceCapture.End.SILENCED)
        voice.result("", last = true, status = DictationLoop.NO_SPEECH)
        assertEquals(Screen.BUSY, practice.screen)
        listen()
        voice.mic.ended(VoiceCapture.End.SILENCED)
        voice.result("घर", last = true)
        assertEquals("what was said before counts", Screen.SUCCESS, practice.screen)
    }

    @Test fun failures() {
        practice.tap()
        voice.mic.ended(VoiceCapture.End.FAILED)
        assertEquals(Screen.FAILED, practice.screen)
        listen()
        voice.link.died()
        assertEquals(Screen.FAILED, practice.screen)
        listen()
        voice.result("", last = true, status = DictationLoop.ERROR, code = -5)
        assertEquals(Screen.FAILED, practice.screen)
        listen()
        practice.tap()
        voice.now += VoiceController.RESULT_WAIT
        practice.tick()
        assertEquals(Screen.FAILED, practice.screen)
        voice.now += 60_000
        practice.tick()
        assertEquals("a message stays", Screen.FAILED, practice.screen)
        short = true
        val before = voice.begun.size
        practice.tap()
        assertEquals(Screen.LOW_MEMORY, practice.screen)
        assertEquals(before, voice.begun.size)
        short = false
        listen()
        assertEquals(Screen.LISTENING, practice.screen)
    }

    @Test fun aModelThatCannotLoad() {
        listen()
        failed = true
        voice.link.unavailable(-2)
        assertEquals(Screen.UNAVAILABLE, practice.screen)
        practice.tap()
        assertEquals(1, voice.begun.size)
        assertEquals("also when opened later", Screen.UNAVAILABLE, practice().screen)
    }

    @Test fun leavingAtAnyMomentTurnsTheMicrophoneOff() {
        val moments = listOf({ practice.tap() }, { listen() }, { listen(); practice.tap() })
        for (moment in moments) for (leave in listOf(practice::close, practice::interrupted)) {
            moment()
            leave()
            assertFalse(voice.on)
            voice.link.result(DictationLoop.OK, 0, "ढिलो", 500, true)
            assertEquals("", practice.text)
            assertEquals(Screen.START, practice.screen)
        }
    }

    @Test fun leavingForgetsTheText() {
        listen()
        voice.result("घर", last = true)
        practice.close()
        assertEquals("", practice.text)
    }
}
