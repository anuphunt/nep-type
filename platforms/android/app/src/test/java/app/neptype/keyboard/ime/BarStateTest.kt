package app.neptype.keyboard.ime

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class BarStateTest {
    private fun suggestion(value: String, selected: Boolean = false, original: Boolean = false, typed: Int? = null) =
        SuggestionInput(listOf(BarSuggestion(value, selected, original, typed)), totalCount = 1)

    private fun base(update: Boolean = false, covered: Boolean = false) = BarInputs(
        literal = false,
        modeShort = "ने+EN",
        modeFull = "Nepali + EN",
        composingActive = false,
        updateAvailable = update,
        barCovered = covered,
    )

    @Test
    fun contentPrecedencePicksExactlyOneSourceInOrder() {
        val composing = suggestion("क", selected = true)
        val fullStop = suggestion("।", selected = true)
        val caret = suggestion("घर", selected = true)
        val english = suggestion("the", selected = true)
        val manual = suggestion("goi", selected = true)
        val paste = BarInputs(
            literal = false, modeShort = "EN", modeFull = "English", composingActive = false,
            pastePreview = "balance", pasteSensitive = false,
        )

        // Lowest priority shows only when nothing above it is available.
        assertEquals(
            "क",
            (BarStateComposer.compose(base().copy(
                composing = composing, fullStop = fullStop, caretWord = caret,
                english = english, manualRestore = manual, autoCorrectRestore = null, pastePreview = "x",
            )).content as BarContent.Suggestions).items.single().value,
        )
        assertEquals(
            "।",
            (BarStateComposer.compose(base().copy(
                fullStop = fullStop, caretWord = caret, english = english, manualRestore = manual, pastePreview = "x",
            )).content as BarContent.Suggestions).items.single().value,
        )
        assertEquals(
            "घर",
            (BarStateComposer.compose(base().copy(
                caretWord = caret, english = english, manualRestore = manual, pastePreview = "x",
            )).content as BarContent.Suggestions).items.single().value,
        )
        assertEquals(
            "the",
            (BarStateComposer.compose(base().copy(
                english = english, manualRestore = manual, pastePreview = "x",
            )).content as BarContent.Suggestions).items.single().value,
        )
        assertEquals(BarContent.Restore("teh"), BarStateComposer.compose(base().copy(
            autoCorrectRestore = "teh", manualRestore = manual, pastePreview = "x",
        )).content)
        assertEquals(
            "goi",
            (BarStateComposer.compose(base().copy(
                manualRestore = manual, pastePreview = "x",
            )).content as BarContent.Suggestions).items.single().value,
        )
        assertEquals(BarContent.EmojiOnly("🐶"),
            BarStateComposer.compose(base().copy(emojiOnly = "🐶", pastePreview = "x")).content)
        assertEquals(BarContent.Paste("balance", false), BarStateComposer.compose(paste).content)
        assertEquals(BarContent.Empty, BarStateComposer.compose(base()).content)
    }

    @Test
    fun undoAndRedoComeAfterEverythingAboutAWordAndBeforePaste() {
        val both = BarContent.UndoRedo(canUndo = true, canRedo = true)
        val waiting = base().copy(undoRedo = both, pastePreview = "x")
        assertEquals(both, BarStateComposer.compose(waiting).content)
        assertTrue(BarStateComposer.compose(waiting).settingsEnabled)
        val word = suggestion("राम", selected = true)
        for (busy in listOf(
            waiting.copy(composing = word), waiting.copy(swipe = word), waiting.copy(fullStop = word), waiting.copy(caretWord = word),
            waiting.copy(english = word), waiting.copy(manualRestore = word), waiting.copy(autoCorrectRestore = "teh"),
            waiting.copy(voiceRestore = true), waiting.copy(emojiOnly = "🐶"), waiting.copy(literal = true), waiting.copy(barCovered = true),
        )) assertFalse("$busy", BarStateComposer.compose(busy).content is BarContent.UndoRedo)

        // After a tap on them they stay in place of what the word at the cursor offers, not of a word being typed.
        val tapped = waiting.copy(undoRedoStays = true)
        for (offer in listOf(tapped.copy(caretWord = word), tapped.copy(english = word), tapped.copy(fullStop = word), tapped.copy(emojiOnly = "🐶")))
            assertEquals(both, BarStateComposer.compose(offer).content)
        assertTrue(BarStateComposer.compose(tapped.copy(composing = word)).content is BarContent.Suggestions)
        // Nothing to undo or redo reserves nothing.
        assertEquals(BarContent.Empty, BarStateComposer.compose(base().copy(undoRedoStays = true)).content)
    }

    @Test
    fun swipeOwnsTheBarWhileActive() {
        val swipe = SuggestionInput(
            listOf(BarSuggestion("world", true, false), BarSuggestion("works", false, false)),
            totalCount = 2,
        )
        val state = BarStateComposer.compose(base().copy(
            swipe = swipe,
            fullStop = suggestion("।", selected = true),
            caretWord = suggestion("घर", selected = true),
            english = suggestion("the", selected = true),
            manualRestore = suggestion("goi", selected = true),
            autoCorrectRestore = "teh",
        ))
        val content = state.content as BarContent.Suggestions
        assertEquals(SuggestionSource.Swipe, content.source)
        assertEquals(listOf("world", "works"), content.items.map { it.value })
        assertTrue(content.overflow)
        assertTrue(state.settingsEnabled)
    }

    @Test
    fun literalAndHiddenStatesAndSettingsAreDerivedByComposer() {
        val literal = BarStateComposer.compose(base().copy(literal = true))
        assertEquals(BarMode.Static("English"), literal.mode)
        assertEquals(BarContent.Empty, literal.content)
        assertFalse(literal.settingsEnabled)
        assertTrue(literal.visible)

        val hidden = BarStateComposer.compose(base(covered = true))
        assertFalse(hidden.visible)
        assertEquals(BarContent.Empty, hidden.content)

        // Composing or Auto-correct's owned English word blocks settings; idle/paste allow it.
        assertFalse(BarStateComposer.settingsAvailable(literal = false, composingActive = true))
        assertTrue(BarStateComposer.settingsAvailable(literal = false, composingActive = false))
        assertFalse(BarStateComposer.settingsAvailable(literal = true, composingActive = false))

        val idle = BarStateComposer.compose(base(update = true))
        assertTrue(idle.settingsEnabled)
        assertTrue(idle.updateAvailable)

        val pendingInput = SuggestionInput(
            listOf(BarSuggestion("teh", false, true), BarSuggestion("the", true, false)),
            totalCount = 2, source = SuggestionSource.PendingCorrection,
        )
        val pending = BarStateComposer.compose(base().copy(
            composingActive = true, english = pendingInput,
        ))
        assertFalse(pending.settingsEnabled)
        val content = pending.content as BarContent.Suggestions
        assertEquals(SuggestionSource.PendingCorrection, content.source)
        assertTrue(content.overflow)
        assertNull(content.emoji)
    }

    @Test
    fun overflowAndEmojiFlagsFollowTheSource() {
        val englishWithEmoji = SuggestionInput(
            listOf(BarSuggestion("dog", false, true), BarSuggestion("doggy", true, false)),
            totalCount = 2, emoji = "🐶",
        )
        val english = BarStateComposer.compose(base().copy(english = englishWithEmoji)).content as BarContent.Suggestions
        assertTrue(english.overflow)
        assertEquals("🐶", english.emoji)

        val fullStop = BarStateComposer.compose(base().copy(
            fullStop = SuggestionInput(listOf(BarSuggestion("।", true, false), BarSuggestion(".", false, false)), totalCount = 2, emoji = "x"),
        )).content as BarContent.Suggestions
        assertFalse(fullStop.overflow)
        assertNull(fullStop.emoji)
        assertFalse(fullStop.panelOpen)

        val pending = BarStateComposer.compose(base().copy(
            composingActive = true,
            composing = SuggestionInput(
                listOf(BarSuggestion("teh", false, true), BarSuggestion("the", true, false)),
                totalCount = 2, source = SuggestionSource.PendingCorrection, emoji = "🐶",
            ),
        )).content as BarContent.Suggestions
        assertTrue(pending.overflow)
        assertNull(pending.emoji)

        val panel = BarStateComposer.compose(base().copy(
            composing = suggestion("क"), allSuggestionsPanelOpen = true,
        )).content as BarContent.Suggestions
        assertTrue(panel.overflow)
        assertTrue(panel.panelOpen)
    }

    private val metrics = BarMetrics(
        sideInset = 6.5f, rightSlotWidth = 44f, modePadding = 10f, modeArrowGap = 4f, modeArrowSize = 14f,
        emojiSlotWidth = 44f, pasteVerticalInset = 6f, pastePadding = 10f, pasteIconSize = 18f, pasteIconGap = 6f,
        restoreSideMargin = 6f, restoreEdgePadding = 10f, restoreIconSize = 18f, restoreIconGap = 8f,
        minWordCell = 56f, shortcutGap = 2f, shortcutPlace = 12f,
    )
    private val measure: (String, BarTextStyle) -> Float = { value, style ->
        val scale = when (style) {
            BarTextStyle.ModeChip, BarTextStyle.PastePreview, BarTextStyle.Shortcut -> 8f
            BarTextStyle.Literal, BarTextStyle.RestoreWord -> 9f
            BarTextStyle.Suggestion -> 10f
        }
        value.length * scale
    }

    private fun layout(state: BarState, width: Float = 411f, height: Float = 44f) =
        BarLayout.compute(state, width, height, metrics, measure = measure)

    private fun suggestions(vararg values: String, source: SuggestionSource = SuggestionSource.Composing, emoji: String? = null, overflow: Boolean = false) =
        BarState(
            visible = true,
            mode = BarMode.Switchable("EN", "English"),
            content = BarContent.Suggestions(
                source = source,
                items = values.mapIndexed { i, v -> BarSuggestion(v, selected = values.size == 1 || i == 1, original = i == 0) },
                overflow = overflow,
                panelOpen = false,
                emoji = emoji,
                totalCount = maxOf(values.size, if (overflow) 5 else values.size),
            ),
            _settingsEnabled = true,
            updateAvailable = false,
        )

    @Test
    fun singleSuggestionUsesMiddleCellAndEmptyCellsStillPage() {
        val state = suggestions("राम")
        val layout = layout(state)
        val suggestion = layout.slots.filterIsInstance<BarSlot.Suggestion>().single()
        val area = layout.suggestionArea!!
        val cellWidth = area.width / 3f
        assertEquals(area.left + cellWidth * 1.5f, suggestion.bounds.centerX, 0.01f)
        assertEquals(area.left + cellWidth * 1.5f, suggestion.bounds.centerX, 0.01f)
        // An empty cell resolves to the paging area, while the suggestion cell is a slot.
        val leftCellX = area.left + cellWidth * 0.5f
        assertTrue(layout.regionAt(leftCellX, 22f) is BarRegion.SuggestionArea)
        assertTrue(layout.regionAt(suggestion.bounds.centerX, 22f) is BarRegion.Slot)

        val tracker = BarTouchTracker()
        tracker.down(null, inSuggestionArea = true, x = leftCellX)
        assertTrue(tracker.move(leftCellX + 80f, threshold = 30f))
        assertFalse(tracker.move(leftCellX + 100f, threshold = 30f))
        assertNull(tracker.up(leftCellX + 100f, null))

        val tap = BarTouchTracker()
        tap.down(suggestion, inSuggestionArea = true, x = suggestion.bounds.centerX)
        assertFalse(tap.move(suggestion.bounds.centerX + 5f, threshold = 30f))
        assertEquals(suggestion, tap.up(suggestion.bounds.centerX, suggestion))
    }

    @Test
    fun modeChipStaysLeftAndRightSlotIsReservedForEveryState() {
        val idle = layout(BarStateComposer.compose(base()))
        val mode = idle.slots.filterIsInstance<BarSlot.Mode>().single()
        assertEquals(6.5f, mode.bounds.left, 0.01f)
        val settings = idle.slots.filterIsInstance<BarSlot.Settings>().single()
        assertEquals(411f - 6.5f - 44f, settings.bounds.left, 0.01f)
        assertTrue(settings.updateAvailable == false)

        val literal = layout(BarStateComposer.compose(base().copy(literal = true)))
        assertTrue(literal.slots.none { it.action != null })
        val literalSlot = literal.slots.filterIsInstance<BarSlot.StaticLabel>().single()
        assertEquals("English", literalSlot.text)
        assertEquals(411f / 2f, literalSlot.bounds.centerX, 0.01f)

        val hidden = layout(BarStateComposer.compose(base(covered = true)))
        assertTrue(hidden.slots.isEmpty())
        assertNull(hidden.suggestionArea)

        val update = layout(BarStateComposer.compose(base(update = true)))
        val updateSettings = update.slots.filterIsInstance<BarSlot.Settings>().single()
        assertTrue(updateSettings.updateAvailable)
        assertEquals("Keyboard settings, update available", updateSettings.label)
    }

    @Test
    fun emojiOnlyCentersInContentAndKeepsGear() {
        val state = BarStateComposer.compose(base().copy(emojiOnly = "🐶", updateAvailable = true))
        val layout = layout(state)
        val emojiSlot = layout.slots.filterIsInstance<BarSlot.Emoji>().single()
        val chipRight = layout.slots.filterIsInstance<BarSlot.Mode>().single().bounds.right
        val rightLeft = layout.slots.filterIsInstance<BarSlot.Settings>().single().bounds.left
        val area = BarBounds(chipRight, 0f, rightLeft, 44f)
        assertEquals(BarContent.EmojiOnly("🐶"), state.content)
        // The emoji slot is the middle cell of the content area.
        val cellWidth = area.width / 3f
        assertEquals(area.left + cellWidth * 1.5f, emojiSlot.bounds.centerX, 0.01f)
        assertTrue(layout.slots.any { it is BarSlot.Settings && it.updateAvailable })
        assertEquals("Replace with emoji 🐶", emojiSlot.label)
        assertEquals(BarAction.EmojiTap("🐶"), emojiSlot.action)
        // With word suggestions it uses the free third cell instead.
        val withWords = layout(suggestions("dog", "doggy", source = SuggestionSource.English, emoji = "🐶", overflow = true))
        val e = withWords.slots.filterIsInstance<BarSlot.Emoji>().single()
        val cell3 = withWords.suggestionArea!!.let { it.left + it.width / 3f * 2.5f }
        assertEquals(cell3, e.bounds.centerX, 0.01f)
    }

    @Test
    fun pastePillIsCenteredAndFitsOrHidesByMinimumWidth() {
        val state = BarStateComposer.compose(base().copy(pastePreview = "Balance due Rs 1,250"))
        val layout = layout(state)
        val paste = layout.slots.filterIsInstance<BarSlot.Paste>().single()
        val right = layout.slots.filterIsInstance<BarSlot.Settings>().single().bounds.left
        val chip = layout.slots.filterIsInstance<BarSlot.Mode>().single().bounds.right
        assertEquals((chip + right) / 2f, paste.pill.centerX, 0.01f)
        assertEquals(32f, paste.pill.height, 0.01f)
        assertTrue(paste.pill.left >= chip && paste.pill.right <= right)

        // Very narrow content falls back to icon-only, then hides only if even icon + padding cannot fit.
        val narrow = layout(state, width = 180f)
        val iconOnly = narrow.slots.filterIsInstance<BarSlot.Paste>().singleOrNull()
        assertNotNull(iconOnly)
        assertEquals("", iconOnly!!.preview)
        val tooNarrow = layout(state, width = 165f)
        assertTrue(tooNarrow.slots.none { it is BarSlot.Paste })
    }

    @Test
    fun restoreChipIsFullBarCenteredAndBoundedByChipAndRightSlot() {
        val state = BarStateComposer.compose(base().copy(autoCorrectRestore = "teh"))
        val layout = layout(state, width = 800f)
        val restore = layout.slots.filterIsInstance<BarSlot.Restore>().single()
        assertEquals(400f, restore.bounds.centerX, 0.01f)
        assertEquals("Restore teh", restore.label)
        assertEquals(BarAction.SuggestionTap("teh"), restore.action)
        val modeRight = layout.slots.filterIsInstance<BarSlot.Mode>().single().bounds.right
        val settingsLeft = layout.slots.filterIsInstance<BarSlot.Settings>().single().bounds.left
        assertTrue(restore.bounds.left >= modeRight + 6f - 0.01f)
        assertTrue(restore.bounds.right <= settingsLeft - 6f + 0.01f)
    }

    @Test
    fun overflowUsesRightSlotAndLabelsMatchPanelState() {
        val open = suggestions("राम", "राम्", "राग", source = SuggestionSource.CaretWord, overflow = true)
            .let { it.copy(content = (it.content as BarContent.Suggestions).copy(panelOpen = true)) }
        val layout = layout(open)
        val overflow = layout.slots.filterIsInstance<BarSlot.Overflow>().single()
        assertTrue(overflow.open)
        assertEquals("Hide all suggestions", overflow.label)
        assertEquals(BarAction.OverflowTap, overflow.action)
        assertTrue(layout.slots.none { it is BarSlot.Settings })

        val closed = layout(suggestions("राम", "राम्", "राग", overflow = true))
        val down = closed.slots.filterIsInstance<BarSlot.Overflow>().single()
        assertFalse(down.open)
        assertTrue(down.label.startsWith("Show all"))
    }

    @Test
    fun pressTrackerCancelsOnDragOffAndStateChange() {
        val state = suggestions("राम", "राम्", "राग")
        val layout = layout(state)
        val mode = layout.slots.filterIsInstance<BarSlot.Mode>().single()
        val tracker = BarTouchTracker()
        tracker.down(mode, inSuggestionArea = false, x = mode.bounds.centerX)
        tracker.move(mode.bounds.right + 20f, threshold = 30f)
        assertNull(tracker.up(mode.bounds.right + 20f, layout.slotAt(mode.bounds.right + 20f, 22f)))

        val tap = BarTouchTracker()
        tap.down(mode, inSuggestionArea = false, x = mode.bounds.centerX)
        tap.cancel()
        assertNull(tap.up(mode.bounds.centerX, mode))

        // A swipe past threshold suppresses the suggestion tap; a short move keeps it.
        val suggestion = layout.slots.filterIsInstance<BarSlot.Suggestion>().first()
        val swipe = BarTouchTracker()
        swipe.down(suggestion, inSuggestionArea = true, x = suggestion.bounds.centerX)
        assertTrue(swipe.move(suggestion.bounds.centerX + 40f, threshold = 30f))
        assertNull(swipe.up(suggestion.bounds.centerX + 40f, suggestion))
        val short = BarTouchTracker()
        short.down(suggestion, inSuggestionArea = true, x = suggestion.bounds.centerX)
        assertFalse(short.move(suggestion.bounds.centerX + 10f, threshold = 30f))
        assertEquals(suggestion, short.up(suggestion.bounds.centerX, suggestion))
    }

    @Test
    fun restoreChipStaysInsideAtNarrowAndSidewaysSizes() {
        val state = BarStateComposer.compose(base().copy(autoCorrectRestore = "averylongtypedwordthatmustfit"))
        for (height in listOf(36f, 44f)) for (width in listOf(320f, 411f, 600f)) {
            val layout = layout(state, width, height)
            val restore = layout.slots.filterIsInstance<BarSlot.Restore>().singleOrNull() ?: continue
            val chipRight = layout.slots.filterIsInstance<BarSlot.Mode>().single().bounds.right
            val settingsLeft = layout.slots.filterIsInstance<BarSlot.Settings>().single().bounds.left
            assertTrue(restore.bounds.left >= chipRight + 6f - 0.5f)
            assertTrue(restore.bounds.right <= settingsLeft - 6f + 0.5f)
            assertEquals(height, restore.bounds.height, 0.01f)
            assertTrue(restore.display.endsWith("…") || restore.display == "averylongtypedwordthatmustfit")
        }
    }

    @Test
    fun zeroWidthLayoutIsEmptyAndKeysAreUnique() {
        val state = BarStateComposer.compose(base().copy(pastePreview = "Balance due"))
        assertTrue(layout(state, width = 0f).slots.isEmpty())
        val l = layout(state)
        val keys = l.slots.map { it.key }
        assertEquals(keys.size, keys.toSet().size)
        assertTrue(l.slots.first() is BarSlot.Mode)
        assertEquals(6.5f, l.slots.first().bounds.left, 0.01f)
        val settings = l.slots.filterIsInstance<BarSlot.Settings>().single()
        assertEquals(411f - 6.5f, settings.bounds.right, 0.01f)
        assertEquals(44f, settings.bounds.width, 0.01f)
    }

    @Test
    fun everyStateStaysInsideBarAndKeepsConfiguredHeight() {
        val states = listOf(
            BarStateComposer.compose(base()),
            BarStateComposer.compose(base().copy(literal = true)),
            BarStateComposer.compose(base(covered = true)),
            BarStateComposer.compose(base().copy(pastePreview = "Balance due Rs 1,250")),
            BarStateComposer.compose(base().copy(emojiOnly = "🐶")),
            BarStateComposer.compose(base().copy(autoCorrectRestore = "teh")),
            BarStateComposer.compose(base().copy(
                fullStop = SuggestionInput(listOf(BarSuggestion("।", true, false), BarSuggestion(".", false, false)), totalCount = 2),
            )),
            BarStateComposer.compose(base().copy(
                manualRestore = SuggestionInput(listOf(BarSuggestion("राम", true, false), BarSuggestion("ram", false, true)), totalCount = 0),
            )),
            BarStateComposer.compose(base().copy(
                composingActive = true,
                english = SuggestionInput(
                    listOf(BarSuggestion("teh", false, true), BarSuggestion("the", true, false), BarSuggestion("ten", false, false)),
                    totalCount = 3, source = SuggestionSource.PendingCorrection,
                ),
            )),
            BarStateComposer.compose(base().copy(
                english = SuggestionInput(
                    listOf(BarSuggestion("dog", false, true), BarSuggestion("doggy", true, false), BarSuggestion("doge", false, false)),
                    totalCount = 5, emoji = "🐶",
                ),
            )),
        )
        for (height in listOf(36f, 44f)) {
            for (width in listOf(320f, 411f, 600f)) {
                for (state in states) {
                    val l = layout(state, width, height)
                    for (slot in l.slots) {
                        assertTrue("${slot.key} left", slot.bounds.left >= -0.01f)
                        assertTrue("${slot.key} right", slot.bounds.right <= width + 0.01f)
                        assertEquals(height, slot.bounds.height, 0.01f)
                        assertEquals(height, slot.bounds.bottom, 0.01f)
                    }
                    val interactive = l.slots.filter { it.action != null }
                    for (i in interactive.indices) for (j in i + 1 until interactive.size) {
                        val a = interactive[i].bounds
                        val b = interactive[j].bounds
                        val overlap = a.left < b.right - 0.5f && b.left < a.right - 0.5f
                        assertFalse("overlap ${interactive[i].key} / ${interactive[j].key}", overlap)
                    }
                }
            }
        }
    }

    @Test
    fun aPurnabiramWithItsSpaceIsShownWithoutIt() {
        val mark = BarSuggestion("\u00a0।", selected = true, original = false)
        assertEquals("।", mark.shown)
        assertEquals("Choose ।, selected", suggestionLabel(mark))
        // A word keeps the space inside it.
        assertEquals("घर\u00a0।", BarSuggestion("घर\u00a0।", selected = false, original = false).shown)
    }

    @Test
    fun micFlag_followsAvailabilityInNormalFieldsOnly() {
        val typing = base().copy(composingActive = true, composing = suggestion("क", selected = true))
        assertTrue(BarStateComposer.compose(typing.copy(micAvailable = true)).mic)
        assertTrue(BarStateComposer.compose(base().copy(micAvailable = true)).mic)
        assertFalse(BarStateComposer.compose(base()).mic)
        assertFalse(BarStateComposer.compose(base().copy(literal = true, micAvailable = true)).mic)
        assertFalse(BarStateComposer.compose(base(covered = true).copy(micAvailable = true)).mic)
        assertFalse(BarStateComposer.compose(base().copy(micAvailable = true)).hidden().mic)
    }

    @Test
    fun voiceRestore_ranksWhereTheRestoreChipDoes() {
        val offer = base().copy(voiceRestore = true, manualRestore = suggestion("goi"), pastePreview = "x")
        assertEquals(BarContent.VoiceRestore, BarStateComposer.compose(offer).content)
        val stop = BarStateComposer.compose(offer.copy(fullStop = suggestion("।"))).content as BarContent.Suggestions
        assertEquals(SuggestionSource.FullStop, stop.source)
    }

    @Test
    fun voiceRestore_shortensToOneWordBesideTheMicKey() {
        fun chip(width: Float) = layout(BarStateComposer.compose(base().copy(voiceRestore = true, micAvailable = true)), width)
            .slots.filterIsInstance<BarSlot.VoiceRestore>().single()
        assertEquals("Restore", chip(360f).display)
        assertEquals("Restore what you said", chip(800f).display)
        assertEquals("Restore what you said", chip(360f).label)
        assertEquals(BarAction.VoiceRestore, chip(360f).action)
    }

    @Test
    fun micKey_keepsThePasteChipClearOfTheGear() {
        val slots = layout(BarStateComposer.compose(base().copy(micAvailable = true, pastePreview = "x".repeat(200))), 360f).slots
        val chip = slots.filterIsInstance<BarSlot.Paste>().single().bounds
        val gear = slots.filterIsInstance<BarSlot.Settings>().single().bounds
        val mode = slots.filterIsInstance<BarSlot.Mode>().single().bounds
        assertTrue(chip.right <= gear.left)
        assertEquals((mode.right + gear.left) / 2f, chip.centerX, 0.5f)
    }
}
