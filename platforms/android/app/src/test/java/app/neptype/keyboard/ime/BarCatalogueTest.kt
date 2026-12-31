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
        minWordCell = 56f, shortcutGap = 2f, shortcutPlace = 12f,
    )

    private fun layout(state: BarState, width: Float, height: Float, scroll: Float = 0f) =
        BarLayout.compute(state, width, height, metrics, scroll) { text, _ -> text.length * 8f }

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
        is BarSlot.Shortcut -> "shortcut"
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
            is BarSlot.Shortcut -> error("Shortcuts show without any saved: $where")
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

    // MARK: With shortcuts

    private val saved = listOf("eSewa", "मिति") + List(18) { "नमस्ते $it" }
    private fun withShortcuts(inputs: BarInputs, labels: List<String> = saved) =
        BarStateComposer.compose(inputs.copy(shortcutsAllowed = true, shortcuts = labels, shortcutsVersion = 3))

    @Test
    fun shortcuts_takeOnlyTheRoomThatEmptyAndUndoLeave() = everywhere { fixture, without, width, where ->
        val height = without.slots.firstOrNull()?.bounds?.bottom ?: 44f
        val room = fixture.inputs.literal || fixture.state.visible &&
            (fixture.state.content == BarContent.Empty || fixture.state.content is BarContent.UndoRedo)
        val state = withShortcuts(fixture.inputs)
        assertEquals(where, if (room) saved else emptyList<String>(), state.shortcuts)
        val layout = layout(state, width, height)
        if (room) assertEquals(where, saved.size, layout.slots.count { it is BarSlot.Shortcut })
        // Every other state is drawn exactly as it is without them.
        else assertEquals(where, without.slots, layout.slots)
        // Nothing saved, or a field that may not have them.
        for (none in listOf(withShortcuts(fixture.inputs, emptyList()), BarStateComposer.compose(fixture.inputs.copy(shortcuts = saved)))) {
            assertEquals(where, without.slots, layout(none, width, height).slots)
        }
    }

    @Test
    fun shortcuts_waitForTheUnfinishedWord() {
        assertTrue(withShortcuts(typing).shortcuts.isEmpty())
        assertTrue(withShortcuts(typing.copy(undoRedo = BarContent.UndoRedo(true, false))).shortcuts.isEmpty())
        assertEquals(saved, withShortcuts(idle).shortcuts)
        assertTrue(withShortcuts(idle).hidden().shortcuts.isEmpty())
    }

    @Test
    fun shortcuts_comeAfterUndoAndBeforeTheGearAndMic() {
        val state = withShortcuts(idle.copy(micAvailable = true, undoRedo = BarContent.UndoRedo(true, false)), listOf("Ram", "मिति"))
        for (width in listOf(320f, 360f, 411f)) {
            val slots = layout(state, width, 44f).slots
            assertEquals(listOf("mode", "undo", "(redo)", "shortcut", "shortcut", "settings", "mic"), slots.map(::kind))
            assertEquals(slots[0].bounds.right, slots[1].bounds.left, 0.01f)
            assertEquals(slots[2].bounds.right, slots[3].bounds.left, 0.01f)
        }
        val literal = layout(withShortcuts(idle.copy(literal = true, micAvailable = true), listOf("Ram")), 360f, 44f).slots
        assertEquals(listOf("literal", "shortcut"), literal.map(::kind))
        assertEquals(16.5f, literal[0].bounds.left, 0.01f)
    }

    @Test
    fun shortcuts_neverOverlapAndTheLastCanBeReached() {
        for (undo in listOf(true, false)) for (literal in listOf(false, true)) for (width in listOf(320f, 360f, 411f)) {
            val where = "undo $undo, literal $literal, $width"
            val state = withShortcuts(idle.copy(literal = literal, micAvailable = true, undoRedo = if (undo) BarContent.UndoRedo(true, true) else null))
            val strip = layout(state, width, 44f).shortcutStrip!!
            assertTrue(where, strip.bounds.width >= 44f && strip.maxScroll > 0f)
            for (scroll in listOf(-50f, 0f, 37f, strip.maxScroll / 2f, strip.maxScroll, strip.maxScroll + 500f)) {
                val slots = layout(state, width, 44f, scroll).slots
                val shortcuts = slots.filterIsInstance<BarSlot.Shortcut>()
                assertEquals(where, saved.indices.toList(), shortcuts.map { it.index })
                slots.zipWithNext { a, b -> assertTrue(where, a.bounds.right <= b.bounds.left + 0.01f) }
                for (slot in slots - shortcuts.toSet()) assertTrue(where, slot.bounds.right <= strip.bounds.left + 0.01f || slot.bounds.left >= strip.bounds.right - 0.01f)
                for (slot in shortcuts) {
                    assertTrue(where, slot.pill.width + 4f >= 44f - 0.01f)
                    assertEquals(where, 44f, slot.bounds.height, 0f)
                    assertTrue(where, slot.bounds.left >= strip.bounds.left && slot.bounds.right <= strip.bounds.right)
                    // A screen reader always has a place for it, inside the strip.
                    assertTrue(where, slot.place.width >= 12f - 0.01f && slot.place.left >= strip.bounds.left - 0.01f && slot.place.right <= strip.bounds.right + 0.01f)
                    assertEquals(where, "Shortcut, ${saved[slot.index]}", slot.label)
                    assertEquals(where, BarAction.ShortcutTap(3, slot.index), slot.action)
                }
            }
            assertTrue(where, layout(state, width, 44f, 0f).slots.filterIsInstance<BarSlot.Shortcut>().first().bounds.width >= 44f - 0.01f)
            val last = layout(state, width, 44f, strip.maxScroll).slots.filterIsInstance<BarSlot.Shortcut>().last()
            assertEquals(where, strip.bounds.right, last.pill.right + 2f, 0.1f)
            assertTrue(where, last.bounds.width >= 44f - 0.1f)
            val scrolled = layout(state, width, 44f, strip.maxScroll)
            assertEquals(where, last, scrolled.slotAt(last.bounds.centerX, 22f))
        }
    }

    @Test
    fun shortcuts_thatFitDoNotScroll() {
        val strip = layout(withShortcuts(idle, listOf("Ram")), 360f, 44f).shortcutStrip!!
        assertEquals(0f, strip.maxScroll, 0f)
    }

    @Test
    fun shortcuts_needRoomForOne() {
        val undo = withShortcuts(idle.copy(undoRedo = BarContent.UndoRedo(true, true)), listOf("Ram"))
        // The mode chip, Undo, Redo and the gear leave the rest.
        val strip = layout(undo, 411f, 44f).shortcutStrip!!
        val taken = 411f - strip.bounds.width
        assertEquals(1, layout(undo, taken + 44.5f, 44f).slots.count { it is BarSlot.Shortcut })
        val narrow = layout(undo, taken + 43.5f, 44f)
        assertNull(narrow.shortcutStrip)
        assertTrue(narrow.slots.none { it is BarSlot.Shortcut })
    }

    @Test
    fun aLongLabelIsShortenedBetweenWholeLetters() {
        val label = "क्षेत्रीक्षेत्री"
        val state = withShortcuts(idle.copy(micAvailable = true, undoRedo = BarContent.UndoRedo(true, true)), listOf(label))
        val slot = layout(state, 320f, 44f).slots.filterIsInstance<BarSlot.Shortcut>().single()
        assertTrue(slot.display, slot.display != label)
        val kept = slot.display.removeSuffix("…")
        assertTrue(slot.display, kept.isNotEmpty() && label.startsWith(kept) && PasteOffer.isLetterBoundary(label, kept.length))
        assertEquals("Shortcut, $label", slot.label)
    }

    @Test
    fun aDragFromTheShortcutsScrollsAndTapsNothing() {
        val layout = layout(withShortcuts(idle), 360f, 44f)
        val slot = layout.slots.filterIsInstance<BarSlot.Shortcut>().first()
        val x = slot.bounds.centerX
        val touch = BarTouchTracker()
        touch.down(slot, inSuggestionArea = false, x = x, inShortcuts = true)
        assertEquals(0f, touch.scroll(x - 5f, slop = 8f), 0f)
        assertEquals(slot.key, touch.pressedKey)
        assertEquals(20f, touch.scroll(x - 20f, slop = 8f), 0.01f)
        assertTrue(touch.scrolling)
        assertNull(touch.pressedKey)
        // Back to where it began is still not a tap.
        assertEquals(-20f, touch.scroll(x, slop = 8f), 0.01f)
        assertNull(touch.up(x, slot))

        val tap = BarTouchTracker()
        tap.down(slot, inSuggestionArea = false, x = x, inShortcuts = true)
        tap.scroll(x + 4f, slop = 8f)
        assertEquals(slot, tap.up(x + 4f, slot))

        val other = BarTouchTracker()
        other.down(layout.slots.first(), inSuggestionArea = false, x = 10f)
        assertEquals(0f, other.scroll(60f, slop = 8f), 0f)
        assertFalse(other.scrolling)
    }
}
