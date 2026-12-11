package app.neptype.keyboard.ui

import android.content.Context
import android.content.res.Configuration
import android.graphics.Color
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
    val success = Color.rgb(122, 212, 139)
    val warning = Color.rgb(240, 180, 91)
    val promptBackground = gray(48)
    val promptBorder = gray(90)
}

/** The keyboard's colours follow the system light or dark setting, as on iPhone. */
class KeyboardColors(dark: Boolean) {
    val background = if (dark) Color.rgb(22, 22, 24) else Color.rgb(209, 212, 217)
    val key = if (dark) gray(59) else Color.WHITE
    /** Shift, delete, 123 and return: darker than letters, as on iPhone. */
    val functionKey = if (dark) gray(43) else Color.rgb(171, 177, 186)
    val text = if (dark) Color.WHITE else Color.BLACK
    val secondaryText = if (dark) gray(166) else gray(97)
    val divider = if (dark) gray(64) else gray(166)
    val selectedPrediction = if (dark) gray(61) else gray(240)
    val popup = if (dark) gray(92) else Color.WHITE
    val pressed = if (dark) gray(122) else gray(230)
    val shadow = if (dark) Color.argb(60, 0, 0, 0) else Color.argb(80, 0, 0, 0)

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
