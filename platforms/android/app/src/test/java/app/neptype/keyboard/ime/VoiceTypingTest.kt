package app.neptype.keyboard.ime

import app.neptype.keyboard.SharedCheck
import app.neptype.keyboard.core.TypingLanguage
import app.neptype.keyboard.voice.DictationLoop
import app.neptype.keyboard.voice.FakeVoice
import app.neptype.keyboard.voice.VoiceCapture
import app.neptype.keyboard.voice.VoiceController
import app.neptype.keyboard.voice.VoiceProblem
import app.neptype.keyboard.voice.VoiceState
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Where a phrase goes, how it is taken back, what is said aloud and what is noted. */
class VoiceTypingTest {
    private val voice = FakeVoice()
    private val notes = ArrayList<Map<String, String>>()

    private inner class Editor : VoiceTyping.Host {
        var left = ""
        var right = ""
        var selected = ""
        var readable = true
        override var field = 1
        override var identity: Any? = "message"
        override var writable = true
        override fun before(count: Int) = if (readable) left.takeLast(count) else ""
        override fun after(count: Int) = if (readable) right.take(count) else ""
        override fun hasSelection() = selected.isNotEmpty()
        override var editPending = false
        val edits = ArrayList<String>()
        override fun replace(delete: Int, text: String) {
            left = left.dropLast(delete) + text
            selected = ""
            edits += text
        }
        var settled = 0
        override fun settleWord() { settled++; order += "settle" }
        override var language = TypingLanguage.NEPALI
        override var loanwords = true
        override var digits = true
        override var nepaliDigits = false
        override var purnabiramSpace = false
        override var privateField = false
        val calls = ArrayList<List<Any>>()
        /** What the engine answers for a transcript, besides the text itself. */
        var original: String? = null
        var silent = false
        override fun convert(transcript: String, before: String, after: String, mode: Int, flags: Int): Array<String>? {
            calls += listOf(before, after, mode, flags)
            return if (silent) null else listOfNotNull(transcript.ifEmpty { "" }, original).toTypedArray()
        }
        val order = ArrayList<String>()
        var onShow = {}
        override fun show(state: VoiceState) { onShow(); if (order.lastOrNull() != state.toString()) order += state.toString() }
        val spoken = ArrayList<String>()
        override fun say(text: String) { spoken += text }
        var ticks = 0
        override fun tick() { ticks++ }
        override val screenReader = false
    }

    private val host = Editor()
    private val typing = VoiceTyping(host, voice.clock, voice, voice, { MODEL }, { notes += it })

    private fun tap() = typing.tap(permission = true, lowMemory = false)
    private fun say(vararg phrases: String) {
        tap()
        voice.listen()
        phrases.forEachIndexed { i, text -> voice.result(text, last = i == phrases.size - 1) }
    }
    private fun note(): Map<String, String> {
        voice.now += 61_000
        typing.tick()
        val note = notes.single()
        notes.clear()
        SharedCheck.event(note + mapOf("platform" to "android", "app_version" to "1.2.3"))
        return note
    }

    @Test fun theWordBeingTypedIsSettledFirst() {
        typing.tap(permission = false, lowMemory = false)
        assertEquals(listOf("settle", VoiceState.Permission.toString()), host.order)
        assertEquals(1, host.settled)
    }

    @Test fun eachPhraseIsOneEditWithTheTextAroundItReadAgain() {
        host.left = "क".repeat(60)
        host.right = " पछि"
        say("एक ", "दुई ")
        assertEquals(listOf("एक ", "दुई "), host.edits)
        assertEquals(listOf("क".repeat(48), " पछि", 0, 3), host.calls[0])
        assertEquals("क".repeat(45) + "एक ", host.calls[1][0])
    }

