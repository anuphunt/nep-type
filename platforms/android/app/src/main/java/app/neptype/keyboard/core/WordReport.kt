package app.neptype.keyboard.core

import android.content.Context
import android.content.Intent
import android.net.Uri
import app.neptype.keyboard.BuildConfig
import java.util.Locale

/**
 * Opens the "Wrong word?" form on neptype.com with the word filled in. The details go after #,
 * which a browser never sends to the website, and nothing is sent until the person presses Send.
 */
data class WordReport(
    val typed: String = "",
    val gave: String = "",
    val choices: List<String> = emptyList(),
    /** The form offers this, but leaves it out until the person adds it. */
    val sentence: String = "",
    val language: TypingLanguage? = null
) {
    /** [words] is the revision of the word list in use. */
    fun link(version: String, words: Long): String {
        val details = buildList {
            add("platform" to "android")
            when (language) {
                TypingLanguage.NEPALI -> "mixed"
                TypingLanguage.ALL_NEPALI -> "all"
                TypingLanguage.ENGLISH -> "english"
                null -> null
            }?.let { add("mode" to it) }
            add("version" to version)
            add("words" to "$words")
            // The form asks for the Roman spelling when the app does not know it.
            if (typed.isNotEmpty()) add("typed" to typed.take(64))
            if (gave.isNotEmpty()) add("gave" to gave.take(64))
            choices.filter { it != typed && it != gave }.distinct().take(5).forEach { add("choice" to it.take(64)) }
            if (sentence.isNotEmpty()) add("sentence" to sentence)
        }
        return "$PAGE#" + details.joinToString("&") { (name, value) -> "$name=" + escaped(value) }
    }

    /** False when the phone has no browser to open it. */
    fun open(context: Context): Boolean = runCatching {
        context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(link(BuildConfig.VERSION_NAME, SharedEngine.wordsRevision()))).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    }.isSuccess

    companion object {
        const val PAGE = "https://neptype.com/report/"

        private fun escaped(value: String) = value.toByteArray().joinToString("") { byte ->
            val c = byte.toInt().toChar()
            if (c in 'a'..'z' || c in 'A'..'Z' || c in '0'..'9' || c in "-._") c.toString() else "%%%02X".format(Locale.ROOT, byte)
        }

        private val sentenceEnd = Regex("[।?!\n]|\\.(?=\\s|$)")

        /** The sentence around a word, so a long draft is never offered whole. Empty when it is too long to send. */
        fun sentenceAround(text: String, start: Int, end: Int): String {
            val from = sentenceEnd.findAll(text.substring(0, start)).lastOrNull()?.let { it.range.last + 1 } ?: 0
            val to = sentenceEnd.find(text.substring(end))?.let { end + it.range.first } ?: text.length
            return text.substring(from, to).trim().takeIf { it.length <= 300 } ?: ""
        }
    }
}
