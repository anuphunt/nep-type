package app.neptype.keyboard.core

import java.net.URLDecoder
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class WordReportTest {
    private fun details(link: String) = link.substringAfter('#').split('&').map {
        URLDecoder.decode(it.substringBefore('='), "UTF-8") to URLDecoder.decode(it.substringAfter('='), "UTF-8")
    }

    @Test
    fun wordsStayBehindTheHash() {
        val link = WordReport("jharna", "झर्न", listOf("झर्न", "झरना", "jharna", "झरना", "झर्ना"), "हामी झर्न & हेर्न #1", TypingLanguage.NEPALI).link("1.2", 42)
        // Everything before # reaches the website, so it must never change with the word.
        assertEquals("https://neptype.com/report/", link.substringBefore('#'))
        assertEquals(1, link.count { it == '#' })
        assertEquals(listOf("platform" to "android", "mode" to "mixed", "version" to "1.2", "words" to "42", "typed" to "jharna", "gave" to "झर्न",
            "choice" to "झरना", "choice" to "झर्ना", "sentence" to "हामी झर्न & हेर्न #1"), details(link))
    }

    @Test
    fun unknownDetailsAreLeftOut() {
        assertEquals(listOf("platform" to "android", "version" to "1.2", "words" to "42"), details(WordReport().link("1.2", 42)))
        assertEquals(listOf("platform" to "android", "mode" to "all", "version" to "1.2", "words" to "42", "gave" to "झर्न"),
            details(WordReport(gave = "झर्न", language = TypingLanguage.ALL_NEPALI).link("1.2", 42)))
    }

    @Test
    fun onlyTheSentenceAroundTheWordIsOffered() {
        val text = "पहिलो कुरा। हामी झर्न हेर्न जाने। गोप्य कुरा"
        val start = text.indexOf("झर्न")
        assertEquals("हामी झर्न हेर्न जाने", WordReport.sentenceAround(text, start, start + 4))
        assertEquals("", WordReport.sentenceAround("क".repeat(301), 0, 4))
        assertTrue(WordReport.sentenceAround("मूल्य 2.5 हो. अर्को", 0, 5) == "मूल्य 2.5 हो")
    }
}