    @Test fun modesAndSwitchesReachTheEngine() {
        for ((loanwords, digits, nepali, flags) in listOf(listOf(false, false, false, 0), listOf(true, false, false, 1), listOf(false, true, false, 2),
            listOf(true, true, true, 7), listOf(false, false, true, 4))) {
            assertEquals(flags, VoiceText.flags(loanwords as Boolean, digits as Boolean, nepali as Boolean))
        }
        assertEquals(0, VoiceText.mode(TypingLanguage.NEPALI))
        assertEquals(2, VoiceText.mode(TypingLanguage.ALL_NEPALI))
        host.language = TypingLanguage.ALL_NEPALI
        host.nepaliDigits = true
        say("एक")
        assertEquals(listOf("", "", 2, 7), host.calls.single())
        host.language = TypingLanguage.NEPALI
        host.nepaliDigits = false
        host.purnabiramSpace = true
        say("एक")
        assertEquals(listOf(0, 11), host.calls.last().drop(2))
    }

    @Test fun aSelectionIsReplaced() {
        host.selected = "पुरानो"
        say("नयाँ")
        assertEquals("नयाँ", host.left)
        assertFalse(host.hasSelection())
    }

    @Test fun nothingSaidIsLostWithoutTheEngine() {
        host.silent = true
        say(" घर ")
        assertEquals("घर", host.left)
    }

    @Test fun anEmptyResultWritesNothing() {
        say("")
        assertTrue(host.edits.isEmpty())
        assertEquals(VoiceState.Problem(VoiceProblem.NOT_HEARD), typing.controller.state)
        assertEquals("none", note()["outcome"])
    }

    @Test fun anotherFieldGetsNothing() {
        tap()
        voice.listen()
        host.field++
        voice.result("एक")
        assertTrue(host.edits.isEmpty())
        assertEquals("field_change", note()["ended_by"])
    }

    // MARK: The input restarts

    @Test fun aRestartWithOtherFactsEndsTheDictation() {
        host.left = "अघि "
        tap()
        voice.listen()
        voice.result("एक ")
        host.identity = "password"
        host.left = "अर्को"
        typing.restarted()
        assertFalse(voice.on)
        voice.result("दुई ")
        assertEquals(listOf("एक "), host.edits)
        val note = note()
        assertEquals("field_change", note["ended_by"])
        assertEquals("the other field is not read for it", "unknown", note["outcome"])
    }

    @Test fun aFieldThatIsNotForVoiceGetsNothing() {
        tap()
        voice.listen()
        host.writable = false
        voice.result("एक")
        assertTrue(host.edits.isEmpty())
        assertEquals(VoiceState.Idle, typing.controller.state)
    }

    @Test fun aRestartInAFieldWithOtherTextEndsTheDictation() {
        for ((here, there) in listOf("अघि " to "", "अघि " to "अर्को", "" to "अर्को", "" to "")) {
            host.left = here
            tap()
            voice.listen()
            host.left = there
            typing.restarted()
            assertFalse("$here to $there", voice.on)
            assertEquals(VoiceState.Idle, typing.controller.state)
        }
    }

    @Test fun anAppThatRestartsAfterEveryEditLosesNothing() {
        for (readable in listOf(true, false)) {
            host.readable = readable
            host.left = "अघि "
            host.right = " पछि"
            tap()
            voice.listen()
            for (text in listOf("एक ", "दुई ")) {
                voice.result(text)
                host.editPending = true
                typing.restarted()
                host.editPending = false
                typing.tick()
            }
            voice.result("तीन", last = true)
            assertEquals("अघि एक दुई तीन", host.left)
        }
    }

    @Test fun aRestartWithTheSameTextGoesOn() {
        host.left = "अघि "
        tap()
        voice.listen()
        host.right = host.left
        host.left = ""
        typing.restarted()
        voice.result("एक ", last = true)
        assertEquals("the caret moved in the field", "एक ", host.left)
    }

