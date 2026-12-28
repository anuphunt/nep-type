package app.neptype.keyboard.ime

import android.text.InputType
import app.neptype.keyboard.core.EnglishWord
import app.neptype.keyboard.core.LineState
import app.neptype.keyboard.core.TypingLanguage

/** A safe pending correction for the owned word, ready for the next boundary. */
data class PendingCorrection(
    val typed: String,
    val correction: String,
    val suggestions: List<String>,
) {
    /** The first ordinary English suggestion beside the correction, never the typed word or correction. */
    val runnerUp: String?
        get() = suggestions.firstOrNull { it.isNotEmpty() && it != typed && it != correction }
}

/** Protected-field and mode guards for automatic English correction. */
object EnglishField {
    fun hasNoSuggestions(inputType: Int): Boolean =
        (inputType and InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS) != 0

    /** Applies in English and Nepali + EN only; literal, off and suggestions-off fields bypass it. */
    fun englishAutocorrectAllowed(
        enabled: Boolean,
        language: TypingLanguage,
        literalField: Boolean,
        inputType: Int,
        hasSelection: Boolean,
    ): Boolean = enabled && !literalField && !hasNoSuggestions(inputType) && !hasSelection &&
        (language == TypingLanguage.ENGLISH || language == TypingLanguage.NEPALI)

    /** English mode composes its word only when automatic correction may run in this field. */
    fun englishCompositionAllowed(
        enabled: Boolean,
        language: TypingLanguage,
        literalField: Boolean,
        inputType: Int,
    ): Boolean = enabled && language == TypingLanguage.ENGLISH && !literalField && !hasNoSuggestions(inputType)

    /** Existing English suggestion behaviour (also available with the setting off). */
    fun englishSuggestionsAllowed(
        language: TypingLanguage,
        literalField: Boolean,
        inputType: Int,
    ): Boolean = !literalField && language == TypingLanguage.ENGLISH && !hasNoSuggestions(inputType)
}

/** Pure rules for the three-slot bars, boundaries and suppression. */
object EnglishAutocorrect {
    val CLOSING_PUNCTUATION: Set<Char> = setOf(',', '.', '!', '?', ';', ':', ')')

    fun isClosingBoundary(value: String): Boolean = value.length == 1 && value[0] in CLOSING_PUNCTUATION
    fun isBoundary(value: String): Boolean = value == " " || value == "\n" || isClosingBoundary(value)

    /** Automatic restore offers depend on the setting; manual suggestion restores always remain. */
    fun restoreOffered(enabled: Boolean, autoCorrected: Boolean): Boolean = !autoCorrected || enabled

    /** The owned English text to commit as typed before an unrelated insertion (emoji, paste). */
    fun composedTextForInsertion(composition: String, ownershipValid: Boolean): String? =
        composition.takeIf { it.isNotEmpty() && ownershipValid }

    /** True when a tapped Nepali + EN choice is an English lookup correction or runner-up for this word. */
    fun isNepaliEnglishChoice(lookup: EnglishWord?, value: String, roman: String): Boolean =
        lookup != null && lookup.word == roman && value != roman &&
            (value == lookup.correction || value in lookup.suggestions)

    /** Trust a freshly seeded clipped parity when Roman context replaces the host text. */
    fun engineStateForRomanContext(state: LineState, substituted: Boolean): LineState =
        if (substituted && !state.startKnown) state.copy(startKnown = true) else state

    /** All suggestions in Nepali + EN, including the pending correction and its English lookup choices. */
    fun nepaliAllSlots(
        roman: String,
        alternatives: List<String>,
        completions: List<String>,
        lookupSuggestions: List<String>,
        correction: String?,
    ): List<String> = (listOf(roman) + listOfNotNull(correction) + lookupSuggestions + alternatives + completions)
        .filter { it.isNotEmpty() }
        .distinct()

    /**
     * English suggestions the Nepali + EN bar offers for the word being typed: the ones the
     * engine names for exactly this word, never beside a correction, and never a choice the
     * bar lists already.
     */
    fun nepaliEnglishOffers(lookup: EnglishWord?, roman: String, listed: Collection<String>): List<String> {
        if (lookup == null || lookup.correction != null || lookup.word != roman) return emptyList()
        return lookup.nepaliEnglish.filter { it.isNotEmpty() && it != roman && it !in listed }.distinct()
    }

    /**
     * Nepali choices after the first Nepali + EN page with an English suggestion: the completion
     * that suggestion took the place of, then the other spellings. Never an English suggestion.
     */
    fun nepaliEnglishRemainder(alternatives: List<String>, completions: List<String>): List<String> =
        (completions.take(1) + alternatives.drop(1)).filter { it.isNotEmpty() }.distinct()

