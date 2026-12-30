package app.neptype.keyboard.ui

import android.content.SharedPreferences
import java.lang.reflect.Proxy
import kotlin.math.pow
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Appearance palette contrast and preference storage, without Android framework calls. */
class AppearanceTest {
    private fun memoryPreferences(values: MutableMap<String, Any?>): SharedPreferences {
        val loader = javaClass.classLoader
        lateinit var editor: SharedPreferences.Editor
        editor = Proxy.newProxyInstance(loader, arrayOf(SharedPreferences.Editor::class.java)) { _, method, args ->
            when {
                method.name == "putString" -> { values[args[0] as String] = args[1]; editor }
                method.name == "apply" || method.name == "commit" -> true
                method.name == "clear" -> { values.clear(); editor }
                else -> editor
            }
        } as SharedPreferences.Editor
        return Proxy.newProxyInstance(loader, arrayOf(SharedPreferences::class.java)) { _, method, args ->
            when (method.name) {
                "edit" -> editor
                "contains" -> values.containsKey(args[0] as String)
                "getAll" -> values.toMap()
                "getString" -> values[args[0] as String] as String? ?: args[1]
                else -> null
            }
        } as SharedPreferences
    }

    private fun channel(value: Int, shift: Int) = (value ushr shift) and 0xFF
    private fun linear(component: Int): Double {
        val c = component / 255.0
        return if (c <= 0.03928) c / 12.92 else ((c + 0.055) / 1.055).pow(2.4)
    }
    private fun luminance(color: Int): Double =
        0.2126 * linear(channel(color, 16)) + 0.7152 * linear(channel(color, 8)) + 0.0722 * linear(channel(color, 0))
    private fun contrast(a: Int, b: Int): Double {
        val l1 = luminance(a)
        val l2 = luminance(b)
        return (maxOf(l1, l2) + 0.05) / (minOf(l1, l2) + 0.05)
    }

    private fun assertContrast(pair: String, foreground: Int, background: Int, minimum: Double) {
        val ratio = contrast(foreground, background)
        assertTrue("$pair contrast should be at least $minimum, was $ratio", ratio >= minimum)
    }

    @Test
    fun textContrastPairsPassInBothPalettes() {
        for (theme in listOf(AppTheme.Light, AppTheme.Dark)) {
            val name = if (theme.isDark) "dark" else "light"
            assertContrast("$name ink on background", theme.ink, theme.background, 4.5)
            assertContrast("$name ink on surface", theme.ink, theme.surface, 4.5)
            assertContrast("$name muted on background", theme.muted, theme.background, 4.5)
            assertContrast("$name muted on surface", theme.muted, theme.surface, 4.5)
            assertContrast("$name faint on background", theme.faint, theme.background, 4.5)
            assertContrast("$name faint on surface", theme.faint, theme.surface, 4.5)
            assertContrast("$name link on background", theme.link, theme.background, 4.5)
            assertContrast("$name link on surface", theme.link, theme.surface, 4.5)
            assertContrast("$name onAccent on accent", theme.onAccent, theme.accent, 4.5)
            assertContrast("$name success on background", theme.success, theme.background, 4.5)
            assertContrast("$name warning on background", theme.warning, theme.background, 4.5)
        }
    }

    @Test
    fun nonTextContrastPairsPassInBothPalettes() {
        for (theme in listOf(AppTheme.Light, AppTheme.Dark)) {
            val name = if (theme.isDark) "dark" else "light"
            assertContrast("$name emblem on crimson", theme.emblem, theme.crimson, 3.0)
            assertContrast("$name ring on background", theme.ring, theme.background, 3.0)
            assertContrast("$name ring on surface", theme.ring, theme.surface, 3.0)
            assertContrast("$name brandBlue on background", theme.brandBlue, theme.background, 3.0)
            assertContrast("$name brandBlue on surface", theme.brandBlue, theme.surface, 3.0)
            assertContrast("$name accent on surface", theme.accent, theme.surface, 3.0)
        }
    }

