package app.neptype.keyboard.ime

import app.neptype.keyboard.core.TypingLanguage
import app.neptype.keyboard.ime.VoiceAvailability.Reason
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class VoiceAvailabilityTest {
    private val device = VoiceDevice(turnedOn = true, realLibrary = true, model = true, microphone = true, lowMemory = false)
    private val fine = VoiceFacts(
        switchedOn = true, device = device, unlocked = true, screenLocked = false, literalField = false,
        imeOptions = null, language = TypingLanguage.NEPALI, loadFailed = false,
    )

    /** Each change makes voice typing unavailable for one reason, in the order they are checked. */
    private val reasons = listOf<Pair<Reason, (VoiceFacts) -> VoiceFacts>>(
        Reason.SWITCHED_OFF to { it.copy(switchedOn = false) },
        Reason.NOT_BUILT to { it.copy(device = it.device.copy(turnedOn = false)) },
        Reason.NO_MICROPHONE to { it.copy(device = it.device.copy(microphone = false)) },
        Reason.LOW_MEMORY to { it.copy(device = it.device.copy(lowMemory = true)) },
        Reason.NOT_UNLOCKED to { it.copy(unlocked = false) },
        Reason.SCREEN_LOCKED to { it.copy(screenLocked = true) },
        Reason.LITERAL_FIELD to { it.copy(literalField = true) },
        Reason.HOST_OPTED_OUT to { it.copy(imeOptions = "nm") },
        Reason.ENGLISH to { it.copy(language = TypingLanguage.ENGLISH) },
        Reason.LOAD_FAILED to { it.copy(loadFailed = true) },
    )

    @Test
    fun bothNepaliModesOfferIt() {
        assertNull(VoiceAvailability.reason(fine))
        assertNull(VoiceAvailability.reason(fine.copy(language = TypingLanguage.ALL_NEPALI)))
    }

    @Test
    fun eachReasonAloneAndTheFirstOfSeveral() {
        assertEquals(Reason.entries, reasons.map { it.first })
        for ((i, entry) in reasons.withIndex()) {
            assertEquals(entry.first, VoiceAvailability.reason(entry.second(fine)))
            val rest = reasons.drop(i).fold(fine) { facts, (_, change) -> change(facts) }
            assertEquals(entry.first, VoiceAvailability.reason(rest))
        }
    }

    @Test
    fun buildNeedsTheSwitchTheLibraryAndTheModel() {
        for (missing in listOf(device.copy(turnedOn = false), device.copy(realLibrary = false), device.copy(model = false))) {
            assertEquals(Reason.NOT_BUILT, VoiceAvailability.reason(fine.copy(device = missing)))
            assertFalse(missing.offered)
        }
        assertTrue(device.offered)
        assertFalse(device.copy(lowMemory = true).offered)
        assertFalse(device.copy(microphone = false).offered)
    }

    @Test
    fun hostOptions() {
        val gboard = "com.google.android.inputmethod.latin.noMicrophoneKey"
        for (value in listOf("nm", "a,nm", " nm , b", gboard, "x,$gboard")) assertTrue(value, VoiceAvailability.hostOptsOut(value))
        for (value in listOf(null, "", "nmx", "neptype", "com.example.nm")) assertFalse("$value", VoiceAvailability.hostOptsOut(value))
    }

    @Test
    fun memoryFloorIsTwoAndAHalfGiB() {
        val floor = 2_684_354_560L
        assertTrue(VoiceAvailability.lowMemory(false, floor - 1))
        assertFalse(VoiceAvailability.lowMemory(false, floor))
        assertTrue(VoiceAvailability.lowMemory(true, 8L shl 30))
    }
}
