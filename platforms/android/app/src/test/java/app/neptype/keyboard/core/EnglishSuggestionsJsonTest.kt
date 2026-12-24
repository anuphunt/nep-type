package app.neptype.keyboard.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Pure JSON adapters and line parity for englishSuggestions (tasks 3.1/3.2). */
class EnglishSuggestionsJsonTest {
    @Test
    fun decodesResponsesWithAndWithoutCorrection() {
        val corrected = EnglishSuggestionsJson.decode(
            """{"word":"teh","suggestions":["the","ten"],"correction":"the"}"""
        )!!
        assertEquals("teh", corrected.word)
        assertEquals(listOf("the", "ten"), corrected.suggestions)
        assertEquals("the", corrected.correction)

        val plain = EnglishSuggestionsJson.decode("""{"word":"hel","suggestions":["hello"]}""")!!
        assertEquals("hel", plain.word)
        assertEquals(listOf("hello"), plain.suggestions)
        assertNull(plain.correction)

        val explicitNull = EnglishSuggestionsJson.decode(
            """{"word":"form","suggestions":[],"correction":null}"""
        )!!
        assertNull(explicitNull.correction)
        assertNull(EnglishSuggestionsJson.decode("null"))
    }

    @Test
    fun decodesNepaliEnglishSuggestionsWhenGiven() {
        val its = EnglishSuggestionsJson.decode(
            """{"word":"its","suggestions":["it's","itself"],"nepaliEnglish":["it's"]}"""
        )!!
        assertEquals(listOf("it's"), its.nepaliEnglish)
        assertEquals(emptyList<String>(), EnglishSuggestionsJson.decode("""{"word":"pani","suggestions":["panic"]}""")!!.nepaliEnglish)
        assertEquals(emptyList<String>(), EnglishSuggestionsJson.decode("""{"word":"its","suggestions":[],"nepaliEnglish":null}""")!!.nepaliEnglish)
    }

    @Test
    fun legacyEnglishWordConstructionStillWorks() {
        val word = EnglishWord("teh", listOf("the"))
        assertEquals("teh", word.word)
        assertEquals(listOf("the"), word.suggestions)
        assertNull(word.correction)
    }

    @Test
    fun requestCarriesModeClippingAndLineState() {
        val default = EnglishSuggestionsJson.request("before", "after")
        assertEquals("englishSuggestions", default["op"])
        assertEquals("before", default["before"])
        assertEquals("after", default["after"])
        assertEquals(1, default["mode"])
        assertEquals(false, default["clippedBefore"])
        assertFalse(default.containsKey("lineState"))
        assertFalse(default.containsKey("written"))
        assertEquals("its", EnglishSuggestionsJson.request("its", "", 0, written = "its")["written"])

        val explicit = EnglishSuggestionsJson.request(
            "b", "a", mode = TypingLanguage.NEPALI.mode, clippedBefore = true,
            lineState = LineState(startKnown = false, inside = true),
        )
        assertEquals(0, explicit["mode"])
        assertEquals(true, explicit["clippedBefore"])
        @Suppress("UNCHECKED_CAST")
        val state = explicit["lineState"] as Map<String, Any?>
        assertEquals(false, state["startKnown"])
        assertEquals(true, state["inside"])

        val json = EnglishSuggestionsJson.requestJson(
            "teh", "", mode = TypingLanguage.ALL_NEPALI.mode, clippedBefore = true,
            lineState = LineState(startKnown = true, inside = false),
        )
        @Suppress("UNCHECKED_CAST")
        val decoded = RustEngine.decode(json) as Map<String, Any?>
        assertEquals("englishSuggestions", decoded["op"])
        assertEquals(2, decoded["mode"])
        assertEquals(true, decoded["clippedBefore"])
        @Suppress("UNCHECKED_CAST")
        val decodedState = decoded["lineState"] as Map<String, Any?>
        assertEquals(true, decodedState["startKnown"])
        assertEquals(false, decodedState["inside"])
    }

    @Test
    fun lineStateRequestsAndParserMatchTheEngineShape() {
        val seeded = EnglishSuggestionsJson.lineStateRequest("seed", before = "`code", clippedBefore = true)
        assertEquals("lineState", seeded["op"])
        assertEquals("seed", seeded["action"])
        assertEquals("`code", seeded["before"])
        assertEquals(true, seeded["clippedBefore"])

        val state = LineState(startKnown = false, inside = true)
        val appended = EnglishSuggestionsJson.lineStateRequest("append", state = state, text = "`")
        assertEquals("append", appended["action"])
        assertEquals("`", appended["text"])
        assertEquals(false, (appended["state"] as Map<*, *>)["startKnown"])
        val back = EnglishSuggestionsJson.lineStateRequest("backspace", state = state, removed = '`')
        assertEquals("`", back["removed"])
        val reset = EnglishSuggestionsJson.lineStateRequest("reset")
        assertEquals("reset", reset["action"])

        val parsed = EnglishSuggestionsJson.parseLineState(RustEngine.decode("""{"startKnown":false,"inside":true}"""))!!
        assertEquals(LineState(startKnown = false, inside = true), parsed)
    }

    @Test
    fun lineStateSeedsTogglesAndBackspacesLikeTheEngine() {
        val fresh = LineState.seed("", clippedBefore = false)
        assertTrue(fresh.startKnown)
        assertFalse(fresh.inside)
        val open = fresh.append("`code")
        assertTrue(open.inside)
        val closed = open.append("`")
        assertFalse(closed.inside)
        val nextLine = closed.append("\n`open")
        assertTrue(nextLine.inside)
        assertTrue(nextLine.startKnown)
        val afterBreak = nextLine.append("\n")
        assertFalse(afterBreak.inside)
        assertTrue(afterBreak.startKnown)
        val removedBacktick = open.backspace('`')
        assertFalse(removedBacktick.inside)
        val removedBreak = LineState(startKnown = true, inside = true).append("\n").backspace('\n')
        assertFalse(removedBreak.startKnown)

        val clipped = LineState.seed("existing clipped text ", clippedBefore = true)
        assertFalse(clipped.startKnown)
        assertFalse(clipped.inside)
        val visibleUnmatched = LineState.seed("clipped `open ", clippedBefore = true)
        assertTrue(visibleUnmatched.inside)
        val visibleClosed = LineState.seed("`closed` ", clippedBefore = false)
        assertFalse(visibleClosed.inside)
        val longCode = LineState.seed("", false).append("`" + "a".repeat(60))
        assertTrue(longCode.inside)
    }
}