    @Test fun anotherFieldRightAfterAPhraseIsFoundOut() {
        for (phraseComesFirst in listOf(true, false)) {
            host.left = ""
            host.edits.clear()
            tap()
            voice.listen()
            voice.result("एक ")
            host.left = ""
            host.editPending = true
            typing.restarted()
            assertTrue("not known yet", voice.on)
            if (!phraseComesFirst) { host.editPending = false; typing.tick() }
            else voice.result("दुई ")
            assertFalse(voice.on)
            host.editPending = false
            assertEquals(listOf("एक "), host.edits)
        }
    }

    // MARK: The clock

    @Test fun levelsDoNotPutOffTheTimeCap() {
        var due: Long? = null
        val timer = VoiceTimer(voice.clock, { due = voice.now + it }, { due = null })
        host.onShow = { timer.want(typing.nextTick) }
        tap()
        voice.listen()
        while (voice.now < VoiceController.TIME_CAP + 2_000) {
            voice.now += 100
            if (due.let { it != null && it <= voice.now }) { due = null; timer.ran(); typing.tick(); timer.want(typing.nextTick) }
            if (voice.on) voice.mic.level(0.5f)
        }
        assertEquals(VoiceState.Writing, typing.controller.state)
        timer.want(null)
        assertEquals(null, due)
        timer.want(60_000)
        timer.want(200)
        assertEquals("an earlier one replaces it", voice.now + 200, due)
    }

    @Test fun onlyTheLastPhraseIsTakenBackAndOnlyThere() {
        host.original = "मेल"
        say("mail ", "office ")
        assertTrue(typing.offersRestore())
        typing.restore()
        assertEquals("mail मेल", host.left)
        assertFalse(typing.offersRestore())
        val note = note()
        assertEquals("yes", note["transcript_restored"])
        assertEquals("kept", note["outcome"])
        assertEquals("0", note["edited_share"])
    }

    @Test fun noOfferWithoutAnotherTextOrOnceTheCaretMoved() {
        say("घर")
        assertFalse(typing.offersRestore())
        host.original = "मेल"
        say("mail ")
        host.left += "x"
        assertFalse(typing.offersRestore())
        host.left = host.left.dropLast(1)
        assertFalse("gone for good", typing.offersRestore())
        typing.restore()
        assertEquals("घरmail ", host.left)
    }

    @Test fun anEditTheAppHasNotShownYetKeepsTheOffer() {
        host.original = "मेल"
        say("mail ")
        host.left = ""
        host.editPending = true
        assertFalse(typing.offersRestore())
        host.left = "mail "
        host.editPending = false
        assertTrue(typing.offersRestore())
    }

    @Test fun onlyTheEndIsSaidAloud() {
        say("एक", "दुई")
        assertEquals(listOf(VoiceWords.FINISHED), host.spoken)
        assertEquals("one at the start and one at the end", 2, host.ticks)
        tap(); voice.listen(); typing.cancel()
        assertEquals(VoiceWords.CANCELLED, host.spoken.last())
        tap(); voice.listen(); voice.link.died()
        assertEquals(VoiceWords.problem(VoiceProblem.NOT_WRITTEN), host.spoken.last())
        typing.controller.closeProblem()
        tap(); voice.listen(); typing.leave()
        assertEquals(3, host.spoken.size)
    }

    // MARK: The note

    @Test fun oneNoteForADictationOfSeveralPhrases() {
        say("आज पानी पर्छ ", "भोलि ", "घर जान्छु")
        val note = note()
        assertEquals(mapOf("model_id" to MODEL, "ended_by" to "person", "error_code" to "none", "mode" to "nepali_en", "phrases" to "2-5",
            "speech_seconds" to "2-5", "words" to "4-10", "wait" to "under 0.5 s", "first_use_load" to "not a first use", "outcome" to "kept",
            "edited_share" to "0", "transcript_restored" to "no", "rules_enabled" to "both"), note)
        assertTrue(note.values.none { value -> value.any { it.code in 0x900..0x97F } })
    }

