package app.neptype.keyboard.core

import app.neptype.keyboard.core.VoiceDictationNotes as Notes
import org.junit.Assert.assertEquals
import org.junit.Test

class VoiceDictationNotesTest {
    private fun record(id: Int) = Notes.FIELDS.associateWith { "$it $id" }

    @Test fun notesAreKeptWholeAndTheOldestGoFirst() {
        var waiting = ""
        for (i in 1..Notes.LIMIT + 5) waiting = Notes.adding(record(i), waiting)
        val kept = Notes.parse(waiting)
        assertEquals(Notes.LIMIT, kept.size)
        assertEquals(record(6), kept.first())
        assertEquals(record(Notes.LIMIT + 5), kept.last())
        assertEquals("damaged lines are left out", listOf(record(1)), Notes.parse("x|y\n" + Notes.adding(record(1), "")))
        assertEquals(emptyList<Any>(), Notes.parse(""))
    }

    /** A number on the edge of two ranges is in the higher one. */
    @Test fun ranges() {
        assertEquals(listOf("0", "1", "2-5", "2-5", "6-20", "6-20", "21+"), listOf(0, 1, 2, 5, 6, 20, 21).map(Notes::phrases))
        assertEquals(listOf("0", "1-3", "1-3", "4-10", "11-30", "31+"), listOf(0, 1, 3, 4, 11, 31).map(Notes::words))
        assertEquals(listOf("0-2", "0-2", "2-5", "5-15", "15-60", "60+"), listOf(0L, 1_999, 2_000, 5_000, 15_000, 60_000).map(Notes::speechSeconds))
        assertEquals(listOf("none", "under 0.5 s", "0.5-1.5 s", "over 1.5 s"), listOf(null, 499L, 500, 1_500).map(Notes::wait))
        assertEquals(listOf("not a first use", "under 2 s", "2-4 s", "over 4 s"), listOf(null, 1_999L, 2_000, 4_000).map(Notes::load))
        assertEquals(listOf("0", "1-10%", "1-10%", "11-30%", "31-60%", "over 60%", "over 60%"),
            listOf(0, 1, 100, 110, 310, 601, 1_000).map { Notes.editedShare(it, 1_000) })
        assertEquals(listOf("none", "loanwords", "digits", "both"),
            listOf(false to false, true to false, false to true, true to true).map { Notes.rules(it.first, it.second) })
        assertEquals(listOf("none", "-1", "-8", "none", "none"), listOf(0, -1, -8, -9, 4).map(Notes::errorCode))
    }
}
