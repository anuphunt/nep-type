package app.neptype.keyboard.ime

import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import kotlin.math.cos
import kotlin.math.sin

/**
 * Line icons in the style of the iPhone keyboard's symbols, drawn on a 24-unit grid
 * so they stay sharp at every density.
 */
enum class Icon {
    SHIFT, SHIFT_FILL, CAPS_LOCK, DELETE, RETURN, SEARCH, SEND, ARROW_RIGHT, ARROW_LEFT, CHECK, GLOBE, SMILE, CHEVRON_DOWN, CHEVRON_UP, SWAP, GEAR, CLOSE, CHEVRON_RIGHT, CHEVRON_LEFT, FULL_WIDTH,
    CLOCK, HAND, PAW, FORK_KNIFE, BALL, CAR, BULB, HEART, FLAG, CLIPBOARD, UNDO, REDO, MIC, MIC_OFF, LOCK, STOP;

    companion object {
        fun forEmojiGroup(symbol: String) = when (symbol) {
            "clock" -> CLOCK; "face.smiling" -> SMILE; "hand.wave" -> HAND; "pawprint" -> PAW
            "fork.knife" -> FORK_KNIFE; "soccerball" -> BALL; "car" -> CAR; "lightbulb" -> BULB
            "heart" -> HEART; else -> FLAG
        }
    }
}

object IconPainter {
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { strokeCap = Paint.Cap.ROUND; strokeJoin = Paint.Join.ROUND }
    private val path = Path()