    @Test
    fun paletteMatchesTheSharedTokens() {
        val light = AppTheme.Light
        assertEquals(argb(0xFF, 0xF4, 0xF4, 0xF2), light.background)
        assertEquals(argb(0xFF, 0xFF, 0xFF, 0xFF), light.surface)
        assertEquals(argb(0xFF, 0xF8, 0xF8, 0xF6), light.surface2)
        assertEquals(argb(0xFF, 0xEC, 0xEC, 0xE9), light.surface3)
        assertEquals(argb(0xFF, 0x1D, 0x1D, 0x1C), light.ink)
        assertEquals(argb(0xFF, 0x5F, 0x5F, 0x5B), light.muted)
        assertEquals(argb(0xFF, 0x6F, 0x6F, 0x69), light.faint)
        assertEquals(argb(0xFF, 0xD9, 0xD9, 0xD4), light.line)
        assertEquals(argb(0xFF, 0xC6, 0xC6, 0xC0), light.lineStrong)
        assertEquals(argb(0xFF, 0x24, 0x24, 0x23), light.accent)
        assertEquals(argb(0xFF, 0xFB, 0xFB, 0xF9), light.onAccent)
        assertEquals(argb(0xFF, 0xEC, 0xEC, 0xE8), light.accentSoft)
        assertEquals(argb(0xFF, 0x0A, 0x5B, 0xD7), light.link)
        assertEquals(argb(0xFF, 0x0A, 0x63, 0xFF), light.brandBlue)
        assertEquals(argb(0xFF, 0x0A, 0x63, 0xFF), light.ring)
        assertEquals(argb(0xFF, 0xEA, 0xF2, 0xFF), light.tint)
        assertEquals(argb(0xFF, 0xCF, 0xE0, 0xFF), light.tintStrong)
        assertEquals(argb(0xFF, 0x1E, 0x7A, 0x3B), light.success)
        assertEquals(argb(0xFF, 0x9A, 0x5B, 0x00), light.warning)
        assertEquals(argb(0xFF, 0xFF, 0xFF, 0xFF), light.chipBackground)
        assertEquals(argb(0xFF, 0xED, 0xED, 0xEA), light.segmentedTrack)
        assertEquals(argb(0xFF, 0xFF, 0xFF, 0xFF), light.segmentedActive)
        assertEquals(argb(0xFF, 0xDC, 0x14, 0x3C), light.crimson)
        assertEquals(argb(0xFF, 0x00, 0x38, 0x93), light.flagBlue)
        assertEquals(argb(0xFF, 0xFF, 0xFF, 0xFF), light.emblem)
        assertEquals(argb(18, 0x18, 0x18, 0x16), light.hairline)

        val dark = AppTheme.Dark
        assertEquals(argb(0xFF, 0x1E, 0x1E, 0x1E), dark.background)
        assertEquals(argb(0xFF, 0x27, 0x27, 0x27), dark.surface)
        assertEquals(argb(0xFF, 0x2E, 0x2E, 0x2E), dark.surface2)
        assertEquals(argb(0xFF, 0x38, 0x38, 0x38), dark.surface3)
        assertEquals(argb(0xFF, 0xE8, 0xE8, 0xE8), dark.ink)
        assertEquals(argb(0xFF, 0xAA, 0xAA, 0xAA), dark.muted)
        assertEquals(argb(0xFF, 0x9A, 0x9A, 0x9A), dark.faint)
        assertEquals(argb(0xFF, 0x3D, 0x3D, 0x3D), dark.line)
        assertEquals(argb(0xFF, 0x55, 0x55, 0x55), dark.lineStrong)
        assertEquals(argb(0xFF, 0xD7, 0xD7, 0xD7), dark.accent)
        assertEquals(argb(0xFF, 0x22, 0x22, 0x22), dark.onAccent)
        assertEquals(argb(0xFF, 0x35, 0x35, 0x35), dark.accentSoft)
        assertEquals(argb(0xFF, 0x8A, 0xB4, 0xFF), dark.link)
        assertEquals(argb(0xFF, 0x6B, 0xA3, 0xFF), dark.brandBlue)
        assertEquals(argb(0xFF, 0x8A, 0xB4, 0xFF), dark.ring)
        assertEquals(argb(0xFF, 0x1D, 0x31, 0x57), dark.tint)
        assertEquals(argb(0xFF, 0x29, 0x45, 0x79), dark.tintStrong)
        assertEquals(argb(0xFF, 0x7A, 0xD4, 0x8B), dark.success)
        assertEquals(argb(0xFF, 0xF0, 0xB4, 0x5B), dark.warning)
        assertEquals(argb(0xFF, 0x2B, 0x2B, 0x2B), dark.chipBackground)
        assertEquals(argb(0xFF, 0x2F, 0x2F, 0x2F), dark.segmentedTrack)
        assertEquals(argb(0xFF, 0x3E, 0x3E, 0x3E), dark.segmentedActive)
        // Night uses the dim deep crimson and softly pink emblem, not the daytime pair.
        assertEquals(argb(0xFF, 0x7A, 0x11, 0x29), dark.crimson)
        assertEquals(argb(0xFF, 0x00, 0x38, 0x93), dark.flagBlue)
        assertEquals(argb(0xFF, 0xF3, 0xE4, 0xE7), dark.emblem)
        assertEquals(argb(18, 0xFF, 0xFF, 0xFF), dark.hairline)

        assertTrue(AppTheme.of(true) == AppTheme.Dark)
        assertTrue(AppTheme.of(false) == AppTheme.Light)
    }