    @Test fun everyWayToEndFitsTheSharedSchema() {
        val ways = listOf<Pair<String, () -> Unit>>(
            "person" to { typing.cancel() },
            "silence" to { voice.link.progress(0, 8_000, "") },
            "no_speech" to { voice.result("", last = true, status = DictationLoop.NO_SPEECH) },
            "limit" to { voice.result("एक", last = true, status = DictationLoop.LIMIT) },
            "time_cap" to { voice.now += VoiceController.TIME_CAP; typing.tick(); voice.result("एक", last = true) },
            "field_change" to { typing.leave() },
            "interrupted" to { voice.mic.ended(VoiceCapture.End.LOST); voice.result("एक", last = true) },
            "interrupted" to { typing.leave(interrupted = true) },
            "error" to { voice.result("", last = true, status = DictationLoop.ERROR, code = -8) },
            "error" to { voice.link.died() },
            "error" to { voice.link.unavailable(-1) },
        )
        for ((name, end) in ways) {
            tap()
            voice.listen()
            end()
            val note = if (notes.isEmpty()) note() else notes.removeAt(notes.size - 1).also { SharedCheck.event(it + mapOf("platform" to "android", "app_version" to "1.0.0")) }
            assertEquals(name, note["ended_by"])
        }
    }

    @Test fun nothingIsNotedWhenTheMicrophoneNeverRan() {
        typing.tap(permission = false, lowMemory = false)
        typing.controller.notNow()
        typing.tap(permission = true, lowMemory = true)
        typing.controller.closeProblem()
        tap()
        voice.mic.ended(VoiceCapture.End.FAILED)
        voice.now += 61_000
        typing.tick()
        typing.leave()
        assertTrue(notes.isEmpty())
    }

    @Test fun whatBecomesOfTheTextIsFollowedForAMinute() {
        host.left = "अघि "
        host.right = " पछि"
        say("एक दुई")
        host.left = "अघि "
        typing.fieldChanged()
        assertEquals("deleted", note()["outcome"])
        host.left = "अघि "
        say("एक दुई")
        host.left = "अघि एक"
        typing.fieldChanged()
        val edited = note()
        assertEquals("edited" to "over 60%", edited["outcome"] to edited["edited_share"])
        host.left = "अघि "
        say("एक दुई")
        voice.now += 61_000
        typing.tick()
        host.left = ""
        typing.fieldChanged()
        assertEquals("after the minute nothing counts", "kept", notes.single()["outcome"])
    }

    @Test fun theNextDictationOrAnotherFieldClosesTheNote() {
        say("एक")
        assertTrue(notes.isEmpty())
        tap()
        assertEquals(1, notes.size)
        voice.listen()
        voice.result("दुई", last = true)
        typing.leave()
        assertEquals(2, notes.size)
        typing.leave()
        assertEquals(2, notes.size)
    }

    @Test fun whatCannotBeKnownIsUnknown() {
        host.readable = false
        say("एक")
        assertEquals("unknown", note()["outcome"])
        host.readable = true
        host.privateField = true
        say("एक")
        assertEquals("unknown", note()["edited_share"])
        host.privateField = false
        tap()
        voice.listen()
        voice.result("एक ")
        host.right = host.left
        host.left = ""
        voice.result("दुई ", last = true)
        assertEquals("the caret moved between phrases", "unknown", note()["outcome"])
    }

    @Test fun aLongDictationIsReadBackWhole() {
        host.left = "क".repeat(500)
        host.right = "ख".repeat(500)
        say(*Array(10) { "यो एउटा लामो वाक्य हो जुन बोलिएको $it " })
        assertTrue(host.left.length > 800)
        assertEquals("kept", note()["outcome"])
    }

    private companion object { const val MODEL = "voice-model@0123456789abcdef0123456789abcdef01234567" }
}