    /**
     * Nepali + EN page with an English suggestion, before centring: typed Roman | first Nepali
     * spelling | best English suggestion; later pages are the typed word and two Nepali choices.
     */
    fun nepaliEnglishPage(
        roman: String,
        alternatives: List<String>,
        completions: List<String>,
        offers: List<String>,
        page: Int,
    ): List<String> {
        if (page <= 0) return listOf(roman) + alternatives.take(1) + offers.take(1)
        return listOf(roman) + nepaliEnglishRemainder(alternatives, completions).drop((page - 1) * 2).take(2)
    }

    fun nepaliEnglishPageCount(alternatives: List<String>, completions: List<String>): Int =
        1 + (nepaliEnglishRemainder(alternatives, completions).size + 1) / 2

    fun matchesOwnedWord(active: String, word: String): Boolean {
        if (active == word) return true
        if (!active.endsWith(word)) return false
        val prefix = active.dropLast(word.length)
        return prefix.isNotEmpty() && prefix.all { it in "([{\"'“‘«" }
    }

    /** Returns the safe correction only when enabled, allowed and not suppressed for this session. */
    fun pending(
        lookup: EnglishWord?,
        enabled: Boolean,
        language: TypingLanguage,
        inputType: Int = InputType.TYPE_CLASS_TEXT,
        literalField: Boolean = false,
        hasSelection: Boolean = false,
        suppressed: Set<String> = emptySet(),
        ownedWord: String? = lookup?.word,
        atWordEnd: Boolean = true,
    ): PendingCorrection? {
        if (!EnglishField.englishAutocorrectAllowed(enabled, language, literalField, inputType, hasSelection)) return null
        if (!atWordEnd) return null
        val word = lookup ?: return null
        if (ownedWord == null || !matchesOwnedWord(ownedWord, word.word)) return null
        val correction = word.correction ?: return null
        if (word.word.isEmpty() || correction.isEmpty() || correction == word.word) return null
        if (word.word.lowercase() in suppressed) return null
        return PendingCorrection(word.word, correction, word.suggestions)
    }

    /**
     * English page before centering: a pending correction shows typed / correction / runner-up;
     * otherwise existing typed word / suggestions. Selected is the correction when pending.
     */
    fun englishPage(lookup: EnglishWord?, pending: PendingCorrection?): List<String> {
        if (pending != null) {
            val runner = pending.runnerUp
            return if (runner != null) listOf(pending.typed, pending.correction, runner)
            else listOf(pending.typed, pending.correction)
        }
        val word = lookup ?: return emptyList()
        if (word.suggestions.isEmpty()) return emptyList()
        return listOf(word.word) + word.suggestions.take(2)
    }

    fun englishSelected(pending: PendingCorrection?): String? = pending?.correction

    /** Nepali + EN pending page 0: typed Roman | highlighted correction | best Nepali choice. */
    fun nepaliPendingSlots(roman: String, correction: String, candidates: List<String>): List<String> {
        val best = candidates.firstOrNull { it != roman && it != correction }
            ?: candidates.firstOrNull { it != roman }
        return if (best == null) listOf(roman, correction) else listOf(roman, correction, best)
    }

    /** Remaining Nepali + EN choices after the pending page 0, paged two at a time beside the Roman word. */
    fun nepaliPendingRemainder(
        alternatives: List<String>,
        completions: List<String>,
        extras: List<String> = emptyList(),
        correction: String? = null,
    ): List<String> = (alternatives.drop(1) + completions + extras)
        .filter { it.isNotEmpty() && it != correction }
        .distinct()

    fun nepaliPendingPageCount(
        alternatives: Int,
        completions: Int,
        extras: Int = 0,
        correctionPresent: Boolean = true,
    ): Int {
        val remaining = maxOf(0, alternatives - if (correctionPresent) 1 else 0) + completions + extras
        return 1 + (remaining + 1) / 2
    }

    fun nepaliPendingNextPage(
        roman: String,
        alternatives: List<String>,
        completions: List<String>,
        extras: List<String> = emptyList(),
        correction: String? = null,
        extraPage: Int,
    ): List<String> {
        val remainder = nepaliPendingRemainder(alternatives, completions, extras, correction)
        val start = maxOf(0, extraPage) * 2
        return listOf(roman) + remainder.drop(start).take(2)
    }
}

