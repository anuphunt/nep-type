package app.neptype.keyboard.ime

import kotlin.math.abs
import kotlin.math.max

/** A rectangle in bar pixels, independent of Android's RectF so layout stays JVM-testable. */
data class BarBounds(
    val left: Float,
    val top: Float,
    val right: Float,
    val bottom: Float,
) {
    val width get() = right - left
    val height get() = bottom - top
    val centerX get() = (left + right) / 2f
    val centerY get() = (top + bottom) / 2f

    fun contains(x: Float, y: Float): Boolean = x >= left && x <= right && y >= top && y <= bottom
}

enum class BarTextStyle { ModeChip, Literal, Suggestion, PastePreview, RestoreWord, Shortcut }

/** Density-scaled measurements in pixels; pure tests pass their own numbers. */
data class BarMetrics(
    val sideInset: Float,
    val rightSlotWidth: Float,
    val modePadding: Float,
    val modeArrowGap: Float,
    val modeArrowSize: Float,
    val emojiSlotWidth: Float,
    val pasteVerticalInset: Float,
    val pastePadding: Float,
    val pasteIconSize: Float,
    val pasteIconGap: Float,
    val restoreSideMargin: Float,
    val restoreEdgePadding: Float,
    val restoreIconSize: Float,
    val restoreIconGap: Float,
    /** Beside the mic key, an emoji that would make a word's cell narrower than this is left out. */
    val minWordCell: Float,
    /** The space beside a shortcut's pill, inside its slot. */
    val shortcutGap: Float,
    /** What a screen reader gets of a shortcut that is scrolled out: it passes over anything narrower. */
    val shortcutPlace: Float,
) {
    companion object {
        /**
         * One-handed, the text, icons and paddings shrink with the keys. The controls keep their widths,
         * and the smaller side margin makes room for them.
         */
        fun of(dp: (Float) -> Float, lowBar: Boolean, oneHanded: Boolean): BarMetrics {
            fun scaled(value: Float) = dp(if (oneHanded) value * OneHandedLayout.BAR_SCALE else value)
            return BarMetrics(
                sideInset = dp(if (oneHanded) 2f else 6.5f),
                rightSlotWidth = dp(44f),
                modePadding = scaled(10f),
                modeArrowGap = scaled(4f),
                modeArrowSize = scaled(14f),
                emojiSlotWidth = dp(44f),
                pasteVerticalInset = dp(if (lowBar) 4f else 6f),
                pastePadding = scaled(10f),
                pasteIconSize = scaled(18f),
                pasteIconGap = scaled(6f),
                restoreSideMargin = scaled(RestoreChip.SIDE_MARGIN_DP),
                restoreEdgePadding = scaled(RestoreChip.EDGE_PADDING_DP),
                restoreIconSize = scaled(RestoreChip.ICON_SIZE_DP),
                restoreIconGap = scaled(RestoreChip.ICON_GAP_DP),
                minWordCell = dp(56f),
                shortcutGap = dp(2f),
                shortcutPlace = dp(12f),
            )
        }
    }
}

sealed interface BarAction {
    data object ModeTap : BarAction
    data class SuggestionTap(val value: String) : BarAction
    data object PasteTap : BarAction
    data object SettingsTap : BarAction
    data object OverflowTap : BarAction
    data class EmojiTap(val emoji: String) : BarAction
    data object MicTap : BarAction
    data object VoiceRestore : BarAction
    data object UndoTap : BarAction
    data object RedoTap : BarAction
    data class ShortcutTap(val version: Int, val index: Int) : BarAction
}

fun suggestionLabel(item: BarSuggestion): String {
    val action = when {
        item.original -> "Keep ${item.shown}"
        item.typed != null -> "Complete as ${item.shown}"
        else -> "Choose ${item.shown}"
    }
    return action + if (item.selected) ", selected" else ""
}

sealed class BarSlot {
    abstract val bounds: BarBounds
    abstract val key: String
    abstract val label: String
    abstract val action: BarAction?

    data class Mode(
        override val bounds: BarBounds,
        val chipBounds: BarBounds,
        val mode: BarMode.Switchable,
    ) : BarSlot() {
        override val key = "mode"
        override val label = "Typing mode, ${mode.fullTitle}"
        override val action: BarAction = BarAction.ModeTap
    }

