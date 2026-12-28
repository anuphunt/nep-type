package app.neptype.keyboard.voice

import java.io.ByteArrayInputStream
import java.io.InputStream
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class DictationLoopTest {
    private val said = ArrayList<String>()
    /** What each feed answers, by session. */
    private var feeds: (session: Long, chunk: Int) -> Int = { _, _ -> 1 }
    private var status = "ok"
    private var step: (String) -> Unit = {}
    private val live = HashSet<Long>()
    private var sessions = 0L
    private var cancels = 0
    private var fed = 0
    private var startFails = false

    private val library = object : VoiceLibrary {
        private var chunks = 0
        private fun use(session: Long) = assertTrue("session $session is not live", session in live)
        override fun supported() = true
        override fun modelId() = "model"
        override fun load(fd: Int, offset: Long, length: Long) = 0
        override fun start(rate: Int): Long {
            step("start")
            if (startFails) return 0
            chunks = 0
            return (++sessions).also { live += it }
        }
        override fun lastError() = -4
        override fun feed(session: Long, audio: ByteArray, samples: Int): Int {
            step("feed"); use(session); fed += samples
            return feeds(session, ++chunks)
        }
        override fun partial(session: Long): ByteArray { use(session); return """{"committed":"एक","pending":"दुई"}""".toByteArray() }
        override fun finish(session: Long): ByteArray {
            step("finish"); use(session)
            return """{"status":"$status","code":0,"text":"phrase $session","speech_ms":100}""".toByteArray()
        }
        override fun cancel(session: Long) { use(session); cancels++ }
        override fun destroy(session: Long) { use(session); live -= session; step("destroy") }
    }

    private fun loop() = DictationLoop(library, object : DictationLoop.Events {
        override fun started(dictation: Int) { said += "started"; step("started") }
        override fun progress(dictation: Int, state: Int, audioMs: Long, partial: String) { said += "progress $audioMs $partial" }
        override fun finishing(dictation: Int) { step("finishing") }
        override fun result(dictation: Int, status: String, code: Int, text: String, speechMs: Long, last: Boolean) {
            said += "$status $code $text ${if (last) "last" else "more"}"
        }
    }) { 0L }

    private fun audio(chunks: Int): InputStream = ByteArrayInputStream(ByteArray(chunks * DictationLoop.CHUNK))

    @Test fun aPauseStartsTheNextPhraseAndLosesNoSound() {
        feeds = { session, chunk -> if (session == 1L && chunk == 3) DictationLoop.END_OF_SPEECH else 1 }
        loop().run(1, audio(5), onePhrase = false)
        assertEquals(listOf("started", "ok 0 phrase 1 more", "ok 0 phrase 2 last"), said)
        assertEquals(5 * DictationLoop.CHUNK / 2, fed)
        assertTrue(live.isEmpty())
    }

    @Test fun aPauseAtTheVeryEndIsNoSecondPhrase() {
        feeds = { _, chunk -> if (chunk == 3) DictationLoop.END_OF_SPEECH else 1 }
        loop().run(1, audio(3), onePhrase = false)
        assertEquals(listOf("started", "ok 0 phrase 1 more", "no_speech 0  last"), said)
        assertEquals(1L, sessions)
    }

    @Test fun onePhraseEndsWithTheFirst() {
        feeds = { _, chunk -> if (chunk == 2) DictationLoop.END_OF_SPEECH else 1 }
        loop().run(1, audio(9), onePhrase = true)
        assertEquals(listOf("started", "ok 0 phrase 1 last"), said)
    }

    @Test fun theLimitNoSpeechAndErrorsAreTheLast() {
        feeds = { _, _ -> DictationLoop.LENGTH_LIMIT }
        status = "limit"
        loop().run(1, audio(9), onePhrase = false)
        feeds = { _, _ -> DictationLoop.END_OF_SPEECH }
        status = "no_speech"
        loop().run(1, audio(9), onePhrase = false)
        feeds = { _, _ -> -5 }
        loop().run(1, audio(9), onePhrase = false)
        startFails = true
        loop().run(1, audio(9), onePhrase = false)
        assertEquals(listOf("limit 0 phrase 1 last", "no_speech 0 phrase 2 last", "error -5  last", "error -4  last"), said.filter { it != "started" })
        assertTrue(live.isEmpty())
    }

    @Test fun eightQuietSecondsAreToldOnce() {
        feeds = { _, _ -> DictationLoop.WAITING }
        loop().run(1, audio(90), onePhrase = false)
        assertEquals(listOf("progress 8000 एक दुई"), said.filter { it.startsWith("progress") })
    }

    /** A cancel from the binder's thread, at every point where the reader can be. */
    @Test fun cancelAtEveryStepUsesOnlyALiveSessionAndSaysNothingMore() {
        for (point in listOf("start", "started", "feed", "finishing", "finish")) {
            said.clear(); live.clear(); cancels = 0
            lateinit var loop: DictationLoop
            var done = false
            step = {
                if (it == point && !done) {
                    done = true
                    Thread { loop.cancel(7) }.run { start(); join(2_000); assertTrue("cancel waited", !isAlive) }
                }
            }
            loop = loop()
            loop.run(7, audio(4), onePhrase = false)
            step = {}
            assertTrue("$point: ${said}", said.none { it.startsWith("ok") || it.startsWith("error") })
            assertTrue(point, live.isEmpty())
            assertEquals(point, if (point == "start") 0 else 1, cancels)
        }
    }

    @Test fun aCancelBeforeTheStartCounts() {
        val loop = loop()
        loop.cancel(3)
        loop.run(3, audio(4), onePhrase = false)
        loop.run(2, audio(4), onePhrase = false)
        assertEquals(0L, sessions)
        loop.run(4, audio(4), onePhrase = false)
        assertEquals(1L, sessions)
        loop.cancel(4)
        assertEquals("nothing is live any more", 0, cancels)
    }
}
