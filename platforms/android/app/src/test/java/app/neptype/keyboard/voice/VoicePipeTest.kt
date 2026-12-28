package app.neptype.keyboard.voice

import java.io.ByteArrayOutputStream
import java.io.IOException
import java.io.OutputStream
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class VoicePipeTest {
    /** A reader that takes nothing until [open]. */
    private class Slow : OutputStream() {
        val open = CountDownLatch(1)
        val asked = CountDownLatch(1)
        val taken = ByteArrayOutputStream()
        var closed = false
        override fun write(b: Int) = error("whole pieces only")
        override fun write(b: ByteArray, off: Int, len: Int) { asked.countDown(); open.await(5, TimeUnit.SECONDS); taken.write(b, off, len) }
        override fun close() { closed = true }
    }

    @Test fun soundWaitsForASlowReaderInOrder() {
        val slow = Slow()
        val pipe = VoicePipe(slow)
        val chunk = ByteArray(2)
        for (i in 1..50) { chunk.fill(i.toByte()); assertTrue(pipe.offer(chunk, 2)) }
        pipe.finish()
        slow.open.countDown()
        assertTrue(pipe.join(5_000))
        assertArrayEquals(ByteArray(100) { (it / 2 + 1).toByte() }, slow.taken.toByteArray())
        assertTrue(slow.closed)
    }

    @Test fun tooMuchWaitingIsRefused() {
        val slow = Slow()
        val pipe = VoicePipe(slow, limit = 10)
        assertTrue(pipe.offer(ByteArray(2), 2))
        assertTrue(slow.asked.await(5, TimeUnit.SECONDS)) // The first piece is with the writer.
        repeat(5) { assertTrue(pipe.offer(ByteArray(2), 2)) }
        assertFalse(pipe.offer(ByteArray(2), 2))
        pipe.abort()
        slow.open.countDown()
        assertTrue(pipe.join(5_000))
        assertTrue(slow.taken.size() <= 2)
    }

    @Test fun aReaderThatIsGoneEndsTheWriter() {
        val pipe = VoicePipe(object : OutputStream() {
            override fun write(b: Int) = throw IOException("broken pipe")
            override fun write(b: ByteArray, off: Int, len: Int) = throw IOException("broken pipe")
        })
        pipe.offer(ByteArray(2), 2)
        assertTrue(pipe.join(5_000))
        assertEquals("later sound goes nowhere", true, pipe.offer(ByteArray(2), 2))
    }
}
