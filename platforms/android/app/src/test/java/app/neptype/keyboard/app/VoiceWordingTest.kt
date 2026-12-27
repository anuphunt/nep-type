package app.neptype.keyboard.app

import app.neptype.keyboard.BuildConfig
import app.neptype.keyboard.SharedCheck
import app.neptype.keyboard.ime.VoiceWords
import java.io.File
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class VoiceWordingTest {
    /** No case for these on Android: see "States of the practice screen" in the specs. */
    private val unused = listOf("no_mic_title", "no_mic_tip", "mic_lost_title", "mic_lost_tip", "no_sound_title", "no_sound_tip",
        "secure_title", "secure_tip", "keyboard_title", "keyboard_tip")

    @Test fun textsAreTheSharedOnes() {
        for (tablet in listOf(false, true)) for (keyboardOn in listOf(false, true)) {
            val texts = VoicePracticeTexts(tablet, keyboardOn)
            SharedCheck.texts(mapOf("device" to if (tablet) "tablet" else "phone", "press" to "Tap", "settings" to "Settings", "mic_app" to "NepType",
                "mic_path" to "Settings > Permissions > Microphone", "keyboard" to "NepType",
                "trigger" to if (keyboardOn) "Tap the microphone on the NepType keyboard." else "Turn on the NepType keyboard, then tap the microphone on it."),
                texts.keys.associateWith { texts[it] }, unused)
        }
    }

    @Test fun everyScreenHasItsTexts() {
        val texts = VoicePracticeTexts(tablet = false, keyboardOn = true)
        for (screen in VoicePractice.Screen.entries) for (key in listOfNotNull(screen.title, screen.tip)) assertTrue(texts[key].isNotBlank())
    }

    @Test fun privacyWordsSpeakOfVoiceOnlyWhereItIsOffered() {
        assertEquals("Words you type or say never leave your device.", VoicePracticeTexts.privacy(true))
        assertEquals("Words you type never leave your device.", VoicePracticeTexts.privacy(false))
        assertEquals("Typing and voice typing (Beta) never use the internet", VoicePracticeTexts.offline(true))
        assertEquals("Typing never uses the internet", VoicePracticeTexts.offline(false))
        assertEquals("What you type or say never leaves your phone, even with this on.", VoicePracticeTexts.analytics(true))
        assertEquals("What you type never leaves your phone, even with this on.", VoicePracticeTexts.analytics(false))
    }

    /** Everything that introduces voice typing says it is a Beta, spelled as everywhere else. */
    @Test fun everyMentionCarriesBeta() {
        val beta = SharedCheck.strings.getJSONObject("texts").getJSONObject("en").getString("beta")
        assertEquals(beta, VoiceWords.BETA)
        for (text in listOf(VoiceWords.MIC_KEY, VoiceWords.NOT_AVAILABLE, VoicePracticeTexts.offline(true))) assertTrue(text, text.contains(beta))
        val main = File("src/main/java/app/neptype/keyboard")
        for ((file, tag) in listOf("ime/SettingsPanel.kt" to "betaTag(VoiceWords.BETA", "ime/VoicePanel.kt" to "betaTag(VoiceWords.BETA",
            "app/VoicePracticePage.kt" to "betaTag(texts[\"beta\"])", "app/HelpActivity.kt" to "betaTag(texts[\"beta\"])")) {
            assertTrue(file, File(main, file).readText().contains(tag))
        }
    }

    /** Which model is inside is not shown or written anywhere in the Android project. */
    @Test fun noFileNamesTheModel() {
        val manifest = JSONObject(File(SharedCheck.root, "voice/vendor/manifest.json").readText())
        val model = manifest.getJSONObject("model")
        val id = BuildConfig.VOICE_MODEL_ID
        assertTrue(Regex("[a-z0-9][a-z0-9.-]{0,39}@[0-9a-f]{40}").matches(id))
        val names = (listOf(id, id.substringBefore('@'), id.substringAfter('@')) +
            model.keys().asSequence().toList().mapNotNull { model.opt(it) as? String }.filter { Regex("[0-9a-f]{40,}").matches(it) }).distinct()
        val files = File("..").walk().onEnter { it.name !in setOf("build", ".gradle", ".cxx", "assets", ".kotlin") }.filter { it.isFile && it.length() < 1_000_000 }.toList()
        assertTrue(files.size > 50)
        for (file in files) { val text = file.readText(); for (name in names) assertTrue("${file.name} names the model", !text.contains(name)) }
    }

    @Test fun onlyTheTwoArmKindsHaveARealLibrary() = assertEquals(setOf("arm64-v8a", "armeabi-v7a"), BuildConfig.VOICE_ABIS.split(',').toSet())
}