    @Test
    fun imeKeyboardSetupColoursStayUnchanged() {
        assertEquals(argb(0xFF, 10, 99, 255), SetupStyle.blue)
        assertEquals(argb(0xFF, 107, 163, 255), SetupStyle.ring)
        assertEquals(argb(0xFF, 23, 56, 110), SetupStyle.darkBlue)
        assertEquals(argb(0xFF, 29, 49, 87), SetupStyle.tint)
        assertEquals(argb(0xFF, 122, 212, 139), SetupStyle.success)
        assertEquals(argb(0xFF, 240, 180, 91), SetupStyle.warning)
    }

    @Test
    fun keyboardBetaBadgeKeepsItsOriginalPalette() {
        assertEquals(argb(0xFF, 165, 198, 255) to argb(0xFF, 29, 49, 87), betaTagColors(dark = true, keyboard = true))
        assertEquals(argb(0xFF, 8, 70, 180) to argb(0xFF, 217, 230, 255), betaTagColors(dark = false, keyboard = true))
        assertEquals(AppTheme.Dark.link to AppTheme.Dark.tint, betaTagColors(dark = true, keyboard = false))
        assertEquals(AppTheme.Light.link to AppTheme.Light.tint, betaTagColors(dark = false, keyboard = false))
    }

    @Test
    fun writingAppearanceLeavesOtherPreferencesIntact() {
        val stored = mutableMapOf<String, Any?>("neptype.padTextSize" to 18f, "neptype.keyboardSetup.state" to "done")
        val store = AppearanceStore(memoryPreferences(stored)) { false }
        store.write(AppearancePreference.LIGHT)
        assertEquals(AppearancePreference.LIGHT, store.read())
        assertEquals(18f, stored["neptype.padTextSize"])
        assertEquals("done", stored["neptype.keyboardSetup.state"])
        assertEquals("light", stored[AppearanceStore.KEY])
    }

    @Test
    fun freshInstallDefaultsToSystemAndSavesIt() {
        val stored = mutableMapOf<String, Any?>()
        val store = AppearanceStore(memoryPreferences(stored)) { false }
        assertEquals(AppearancePreference.SYSTEM, store.read())
        assertEquals("system", stored[AppearanceStore.KEY])
    }

    @Test
    fun existingInstallKeepsDarkOnceAndSavesIt() {
        val stored = mutableMapOf<String, Any?>("neptype.padTextSize" to 18f)
        val store = AppearanceStore(memoryPreferences(stored)) { false }
        assertEquals(AppearancePreference.DARK, store.read())
        assertEquals("dark", stored[AppearanceStore.KEY])
        // Once saved, a later reset of other preferences does not change appearance.
        stored.remove("neptype.padTextSize")
        assertEquals(AppearancePreference.DARK, store.read())
    }

    @Test
    fun savedDraftCountsAsExistingInstall() {
        val stored = mutableMapOf<String, Any?>()
        val store = AppearanceStore(memoryPreferences(stored)) { true }
        assertEquals(AppearancePreference.DARK, store.read())
        assertEquals("dark", stored[AppearanceStore.KEY])
    }

    @Test
    fun savedChoicePersistsAndInvalidFallsBack() {
        val stored = mutableMapOf<String, Any?>()
        val store = AppearanceStore(memoryPreferences(stored)) { false }
        store.write(AppearancePreference.LIGHT)
        assertEquals(AppearancePreference.LIGHT, store.read())
        assertEquals("light", stored[AppearanceStore.KEY])
        stored[AppearanceStore.KEY] = "sepia"
        assertEquals(AppearancePreference.SYSTEM, store.read())
        assertEquals("system", stored[AppearanceStore.KEY])
        stored[AppearanceStore.KEY] = "sepia"
        stored["other"] = true
        assertEquals(AppearancePreference.DARK, store.read())
    }

    @Test
    fun systemPreferenceFollowsTheDeviceAndChoicesDoNot() {
        assertEquals(true, AppearancePreference.SYSTEM.resolvedDark(true))
        assertEquals(false, AppearancePreference.SYSTEM.resolvedDark(false))
        assertEquals(false, AppearancePreference.LIGHT.resolvedDark(true))
        assertEquals(true, AppearancePreference.DARK.resolvedDark(false))
    }

    @Test
    fun stateTextNamesPreferenceAndResolvedSystemAppearance() {
        assertEquals("Light" to "Always light on this device", appearanceState(AppearancePreference.LIGHT, false))
        assertEquals("Dark" to "Always dark on this device", appearanceState(AppearancePreference.DARK, true))
        assertEquals("System" to "Following this device (dark now)", appearanceState(AppearancePreference.SYSTEM, true))
        assertEquals("System" to "Following this device (light now)", appearanceState(AppearancePreference.SYSTEM, false))
    }
}
