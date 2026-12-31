package app.neptype.keyboard.ui

import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * Sun, moon and System artwork adapted from Sanam Pakuwal's nepali-theme-toggle
 * (https://nepali-theme-toggle.sanam.me, MIT, Copyright (c) 2026 Sanam Pakuwal).
 * Geometry and colours follow the reference's glyphs.ts and template.ts; see
 * THIRD_PARTY_NOTICES.md. Kept as plain paths so every Android control draws the same shapes.
 */
object FlagGlyphs {
    private const val SUN_RAYS =
        "M2.108 7.866L0 12.84L-2.108 7.866ZM-2.108 7.866L-6.42 11.12L-5.758 5.758Z" +
            "M-5.758 5.758L-11.12 6.42L-7.866 2.108ZM-7.866 2.108L-12.84 0L-7.866-2.108Z" +
            "M-7.866-2.108L-11.12-6.42L-5.758-5.758ZM-5.758-5.758L-6.42-11.12L-2.108-7.866Z" +
            "M-2.108-7.866L0-12.84L2.108-7.866ZM2.108-7.866L6.42-11.12L5.758-5.758Z" +
            "M5.758-5.758L11.12-6.42L7.866-2.108ZM7.866-2.108L12.84 0L7.866 2.108Z" +
            "M7.866 2.108L11.12 6.42L5.758 5.758ZM5.758 5.758L6.42 11.12L2.108 7.866Z"
    private const val MOON_CRESCENT =
        "M-11.95 23.483A12.84 12.84 0 0 0 11.95 23.483A11.95 11.95 0 0 1-11.95 23.483Z"
    private const val MOON_RAYS =
        "M2.128 23.907L1.507 21.47L0 23.484ZM3.932 25.113L4.291 22.623L2.128 23.907Z" +
            "M5.138 26.917L6.422 24.754L3.932 25.113ZM5.561 29.045L7.575 27.538L5.138 26.917Z" +
            "M5.138 31.173L7.575 30.552L5.561 29.045ZM3.932 32.977L6.422 33.336L5.138 31.173Z" +
            "M0 23.484L-1.507 21.47L-2.128 23.907ZM-2.128 23.907L-4.291 22.623L-3.932 25.113Z" +
            "M-3.932 25.113L-6.422 24.754L-5.138 26.917ZM-5.138 26.917L-7.575 27.538L-5.561 29.045Z" +
            "M-5.561 29.045L-7.575 30.552L-5.138 31.173ZM-5.138 31.173L-6.422 33.336L-3.932 32.977Z"
    private const val SYSTEM_HALF = "M0-11A11 11 0 0 1 0 11Z"

    private val sunRays by lazy { SvgPath.parse(SUN_RAYS) }
    private val moonCrescent by lazy { SvgPath.parse(MOON_CRESCENT) }
    private val moonRays by lazy { SvgPath.parse(MOON_RAYS) }
    private val systemHalf by lazy { SvgPath.parse(SYSTEM_HALF) }

    /** Draws the reference sun centred in the square of [size] at ([left], [top]). */
    fun drawSun(canvas: Canvas, left: Float, top: Float, size: Float, color: Int, paint: Paint) {
        val scale = size / 26f
        canvas.save()
        canvas.translate(left, top)
        canvas.scale(scale, scale)
        canvas.translate(13f, 13f)
        paint.style = Paint.Style.FILL
        paint.color = color
        canvas.drawCircle(0f, 0f, 8.143f, paint)
        canvas.drawPath(sunRays, paint)
        canvas.restore()
    }

    /** Draws the reference crescent-over-disc moon. */
    fun drawMoon(canvas: Canvas, left: Float, top: Float, size: Float, color: Int, paint: Paint) {
        val scale = size / 25f
        canvas.save()
        canvas.translate(left, top)
        canvas.scale(scale, scale)
        canvas.translate(12.5f, -15.95f)
        paint.style = Paint.Style.FILL
        paint.color = color
        canvas.drawPath(moonCrescent, paint)
        canvas.drawCircle(0f, 29.045f, 5.561f, paint)
        canvas.drawPath(moonRays, paint)
        canvas.restore()
    }

    /** Draws the half-disc-in-ring System glyph. */
    fun drawSystem(canvas: Canvas, left: Float, top: Float, size: Float, color: Int, paint: Paint) {
        val scale = size / 26f
        canvas.save()
        canvas.translate(left, top)
        canvas.scale(scale, scale)
        canvas.translate(13f, 13f)
        paint.style = Paint.Style.FILL
        paint.color = color
        canvas.drawPath(systemHalf, paint)
        paint.style = Paint.Style.STROKE
        paint.strokeWidth = 2.8f
        canvas.drawCircle(0f, 0f, 9.6f, paint)
        canvas.restore()
        paint.style = Paint.Style.FILL
    }
}

/** Minimal SVG path parser for the fixed M/L/A/Z glyph paths above. */
internal object SvgPath {
    private val tokens = Regex("[MmLlHhVvCcSsQqTtAaZz]|[-+]?(?:\\d*\\.\\d+|\\d+\\.?)(?:[eE][-+]?\\d+)?")

    fun parse(data: String): Path {
        val parts = tokens.findAll(data).map { it.value }.toList()
        val path = Path()
        var i = 0
        var command = ' '
        var x = 0f
        var y = 0f
        var startX = 0f
        var startY = 0f
        fun number(): Float = parts[i++].toFloat()
        while (i < parts.size) {
            val token = parts[i]
            if (token[0].isLetter()) {
                command = token[0]
                i++
            }
            when (command) {
                'M' -> {
                    x = number(); y = number()
                    path.moveTo(x, y)
                    startX = x; startY = y
                    command = 'L'
                }
                'L' -> {
                    x = number(); y = number()
                    path.lineTo(x, y)
                }
                'A' -> {
                    val rx = number(); val ry = number(); val rotation = number()
                    val largeArc = number() != 0f; val sweep = number() != 0f
                    val endX = number(); val endY = number()
                    arcTo(path, x, y, rx, ry, rotation, largeArc, sweep, endX, endY)
                    x = endX; y = endY
                }
                'Z', 'z' -> {
                    path.close()
                    x = startX; y = startY
                }
                else -> error("Unsupported SVG path command $command")
            }
        }
        return path
    }

    private fun arcTo(path: Path, x1: Float, y1: Float, rxIn: Float, ryIn: Float, rotationDeg: Float,
                      largeArc: Boolean, sweep: Boolean, x2: Float, y2: Float) {
        var rx = abs(rxIn)
        var ry = abs(ryIn)
        if (rx == 0f || ry == 0f || (x1 == x2 && y1 == y2)) {
            path.lineTo(x2, y2)
            return
        }
        val phi = Math.toRadians(rotationDeg.toDouble())
        val cosPhi = cos(phi).toFloat()
        val sinPhi = sin(phi).toFloat()
        val dx = (x1 - x2) / 2f
        val dy = (y1 - y2) / 2f
        val x1p = cosPhi * dx + sinPhi * dy
        val y1p = -sinPhi * dx + cosPhi * dy
        val lambda = x1p * x1p / (rx * rx) + y1p * y1p / (ry * ry)
        if (lambda > 1f) {
            val factor = sqrt(lambda.toDouble()).toFloat()
            rx *= factor; ry *= factor
        }
        val rx2 = rx * rx
        val ry2 = ry * ry
        val x1p2 = x1p * x1p
        val y1p2 = y1p * y1p
        val numerator = max(0.0, (rx2 * ry2 - rx2 * y1p2 - ry2 * x1p2).toDouble())
        val denominator = (rx2 * y1p2 + ry2 * x1p2).toDouble()
        val coefficient = (if (largeArc == sweep) -1.0 else 1.0) * sqrt(numerator / denominator)
        val cxp = (coefficient * rx * y1p / ry).toFloat()
        val cyp = (-coefficient * ry * x1p / rx).toFloat()
        val cx = cosPhi * cxp - sinPhi * cyp + (x1 + x2) / 2f
        val cy = sinPhi * cxp + cosPhi * cyp + (y1 + y2) / 2f
        fun angle(ux: Float, uy: Float, vx: Float, vy: Float): Double =
            atan2((ux * vy - uy * vx).toDouble(), (ux * vx + uy * vy).toDouble())
        val ux = (x1p - cxp) / rx
        val uy = (y1p - cyp) / ry
        val vx = (-x1p - cxp) / rx
        val vy = (-y1p - cyp) / ry
        val theta1 = angle(1f, 0f, ux, uy)
        var delta = angle(ux, uy, vx, vy)
        if (!sweep && delta > 0) delta -= Math.PI * 2
        if (sweep && delta < 0) delta += Math.PI * 2
        val oval = RectF(cx - rx, cy - ry, cx + rx, cy + ry)
        if (rotationDeg == 0f) {
            path.arcTo(oval, Math.toDegrees(theta1).toFloat(), Math.toDegrees(delta).toFloat(), false)
        } else {
            val arc = Path()
            arc.arcTo(oval, Math.toDegrees(theta1).toFloat(), Math.toDegrees(delta).toFloat(), false)
            val matrix = android.graphics.Matrix()
            matrix.postRotate(rotationDeg, cx, cy)
            arc.transform(matrix)
            path.addPath(arc)
        }
    }
}