    data class StaticLabel(
        override val bounds: BarBounds,
        val text: String,
    ) : BarSlot() {
        override val key = "literal"
        override val label = text
        override val action: BarAction? = null
    }

    data class Suggestion(
        override val bounds: BarBounds,
        val item: BarSuggestion,
        val source: SuggestionSource,
        val cell: Int,
    ) : BarSlot() {
        override val key = "suggestion:${source.name}:$cell:${item.value}"
        override val label = suggestionLabel(item)
        override val action: BarAction = BarAction.SuggestionTap(item.value)
    }

    data class Emoji(
        override val bounds: BarBounds,
        val emoji: String,
    ) : BarSlot() {
        override val key = "emoji:$emoji"
        override val label = "Replace with emoji $emoji"
        override val action: BarAction = BarAction.EmojiTap(emoji)
    }

    data class Overflow(
        override val bounds: BarBounds,
        val open: Boolean,
        val count: Int,
    ) : BarSlot() {
        override val key = "overflow"
        override val label = if (open) "Hide all suggestions" else "Show all $count suggestions"
        override val action: BarAction = BarAction.OverflowTap
    }

    data class Settings(
        override val bounds: BarBounds,
        val updateAvailable: Boolean,
    ) : BarSlot() {
        override val key = "settings"
        override val label = if (updateAvailable) "Keyboard settings, update available" else "Keyboard settings"
        override val action: BarAction = BarAction.SettingsTap
    }

    data class Restore(
        override val bounds: BarBounds,
        val typed: String,
        val display: String,
    ) : BarSlot() {
        override val key = "restore:$typed"
        override val label = "Restore $typed"
        override val action: BarAction = BarAction.SuggestionTap(typed)
    }

    /** Puts back what was said, as it was heard. */
    data class VoiceRestore(
        override val bounds: BarBounds,
        val display: String,
    ) : BarSlot() {
        override val key = "voiceRestore"
        override val label = VoiceWords.RESTORE
        override val action: BarAction = BarAction.VoiceRestore
    }

    data class Mic(override val bounds: BarBounds) : BarSlot() {
        override val key = "mic"
        override val label = VoiceWords.MIC_KEY
        override val action: BarAction = BarAction.MicTap
    }

    /** Undo or Redo of typing; without an action while there is nothing to take back or put back. */
    data class History(
        override val bounds: BarBounds,
        val undo: Boolean,
        val enabled: Boolean,
    ) : BarSlot() {
        override val key = if (undo) "undo" else "redo"
        override val label = if (undo) "Undo" else "Redo"
        override val action: BarAction? = if (!enabled) null else if (undo) BarAction.UndoTap else BarAction.RedoTap
    }

    /** A saved shortcut. [bounds] is what the strip shows of it, with no width when it is scrolled out. */
    data class Shortcut(
        override val bounds: BarBounds,
        /** The whole pill, also where the strip cuts it. */
        val pill: BarBounds,
        /** Where a screen reader finds it, always inside the strip. */
        val place: BarBounds,
        val name: String,
        val display: String,
        val index: Int,
        val version: Int,
    ) : BarSlot() {
        override val key = "shortcut:$version:$index"
        override val label = "Shortcut, $name"
        override val action: BarAction = BarAction.ShortcutTap(version, index)
    }

    data class Paste(
        override val bounds: BarBounds,
        val pill: BarBounds,
        val preview: String,
    ) : BarSlot() {
        override val key = "paste"
        override val label = "Paste copied text"
        override val action: BarAction = BarAction.PasteTap
    }
}

sealed interface BarRegion {
    data class Slot(val slot: BarSlot) : BarRegion
    data class SuggestionArea(val bounds: BarBounds) : BarRegion
}

/** The part of the bar with the shortcuts, and how far they scroll in it. */
data class ShortcutStrip(val bounds: BarBounds, val maxScroll: Float)