/** Spacing and ink bounds for the single restore chip, in density-independent units. */
data class RestoreChipMetrics(
    val iconSizeDp: Float,
    val iconGapDp: Float,
    val edgePaddingDp: Float,
    val undoMinX: Float,
    val undoMaxX: Float,
    val undoGrid: Float,
) {
    /** How much of the icon box is empty to the right of the arrow's ink. */
    val undoRightPaddingFraction: Float get() = (undoGrid - undoMaxX) / undoGrid
    val undoRightPaddingDp: Float get() = iconSizeDp * undoRightPaddingFraction
    /** Distance from the arrow's rightmost ink to the first letter of the typed word. */
    val minVisualGapDp: Float get() = iconGapDp + undoRightPaddingDp
}

/** Centered horizontal placement of the icon and left-aligned word inside a restore cell. */
data class RestoreChipLayout(
    val totalWidth: Float,
    val groupLeft: Float,
    val iconLeft: Float,
    val iconRight: Float,
    val wordLeft: Float,
)

/** Compact restore pill bounds on the full keyboard bar, plus its clipped word width. */
data class RestoreChipCell(
    val pillLeft: Float,
    val pillRight: Float,
    val pillWidth: Float,
    val centerX: Float,
    val maxWordWidth: Float,
    val layout: RestoreChipLayout,
)

/** The single revert chip shown after an automatic correction: undo icon plus the typed word. */
object RestoreChip {
    const val ICON_SIZE_DP = 18f
    const val ICON_GAP_DP = 8f
    const val EDGE_PADDING_DP = 10f
    const val PILL_BORDER_DP = 1f
    const val SIDE_MARGIN_DP = 6f
    const val PILL_BORDER_ALPHA = 0x66
    /** Ink bounds on the 24-unit icon grid: the arrow leaves right-side breathing room. */
    const val UNDO_MIN_X = 4f
    const val UNDO_MAX_X = 18.5f
    const val UNDO_MIN_Y = 4.5f
    const val UNDO_MAX_Y = 20.5f
    const val UNDO_GRID = 24f

    val metrics = RestoreChipMetrics(
        iconSizeDp = ICON_SIZE_DP,
        iconGapDp = ICON_GAP_DP,
        edgePaddingDp = EDGE_PADDING_DP,
        undoMinX = UNDO_MIN_X,
        undoMaxX = UNDO_MAX_X,
        undoGrid = UNDO_GRID,
    )

    fun page(restore: TappedCompletion?): List<String> =
        if (restore?.autoCorrected == true && restore.typed.isNotEmpty()) listOf(restore.typed) else emptyList()

    fun icon(): Icon = Icon.UNDO

    fun predictions(restore: TappedCompletion?): List<Prediction> =
        page(restore).map {
            Prediction(value = it, selected = true, original = false, typed = null, restore = true)
        }

    /** Width left for the typed word after side padding, icon and gap. */
    fun wordWidthLimit(cellWidth: Float, edgePadding: Float, iconSize: Float, gap: Float): Float =
        maxOf(0f, cellWidth - 2f * edgePadding - iconSize - gap)

    /** Centers the icon box + gap + word as one group on [centerX]. */
    fun layout(centerX: Float, iconSize: Float, gap: Float, wordWidth: Float): RestoreChipLayout {
        val wordGap = if (wordWidth > 0f) gap else 0f
        val total = iconSize + wordGap + wordWidth
        val left = centerX - total / 2f
        val iconRight = left + iconSize
        return RestoreChipLayout(
            totalWidth = total,
            groupLeft = left,
            iconLeft = left,
            iconRight = iconRight,
            wordLeft = iconRight + wordGap,
        )
    }

    /** Widest symmetric pill centered on the full bar without reaching [leftLimit]/[rightLimit]. */
    fun maxPillWidth(barWidth: Float, leftLimit: Float, rightLimit: Float, margin: Float): Float {
        val center = barWidth / 2f
        val halfRoom = minOf(center - leftLimit - margin, rightLimit - center - margin)
        return maxOf(0f, 2f * halfRoom)
    }

    /** Width left for the typed word after the compact pill's side padding, icon and gap. */
    fun maxWordWidth(
        barWidth: Float,
        leftLimit: Float,
        rightLimit: Float,
        margin: Float,
        padding: Float,
        iconSize: Float,
        gap: Float,
    ): Float = maxOf(0f, maxPillWidth(barWidth, leftLimit, rightLimit, margin) - 2f * padding - iconSize - gap)

