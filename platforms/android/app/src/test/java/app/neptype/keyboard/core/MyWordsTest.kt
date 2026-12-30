package app.neptype.keyboard.core

import android.content.SharedPreferences
import java.lang.reflect.Proxy
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The store around the engine's My words: what it asks, what it writes and what it leaves alone.
 * The format, the limits and the matching are tested in the engine; here a stub stands in for it.
 */
class MyWordsTest {
    private val disk = mutableMapOf<String, Any?>()
    private val memory = mutableMapOf<String, Any?>()
    private var writes = true
    private var reads = true
    private val asked = mutableListOf<Map<String, Any?>>()
    private var reply: Map<String, Any?>? = list("T1", "neptype" to "नेप्टाइप")

    private fun list(table: String, vararg words: Pair<String, String>, error: String? = null, present: String? = null) = mapOf(
        "table" to table, "words" to mapOf(*words), "entries" to words.map { mapOf("roman" to it.first, "word" to it.second) },
        "error" to error, "present" to present, "found" to null)

    /** As Android does, a value that could not be written stays in memory. */
    private val prefs: SharedPreferences by lazy {
        lateinit var editor: SharedPreferences.Editor
        editor = Proxy.newProxyInstance(javaClass.classLoader, arrayOf(SharedPreferences.Editor::class.java)) { _, method, args ->
            when (method.name) {
                "putString" -> { memory[args[0] as String] = args[1]; editor }
                "remove" -> { memory.remove(args[0] as String); editor }
                "commit" -> { if (writes) { disk.clear(); disk.putAll(memory) }; writes }
                else -> error(method.name)
            }
        } as SharedPreferences.Editor
        Proxy.newProxyInstance(javaClass.classLoader, arrayOf(SharedPreferences::class.java)) { _, method, args ->
            when (method.name) {
                "edit" -> editor
                "getString" -> if (reads) memory[args[0] as String] ?: args[1] else throw ClassCastException("damaged")
                else -> error(method.name)
            }
        } as SharedPreferences
    }
    private fun store() = MyWords(prefs) { asked += it; reply }
    private fun save(text: String) { disk[MyWords.KEY] = text; memory[MyWords.KEY] = text }

    @After fun forget() { MyWords.current = emptyMap() }

    @Test fun anEmptyListAsksNothing() {
        val words = store()
        words.load()
        assertTrue(words.entries.isEmpty())
        assertNull(words.problem)
        assertNull(words.entry("neptype", "", TypingLanguage.NEPALI))
        assertTrue(asked.isEmpty())
    }

    @Test fun aSavedWordIsStoredAndUsed() {
        val words = store()
        assertNull(words.change(saving = MyWords.Entry("neptype", "नेप्टाइप")))
        assertEquals("T1", disk[MyWords.KEY])
        assertEquals(mapOf("neptype" to "नेप्टाइप"), MyWords.current)
        assertEquals(listOf(MyWords.Entry("neptype", "नेप्टाइप")), words.entries)
        assertEquals(mapOf("table" to "", "set" to mapOf("roman" to "neptype", "value" to "नेप्टाइप", "replace" to false), "op" to "myWords"), asked.single())
    }

    @Test fun eachChangeStartsFromWhatIsStoredNow() {
        val words = store()
        words.load()
        // Saved by the keyboard while the page is open.
        save("T0")
        words.change(removing = "neptyp", saving = MyWords.Entry("neptype", "नेप्टाइप"), replacing = true)
        assertEquals("T0", asked.single()["table"])
        assertEquals("neptyp", asked.single()["remove"])
    }

    @Test fun aRefusedWordChangesNothing() {
        save("T0")
        val words = store()
        for ((error, message) in listOf("spelling" to "English letters only", "long" to "Too long", "full" to "List full", "word" to "Not saved")) {
            reply = list("T2", error = error)
            assertEquals(message, words.change(saving = MyWords.Entry("a", "b"))?.message)
        }
        reply = list("T2", error = "exists", present = "नेप्टाइप")
        assertEquals(MyWords.Problem.Exists("नेप्टाइप"), words.change(saving = MyWords.Entry("a", "b")))
        assertEquals("T0", disk[MyWords.KEY])
        assertEquals("T0", memory[MyWords.KEY])
    }

    @Test fun aWriteThatFailsIsToldAndUndone() {
        save("T0")
        val words = store()
        words.load()
        val before = MyWords.current
        writes = false
        reply = list("T2", "ram" to "राम")
        assertEquals(MyWords.Problem.NotSaved, words.change(saving = MyWords.Entry("ram", "राम")))
        assertEquals("T0", disk[MyWords.KEY])
        assertEquals("T0", memory[MyWords.KEY])
        assertEquals(before, MyWords.current)
    }

    @Test fun aListFromANewerVersionIsLeftAsItIs() {
        save("NEWER")
        MyWords.current = mapOf("old" to "पुरानो")
        reply = null
        val words = store()
        words.load()
        assertEquals("Update NepType", words.problem?.message)
        assertEquals(MyWords.Problem.Newer, words.change(saving = MyWords.Entry("ram", "राम")))
        assertEquals("NEWER", disk[MyWords.KEY])
        assertTrue(MyWords.current.isEmpty())
    }

    @Test fun storageThatCannotBeReadIsNotWrittenOver() {
        save("T0")
        reads = false
        val words = store()
        words.load()
        assertEquals(MyWords.Problem.NotSaved, words.change(saving = MyWords.Entry("ram", "राम")))
        assertEquals("T0", disk[MyWords.KEY])
        assertTrue(asked.isEmpty())
    }

    @Test fun theEntryOfAWordIsAskedWithItsMode() {
        save("T1")
        val words = store()
        words.load()
        reply = reply!! + ("found" to mapOf("roman" to "neptype", "word" to "नेप्टाइप"))
        assertEquals(MyWords.Entry("neptype", "नेप्टाइप"), words.entry("neptypema", "", TypingLanguage.ALL_NEPALI))
        assertEquals(mapOf("roman" to "neptypema", "written" to ""), asked.last()["find"])
        assertEquals(2, asked.last()["mode"])
    }

    @Test fun lookupsAndLearningKnowTheList() {
        assertNull(EnglishSuggestionsJson.request("a", "", TypingLanguage.NEPALI.mode, false, null, null)["myWords"])
        assertEquals(mapOf("ram" to "राम"), EnglishSuggestionsJson.request("a", "", TypingLanguage.NEPALI.mode, false, null, null, mapOf("ram" to "राम"))["myWords"])
    }
}
