package app.neptype.keyboard.voice

import android.media.AudioFormat
import android.media.MediaRecorder
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class VoiceCaptureConfigTest {
    @Test fun theMicrophoneGivesWhatTheVoiceLibraryTakes() {
        assertEquals(MediaRecorder.AudioSource.VOICE_RECOGNITION, MicCapture.SOURCE)
        assertEquals(16_000, MicCapture.RATE)
        assertEquals(AudioFormat.CHANNEL_IN_MONO, MicCapture.CHANNEL)
        assertEquals(AudioFormat.ENCODING_PCM_16BIT, MicCapture.ENCODING)
        assertEquals("100 ms", MicCapture.RATE / 10 * 2, MicCapture.CHUNK)
        assertEquals(DictationLoop.RATE, MicCapture.RATE)
        assertEquals(DictationLoop.CHUNK, MicCapture.CHUNK)
    }

    @Test fun louderSoundIsAHigherLevel() {
        fun tone(value: Int) = ByteArray(200) { (if (it % 2 == 0) value else value shr 8).toByte() }
        val levels = listOf(0, 100, 1_000, 10_000, -30_000).map { MicCapture.level(tone(it), 200) }
        assertEquals(levels.sorted(), levels)
        assertEquals(0f, levels.first())
        assertTrue(levels.last() <= 1f && levels[1] < levels[2])
    }
}