    /**
     * Compact pill centered on the full bar width ([barWidth] / 2), not on the suggestion
     * area after the mode chip. [wordWidth] is the measured (already ellipsized) word.
     */
    fun cell(
        barWidth: Float,
        leftLimit: Float,
        rightLimit: Float,
        margin: Float,
        padding: Float,
        iconSize: Float,
        gap: Float,
        wordWidth: Float,
    ): RestoreChipCell {
        val maxPill = maxPillWidth(barWidth, leftLimit, rightLimit, margin)
        val maxWord = maxOf(0f, maxPill - 2f * padding - iconSize - gap)
        val fittedWord = minOf(maxOf(0f, wordWidth), maxWord)
        val wordGap = if (fittedWord > 0f) gap else 0f
        val content = iconSize + wordGap + fittedWord
        val pillWidth = minOf(maxPill, content + 2f * padding)
        val center = barWidth / 2f
        val left = center - pillWidth / 2f
        return RestoreChipCell(
            pillLeft = left,
            pillRight = left + pillWidth,
            pillWidth = pillWidth,
            centerX = center,
            maxWordWidth = maxWord,
            layout = layout(center, iconSize, gap, fittedWord),
        )
    }
}

/**
 * One bounded read of the editor around the caret. [before] is the text before the
 * selection/caret and [after] is the text after it, each capped at the requested limit.
 * Reused across the bar's lookups and across an editor's echo of our own edit.
 */
data class HostSnapshot(
    val before: String,
    val after: String,
    val maxBefore: Int,
    val maxAfter: Int,
    val hasSelection: Boolean,
    val absoluteSelectionStart: Int? = null,
    val absoluteSelectionEnd: Int? = null,
) {
    /** True when this snapshot has enough text to answer a read of [count] characters. */
    fun servesBefore(count: Int): Boolean = maxBefore >= count || before.length < maxBefore
    fun servesAfter(count: Int): Boolean = maxAfter >= count || after.length < maxAfter
    fun serves(beforeCount: Int, afterCount: Int): Boolean =
        servesBefore(beforeCount) && servesAfter(afterCount)

    fun beforeSuffix(count: Int): String =
        if (count >= before.length) before else before.takeLast(count)
    fun afterPrefix(count: Int): String =
        if (count >= after.length) after else after.take(count)
    fun matchesSelection(start: Int, end: Int): Boolean =
        absoluteSelectionStart == start && absoluteSelectionEnd == end
}

/** Decides whether a selection report from the editor is only the echo of our own edit. */
object HostEcho {
    /**
     * True when the report shows exactly what our edit left: it came soon after the edit,
     * the caret is where [snapshot] was read, and the composing span is our word
     * ([composingLength] characters, with [tail] of them after the caret). With no word of
     * ours there must be no composing span. A snapshot without absolute positions (older
     * Android, or an editor that does not give them) is never confirmed.
     */
    fun confirms(
        snapshot: HostSnapshot?,
        withinGrace: Boolean,
        selStart: Int,
        selEnd: Int,
        candidatesStart: Int,
        candidatesEnd: Int,
        composingLength: Int,
        tail: Int = 0,
    ): Boolean {
        if (snapshot == null || !withinGrace || !snapshot.matchesSelection(selStart, selEnd)) return false
        if (composingLength <= 0) return candidatesStart < 0 || candidatesStart == candidatesEnd
        return candidatesStart >= 0 && selStart == selEnd && selEnd == candidatesEnd - tail &&
            candidatesEnd - candidatesStart == composingLength
    }

    /** The bar was already drawn for our edit; draw again only if the report changed something. */
    fun skipsBarUpdate(ownEcho: Boolean, stateChanged: Boolean): Boolean = ownEcho && !stateChanged
}

/** Host context assembled with the keyboard's own uncommitted word included exactly once. */
data class LookupContext(
    val hostBefore: String,
    val hostAfter: String,
    val before: String,
    val after: String,
    val clippedBefore: Boolean,
    val composingIncludedInHost: Boolean,
)

object OwnedWordContext {
    /** Generous current-line cap requested from the editor. */
    const val LINE_CAP = 4096
    const val AFTER_CAP = 64
    /** English mode only looks at the word at the caret; the full line is not needed every key. */
    const val ENGLISH_BEFORE_CAP = 128
    const val ENGLISH_AFTER_CAP = 1

    data class ReadLimits(val before: Int, val after: Int)

