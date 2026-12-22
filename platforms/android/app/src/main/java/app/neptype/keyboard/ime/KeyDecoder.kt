package app.neptype.keyboard.ime

import android.content.Context
import android.graphics.PointF
import android.graphics.RectF
import app.neptype.keyboard.R
import app.neptype.keyboard.core.TypingLanguage
import kotlin.math.abs
import kotlin.math.sqrt

/**
 * How likely each letter is after the two letters before it, for settling taps between letter
 * keys. Each table is the iPhone keyboard's, byte for byte (res/raw/key_letter_model*.bin).
 */
class KeyLetterModel(private val costs: ByteArray) {
    /** Cost in bits of typing [letter] (a-z) after [context] (the word so far). Unknown letters cost nothing. */
    fun bits(letter: Char, context: CharSequence): Double {
        val c = index(letter) ?: return 0.0
        var a = 0
        var b = 0
        for (ch in context.takeLast(2)) { a = b; b = index(ch)?.plus(1) ?: 0 }
        return (costs[(a * 27 + b) * 26 + c].toInt() and 0xFF) / 16.0
    }

    private fun index(ch: Char): Int? {
        val lower = ch.lowercaseChar()
        return if (lower in 'a'..'z') lower - 'a' else null
    }

    companion object {
        const val SIZE = 27 * 27 * 26
        @Volatile private var shared: KeyLetterModels? = null
        fun load(context: Context): KeyLetterModels = shared ?: synchronized(this) {
            fun table(id: Int) = KeyLetterModel(context.resources.openRawResource(id).use { it.readBytes() }
                .also { check(it.size == SIZE) })
            shared ?: KeyLetterModels(table(R.raw.key_letter_model), table(R.raw.key_letter_model_english))
                .also { shared = it }
        }
    }
}

/** The Roman Nepali table (Nepali + EN, All Nepali) and the English-only table (English mode). */
class KeyLetterModels(val nepali: KeyLetterModel, val english: KeyLetterModel) {
    fun forLanguage(language: TypingLanguage): KeyLetterModel =
        if (language == TypingLanguage.ENGLISH) english else nepali
}

/**
 * Decides which key a touch meant, as on iPhone.
 *
 * 1. Thumbs land a little below the point they aim at, so the touch is read [lift] higher.
 *    A touch that starts inside Space, Shift, Delete or another non-letter key stays on that key.
 * 2. A touch near the edge between letter keys goes to the letter that more often comes next in
 *    the word being typed. A touch in the middle of a letter key always types it.
 */
class KeyDecoder(private val lift: Float) {
    class Target(val frame: RectF, val letter: Char?)

    var core = 0.5f
    var languageWeight = 0.45
    var spread = 0.4

    /**
     * The index of the key meant, or null when there are no keys. [context] is the word typed so far;
     * [model] is the table of the typing mode ([KeyLetterModels.forLanguage]); null types the nearest key.
     */
    fun choose(point: PointF, keys: List<Target>, context: CharSequence?, model: KeyLetterModel?): Int? {
        val raw = nearest(point, keys) ?: return null
        if (keys[raw].letter == null && keys[raw].frame.contains(point.x, point.y)) return raw
        val lifted = PointF(point.x, point.y - lift)
        val best = nearest(lifted, keys) ?: return null
        val key = keys[best]
        if (context == null || model == null || key.letter == null || languageWeight <= 0) return best
        val width = key.frame.width()
        val height = key.frame.height()
        if (abs(lifted.x - key.frame.centerX()) <= core * width / 2 && abs(lifted.y - key.frame.centerY()) <= core * height / 2) return best
        var choice = best
        var lowest = Double.POSITIVE_INFINITY
        for ((index, candidate) in keys.withIndex()) {
            val letter = candidate.letter ?: continue
            if (distance(candidate.frame, lifted) > 0.5f * width) continue
            val dx = (lifted.x - candidate.frame.centerX()).toDouble() / width
            val dy = (lifted.y - candidate.frame.centerY()).toDouble() / height
            val cost = (dx * dx + dy * dy) / (2 * spread * spread) / 0.693147 + languageWeight * model.bits(letter, context)
            if (cost < lowest) { lowest = cost; choice = index }
        }
        return choice
    }

