package app.neptype.keyboard.voice

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class VoiceControllerTest {
    private val voice = FakeVoice()
    private val written = ArrayList<String>()
    private var connected = true
    private var reader = false
    private val summaries = ArrayList<VoiceSummary>()
    private val states = ArrayList<VoiceState>()
    private val controller = controller()

    private fun controller(onePhrase: Boolean = false) = VoiceController(voice.clock, voice, voice, object : VoiceEditor {
        override fun begin() = Unit
        override fun insert(transcript: String): VoiceEditor.Result = when {
            !connected -> VoiceEditor.Result.NoField
            transcript.isEmpty() -> VoiceEditor.Result.Nothing
            else -> { written += transcript; VoiceEditor.Result.Inserted(transcript) }
        }
    }, object : VoiceController.Host {
        override fun changed(state: VoiceState) { if (states.lastOrNull() != state) states += state }
        override fun finished(summary: VoiceSummary) { summaries += summary }
        override val screenReader get() = reader
    }, onePhrase)

    private fun tap() = controller.tap(permission = true, lowMemory = false)
    private fun listening() { tap(); voice.listen() }
    private fun problem(what: VoiceProblem) = assertEquals(VoiceState.Problem(what), controller.state)
    private fun ended(why: VoiceEnd, phrases: Int = 0) {
        assertFalse("the microphone is still on", voice.on)
        assertEquals(1, summaries.size)
        assertEquals(why, summaries[0].endedBy)
        assertEquals(phrases, summaries[0].phrases)
    }

    @Test fun withoutPermissionNothingIsOpened() {
        controller.tap(permission = false, lowMemory = false)
        assertEquals(VoiceState.Permission, controller.state)
        controller.notNow()
        assertEquals(VoiceState.Idle, controller.state)
        assertEquals(0, voice.opened)
        assertTrue(voice.begun.isEmpty() && summaries.isEmpty())
    }

    @Test fun lowMemoryStartsNothing() {
        controller.tap(permission = true, lowMemory = true)
        problem(VoiceProblem.LOW_MEMORY)
        assertTrue(voice.begun.isEmpty() && voice.opened == 0 && summaries.isEmpty())
    }

    @Test fun refusedFocusOpensNoMicrophone() {
        voice.focus = false
        tap()
        problem(VoiceProblem.MIC_BUSY)
        assertTrue(controller.micTaken && voice.opened == 0 && summaries.isEmpty())
    }

    @Test fun aRecorderThatFailsIsAProblemAndNotCounted() {
        for ((why, what) in listOf(VoiceCapture.End.FAILED to VoiceProblem.MIC_FAILED, VoiceCapture.End.BUSY to VoiceProblem.MIC_FAILED,
            VoiceCapture.End.LOST to VoiceProblem.MIC_BUSY)) {
            tap()
            voice.mic.ended(why)
            problem(what)
            assertFalse(voice.on)
            controller.closeProblem()
        }
        assertTrue(summaries.isEmpty())
    }

    @Test fun severalPhrasesUntilDone() {
        listening()
        assertEquals(VoiceState.Listening, controller.state)
        voice.result("एक दुई")
        assertEquals(VoiceState.Listening, controller.state)
        assertTrue(voice.on)
        voice.result("तीन")
        controller.done()
        assertEquals(VoiceState.Writing, controller.state)
        assertFalse(voice.on)
        voice.result("चार", last = true)
        assertEquals(VoiceState.Idle, controller.state)
        assertEquals(listOf("एक दुई", "तीन", "चार"), written)
        ended(VoiceEnd.PERSON, phrases = 3)
        assertEquals(4, summaries[0].words)
        assertEquals(3_000, summaries[0].speechMs)
    }

    @Test fun doneWhileAPausedPhraseIsStillBeingWritten() {
        listening()
        voice.link.finishing()
        controller.done()
        voice.link.result(DictationLoop.OK, 0, "पहिलो", 900, false)
        assertEquals(VoiceState.Writing, controller.state)
        voice.result("", status = DictationLoop.NO_SPEECH, last = true)
        assertEquals(VoiceState.Idle, controller.state)
        ended(VoiceEnd.PERSON, phrases = 1)
    }

    @Test fun eightSecondsWithoutSpeech() {
        listening()
        voice.link.progress(DictationLoop.WAITING, 7_900, "")
        assertEquals(VoiceState.Listening, controller.state)
        voice.link.progress(DictationLoop.WAITING, 8_000, "")
        problem(VoiceProblem.NOT_HEARD)
        ended(VoiceEnd.SILENCE)
        assertEquals(listOf(false), voice.cancelled)
    }

    @Test fun silenceAfterAPhraseJustEnds() {
        listening()
        voice.link.progress(1, 500, "")
        voice.result("पहिलो")
        voice.link.progress(DictationLoop.WAITING, 8_000, "")
        assertEquals(VoiceState.Idle, controller.state)
        ended(VoiceEnd.SILENCE, phrases = 1)
    }

    @Test fun speechThatPausedIsNotSilence() {
        listening()
        voice.link.progress(1, 1_000, "अ")
        assertEquals("अ", controller.partial)
        voice.link.progress(DictationLoop.WAITING, 9_000, "अ")
        assertEquals(VoiceState.Listening, controller.state)
    }

    @Test fun theLengthLimitTurnsTheMicrophoneOff() {
        listening()
        voice.result("लामो", last = true, status = DictationLoop.LIMIT)
        assertEquals(VoiceState.Idle, controller.state)
        ended(VoiceEnd.LIMIT, phrases = 1)
    }

    @Test fun noSpeechTurnsTheMicrophoneOff() {
        listening()
        voice.result("", last = true, status = DictationLoop.NO_SPEECH)
        problem(VoiceProblem.NOT_HEARD)
        ended(VoiceEnd.NO_SPEECH)
    }

    @Test fun fiveMinutesKeepTheLastPhrase() {
        listening()
        voice.now += VoiceController.TIME_CAP
        controller.tick()
        assertEquals(VoiceState.Writing, controller.state)
        assertEquals(VoiceController.TIME_CAP, controller.elapsedMs)
        voice.result("अन्तिम", last = true)
        ended(VoiceEnd.TIME_CAP, phrases = 1)
    }

    @Test fun lostSoundIsFinishedLikeDone() {
        for (why in listOf(VoiceCapture.End.LOST, VoiceCapture.End.SILENCED)) {
            summaries.clear()
            listening()
            voice.mic.ended(why)
            assertEquals(VoiceState.Writing, controller.state)
            assertEquals(why == VoiceCapture.End.SILENCED, controller.micTaken)
            voice.result("यति", last = true)
            ended(VoiceEnd.INTERRUPTED, phrases = 1)
        }
    }

    @Test fun cancelKeepsEarlierPhrases() {
        tap()
        controller.cancel()
        assertEquals(VoiceState.Idle, controller.state)
        assertTrue("the microphone never ran", summaries.isEmpty())
        listening()
        voice.result("रहन्छ")
        controller.cancel()
        voice.link.result(DictationLoop.OK, 0, "रहँदैन", 500, true)
        assertEquals(listOf("रहन्छ"), written)
        ended(VoiceEnd.PERSON, phrases = 1)
        summaries.clear()
        listening()
        voice.link.finishing()
        controller.cancel()
        assertEquals("only ending the process stops a runtime at work", true, voice.cancelled.last())
    }

    @Test fun leavingDropsWhatIsComing() {
        listening()
        controller.leave()
        voice.link.result(DictationLoop.OK, 0, "ढिलो", 500, true)
        assertTrue(written.isEmpty())
        ended(VoiceEnd.FIELD_CHANGE)
        summaries.clear()
        listening()
        controller.leave(interrupted = true)
        ended(VoiceEnd.INTERRUPTED)
    }

    @Test fun aFieldThatIsGoneEndsIt() {
        listening()
        connected = false
        voice.result("कता")
        assertEquals(VoiceState.Idle, controller.state)
        ended(VoiceEnd.FIELD_CHANGE)
    }

    @Test fun aResultOfAnEarlierDictationIsDropped() {
        listening()
        val old = voice.link
        controller.cancel()
        listening()
        old.result(DictationLoop.OK, 0, "पुरानो", 500, true)
        old.died()
        assertEquals(VoiceState.Listening, controller.state)
        assertTrue(written.isEmpty())
    }

    @Test fun theProcessDies() {
        listening()
        voice.result("पहिलो")
        voice.link.died()
        problem(VoiceProblem.NOT_WRITTEN)
        ended(VoiceEnd.ERROR, phrases = 1)
        assertEquals(0, summaries[0].errorCode)
    }

    @Test fun anErrorResultHasItsCode() {
        listening()
        voice.result("", status = DictationLoop.ERROR, code = -5, last = true)
        problem(VoiceProblem.NOT_WRITTEN)
        assertEquals(-5, summaries.single().errorCode)
    }

    @Test fun theModelCannotBeLoaded() {
        listening()
        voice.link.unavailable(-2)
        problem(VoiceProblem.NOT_AVAILABLE)
        assertEquals(-2, summaries.single().errorCode)
    }

    @Test fun aProcessThatCannotStartTurnsNothingOn() {
        voice.available = false
        tap()
        problem(VoiceProblem.NOT_WRITTEN)
        assertEquals(0, voice.opened)
    }

    @Test fun aMinuteWithoutAResultEndsTheProcess() {
        listening()
        controller.done()
        voice.now += VoiceController.RESULT_WAIT - 1
        controller.tick()
        assertEquals(VoiceState.Writing, controller.state)
        voice.now += 1
        controller.tick()
        problem(VoiceProblem.NOT_WRITTEN)
        assertEquals(listOf(true), voice.cancelled)
        ended(VoiceEnd.ERROR)
    }

    @Test fun aProblemClosesItselfUnlessItIsBeingRead() {
        voice.focus = false
        tap()
        voice.now += VoiceController.PROBLEM_TIME
        reader = true
        controller.tick()
        problem(VoiceProblem.MIC_BUSY)
        reader = false
        controller.tick()
        assertEquals(VoiceState.Idle, controller.state)
    }

    @Test fun loadAndWaitAreMeasured() {
        voice.cold = true
        tap()
        voice.now += 1_500
        voice.link.loaded()
        voice.listen()
        voice.link.finishing()
        voice.now += 700
        voice.link.result(DictationLoop.OK, 0, "एक", 500, false)
        voice.link.finishing()
        voice.now += 200
        voice.link.result(DictationLoop.OK, 0, "दुई", 500, true)
        assertEquals(1_500L, summaries[0].loadMs)
        assertEquals("the slowest phrase", 700L, summaries[0].waitMs)
        voice.cold = false
        listening()
        controller.cancel()
        assertNull(summaries[1].loadMs)
        assertNull(summaries[1].waitMs)
    }

    @Test fun anotherDictationTakesOver() {
        listening()
        voice.link.displaced()
        assertEquals(VoiceState.Idle, controller.state)
        ended(VoiceEnd.PERSON)
    }

    @Test fun practiceAsksForOnePhrase() {
        controller(onePhrase = true).tap(permission = true, lowMemory = false)
        assertTrue(voice.onePhrase)
    }
}
