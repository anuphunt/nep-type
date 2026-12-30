package app.neptype.keyboard.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Swipe adapter payload and failure-path parsing (tasks 1.2, 1.3). */
class SwipeJsonTest {
    private val keys = listOf(
        SwipeKey("h", 1f, 2f, 30f, 40f),
        SwipeKey("i", 35f, 2f, 30f, 40f),
    )

    @Test
    fun requestCarriesPointsGeometryAndCase() {
        val request = SwipeJson.request(listOf(10f to 20f, 50f to 20f), keys, "title")
        assertEquals("swipe", request["op"])
        assertEquals("title", request["case"])
        @Suppress("UNCHECKED_CAST")
        val points = request["points"] as List<List<Double>>
        assertEquals(listOf(10.0, 20.0), points[0])
        @Suppress("UNCHECKED_CAST")
        val payload = request["keys"] as List<Map<String, Any?>>
        assertEquals("h", payload[0]["letter"])
        assertEquals(1.0, payload[0]["x"])
        assertEquals(30.0, payload[0]["width"])
        assertEquals(40.0, payload[0]["height"])
        val warm = SwipeJson.warmRequest(keys)
        assertEquals("swipeWarm", warm["op"])
        assertEquals(2, (warm["keys"] as List<*>).size)
    }

    @Test
    fun nepaliChoicesCarryTheirSpelling() {
        val request = SwipeJson.nepaliRequest(listOf(10f to 20f, 50f to 20f), keys, "lower", 2, mapOf("roman" to "mero"), mapOf("pani" to "पानी"), mapOf("ram" to "रामु"))
        assertEquals("swipe", request["op"])
        assertEquals(2, request["mode"])
        assertEquals(mapOf("roman" to "mero"), request["state"])
        assertEquals(mapOf("pani" to "पानी"), request["learned"])
        assertEquals(mapOf("ram" to "रामु"), request["myWords"])
        val answer = "{\"choices\":[{\"text\":\"जान्छु\",\"roman\":\"janchu\"},{\"text\":\"janchu\",\"roman\":\"janchu\"}]}"
        assertEquals(listOf(SwipeChoice("जान्छु", "janchu"), SwipeChoice("janchu", "janchu")), SwipeJson.decodeChoices(answer))
    }

    @Test
    fun nepaliAnswersWithoutChoicesGiveNone() {
        for (answer in listOf("{\"choices\":[]}", "{\"candidates\":[\"hello\"]}", "{\"choices\":[{\"text\":\"घर\"}]}", "{\"choices\":5}", "not json"))
            assertEquals(answer, emptyList<SwipeChoice>(), SwipeJson.decodeChoices(answer))
        assertEquals(emptyList<SwipeChoice>(), SwipeJson.parseChoices(null))
    }

    /** Task 4.7: each mode warms its own word lists. */
    @Test
    fun warmRequestCarriesTheMode() {
        for (language in TypingLanguage.entries) assertEquals(language.mode, SwipeJson.warmRequest(keys, language.mode)["mode"])
    }

    @Test
    fun malformedAndFailedResponsesReturnEmptyOrFalse() {
        assertEquals(emptyList<String>(), SwipeJson.parse(null))
        assertEquals(emptyList<String>(), SwipeJson.parse(mapOf("candidates" to "bad")))
        assertEquals(emptyList<String>(), SwipeJson.parse(mapOf("candidates" to listOf("hello", 3, null))))
        assertEquals(listOf("hello", "world"), SwipeJson.parse(mapOf("candidates" to listOf("hello", "world"))))
        assertEquals(emptyList<String>(), SwipeJson.decode("not json"))
        assertEquals(emptyList<String>(), SwipeJson.decode("{\"candidates\":[]}"))
        assertFalse(SwipeJson.parseWarm(null))
        assertFalse(SwipeJson.parseWarm(mapOf("ready" to "yes")))
        assertFalse(SwipeJson.parseWarm(mapOf("ready" to false)))
        assertTrue(SwipeJson.parseWarm(mapOf("ready" to true)))
        assertFalse(SwipeJson.decodeWarm("not json"))
        assertTrue(SwipeJson.decodeWarm("{\"ready\":true,\"words\":40800}"))
    }
}