    companion object {
        fun nearest(point: PointF, keys: List<Target>): Int? =
            keys.indices.minByOrNull { distance(keys[it].frame, point) }

        fun distance(rect: RectF, point: PointF): Float {
            val dx = maxOf(rect.left - point.x, 0f, point.x - rect.right)
            val dy = maxOf(rect.top - point.y, 0f, point.y - rect.bottom)
            return sqrt(dx * dx + dy * dy)
        }
    }
}

/** The word the caret touches, and other ways to write it. A port of the iPhone WordAtCaret. */
data class WordAtCaret(val before: String, val after: String) {
    val text get() = before + after
    val isRoman get() = text.all { it.code < 128 }

    companion object {
        private fun belongs(cp: Int) = when (cp) {
            in 0x41..0x5A, in 0x61..0x7A -> true
            in 0x0964..0x096F -> false // danda and digits end a word
            in 0x0900..0x097F, 0x200C, 0x200D -> true
            else -> false
        }

        /** Null between words, in mixed-script words, and in anything too long to be a word. */
        fun find(contextBefore: CharSequence?, contextAfter: CharSequence?): WordAtCaret? {
            val left = StringBuilder()
            val before = contextBefore?.toString() ?: ""
            var i = before.length
            while (i > 0) {
                val cp = before.codePointBefore(i)
                if (!belongs(cp)) break
                left.insert(0, String(Character.toChars(cp)))
                i -= Character.charCount(cp)
            }
            val right = StringBuilder()
            val after = contextAfter?.toString() ?: ""
            var j = 0
            while (j < after.length) {
                val cp = after.codePointAt(j)
                if (!belongs(cp)) break
                right.appendCodePoint(cp)
                j += Character.charCount(cp)
            }
            val text = left.toString() + right
            val count = text.codePointCount(0, text.length)
            if (count == 0 || count > 40) return null
            val roman = text.count { it.code < 128 }
            if (roman != 0 && roman != text.length) return null
            return WordAtCaret(left.toString(), right.toString())
        }

        /** A casual Roman spelling of a Nepali word, only used to look up alternatives. */
        fun romanize(word: String): String {
            val consonants = mapOf('क' to "k", 'ख' to "kh", 'ग' to "g", 'घ' to "gh", 'ङ' to "ng", 'च' to "ch", 'छ' to "chh", 'ज' to "j", 'झ' to "jh", 'ञ' to "n", 'ट' to "t", 'ठ' to "th", 'ड' to "d", 'ढ' to "dh", 'ण' to "n", 'त' to "t", 'थ' to "th", 'द' to "d", 'ध' to "dh", 'न' to "n", 'प' to "p", 'फ' to "ph", 'ब' to "b", 'भ' to "bh", 'म' to "m", 'य' to "y", 'र' to "r", 'ल' to "l", 'व' to "w", 'श' to "sh", 'ष' to "sh", 'स' to "s", 'ह' to "h")
            val vowels = mapOf('अ' to "a", 'आ' to "aa", 'इ' to "i", 'ई' to "i", 'उ' to "u", 'ऊ' to "u", 'ऋ' to "ri", 'ए' to "e", 'ऐ' to "ai", 'ओ' to "o", 'औ' to "au")
            val signs = mapOf('ा' to "a", 'ि' to "i", 'ी' to "i", 'ु' to "u", 'ू' to "u", 'ृ' to "ri", 'े' to "e", 'ै' to "ai", 'ो' to "o", 'ौ' to "au")
            val result = StringBuilder()
            for ((index, ch) in word.withIndex()) {
                val letter = consonants[ch]
                when {
                    letter != null -> {
                        result.append(letter)
                        val next = word.getOrNull(index + 1)
                        // An inherent vowel is written except at the end or before a sign or virama.
                        if (next != null && next !in signs && next != '्' && next != '‍' && next != '‌') result.append('a')
                    }
                    ch in vowels -> result.append(vowels[ch])
                    ch in signs -> result.append(signs[ch])
                    ch == 'ं' -> result.append('n')
                }
            }
            return result.toString()
        }
    }
}
