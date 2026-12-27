package app.neptype.keyboard.ui

import android.content.Context
import android.content.res.Configuration
import android.graphics.Color
import android.os.Build
import android.util.TypedValue
import kotlin.math.roundToInt

/** The iPhone app's dark palette, value for value. */
object Graphite {
    val background = gray(30)
    val surface = gray(39)
    val ink = gray(232)
    val muted = gray(170)
    val line = gray(61)
    val accent = gray(215)
    val onAccent = gray(34)
}

/** Setup guide colours, as on iPhone. */
object SetupStyle {
    val blue = Color.rgb(10, 99, 255)
    val darkBlue = Color.rgb(23, 56, 110)
    val ring = Color.rgb(107, 163, 255)
    /** The dark blue behind anything the pictures point at. */
    val tint = Color.rgb(29, 49, 87)
    val success = Color.rgb(122, 212, 139)
    val warning = Color.rgb(240, 180, 91)
    val promptBackground = gray(48)
    val promptBorder = gray(90)
}

/**
 * The keyboard's colours follow the system light or dark setting. Keys use the phone's own
 * Material You colours where Android has them (12 and later), the same tones Gboard uses, so
 * someone coming from Gboard sees the keyboard they know. Older phones get Gboard's default blue.
 */
class KeyboardColors(val dark: Boolean, private val context: Context? = null) {
    private val system = context != null && Build.VERSION.SDK_INT >= 31
    private fun tone(id: Int, fallback: Int) = if (system) context!!.getColor(id) else fallback

    val background = if (dark) tone(android.R.color.system_neutral1_900, Color.rgb(26, 27, 32))
        else tone(android.R.color.system_neutral1_50, Color.rgb(241, 240, 247))
    val key = if (dark) tone(android.R.color.system_neutral1_800, Color.rgb(47, 48, 54)) else Color.WHITE
    /** Shift, delete, comma, full stop and the symbol page keys. */
    val functionKey = if (dark) tone(android.R.color.system_neutral1_700, Color.rgb(69, 70, 76))
        else tone(android.R.color.system_accent2_100, Color.rgb(220, 226, 249))
    /** ?123 and ABC. */
    val pageKey = if (dark) tone(android.R.color.system_accent2_300, Color.rgb(164, 171, 193))
        else tone(android.R.color.system_accent2_200, Color.rgb(192, 198, 220))
    /** Return, search, send and the other editor actions. */
    val actionKey = if (dark) tone(android.R.color.system_accent1_100, Color.rgb(217, 226, 255))
        else tone(android.R.color.system_accent1_200, Color.rgb(176, 198, 255))
    /** Text on the page and action keys, which stay light in dark mode. */
    val onAccent = tone(android.R.color.system_neutral1_900, Color.rgb(26, 27, 32))
    val text = if (dark) tone(android.R.color.system_neutral1_100, Color.rgb(227, 226, 233))
        else tone(android.R.color.system_neutral1_900, Color.rgb(26, 27, 32))
    val secondaryText = if (dark) gray(166) else gray(97)
    /** The small digit in the corner of q to p. */
    val hint = if (dark) tone(android.R.color.system_neutral1_300, Color.rgb(145, 144, 151))
        else tone(android.R.color.system_neutral1_600, Color.rgb(94, 94, 101))
    val divider = if (dark) gray(64) else gray(166)
    val selectedPrediction = if (dark) gray(61) else Color.WHITE
    /** Behind the three typing modes in the settings panel. */
    val settingsTrack = if (dark) gray(43) else Color.rgb(221, 224, 230)
    /** The switch when off, and the lines between rows in the settings panel. */
    val settingsOff = if (dark) gray(110) else gray(166)
    val popup = if (dark) tone(android.R.color.system_neutral1_700, gray(92)) else Color.WHITE
    /** The highlighted choice in a held key's menu. */
    val popupSelected = actionKey
    val pressed = if (dark) tone(android.R.color.system_neutral1_600, gray(122))
        else tone(android.R.color.system_neutral1_100, Color.rgb(227, 226, 233))
    val shadow = if (dark) Color.argb(60, 0, 0, 0) else Color.argb(80, 0, 0, 0)

    /** Same Material You tones: false after a new wallpaper or color choice, as well as light/dark. */
    fun sameAs(other: KeyboardColors) =
        listOf(background, key, pageKey, actionKey, popup, pressed) ==
            listOf(other.background, other.key, other.pageKey, other.actionKey, other.popup, other.pressed)

    companion object {
        fun isDark(context: Context) =
            (context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES
    }
}

fun gray(value: Int) = Color.rgb(value, value, value)

/** iOS points map to Android dp one to one. */
fun Context.dp(value: Float): Int = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, value, resources.displayMetrics).roundToInt()
fun Context.dp(value: Int): Int = dp(value.toFloat())
fun Context.dpf(value: Float): Float = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, value, resources.displayMetrics)