/** The complete pure result of laying out one [BarState]. */
class BarLayout(
    val slots: List<BarSlot>,
    val suggestionArea: BarBounds?,
    val shortcutStrip: ShortcutStrip? = null,
) {
    fun slotAt(x: Float, y: Float): BarSlot? =
        slots.firstOrNull { it.action != null && it.bounds.width > 0f && it.bounds.contains(x, y) }

    fun regionAt(x: Float, y: Float): BarRegion? {
        val slot = slotAt(x, y)
        if (slot != null) return BarRegion.Slot(slot)
        val area = suggestionArea ?: return null
        return if (area.contains(x, y)) BarRegion.SuggestionArea(area) else null
    }

    companion object {
        /** The shortcuts of [state] between [left] and [right], or null when there are none or no room for one. */
        private fun shortcuts(
            state: BarState,
            left: Float,
            right: Float,
            barHeight: Float,
            scroll: Float,
            metrics: BarMetrics,
            measure: (String, BarTextStyle) -> Float,
        ): Pair<ShortcutStrip, List<BarSlot>>? {
            val strip = BarBounds(left, 0f, right, barHeight)
            if (state.shortcuts.isEmpty() || strip.width < metrics.rightSlotWidth) return null
            val around = 2f * (metrics.shortcutGap + metrics.pastePadding)
            val fitted = state.shortcuts.map { name ->
                PasteOffer.fit(name, strip.width - around) { measure(it, BarTextStyle.Shortcut) }
                    .ifEmpty { name.take((1..name.length).first { PasteOffer.isLetterBoundary(name, it) }) }
            }
            val widths = fitted.map {
                (measure(it, BarTextStyle.Shortcut) + around).coerceIn(metrics.rightSlotWidth, strip.width)
            }
            val maxScroll = max(0f, widths.sum() - strip.width)
            var start = strip.left - scroll.coerceIn(0f, maxScroll)
            val slots = fitted.mapIndexed { index, display ->
                val end = start + widths[index]
                val shown = BarBounds(start.coerceIn(left, right), 0f, end.coerceIn(left, right), barHeight)
                val placeLeft = shown.left.coerceIn(left, right - metrics.shortcutPlace)
                BarSlot.Shortcut(
                    shown,
                    BarBounds(start + metrics.shortcutGap, metrics.pasteVerticalInset, end - metrics.shortcutGap, barHeight - metrics.pasteVerticalInset),
                    BarBounds(placeLeft, 0f, max(shown.right, placeLeft + metrics.shortcutPlace), barHeight),
                    state.shortcuts[index], display, index, state.shortcutsVersion,
                ).also { start = end }
            }
            return ShortcutStrip(strip, maxScroll) to slots
        }

        /** [shortcutScroll] is how far the shortcuts are scrolled to the left. */
        fun compute(
            state: BarState,
            width: Float,
            barHeight: Float,
            metrics: BarMetrics,
            shortcutScroll: Float = 0f,
            measure: (String, BarTextStyle) -> Float,
        ): BarLayout {
            if (!state.visible || width <= 0f || barHeight <= 0f) return BarLayout(emptyList(), null)
            val slots = ArrayList<BarSlot>()
            val mode = state.mode
            if (mode is BarMode.Static) {
                // Literal fields have a static label, centred when it is alone, and no controls but shortcuts.
                val textWidth = measure(mode.label, BarTextStyle.Literal)
                val start = metrics.sideInset + metrics.modePadding
                val shortcuts = shortcuts(state, start + textWidth + metrics.modePadding, width - metrics.sideInset,
                    barHeight, shortcutScroll, metrics, measure)
                val left = if (shortcuts != null) start else (width - textWidth) / 2f
                slots += BarSlot.StaticLabel(
                    BarBounds(left, 0f, left + textWidth, barHeight),
                    mode.label,
                )
                return BarLayout(slots + shortcuts?.second.orEmpty(), null, shortcuts?.first)
            }
            require(mode is BarMode.Switchable)
            val modeText = measure(mode.shortLabel, BarTextStyle.ModeChip)
            val chipWidth = metrics.modePadding * 2f + modeText + metrics.modeArrowGap + metrics.modeArrowSize
            val chip = BarBounds(metrics.sideInset, 0f, metrics.sideInset + chipWidth, barHeight)
            slots += BarSlot.Mode(chip, chip, mode)

            val barEnd = width - metrics.sideInset
            val controlsEnd = if (state.mic) barEnd - metrics.rightSlotWidth else barEnd
            val right = BarBounds(
                max(chip.right, controlsEnd - metrics.rightSlotWidth), 0f,
                controlsEnd, barHeight,
            )
            val contentLeft = chip.right
            var contentRight = right.left
            var suggestionArea: BarBounds? = null

            val content = state.content
            val history = if (content is BarContent.UndoRedo) 2f * metrics.rightSlotWidth else 0f
            val shortcuts = shortcuts(state, contentLeft + history, contentRight, barHeight, shortcutScroll, metrics, measure)
            when (content) {
                BarContent.Empty -> Unit
                is BarContent.Restore, BarContent.VoiceRestore -> {
                    val leftLimit = chip.right
                    val rightLimit = right.left
                    val margin = metrics.restoreSideMargin
                    val padding = metrics.restoreEdgePadding
                    val icon = metrics.restoreIconSize
                    val gap = metrics.restoreIconGap
                    val maxWord = RestoreChip.maxWordWidth(width, leftLimit, rightLimit, margin, padding, icon, gap)
                    fun wordWidth(value: String) = measure(value, BarTextStyle.RestoreWord)
                    val word = when {
                        content is BarContent.Restore -> content.typed
                        wordWidth(VoiceWords.RESTORE) <= maxWord -> VoiceWords.RESTORE
                        else -> VoiceWords.RESTORE_SHORT
                    }
                    val display = PasteOffer.fit(word, maxWord, ::wordWidth)
                    val displayWidth = if (display.isEmpty()) 0f else wordWidth(display)
                    val cell = RestoreChip.cell(width, leftLimit, rightLimit, margin, padding, icon, gap, displayWidth)
                    if (cell.pillWidth > 0f) {
                        val bounds = BarBounds(cell.pillLeft, 0f, cell.pillRight, barHeight)
                        slots += if (content is BarContent.Restore) BarSlot.Restore(bounds, content.typed, display)
                            else BarSlot.VoiceRestore(bounds, display)
                    }
                }
                is BarContent.EmojiOnly -> {
                    val area = BarBounds(contentLeft, 0f, contentRight, barHeight)
                    val cellWidth = area.width / 3f
                    val middle = BarBounds(area.left + cellWidth, 0f, area.left + 2f * cellWidth, barHeight)
                    slots += BarSlot.Emoji(middle, content.emoji)
                }
                is BarContent.UndoRedo -> {
                    val each = metrics.rightSlotWidth
                    val left = if (shortcuts != null) contentLeft else max(contentLeft, (contentLeft + contentRight) / 2f - each)
                    slots += BarSlot.History(BarBounds(left, 0f, left + each, barHeight), undo = true, content.canUndo)
                    slots += BarSlot.History(BarBounds(left + each, 0f, left + 2f * each, barHeight), undo = false, content.canRedo)
                }
                is BarContent.Paste -> {
                    val contentWidth = contentRight - contentLeft
                    val minWidth = 2f * metrics.pastePadding + metrics.pasteIconSize
                    if (contentWidth >= minWidth) {
                        val maxText = contentWidth - 2f * metrics.pastePadding - metrics.pasteIconSize - metrics.pasteIconGap
                        val label = if (maxText > 0f) PasteOffer.fit(content.preview, maxText) { measure(it, BarTextStyle.PastePreview) } else ""
                        val textWidth = if (label.isEmpty()) 0f else measure(label, BarTextStyle.PastePreview)
                        val pillWidth = minOf(
                            contentWidth,
                            2f * metrics.pastePadding + metrics.pasteIconSize +
                                if (label.isEmpty()) 0f else metrics.pasteIconGap + textWidth,
                        )
                        val pillLeft = contentLeft + (contentWidth - pillWidth) / 2f
                        val pill = BarBounds(
                            pillLeft, metrics.pasteVerticalInset,
                            pillLeft + pillWidth, barHeight - metrics.pasteVerticalInset,
                        )
                        slots += BarSlot.Paste(
                            BarBounds(pillLeft, 0f, pillLeft + pillWidth, barHeight),
                            pill,
                            label,
                        )
                    }
                }
                is BarContent.Suggestions -> {
                    val wordCell = (contentRight - metrics.emojiSlotWidth - contentLeft) / 3f
                    val trailing = content.emoji != null && content.items.size >= 3 &&
                        !(state.mic && wordCell < metrics.minWordCell)
                    val trailingBounds = if (trailing) {
                        val bounds = BarBounds(contentRight - metrics.emojiSlotWidth, 0f, contentRight, barHeight)
                        contentRight = bounds.left
                        bounds
                    } else null
                    val area = BarBounds(contentLeft, 0f, max(contentLeft, contentRight), barHeight)
                    suggestionArea = area
                    val cellWidth = area.width / 3f
                    val cells = List(3) { i ->
                        BarBounds(area.left + i * cellWidth, 0f, area.left + (i + 1) * cellWidth, barHeight)
                    }
                    val occupied = BooleanArray(3)
                    for ((i, item) in content.items.withIndex()) {
                        val cell = if (content.items.size == 1) 1 else i
                        if (cell !in 0..2) continue
                        occupied[cell] = true
                        slots += BarSlot.Suggestion(cells[cell], item, content.source, cell)
                    }
                    val emoji = content.emoji
                    if (emoji != null) {
                        if (trailing && trailingBounds != null) {
                            slots += BarSlot.Emoji(trailingBounds, emoji)
                        } else if (content.items.size < 3 && !occupied[2]) {
                            slots += BarSlot.Emoji(cells[2], emoji)
                        }
                    }
                }
            }

            slots += shortcuts?.second.orEmpty()
            when {
                content is BarContent.Suggestions && content.overflow -> {
                    slots += BarSlot.Overflow(right, content.panelOpen, content.totalCount)
                }
                state.settingsEnabled -> {
                    slots += BarSlot.Settings(right, state.updateAvailable)
                }
            }
            if (state.mic) slots += BarSlot.Mic(BarBounds(controlsEnd, 0f, barEnd, barHeight))
            return BarLayout(slots, suggestionArea, shortcuts?.first)
        }
    }
}

