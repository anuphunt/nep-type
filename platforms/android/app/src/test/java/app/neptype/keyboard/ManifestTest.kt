package app.neptype.keyboard

import app.neptype.keyboard.core.MyWords
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.w3c.dom.Element

class ManifestTest {
    private class Manifest(path: String) {
        private val root = DocumentBuilderFactory.newInstance().newDocumentBuilder().parse(File(path)).documentElement
        fun all(tag: String) = root.getElementsByTagName(tag).let { list -> List(list.length) { list.item(it) as Element } }
        val permissions get() = all("uses-permission").map { it.getAttribute("android:name").removePrefix("android.permission.") }
    }
    private val main = Manifest("src/main/AndroidManifest.xml")
    private val voice = Manifest("src/voice/AndroidManifest.xml")
    private fun Element.has(name: String) = getAttribute("android:$name")

    @Test fun onlyVoiceTypingAddsThePermissionForTheMicrophone() {
        assertEquals(listOf("INTERNET", "ACCESS_NETWORK_STATE", "VIBRATE"), main.permissions)
        assertEquals(listOf("RECORD_AUDIO"), voice.permissions)
        assertEquals(listOf("android.hardware.microphone" to "false"), voice.all("uses-feature").map { it.has("name") to it.has("required") })
    }

    @Test fun theVoiceProcessHasNothing() {
        val service = voice.all("service").single()
        assertEquals("app.neptype.keyboard.voice.VoiceService", service.has("name"))
        assertEquals("true", service.has("isolatedProcess"))
        assertEquals("false", service.has("exported"))
        assertEquals(":voice", service.has("process"))
        assertEquals("not a foreground service", "", service.has("foregroundServiceType"))
    }

    @Test fun thePermissionQuestionStaysOutOfTheWay() {
        val activity = voice.all("activity").single()
        assertEquals("app.neptype.keyboard.app.MicPermissionActivity", activity.has("name"))
        assertEquals("false", activity.has("exported"))
        assertEquals("true", activity.has("excludeFromRecents"))
        assertTrue(activity.has("taskAffinity").isNotEmpty())
        assertEquals("the answer would be lost", "", activity.has("noHistory"))
    }

    /** My words is on this phone only: no backup, no copy to a new phone, and no other app can open its page. */
    @Test fun myWordsStaysOnThePhone() {
        val app = main.all("application").single()
        assertEquals("false", app.has("allowBackup"))
        assertEquals("@xml/data_extraction_rules", app.has("dataExtractionRules"))
        val rules = Manifest("src/main/res/xml/data_extraction_rules.xml")
        for (way in listOf("cloud-backup", "device-transfer")) {
            val left = rules.all(way).single().getElementsByTagName("exclude").let { list -> List(list.length) { list.item(it) as Element } }
            // The file is in device-protected storage, which has its own domain.
            assertEquals(way, listOf("device_sharedpref" to "${MyWords.FILE}.xml"), left.map { it.getAttribute("domain") to it.getAttribute("path") })
        }
        val page = main.all("activity").single { it.has("name") == ".app.MyWordsActivity" }
        assertEquals("false", page.has("exported"))
    }
}
