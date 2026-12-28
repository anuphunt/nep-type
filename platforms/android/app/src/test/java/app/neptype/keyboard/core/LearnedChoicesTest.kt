package app.neptype.keyboard.core

import android.content.SharedPreferences
import android.view.inputmethod.EditorInfo
import java.lang.reflect.Proxy
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The store around the engine's learning: what it asks the engine, what it keeps and what it
 * leaves alone. The rule itself is tested in the engine; here a stub stands in for it.
 */
class LearnedChoicesTest {
    private val stored = mutableMapOf<String, Any?>()
    private val asked = mutableListOf<Map<String, Any?>>()
    /** What the stub engine answers next: a table and its leading words, or null for a newer table. */
    private var reply: Map<String, Any?>? = mapOf("table" to "T1", "preferences" to mapOf("pani" to "पानी"))

    private val prefs: SharedPreferences by lazy {
        val loader = javaClass.classLoader
        lateinit var editor: SharedPreferences.Editor
        editor = Proxy.newProxyInstance(loader, arrayOf(SharedPreferences.Editor::class.java)) { _, method, args ->
            when {
                method.name.startsWith("put") -> { stored[args[0] as String] = args[1]; editor }
                method.name == "remove" -> { stored.remove(args[0] as String); editor }
                else -> null
            }
        } as SharedPreferences.Editor
        Proxy.newProxyInstance(loader, arrayOf(SharedPreferences::class.java)) { _, method, args ->
            when (method.name) {
                "edit" -> editor
                "contains" -> stored.containsKey(args[0])
                else -> stored[args[0] as String] ?: args[1]
            }
        } as SharedPreferences
    }

    private fun store() = LearnedChoices(prefs, "learned", "saved", "pending",
        query = { request -> asked += request; reply }, clock = { 1_800_000_000L })

    @Suppress("UNCHECKED_CAST")
    private fun pick(request: Map<String, Any?>) = request["pick"] as Map<String, Any?>

    @Test
    fun aNewPersonAsksNothingAndStoresNothing() {
        val learned = store()
        learned.use("pani", "पनि", TypingLanguage.NEPALI)
        learned.pick("ghar", "ghar", TypingLanguage.NEPALI, keyboard = true)
        assertTrue(learned.preferences.isEmpty())
        assertTrue(asked.isEmpty())
        assertTrue(stored.isEmpty())
    }

    @Test
    fun aWordWithACapitalInsideHasItsOwnKey() {
        for ((roman, key) in listOf("pani," to "pani", "Pani" to "pani", "PANI" to "pani", "guNa" to "guNa", "(GuNa)" to "guNa", "saMsAr" to "saMsAr")) {
            assertEquals(roman, key, LearnedChoices.spelling(roman))
        }
        reply = mapOf("table" to "T1", "preferences" to mapOf("guNa" to "गुना"))
        val learned = store()
        learned.pick("guNa", "गुना", TypingLanguage.NEPALI, keyboard = true)
        // The Roman word reaches the engine, so the pick can be undone; for guna nothing is learned.
        learned.pick("guNa", "guNa", TypingLanguage.NEPALI, keyboard = true)
        learned.pick("guna", "guna", TypingLanguage.NEPALI, keyboard = true)
        assertEquals(listOf("गुना", "guNa"), asked.map { pick(it)["value"] })
    }

    @Test
    fun earlierSavedAndWaitingSpellingsAreHandedOverOnce() {
        stored["saved"] = """{"pani":"पानी","office":"office"}"""
        stored["pending"] = """{"ghar":"घर"}"""
        val learned = store()
        assertEquals(1, asked.size)
        assertEquals("learned", asked[0]["op"])
        assertEquals("", asked[0]["table"])
        assertEquals(1_800_000_000L, asked[0]["now"])
        assertEquals(mapOf("saved" to mapOf("pani" to "पानी", "office" to "office"), "pending" to mapOf("ghar" to "घर")), asked[0]["import"])
        assertEquals(mapOf<String, Any?>("learned" to "T1"), stored)
        assertEquals(mapOf("pani" to "पानी"), learned.preferences)
        // The next start reads the table and has nothing left to hand over.
        store()
        assertEquals("T1", asked[1]["table"])
        assertFalse(asked[1].containsKey("import"))
    }