    /** Draws [icon] centred in [box], [size] pixels tall, in [color]. */
    fun draw(canvas: Canvas, icon: Icon, box: RectF, size: Float, color: Int) {
        val s = size / 24f
        canvas.save()
        canvas.translate(box.centerX() - 12 * s, box.centerY() - 12 * s)
        canvas.scale(s, s)
        paint.color = color
        paint.strokeWidth = 1.7f
        paint.style = Paint.Style.STROKE
        path.reset()
        when (icon) {
            Icon.SHIFT, Icon.SHIFT_FILL, Icon.CAPS_LOCK -> {
                val top = if (icon == Icon.CAPS_LOCK) 2.5f else 3.5f
                val bottom = if (icon == Icon.CAPS_LOCK) 16f else 20f
                path.moveTo(12f, top); path.lineTo(21f, 12.5f); path.lineTo(16f, 12.5f); path.lineTo(16f, bottom)
                path.lineTo(8f, bottom); path.lineTo(8f, 12.5f); path.lineTo(3f, 12.5f); path.close()
                if (icon != Icon.SHIFT) paint.style = Paint.Style.FILL_AND_STROKE
                canvas.drawPath(path, paint)
                if (icon == Icon.CAPS_LOCK) {
                    paint.style = Paint.Style.FILL_AND_STROKE
                    canvas.drawRect(8f, 19f, 16f, 21f, paint)
                }
            }
            Icon.DELETE -> {
                path.moveTo(8f, 5f); path.lineTo(21f, 5f); path.quadTo(22.5f, 5f, 22.5f, 6.5f); path.lineTo(22.5f, 17.5f)
                path.quadTo(22.5f, 19f, 21f, 19f); path.lineTo(8f, 19f); path.lineTo(1.5f, 12f); path.close()
                canvas.drawPath(path, paint)
                canvas.drawLine(11.5f, 9f, 17.5f, 15f, paint)
                canvas.drawLine(17.5f, 9f, 11.5f, 15f, paint)
            }
            Icon.RETURN -> {
                path.moveTo(20f, 5f); path.lineTo(20f, 14f); path.lineTo(5f, 14f)
                path.moveTo(9.5f, 9.5f); path.lineTo(5f, 14f); path.lineTo(9.5f, 18.5f)
                canvas.drawPath(path, paint)
            }
            Icon.SEARCH -> {
                canvas.drawCircle(10f, 10f, 6.5f, paint)
                canvas.drawLine(14.8f, 14.8f, 20.5f, 20.5f, paint)
            }
            Icon.SEND -> {
                path.moveTo(3f, 4f); path.lineTo(21f, 12f); path.lineTo(3f, 20f); path.lineTo(5.5f, 12f); path.close()
                path.moveTo(5.5f, 12f); path.lineTo(12f, 12f)
                canvas.drawPath(path, paint)
            }
            Icon.ARROW_RIGHT, Icon.ARROW_LEFT -> {
                if (icon == Icon.ARROW_LEFT) { canvas.scale(-1f, 1f, 12f, 12f) }
                path.moveTo(4f, 12f); path.lineTo(20f, 12f); path.moveTo(14f, 6f); path.lineTo(20f, 12f); path.lineTo(14f, 18f)
                canvas.drawPath(path, paint)
            }
            Icon.CHECK -> { path.moveTo(4.5f, 12.5f); path.lineTo(9.5f, 17.5f); path.lineTo(19.5f, 7f); canvas.drawPath(path, paint) }
            Icon.GLOBE -> {
                canvas.drawCircle(12f, 12f, 9.5f, paint)
                canvas.drawOval(RectF(7.5f, 2.5f, 16.5f, 21.5f), paint)
                canvas.drawLine(12f, 2.5f, 12f, 21.5f, paint)
                canvas.drawLine(2.5f, 12f, 21.5f, 12f, paint)
                path.moveTo(4.2f, 7f); path.quadTo(12f, 9.5f, 19.8f, 7f)
                path.moveTo(4.2f, 17f); path.quadTo(12f, 14.5f, 19.8f, 17f)
                canvas.drawPath(path, paint)
            }
            Icon.SMILE -> {
                canvas.drawCircle(12f, 12f, 9.5f, paint)
                paint.style = Paint.Style.FILL
                canvas.drawCircle(8.8f, 9.8f, 1.2f, paint)
                canvas.drawCircle(15.2f, 9.8f, 1.2f, paint)
                paint.style = Paint.Style.STROKE
                canvas.drawArc(RectF(7.5f, 9f, 16.5f, 17f), 25f, 130f, false, paint)
            }
            Icon.CHEVRON_DOWN -> { path.moveTo(6f, 9.5f); path.lineTo(12f, 15.5f); path.lineTo(18f, 9.5f); canvas.drawPath(path, paint) }
            Icon.CHEVRON_UP -> { path.moveTo(6f, 15f); path.lineTo(12f, 9f); path.lineTo(18f, 15f); canvas.drawPath(path, paint) }
            Icon.CHEVRON_RIGHT -> { path.moveTo(9f, 6f); path.lineTo(15f, 12f); path.lineTo(9f, 18f); canvas.drawPath(path, paint) }
            Icon.CHEVRON_LEFT -> { path.moveTo(15f, 6f); path.lineTo(9f, 12f); path.lineTo(15f, 18f); canvas.drawPath(path, paint) }
            Icon.FULL_WIDTH -> {
                // An arrow into each corner.
                for (x in listOf(-1f, 1f)) for (y in listOf(-1f, 1f)) {
                    path.moveTo(12 + 3.5f * x, 12 + 8f * y); path.lineTo(12 + 8f * x, 12 + 8f * y); path.lineTo(12 + 8f * x, 12 + 3.5f * y)
                    path.moveTo(12 + 8f * x, 12 + 8f * y); path.lineTo(12 + 3f * x, 12 + 3f * y)
                }
                canvas.drawPath(path, paint)
            }
            Icon.CLOSE -> { canvas.drawLine(6f, 6f, 18f, 18f, paint); canvas.drawLine(18f, 6f, 6f, 18f, paint) }
            Icon.GEAR -> {
                // Eight teeth, each with a wide foot and a narrower top.
                for (tooth in 0 until 8) for ((degrees, radius) in listOf(-14f to 7.4f, -8.5f to 9.8f, 8.5f to 9.8f, 14f to 7.4f)) {
                    val a = Math.toRadians((45 * tooth + degrees).toDouble())
                    val x = 12f + radius * cos(a).toFloat(); val y = 12f + radius * sin(a).toFloat()
                    if (path.isEmpty) path.moveTo(x, y) else path.lineTo(x, y)
                }
                path.close(); canvas.drawPath(path, paint)
                canvas.drawCircle(12f, 12f, 3.1f, paint)
            }
            Icon.SWAP -> {
                path.moveTo(4f, 9f); path.lineTo(19f, 9f); path.moveTo(15.5f, 5.5f); path.lineTo(19f, 9f); path.lineTo(15.5f, 12.5f)
                path.moveTo(20f, 15f); path.lineTo(5f, 15f); path.moveTo(8.5f, 11.5f); path.lineTo(5f, 15f); path.lineTo(8.5f, 18.5f)
                canvas.drawPath(path, paint)
            }
            Icon.UNDO, Icon.REDO -> {
                if (icon == Icon.REDO) canvas.scale(-1f, 1f, 12f, 12f)
                // A curved arrow pointing back to the left: revert to the typed word. Its ink
                // stays inside RestoreChip.UNDO_MIN_X..UNDO_MAX_X so the arrow clears the word.
                val left = RestoreChip.UNDO_MIN_X
                val right = RestoreChip.UNDO_MAX_X
                val top = RestoreChip.UNDO_MIN_Y
                val bottom = RestoreChip.UNDO_MAX_Y
                path.moveTo(8f, top); path.lineTo(left, 9f); path.lineTo(8f, 13.5f)
                path.moveTo(left, 9f); path.lineTo(12.5f, 9f)
                path.cubicTo(16f, 9f, right, 11.2f, right, 14.5f)
                path.cubicTo(right, 17.8f, 16f, bottom, 12.5f, bottom)
                path.lineTo(9f, bottom)
                canvas.drawPath(path, paint)
            }
            Icon.CLOCK -> {
                canvas.drawCircle(12f, 12f, 9.5f, paint)
                path.moveTo(12f, 6.5f); path.lineTo(12f, 12f); path.lineTo(16f, 14f); canvas.drawPath(path, paint)
            }
            Icon.HAND -> {
                // Palm with four fingers and a thumb.
                path.moveTo(7f, 13f); path.lineTo(7f, 6.5f); path.quadTo(8.25f, 5f, 9.5f, 6.5f); path.lineTo(9.5f, 11f)
                path.moveTo(9.5f, 5f); path.quadTo(10.75f, 3.5f, 12f, 5f); path.lineTo(12f, 11f)
                path.moveTo(12f, 5.5f); path.quadTo(13.25f, 4f, 14.5f, 5.5f); path.lineTo(14.5f, 11.5f)
                path.moveTo(14.5f, 7.5f); path.quadTo(15.75f, 6f, 17f, 7.5f); path.lineTo(17f, 14.5f)
                path.quadTo(17f, 21f, 11.5f, 21f); path.quadTo(8f, 21f, 6.3f, 17.8f); path.lineTo(3.8f, 13.2f)
                path.quadTo(4.6f, 11.5f, 6.2f, 12.6f); path.lineTo(7f, 13.6f)
                canvas.drawPath(path, paint)
            }
            Icon.PAW -> {
                paint.style = Paint.Style.FILL
                canvas.drawOval(RectF(7.5f, 12.5f, 16.5f, 20f), paint)
                canvas.drawOval(RectF(4f, 8.5f, 7.5f, 12.5f), paint)
                canvas.drawOval(RectF(16.5f, 8.5f, 20f, 12.5f), paint)
                canvas.drawOval(RectF(8f, 4f, 11.2f, 9f), paint)
                canvas.drawOval(RectF(12.8f, 4f, 16f, 9f), paint)
            }
            Icon.FORK_KNIFE -> {
                path.moveTo(6f, 3f); path.lineTo(6f, 8f); path.quadTo(6f, 10.5f, 8f, 10.5f); path.quadTo(10f, 10.5f, 10f, 8f); path.lineTo(10f, 3f)
                path.moveTo(8f, 3f); path.lineTo(8f, 21f)
                path.moveTo(17f, 21f); path.lineTo(17f, 3f); path.quadTo(14f, 5f, 14f, 10f); path.lineTo(14f, 13f); path.lineTo(17f, 13f)
                canvas.drawPath(path, paint)
            }
            Icon.BALL -> {
                canvas.drawCircle(12f, 12f, 9.5f, paint)
                for (i in 0 until 5) {
                    val a = Math.toRadians((-90 + 72 * i).toDouble())
                    val x = 12f + 3.6f * cos(a).toFloat(); val y = 12f + 3.6f * sin(a).toFloat()
                    if (i == 0) path.moveTo(x, y) else path.lineTo(x, y)
                    canvas.drawLine(x, y, 12f + 9.5f * cos(a).toFloat(), 12f + 9.5f * sin(a).toFloat(), paint)
                }
                path.close(); canvas.drawPath(path, paint)
            }
            Icon.CAR -> {
                path.moveTo(3f, 16f); path.lineTo(3f, 12.5f); path.lineTo(5.5f, 7f); path.quadTo(6f, 6f, 7.2f, 6f); path.lineTo(16.8f, 6f)
                path.quadTo(18f, 6f, 18.5f, 7f); path.lineTo(21f, 12.5f); path.lineTo(21f, 16f); path.close()
                path.moveTo(3.5f, 12.5f); path.lineTo(20.5f, 12.5f)
                canvas.drawPath(path, paint)
                canvas.drawLine(5f, 16f, 5f, 19f, paint); canvas.drawLine(19f, 16f, 19f, 19f, paint)
            }
            Icon.BULB -> {
                path.moveTo(9f, 17f); path.lineTo(9f, 14.5f); path.quadTo(5.5f, 12.5f, 5.5f, 9f); path.quadTo(5.5f, 2.8f, 12f, 2.8f)
                path.quadTo(18.5f, 2.8f, 18.5f, 9f); path.quadTo(18.5f, 12.5f, 15f, 14.5f); path.lineTo(15f, 17f); path.close()
                canvas.drawPath(path, paint)
                canvas.drawLine(9.5f, 20f, 14.5f, 20f, paint)
            }
            Icon.HEART -> {
                path.moveTo(12f, 20f); path.cubicTo(4f, 14.5f, 2.5f, 11f, 2.5f, 8.5f); path.cubicTo(2.5f, 5.5f, 4.8f, 3.5f, 7.3f, 3.5f)
                path.cubicTo(9.3f, 3.5f, 11f, 4.8f, 12f, 6.5f); path.cubicTo(13f, 4.8f, 14.7f, 3.5f, 16.7f, 3.5f)
                path.cubicTo(19.2f, 3.5f, 21.5f, 5.5f, 21.5f, 8.5f); path.cubicTo(21.5f, 11f, 20f, 14.5f, 12f, 20f); path.close()
                canvas.drawPath(path, paint)
            }
            Icon.CLIPBOARD -> {
                // A board with its clip, as on the iPhone's paste button.
                canvas.drawRoundRect(RectF(5f, 4.5f, 19f, 21f), 2.5f, 2.5f, paint)
                canvas.drawRoundRect(RectF(9f, 2.5f, 15f, 6.5f), 1.5f, 1.5f, paint)
                canvas.drawLine(8.5f, 11f, 15.5f, 11f, paint)
                canvas.drawLine(8.5f, 15f, 13.5f, 15f, paint)
            }
            Icon.MIC, Icon.MIC_OFF -> {
                canvas.drawRoundRect(RectF(9f, 2.5f, 15f, 14f), 3f, 3f, paint)
                path.addArc(RectF(5.5f, 5f, 18.5f, 18f), 0f, 180f)
                path.moveTo(12f, 18f); path.lineTo(12f, 21.5f)
                if (icon == Icon.MIC_OFF) { path.moveTo(4f, 3.5f); path.lineTo(20f, 20.5f) }
                canvas.drawPath(path, paint)
            }
            Icon.LOCK -> {
                canvas.drawRoundRect(RectF(5f, 11f, 19f, 20f), 2f, 2f, paint)
                path.moveTo(8f, 11f); path.lineTo(8f, 8f); path.arcTo(RectF(8f, 4f, 16f, 12f), 180f, 180f)
                path.lineTo(16f, 11f)
                canvas.drawPath(path, paint)
            }
            Icon.STOP -> {
                paint.style = Paint.Style.FILL
                canvas.drawRoundRect(RectF(7f, 7f, 17f, 17f), 2f, 2f, paint)
            }
            Icon.FLAG -> {
                canvas.drawLine(5f, 3f, 5f, 21.5f, paint)
                path.moveTo(5f, 4f); path.quadTo(8.5f, 2.5f, 12f, 4f); path.quadTo(15.5f, 5.5f, 19f, 4f); path.lineTo(19f, 13f)
                path.quadTo(15.5f, 14.5f, 12f, 13f); path.quadTo(8.5f, 11.5f, 5f, 13f)
                canvas.drawPath(path, paint)
            }
        }
        canvas.restore()
    }
}