    /**
     * How much surrounding text an English lookup needs. Once line parity is known, the
     * engine uses the tracked line state instead of re-scanning the whole line, so only the
     * current word and a little context are read. Without a known line start, read the full
     * line so code/backtick parity is seeded exactly as before.
     */
    fun readLimits(language: TypingLanguage, lineStartKnown: Boolean, ownedLength: Int = 0): ReadLimits {
        if (language == TypingLanguage.ENGLISH) {
            val before = if (lineStartKnown)
                maxOf(ENGLISH_BEFORE_CAP, minOf(LINE_CAP, ownedLength + 1))
            else LINE_CAP
            return ReadLimits(before, ENGLISH_AFTER_CAP)
        }
        return ReadLimits(LINE_CAP, AFTER_CAP)
    }

    /**
     * A truncated English window with no whitespace is one long token (link, code, path):
     * read the full line once so its literal prefix is still seen.
     */
    fun needsWiderEnglishRead(before: String, limits: ReadLimits): Boolean =
        limits.before < LINE_CAP && before.length >= limits.before && before.none { it.isWhitespace() }

    fun clippedBefore(hostBefore: String, cap: Int = LINE_CAP): Boolean =
        hostBefore.length >= cap && hostBefore.none { it == '\n' || it == '\r' }

    fun build(
        hostBefore: String,
        hostAfter: String,
        ownedBefore: String,
        ownedAfter: String = "",
        clippedBefore: Boolean = clippedBefore(hostBefore),
    ): LookupContext {
        val includedBefore = ownedBefore.isNotEmpty() && hostBefore.endsWith(ownedBefore)
        val before = if (ownedBefore.isEmpty() || includedBefore) hostBefore else hostBefore + ownedBefore
        val includedAfter = ownedAfter.isNotEmpty() && hostAfter.startsWith(ownedAfter)
        val after = if (ownedAfter.isEmpty() || includedAfter) hostAfter else ownedAfter + hostAfter
        return LookupContext(hostBefore, hostAfter, before, after, clippedBefore, includedBefore)
    }

    /**
     * Roman context words from the composition session stand in for prior Devanagari words
     * the engine cannot read as Nepali context. Empty when no Roman context is available.
     */
    fun withRomanContext(romanContext: List<String>, romanPrefix: String): String? {
        if (romanContext.isEmpty()) return null
        return romanContext.joinToString(" ") + (if (romanPrefix.isEmpty()) "" else " $romanPrefix")
    }
}

/** Incremental engine line-parity state, re-seeded on field/document/caret changes. */
class LineParityTracker(var state: LineState? = null) {
    fun reset() { state = null }

    fun seed(context: String, clippedBefore: Boolean): LineState =
        LineState.seed(context, clippedBefore).also { state = it }

    fun ensure(context: String, clippedBefore: Boolean): LineState {
        val current = state
        if (current != null && current.startKnown) return current
        return seed(context, clippedBefore)
    }

    fun typed(text: String) {
        state = (state ?: LineState()).append(text)
    }

    fun backspace(removed: Char?) {
        state = (state ?: LineState()).backspace(removed)
    }

    fun replace(removed: String, inserted: String) {
        var next = state ?: LineState()
        for (c in removed.reversed()) next = next.backspace(c)
        state = next.append(inserted)
    }
}

/**
 * Boundary preparation shared by Android's Space, Return, closing punctuation and held-mark
 * paths: queued letters are converted and the English lookup is recomputed before the boundary
 * reads the pending correction, so fast typing cannot skip a correction the bar would offer.
 */
object AutocorrectBoundary {
    inline fun <T> pending(
        hasPendingLetters: Boolean,
        finishConversion: () -> Unit,
        updateEnglishWord: () -> Unit,
        readPending: () -> T,
    ): T {
        if (hasPendingLetters) finishConversion()
        updateEnglishWord()
        return readPending()
    }
}

/** Pure Android Return branch plan: editor actions and raw keys take no newline. */
object AutocorrectReturn {
    sealed interface Choice {
        data class EditorAction(val action: Int) : Choice
        data class CustomAction(val actionId: Int?) : Choice
        data object RawKey : Choice
        data object Newline : Choice
    }

    fun plan(imeOptions: Int, actionLabel: CharSequence?, actionId: Int, rawKeyField: Boolean): Choice {
        val custom = NepTypeInputMethodService.actionLabel(actionLabel, actionId, imeOptions)
        val action = NepTypeInputMethodService.editorAction(imeOptions)
        return when {
            custom != null -> {
                val id = actionId.takeIf { it != 0 } ?: action
                Choice.CustomAction(id)
            }
            action != null -> Choice.EditorAction(action)
            rawKeyField -> Choice.RawKey
            else -> Choice.Newline
        }
    }

    fun boundary(choice: Choice): String = if (choice is Choice.Newline) "\n" else ""
}
