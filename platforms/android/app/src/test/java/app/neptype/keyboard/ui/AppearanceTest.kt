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
        assertEquals(argb(0xFF, 0xF4, 0xF4, 0xF2), AppTheme.Light.background)
        assertEquals(argb(0xFF, 0x1E, 0x1E, 0x1E), AppTheme.Dark.background)
        assertEquals(argb(0xFF, 0x6F, 0x6F, 0x69), AppTheme.Light.faint)
        assertEquals(argb(0xFF, 0x9A, 0x9A, 0x9A), AppTheme.Dark.faint)
        assertEquals(argb(0xFF, 30, 30, 30), AppTheme.Dark.background)
        assertEquals(argb(0xFF, 39, 39, 39), AppTheme.Dark.surface)
        assertEquals(argb(0xFF, 232, 232, 232), AppTheme.Dark.ink)
        assertEquals(argb(0xFF, 170, 170, 170), AppTheme.Dark.muted)
        assertEquals(argb(0xFF, 61, 61, 61), AppTheme.Dark.line)
        assertEquals(argb(0xFF, 215, 215, 215), AppTheme.Dark.accent)
        assertEquals(argb(0xFF, 34, 34, 34), AppTheme.Dark.onAccent)
        assertTrue(AppTheme.of(true) == AppTheme.Dark)
        assertTrue(AppTheme.of(false) == AppTheme.Light)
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
