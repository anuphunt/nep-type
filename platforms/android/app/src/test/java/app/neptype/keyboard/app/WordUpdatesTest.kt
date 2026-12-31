package app.neptype.keyboard.app

import java.io.ByteArrayOutputStream
import java.net.ServerSocket
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executor
import kotlin.concurrent.thread
import org.junit.After
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class WordUpdatesTest {
    private val hour = 3_600_000L
    private val start = 1_000 * hour

    private class Times(override var succeeded: Long? = null, override var failed: Long? = null) : WordUpdates.Times
    private class Phone(val times: Times = Times(), var now: Long, val wanted: Long = 0, val saved: Int = 0,
        val answers: (String) -> ByteArray? = { byteArrayOf(1) }) {
        val asked = mutableListOf<Pair<String, Int>>()
        val updates = WordUpdates(times, object : WordUpdates.Engine {
            override val compatibility = 1
            override fun wanted(latest: ByteArray) = wanted
            override fun save(file: ByteArray) = saved
        }, { address, limit -> asked += address to limit; answers(address) }, { now })
    }

    @After fun nothingWaits() { WordRestart.waiting = false }

    @Test fun aCheckIsDueOnceADayAndAnHourAfterAFailure() {
        fun due(succeeded: Long?, failed: Long?) = Phone(Times(succeeded, failed), start).updates.check() != WordUpdates.Result.NOT_DUE
        assertTrue("never checked", due(null, null))
        assertFalse(due(start - 3 * hour, null))
        assertFalse(due(start - 23 * hour, null))
        assertTrue(due(start - 24 * hour, null))
        assertFalse(due(null, start - 59 * 60_000))
        assertTrue(due(null, start - 60 * 60_000))
        assertFalse("a day passed, but it just failed", due(start - 30 * hour, start - 60_000))
        assertTrue("the last success is later than now", due(start + hour, null))
        assertTrue("the last failure is later than now", due(null, start + hour))
        assertFalse("the success still counts", due(start - 3 * hour, start + hour))
    }

    @Test fun nothingNewer() {
        val phone = Phone(now = start)
        assertEquals(WordUpdates.Result.NOTHING_NEW, phone.updates.check())
        assertEquals(listOf("https://neptype.com/updates/words/v1/latest.json" to 1024), phone.asked)
        assertEquals(start, phone.times.succeeded)
        assertNull(phone.times.failed)
    }

    @Test fun newerWordsAreFetchedAndSaved() {
        val phone = Phone(now = start, wanted = 42)
        assertEquals(WordUpdates.Result.SAVED, phone.updates.check())
        assertEquals("https://neptype.com/updates/words/v1/words-42.txt" to 2 * 1024 * 1024, phone.asked.last())
        assertEquals(start, phone.times.succeeded)
        assertEquals(WordUpdates.Result.NOT_DUE, phone.updates.check())
        assertEquals(2, phone.asked.size)
    }

    @Test fun whatCountsAsAFailedCheck() {
        for ((why, phone) in listOf(
            "refused" to Phone(now = start, wanted = 42, saved = 1),
            "not newer" to Phone(now = start, wanted = 42, saved = 2),
            "not written" to Phone(now = start, wanted = 42, saved = 3),
            "latest.json cannot be read" to Phone(now = start, wanted = -1),
            "no connection" to Phone(now = start) { null },
            "the file did not arrive" to Phone(now = start, wanted = 42) { if (it.endsWith(".json")) byteArrayOf(1) else null },
            "an error" to Phone(now = start) { error("broken") },
        )) {
            assertEquals(why, WordUpdates.Result.FAILED, phone.updates.check())
            assertEquals(why, start, phone.times.failed)
            assertNull(why, phone.times.succeeded)
        }
    }

    @Test fun twoChecksAtOnceAskOnce() {
        val phone = Phone(now = start) { Thread.sleep(50); byteArrayOf(1) }
        List(2) { thread { phone.updates.check() } }.forEach { it.join() }
        assertEquals(1, phone.asked.size)
    }

    @Test fun aRestartIsPlannedWhenTheCheckNoLongerCountsAsWork() {
        for (result in WordUpdates.Result.entries) {
            WordRestart.waiting = false
            val work = RunningWork()
            val heard = mutableListOf<String>()
            WordUpdates.run(Executor { it.run() }, work, { assertTrue(work.any); result }, { heard += "failed $it" }) {
                assertFalse(work.any)
                assertTrue(WordRestart.waiting)
                heard += "planned"
            }
            assertEquals(listOf("failed ${result == WordUpdates.Result.FAILED}") +
                if (result == WordUpdates.Result.SAVED) listOf("planned") else emptyList(), heard)
            assertEquals(result == WordUpdates.Result.SAVED, WordRestart.waiting)
        }
    }

    // MARK: Requests

    /** Answers each request with the next of [answers] and gives back what was asked. */
    private fun serve(vararg answers: ByteArray, use: (String) -> Unit): List<String> {
        val asked = mutableListOf<String>()
        ServerSocket(0).use { server ->
            val answering = thread {
                for (answer in answers) server.accept().use { socket ->
                    val request = ByteArrayOutputStream()
                    while (!request.toString().endsWith("\r\n\r\n")) request.write(socket.getInputStream().read())
                    asked += request.toString()
                    runCatching { socket.getOutputStream().apply { write(answer); flush() } }
                }
            }
            use("http://127.0.0.1:${server.localPort}/latest.json")
            answering.join(5_000)
        }
        return asked
    }
    private fun answer(status: String, body: ByteArray, more: String = "") =
        "HTTP/1.1 $status\r\nContent-Length: ${body.size}\r\nConnection: close\r\n$more\r\n".toByteArray() + body

    @Test fun theRequestSaysNothingAboutThePhoneOrPerson() {
        val body = "{}".toByteArray()
        val asked = serve(answer("200 OK", body, "Set-Cookie: id=1; Path=/\r\n"), answer("200 OK", body)) { address ->
            repeat(2) { assertArrayEquals(body, WordUpdates.download(address, 1024)) }
        }
        assertEquals(2, asked.size)
        for (request in asked) {
            assertTrue(request.startsWith("GET /latest.json HTTP/1.1\r\n"))
            assertTrue(request.contains("User-Agent: NepType\r\n"))
            assertFalse("a cookie came back", request.contains("Cookie", ignoreCase = true))
        }
    }

    @Test fun onlyAPlainAnswerCounts() {
        for (status in listOf("301 Moved", "302 Found", "304 Not Modified", "404 Not Found", "500 Error", "204 No Content"))
            serve(answer(status, ByteArray(0), "Location: https://neptype.com/other\r\n")) { assertNull(status, WordUpdates.download(it, 1024)) }
        assertNull("nobody answers", WordUpdates.download("http://127.0.0.1:1/latest.json", 1024))
    }

    @Test fun oneByteTooManyIsRefusedWithoutReadingOn() {
        for (limit in listOf(1024, 2 * 1024 * 1024)) {
            serve(answer("200 OK", ByteArray(limit))) { assertEquals(limit, WordUpdates.download(it, limit)!!.size) }
            serve(answer("200 OK", ByteArray(limit + 1))) { assertNull(WordUpdates.download(it, limit)) }
        }
        // The rest never comes, so an answer shows that nobody waited for it.
        val stop = CountDownLatch(1)
        ServerSocket(0).use { server ->
            thread {
                server.accept().use { socket ->
                    socket.getOutputStream().apply { write("HTTP/1.1 200 OK\r\nContent-Length: 9000000\r\n\r\n".toByteArray() + ByteArray(1025)); flush() }
                    stop.await()
                }
            }
            assertNull(WordUpdates.download("http://127.0.0.1:${server.localPort}/", 1024))
            stop.countDown()
        }
    }
}
