package app.neptype.keyboard.ime

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Every state the top bar can show, with the controls each one must draw, at every bar size. */
class BarCatalogueTest {
    private class Fixture(val name: String, val inputs: BarInputs, vararg slots: String) {
        val slots = slots.toList()
        val state = BarStateComposer.compose(inputs)
    }

    private fun words(
        vararg values: String, total: Int = values.size, emoji: String? = null,
        source: SuggestionSource? = null, typed: Int? = null,
    ) = SuggestionInput(
        values.mapIndexed { i, value ->
            BarSuggestion(value, selected = i == (if (values.size == 1) 0 else 1), original = values.size > 1 && i == 0,
                typed = if (i == 2) typed else null)
        },
        total, emoji, source,
    )

    private val idle = BarInputs(literal = false, modeShort = "ने+EN", modeFull = "Nepali + EN", composingActive = false)
    private val english = idle.copy(modeShort = "EN", modeFull = "English")
    private val typing = idle.copy(composingActive = true)
    private val correction = SuggestionSource.PendingCorrection

    private val fixtures = listOf(
        Fixture("covered by a panel", idle.copy(barCovered = true, pastePreview = "x")),
        Fixture("covered, with all suggestions open", typing.copy(barCovered = true, allSuggestionsPanelOpen = true, composing = words("क"))),
        Fixture("literal field", idle.copy(literal = true, pastePreview = "x", updateAvailable = true), "literal"),
        Fixture("idle", idle, "mode", "settings"),
        Fixture("idle, All Nepali", idle.copy(modeShort = "ने", modeFull = "All Nepali"), "mode", "settings"),
        Fixture("idle, English", english, "mode", "settings"),
        Fixture("idle, update waiting", idle.copy(updateAvailable = true), "mode", "settings"),
        Fixture("paste", idle.copy(pastePreview = "copied"), "mode", "paste", "settings"),
        Fixture("paste, long", idle.copy(pastePreview = "नमस्ते, आज office जान्छु भनेको थियो"), "mode", "paste", "settings"),
        Fixture("paste, masked", idle.copy(pastePreview = PasteOffer.MASK, pasteSensitive = true), "mode", "paste", "settings"),
        Fixture("typing, one choice", typing.copy(composing = words("घर")), "mode", "word", "none"),
        Fixture("typing, two and emoji", typing.copy(composing = words("ghar", "घर", emoji = "🏠")), "mode", "word", "word", "emoji", "overflow"),
        Fixture("typing, three", typing.copy(composing = words("ram", "राम", "राम्", total = 6, typed = 2)), "mode", "word", "word", "word", "overflow"),
        Fixture("typing, three and emoji", typing.copy(composing = words("khusi", "खुसी", "खुशी", total = 5, emoji = "😊")),
            "mode", "word", "word", "word", "emoji", "overflow"),
        Fixture("typing, all suggestions open", typing.copy(composing = words("ram", "राम", "राम्", total = 6), allSuggestionsPanelOpen = true),
            "mode", "word", "word", "word", "overflow"),
        Fixture("Nepali + EN correction", typing.copy(composing = words("teh", "the", "तेह", emoji = "x", source = correction), pastePreview = "x"),
            "mode", "word", "word", "word", "overflow"),
        Fixture("swiped word", english.copy(swipe = words("world", "works")), "mode", "word", "word", "overflow"),
        Fixture("full stop", idle.copy(fullStop = words("।", "."), pastePreview = "x"), "mode", "word", "word", "settings"),
        Fixture("finished word", idle.copy(caretWord = words("राम", "राम्", "राग", total = 5)), "mode", "word", "word", "word", "overflow"),
        Fixture("English", english.copy(english = words("offic", "office", "official", total = 3)), "mode", "word", "word", "word", "overflow"),
        Fixture("English and emoji", english.copy(english = words("dog", "doggy", "doge", total = 3, emoji = "🐶")),
            "mode", "word", "word", "word", "emoji", "overflow"),
        Fixture("English correction", english.copy(composingActive = true, english = words("teh", "the", "ten", emoji = "x", source = correction)),
            "mode", "word", "word", "word", "overflow"),
        Fixture("undo a correction", english.copy(autoCorrectRestore = "teh", emojiOnly = "x", pastePreview = "x"), "mode", "restore", "settings"),
        Fixture("undo a tap", idle.copy(manualRestore = words("राम", "ram")), "mode", "word", "word", "settings"),
        Fixture("emoji only", english.copy(emojiOnly = "😊", pastePreview = "x"), "mode", "emoji", "settings"),
        Fixture("undo typing", idle.copy(undoRedo = BarContent.UndoRedo(true, false), pastePreview = "x"), "mode", "undo", "(redo)", "settings"),
        Fixture("redo typing", english.copy(undoRedo = BarContent.UndoRedo(false, true)), "mode", "(undo)", "redo", "settings"),
        Fixture("undo and redo after a tap", idle.copy(undoRedo = BarContent.UndoRedo(true, true), undoRedoStays = true,
            caretWord = words("राम", "राम्"), emojiOnly = "x"), "mode", "undo", "redo", "settings"),
        Fixture("undo a dictated phrase", idle.copy(voiceRestore = true, pastePreview = "x"), "mode", "voiceRestore", "settings"),
    )