/**
 * Pure press/swipe tracker. A pointerdown records the pressed slot (if any) and whether the
 * gesture began in the suggestion paging area (including an empty cell); pointerup returns
 * the pressed slot only when the same slot still occupies the release point. A drag that began
 * on the shortcuts scrolls them and taps nothing.
 */
class BarTouchTracker {
    private var downSlot: BarSlot? = null
    private var downX = 0f
    private var inSuggestionArea = false
    private var paging = false
    private var cancelled = false
    private var inShortcuts = false
    private var scrolledTo = 0f
    var scrolling = false
        private set

    val pressedKey: String? get() = if (cancelled || paging) null else downSlot?.key

    fun down(slot: BarSlot?, inSuggestionArea: Boolean, x: Float, inShortcuts: Boolean = false) {
        this.inShortcuts = inShortcuts
        scrolledTo = x
        scrolling = false
        downSlot = slot
        this.inSuggestionArea = inSuggestionArea
        downX = x
        paging = false
        cancelled = false
    }

    fun move(x: Float, threshold: Float): Boolean {
        if (downSlot == null && !inSuggestionArea) return false
        if (cancelled || paging) return false
        if (inSuggestionArea) {
            if (abs(x - downX) > threshold) {
                paging = true
                cancelled = true
                downSlot = null
                return true
            }
        } else {
            val slot = downSlot ?: return false
            if (x < slot.bounds.left || x > slot.bounds.right) cancelled = true
        }
        return false
    }

    /** How far the finger has dragged the shortcuts since the last call, to the left. */
    fun scroll(x: Float, slop: Float): Float {
        if (!inShortcuts || !scrolling && abs(x - downX) <= slop) return 0f
        scrolling = true
        cancelled = true
        return (scrolledTo - x).also { scrolledTo = x }
    }

    fun up(x: Float, slotAtRelease: BarSlot?): BarSlot? {
        val pressed = downSlot
        val wasPaging = paging
        val wasCancelled = cancelled
        reset()
        if (wasPaging || wasCancelled || pressed == null || slotAtRelease == null) return null
        return if (pressed.key == slotAtRelease.key && pressed.action == slotAtRelease.action) pressed else null
    }

    fun cancel() = reset()

    private fun reset() {
        downSlot = null
        inSuggestionArea = false
        paging = false
        cancelled = false
        inShortcuts = false
        scrolling = false
    }
}