    @Test
    fun aTableFromANewerVersionIsLeftAsItIs() {
        stored["learned"] = "NEWER"
        stored["saved"] = """{"ghar":"घर"}"""
        reply = null
        val learned = store()
        assertFalse(learned.usable)
        assertTrue(learned.preferences.isEmpty())
        learned.pick("pani", "पानी", TypingLanguage.NEPALI)
        learned.use("pani", "पानी", TypingLanguage.NEPALI)
        assertEquals(1, asked.size)
        assertEquals(mapOf<String, Any?>("learned" to "NEWER", "saved" to """{"ghar":"घर"}"""), stored)
    }

    @Test
    fun aPickGoesToTheEngineWithTheTypingMode() {
        stored["learned"] = "T0"
        val learned = store()
        reply = mapOf("table" to "T2", "preferences" to mapOf("pani" to "पानी", "ghar" to "घार"))
        learned.pick("Ghar", "घार", TypingLanguage.ALL_NEPALI)
        assertEquals(mapOf("roman" to "Ghar", "value" to "घार", "mode" to 2, "picked" to true), pick(asked.last()))
        assertEquals("T1", asked.last()["table"])
        assertEquals("T2", stored["learned"])
        assertEquals("घार", learned.preferences["ghar"])
    }

    @Test
    fun theKeyboardCountsTheRomanWordOnlyAgainstALearnedWord() {
        stored["learned"] = "T0"
        val learned = store()
        learned.pick("ghar", "ghar", TypingLanguage.NEPALI, keyboard = true)
        assertEquals(1, asked.size)
        learned.pick("pani", "pani", TypingLanguage.NEPALI, keyboard = true)
        assertEquals(2, asked.size)
        assertEquals(true, pick(asked.last())["picked"])
        // The typing pad reports every pick.
        learned.pick("ghar", "ghar", TypingLanguage.NEPALI)
        assertEquals(3, asked.size)
    }

    @Test
    fun aUseReachesTheEngineOnlyForASpellingWithALearnedWord() {
        stored["learned"] = "T0"
        val learned = store()
        learned.use("ghar", "घर", TypingLanguage.NEPALI)
        assertEquals(1, asked.size)
        // Marks typed around the word are not part of its spelling.
        learned.use("(Pani,", "(पानी,", TypingLanguage.NEPALI)
        assertEquals(mapOf("roman" to "(Pani,", "value" to "(पानी,", "mode" to 0, "picked" to false), pick(asked.last()))
    }

    @Test
    fun englishTypingLearnsNothing() {
        stored["learned"] = "T0"
        val learned = store()
        learned.pick("pani", "पानी", TypingLanguage.ENGLISH)
        learned.use("pani", "पानी", TypingLanguage.ENGLISH)
        assertEquals(1, asked.size)
    }

    @Test
    fun resetForgetsTheTableAndEarlierSpellings() {
        stored["learned"] = "T0"
        stored["saved"] = "{}"
        reply = null
        val learned = store()
        learned.reset()
        assertTrue(stored.isEmpty())
        assertTrue(learned.usable)
        assertNull(learned.preferences["pani"])
    }

    @Test
    fun protectedAndPrivateFieldsDoNotLearn() {
        assertTrue(LearnedChoices.mayLearn(literal = false, imeOptions = EditorInfo.IME_ACTION_SEND))
        assertFalse(LearnedChoices.mayLearn(literal = true, imeOptions = 0))
        assertFalse(LearnedChoices.mayLearn(literal = false, imeOptions = EditorInfo.IME_FLAG_NO_PERSONALIZED_LEARNING or EditorInfo.IME_ACTION_SEND))
    }
}