    private val metrics = BarMetrics(
        sideInset = 6.5f, rightSlotWidth = 44f, modePadding = 10f, modeArrowGap = 4f, modeArrowSize = 14f,
        emojiSlotWidth = 44f, pasteVerticalInset = 6f, pastePadding = 10f, pasteIconSize = 18f, pasteIconGap = 6f,
        restoreSideMargin = 6f, restoreEdgePadding = 10f, restoreIconSize = 18f, restoreIconGap = 8f,
        minWordCell = 56f,
    )

    private fun layout(state: BarState, width: Float, height: Float) =
        BarLayout.compute(state, width, height, metrics) { text, _ -> text.length * 8f }

    private fun kind(slot: BarSlot) = when (slot) {
        is BarSlot.Mode -> "mode"
        is BarSlot.StaticLabel -> "literal"
        is BarSlot.Suggestion -> "word"
        is BarSlot.Emoji -> "emoji"
        is BarSlot.Overflow -> "overflow"
        is BarSlot.Settings -> "settings"
        is BarSlot.Restore -> "restore"
        is BarSlot.VoiceRestore -> "voiceRestore"
        is BarSlot.Mic -> "mic"
        is BarSlot.Paste -> "paste"
        is BarSlot.History -> slot.key.let { if (slot.enabled) it else "($it)" }
    }

    /** Runs [check] for every state at every bar height, on narrow, usual and wide screens. */
    private fun everywhere(check: (Fixture, BarLayout, Float, String) -> Unit) {
        for (height in listOf(36f, 44f)) for (width in listOf(320f, 360f, 411f, 800f)) for (fixture in fixtures) {
            check(fixture, layout(fixture.state, width, height), width, "${fixture.name}, $width x $height")
        }
    }

    @Test
    fun everyStateDrawsItsControlsInOrder() = everywhere { fixture, layout, _, where ->
        assertEquals(where, fixture.slots.filter { it != "none" }, layout.slots.map(::kind))
        assertEquals(where, layout.slots.size, layout.slots.map { it.key }.toSet().size)
        assertEquals(where, fixture.slots.isNotEmpty(), fixture.state.visible)
    }

    @Test
    fun controlsNeverOverlapAndTheEndsStayPut() = everywhere { fixture, layout, width, where ->
        layout.slots.zipWithNext { a, b -> assertTrue(where, a.bounds.right <= b.bounds.left + 0.01f) }
        for (slot in layout.slots) {
            assertTrue(where, slot.bounds.left >= 0f && slot.bounds.right <= width)
            // What is tapped is what is drawn and read aloud.
            if (slot.action != null) assertEquals(where, slot, layout.slotAt(slot.bounds.centerX, slot.bounds.centerY))
        }
        val mode = layout.slots.filterIsInstance<BarSlot.Mode>().singleOrNull() ?: return@everywhere
        assertEquals(where, 6.5f, mode.bounds.left, 0.01f)
        // The right area is kept for the arrow or gear even when neither shows.
        val right = width - 6.5f - 44f
        val end = layout.slots.lastOrNull { it is BarSlot.Settings || it is BarSlot.Overflow }
        if (end != null) assertEquals(where, right, end.bounds.left, 0.01f)
        assertTrue(where, layout.slots.filter { it !== end }.all { it.bounds.right <= right + 0.01f })
    }

    @Test
    fun labelsSayWhatEachControlDoes() = everywhere { fixture, layout, _, where ->
        for (slot in layout.slots) when (slot) {
            is BarSlot.Mode -> assertEquals(where, "Typing mode, ${fixture.inputs.modeFull}", slot.label)
            is BarSlot.StaticLabel -> { assertEquals(where, "English", slot.label); assertNull(where, slot.action) }
            // Never the copied text, however it is shown.
            is BarSlot.Paste -> assertEquals(where, "Paste copied text", slot.label)
            is BarSlot.Restore -> assertEquals(where, "Restore teh", slot.label)
            is BarSlot.VoiceRestore -> {
                assertEquals(where, "Restore what you said", slot.label)
                assertTrue(where, slot.display == slot.label || slot.display == "Restore")
            }
            is BarSlot.History -> {
                assertEquals(where, if (slot.undo) "Undo" else "Redo", slot.label)
                assertEquals(where, if (!slot.enabled) null else if (slot.undo) BarAction.UndoTap else BarAction.RedoTap, slot.action)
                assertEquals(where, 44f, slot.bounds.width, 0.01f)
            }
            is BarSlot.Mic -> error("The mic key shows without voice typing: $where")
            is BarSlot.Emoji -> assertEquals(where, "Replace with emoji ${slot.emoji}", slot.label)
            is BarSlot.Settings -> {
                assertEquals(where, fixture.inputs.updateAvailable, slot.updateAvailable)
                assertEquals(where, if (slot.updateAvailable) "Keyboard settings, update available" else "Keyboard settings", slot.label)
            }
            is BarSlot.Overflow -> assertEquals(where, fixture.inputs.allSuggestionsPanelOpen, slot.open)
            is BarSlot.Suggestion -> {
                val verb = if (slot.item.original) "Keep" else if (slot.item.typed != null) "Complete as" else "Choose"
                assertEquals(where, "$verb ${slot.item.value}" + if (slot.item.selected) ", selected" else "", slot.label)
                assertEquals(where, BarAction.SuggestionTap(slot.item.value), slot.action)
            }
        }
    }

    @Test
    fun corrections_neverShowAnEmojiOrPaste() {
        for (name in listOf("Nepali + EN correction", "English correction", "undo a correction")) {
            val slots = layout(fixtures.single { it.name == name }.state, 411f, 44f).slots
            assertFalse(name, slots.any { it is BarSlot.Emoji || it is BarSlot.Paste })
        }
    }

    // MARK: With the mic key

    private fun micLayout(fixture: Fixture, width: Float, height: Float) =
        layout(BarStateComposer.compose(fixture.inputs.copy(micAvailable = true)), width, height)

    @Test
    fun micKey_staysAtTheFarRightInEveryState() = everywhere { fixture, without, width, where ->
        val layout = micLayout(fixture, width, without.slots.firstOrNull()?.bounds?.bottom ?: 44f)
        val mic = layout.slots.filterIsInstance<BarSlot.Mic>()
        if (fixture.inputs.literal || fixture.inputs.barCovered) {
            assertEquals(where, without.slots, layout.slots)
            return@everywhere
        }
        assertEquals(where, BarBounds(width - 50.5f, 0f, width - 6.5f, without.slots[0].bounds.bottom), mic.single().bounds)
        assertEquals(where, "Voice typing, Beta", mic.single().label)
        assertEquals(where, BarAction.MicTap, mic.single().action)
        layout.slots.zipWithNext { a, b -> assertTrue(where, a.bounds.right <= b.bounds.left + 0.01f) }
        for (slot in layout.slots) if (slot.action != null) assertEquals(where, slot, layout.slotAt(slot.bounds.centerX, slot.bounds.centerY))
        // The gear or arrow is right beside it, and its place is kept when neither shows.
        layout.slots.singleOrNull { it is BarSlot.Settings || it is BarSlot.Overflow }?.let {
            assertEquals(where, mic.single().bounds.left, it.bounds.right, 0.01f)
            assertEquals(where, 44f, it.bounds.width, 0.01f)
        }
        // Everything else is still there. Only the emoji beside three words may be left out.
        val expected = without.slots.map(::kind) + "mic"
        val narrow = width < 387f && layout.slots.count { it is BarSlot.Suggestion } == 3
        assertEquals(where, if (narrow) expected - "emoji" else expected, layout.slots.map(::kind))
    }
}
