package app.neptype.keyboard.ui

import android.animation.Animator
import android.animation.AnimatorListenerAdapter
import android.animation.ArgbEvaluator
import android.animation.ValueAnimator
import android.app.Activity
import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RadialGradient
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import android.graphics.drawable.ColorDrawable
import android.os.Build
import android.os.SystemClock
import android.view.Gravity
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import android.view.WindowInsetsController
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import android.view.animation.DecelerateInterpolator
import android.view.animation.LinearInterpolator
import android.view.animation.PathInterpolator
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sin

private val flagCurve = PathInterpolator(0.22f, 1f, 0.36f, 1f)
private val fadeCurve = PathInterpolator(0.25f, 0.1f, 0.25f, 1f)

private fun blend(a: Int, b: Int, t: Float): Int =
    ArgbEvaluator().evaluate(t.coerceIn(0f, 1f), a, b) as Int

private fun withAlpha(color: Int, alpha: Float): Int =
    (color and 0x00FFFFFF) or ((alpha.coerceIn(0f, 1f) * 255f).roundToInt() shl 24)

private fun animationsEnabled(): Boolean = ValueAnimator.areAnimatorsEnabled()

/** True when this view currently has TalkBack / accessibility focus. */
fun View.hasAccessibilityFocus(): Boolean =
    runCatching { createAccessibilityNodeInfo().isAccessibilityFocused }.getOrDefault(false)

/** True when this view or a descendant has accessibility focus. */
fun View.hasAccessibilityFocusWithin(): Boolean =
    hasAccessibilityFocus() || (this is ViewGroup && (0 until childCount).any { getChildAt(it).hasAccessibilityFocusWithin() })

/** Reads the saved preference, resolves it against the Activity's night mode and applies window chrome. */
fun Activity.applyAppearance(
    store: AppearanceStore,
    applyWindowBackground: Boolean = true,
): Triple<AppearancePreference, Boolean, AppTheme> {
    val preference = store.read()
    val dark = preference.resolvedDark(systemIsDark())
    val theme = AppTheme.of(dark)
    AppThemeState.current = theme
    applySystemBars(theme, applyWindowBackground)
    return Triple(preference, dark, theme)
}

@Suppress("DEPRECATION")
fun Activity.applySystemBars(theme: AppTheme, applyWindowBackground: Boolean = true) {
    window.statusBarColor = Color.TRANSPARENT
    window.navigationBarColor = Color.TRANSPARENT
    if (applyWindowBackground) window.setBackgroundDrawable(ColorDrawable(theme.background))
    if (Build.VERSION.SDK_INT >= 30) {
        val mask = WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS or WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS
        window.decorView.windowInsetsController?.setSystemBarsAppearance(if (theme.isDark) 0 else mask, mask)
    } else {
        val lightStatus = View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR
        val lightNavigation = if (Build.VERSION.SDK_INT >= 26) View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR else 0
        var flags = window.decorView.systemUiVisibility
        flags = if (theme.isDark) flags and (lightStatus or lightNavigation).inv() else flags or lightStatus or lightNavigation
        window.decorView.systemUiVisibility = flags
    }
}

/** A quiet day/night wash behind app screens: warm glow and rays in light, cool glow and stars in dark. */
class AmbientView(context: Context) : View(context) {
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val rect = RectF()
    private val clip = Path()
    private val raysPath = Path()
    private var glow: Shader? = null
    private var skyWash: Shader? = null
    private var rayMask: Shader? = null
    private var shaderWidth = 0
    private var shaderHeight = 0
    private var shaderDark: Boolean? = null
    private var startedAt = 0L
    private var running = false
    private val stars = ArrayList<Star>()

    private class Star(val x: Float, val y: Float, val radius: Float, val phase: Float, val speed: Float)

    private val tick = object : Runnable {
        override fun run() {
            if (!isAttachedToWindow || !isShown || windowVisibility != VISIBLE || !ValueAnimator.areAnimatorsEnabled()) {
                running = false
                return
            }
            invalidate()
            postOnAnimationDelayed(this, 33L)
        }
    }

    init {
        isClickable = false
        isFocusable = false
        importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO
        setWillNotDraw(false)
    }

    private fun prepare() {
        val theme = AppThemeState.current
        if (width == shaderWidth && height == shaderHeight && shaderDark == theme.isDark && glow != null) return
        shaderWidth = width
        shaderHeight = height
        shaderDark = theme.isDark
        if (width <= 0 || height <= 0) return
        val cx = width * 0.80f
        val cy = -height * 0.08f
        val radius = max(width, height) * 0.72f
        val colors = if (theme.isDark) {
            intArrayOf(argb(33, 0xBE, 0xD2, 0xFF), argb(10, 0xBE, 0xD2, 0xFF), argb(0, 0xBE, 0xD2, 0xFF))
        } else {
            intArrayOf(argb(66, 0xFF, 0xC4, 0x5C), argb(20, 0xFF, 0xC4, 0x5C), argb(0, 0xFF, 0xC4, 0x5C))
        }
        val positions = floatArrayOf(0f, 0.47f, 0.78f)
        glow = RadialGradient(cx, cy, radius, colors, positions, Shader.TileMode.CLAMP)
        val bg = theme.background
        if (theme.isDark) {
            skyWash = LinearGradient(
                0f, 0f, 0f, height.toFloat(),
                intArrayOf(argb(22, 150, 185, 255), argb(0, 150, 185, 255)),
                floatArrayOf(0f, 0.55f), Shader.TileMode.CLAMP,
            )
            rayMask = null
        } else {
            skyWash = LinearGradient(
                0f, 0f, 0f, height.toFloat(),
                intArrayOf(argb(34, 255, 252, 244), argb(0, 255, 252, 244), argb(10, 255, 224, 180)),
                floatArrayOf(0f, 0.42f, 1f), Shader.TileMode.CLAMP,
            )
            // Soft elliptical fade like the reference mask: rays stay near the top-right and melt away.
            rayMask = RadialGradient(
                0f, 0f, 1f,
                intArrayOf(withAlpha(bg, 0f), withAlpha(bg, 0f), bg, bg),
                floatArrayOf(0f, 0.18f, 0.78f, 1f), Shader.TileMode.CLAMP,
            )
        }
        clip.reset()
        rect.set(cx - width * 0.72f, cy - height * 0.62f, cx + width * 0.72f, cy + height * 0.62f)
        clip.addOval(rect, Path.Direction.CW)
        raysPath.reset()
        val reach = max(width, height) * 2f
        var angle = 0f
        while (angle < 360f) {
            val a1 = Math.toRadians((angle - 1.2f).toDouble())
            val a2 = Math.toRadians((angle + 1.2f).toDouble())
            raysPath.moveTo(0f, 0f)
            raysPath.lineTo((Math.cos(a1) * reach).toFloat(), (Math.sin(a1) * reach).toFloat())
            raysPath.lineTo((Math.cos(a2) * reach).toFloat(), (Math.sin(a2) * reach).toFloat())
            raysPath.close()
            angle += 12f
        }
        stars.clear()
        val stepX = context.dp(280)
        val stepY = context.dp(260)
        val field = height * 0.56f
        val pattern = arrayOf(
            floatArrayOf(24f, 40f, 0.55f), floatArrayOf(130f, 92f, 0.40f), floatArrayOf(210f, 18f, 0.48f),
            floatArrayOf(76f, 170f, 0.38f), floatArrayOf(250f, 140f, 0.62f), floatArrayOf(180f, 230f, 0.38f),
        )
        var row = -1
        var yBase = 0
        while (yBase < field) {
            var xBase = 0
            while (xBase < width) {
                for ((i, s) in pattern.withIndex()) {
                    val x = xBase + context.dpf(s[0])
                    val y = (row + 1) * stepY + context.dpf(s[1])
                    if (x > width || y > field) continue
                    stars.add(Star(x, y, context.dpf(s[2]), phase = i * 1.73f + row * 0.91f, speed = 0.55f + (i % 3) * 0.17f))
                }
                xBase += stepX
            }
            row++
            yBase += stepY
        }
    }

    private fun startTicker() {
        if (!isAttachedToWindow || !isShown || windowVisibility != VISIBLE) return
        if (!ValueAnimator.areAnimatorsEnabled()) {
            running = false
            return
        }
        if (running) return
        running = true
        startedAt = SystemClock.uptimeMillis()
        removeCallbacks(tick)
        postOnAnimation(tick)
    }

    private fun stopTicker() {
        running = false
        removeCallbacks(tick)
        invalidate()
    }

    private fun seconds(): Float = if (!running) 0f else (SystemClock.uptimeMillis() - startedAt) / 1000f

    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        startTicker()
    }

    override fun onDetachedFromWindow() {
        removeCallbacks(tick)
        running = false
        super.onDetachedFromWindow()
    }

    override fun onVisibilityChanged(changedView: View, visibility: Int) {
        super.onVisibilityChanged(changedView, visibility)
        if (visibility == VISIBLE && isAttachedToWindow) startTicker() else if (visibility != VISIBLE) stopTicker()
    }

    override fun onWindowVisibilityChanged(visibility: Int) {
        super.onWindowVisibilityChanged(visibility)
        if (visibility == VISIBLE && isAttachedToWindow) startTicker() else if (visibility != VISIBLE) stopTicker()
    }

    override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) {
        super.onSizeChanged(w, h, oldw, oldh)
        shaderWidth = 0
        invalidate()
    }

    override fun onDraw(canvas: Canvas) {
        prepare()
        val theme = AppThemeState.current
        val t = seconds()
        rect.set(0f, 0f, width.toFloat(), height.toFloat())
        paint.style = Paint.Style.FILL
        paint.shader = skyWash
        paint.alpha = 255
        canvas.drawRect(rect, paint)
        paint.shader = glow
        paint.alpha = (255f * (0.92f + 0.08f * sin(t * 0.55f))).roundToInt().coerceIn(0, 255)
        canvas.drawRect(rect, paint)
        if (!theme.isDark) {
            paint.shader = null
            paint.color = argb(255, 0xFF, 0xB8, 0x4C)
            paint.alpha = (18f * (0.85f + 0.15f * sin(t * 0.42f + 0.8f))).roundToInt().coerceIn(0, 255)
            val ox = width * 0.80f
            val oy = -height * 0.08f
            val sway = sin(t * 0.18f) * 3.5f
            canvas.save()
            canvas.clipPath(clip)
            canvas.translate(ox, oy)
            canvas.rotate(sway)
            canvas.drawPath(raysPath, paint)
            canvas.restore()
            paint.shader = rayMask
            paint.alpha = 255
            canvas.save()
            canvas.translate(ox, oy)
            canvas.scale(width * 0.72f, height * 0.62f)
            canvas.drawCircle(0f, 0f, 1f, paint)
            canvas.restore()
        } else {
            paint.shader = null
            paint.alpha = 255
            val field = height * 0.56f
            for (star in stars) {
                val mask = ((field - star.y) / (field * 0.72f)).coerceIn(0f, 1f)
                val twinkle = 0.68f + 0.32f * sin(t * star.speed + star.phase)
                val a = (92f * mask * mask * twinkle).roundToInt().coerceIn(0, 255)
                if (a <= 0) continue
                paint.color = argb(a, 0xFF, 0xFF, 0xFF)
                canvas.drawCircle(star.x, star.y, star.radius, paint)
            }
        }
        paint.alpha = 255
        paint.shader = null
    }
}

/** Cross-fades an old snapshot over the window with a warm dawn or cool dusk wash. */
object ThemeTransition {
    val enabled: Boolean get() = animationsEnabled()

    fun capture(view: View): Bitmap? {
        if (view.width <= 0 || view.height <= 0) return null
        return runCatching {
            val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
            view.draw(Canvas(bitmap))
            bitmap
        }.getOrNull()
    }

    fun boundsInWindow(view: View): android.graphics.Rect {
        val location = IntArray(2)
        view.getLocationInWindow(location)
        return android.graphics.Rect(location[0], location[1], location[0] + view.width, location[1] + view.height)
    }

    /**
     * Fades the old window out over the rebuilt UI while [lifted] (a live copy of the pressed
     * toggle) animates above the fade. The real control can stay hidden until [onDone].
     */
    fun play(
        activity: Activity,
        snapshot: Bitmap,
        towardDark: Boolean,
        lifted: View? = null,
        liftedBounds: android.graphics.Rect? = null,
        onDone: (() -> Unit)? = null,
    ) {
        if (!enabled) {
            onDone?.invoke()
            return
        }
        val host = activity.window.decorView as? FrameLayout
        if (host == null) {
            onDone?.invoke()
            return
        }
        val overlay = ImageView(activity).apply {
            setImageBitmap(snapshot)
            scaleType = ImageView.ScaleType.FIT_XY
            alpha = 1f
            importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
        }
        host.addView(overlay, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
        val wash = View(activity).apply {
            setBackgroundColor(if (towardDark) argb(255, 0x46, 0x74, 0xFF) else argb(255, 0xFF, 0xC4, 0x5C))
            importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
            isClickable = false
            alpha = 0f
        }
        host.addView(wash, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
        var liftedView: View? = null
        if (lifted != null && liftedBounds != null && liftedBounds.width() > 0 && liftedBounds.height() > 0) {
            val location = IntArray(2)
            host.getLocationInWindow(location)
            val params = FrameLayout.LayoutParams(liftedBounds.width(), liftedBounds.height()).apply {
                leftMargin = liftedBounds.left - location[0]
                topMargin = liftedBounds.top - location[1]
            }
            lifted.importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
            lifted.alpha = 1f
            host.addView(lifted, params)
            liftedView = lifted
        }
        val maxWash = if (towardDark) 0.20f else 0.18f
        val animator = ValueAnimator.ofFloat(0f, 1f).setDuration(600L)
        animator.interpolator = DecelerateInterpolator(1.4f)
        animator.addUpdateListener { anim ->
            val t = anim.animatedValue as Float
            overlay.alpha = 1f - t
            wash.alpha = maxWash * (1f - t)
            liftedView?.alpha = 1f
        }
        animator.addListener(object : AnimatorListenerAdapter() {
            override fun onAnimationEnd(animation: Animator) {
                host.removeView(overlay)
                host.removeView(wash)
                liftedView?.let { host.removeView(it) }
                onDone?.invoke()
            }
        })
        // Let the first rebuilt frame sit under the old snapshot before the fade starts.
        host.postOnAnimation { animator.start() }
    }
}

/** The reference `switch` variant: track plus sliding crimson knob with sun/moon glyphs. */
class FlagSwitchView(
    context: Context,
    initialPreference: AppearancePreference,
    initialDark: Boolean,
    fromDark: Boolean? = null,
    private val onToggle: () -> Unit,
) : View(context) {
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val track = RectF()
    private var preference = initialPreference
    private var dark = initialDark
    private var fromOn = (fromDark ?: initialDark).let { if (it) 1f else 0f }
    private var toOn = if (initialDark) 1f else 0f
    private var colorFrom = fromOn
    private var colorTo = toOn
    private var fraction = if (fromDark != null && fromDark != initialDark) 0f else 1f
    private var pendingStart = fromDark != null && fromDark != initialDark
    private var animator: ValueAnimator? = null
    private var pressAmount = 0f
    private var pressAnimator: ValueAnimator? = null
    private var lastPressed = false
    private var forceFocusRing = false

    init {
        isClickable = true
        isFocusable = true
        setOnClickListener { onToggle() }
        accessibilityDelegate = object : AccessibilityDelegate() {
            override fun onInitializeAccessibilityNodeInfo(host: View, info: AccessibilityNodeInfo) {
                super.onInitializeAccessibilityNodeInfo(host, info)
                info.className = "android.widget.Switch"
                info.isCheckable = true
                info.isChecked = dark
                info.contentDescription = label()
            }

            override fun onPopulateAccessibilityEvent(host: View, event: AccessibilityEvent) {
                super.onPopulateAccessibilityEvent(host, event)
                event.isChecked = dark
            }
        }
        contentDescription = label()
    }

    private fun label(): String = when {
        preference == AppearancePreference.SYSTEM ->
            "Dark theme, following system (${if (dark) "dark" else "light"} now)"
        else -> "Dark theme"
    }

    private fun easedMove(): Float = if (fraction >= 1f) 1f else flagCurve.getInterpolation(fraction.coerceIn(0f, 1f))
    private fun easedColor(): Float = if (fraction >= 1f) 1f else fadeCurve.getInterpolation(fraction.coerceIn(0f, 1f))

    private fun currentOn(): Float = fromOn + (toOn - fromOn) * easedMove()
    private fun currentColorOn(): Float = colorFrom + (colorTo - colorFrom) * easedColor()

    fun setState(preference: AppearancePreference, dark: Boolean) {
        val changed = this.preference != preference || this.dark != dark
        this.preference = preference
        this.dark = dark
        contentDescription = label()
        if (changed) {
            val target = if (dark) 1f else 0f
            val currentOn = currentOn()
            val currentColor = currentColorOn()
            animator?.cancel()
            fromOn = currentOn
            colorFrom = currentColor
            toOn = target
            colorTo = target
            if (currentOn == target && currentColor == target) {
                fraction = 1f
            } else {
                fraction = 0f
                pendingStart = true
                if (isAttachedToWindow) {
                    pendingStart = false
                    postOnAnimation { startAnimation() }
                }
            }
        }
        invalidate()
    }

    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        if (pendingStart) {
            pendingStart = false
            postOnAnimation { startAnimation() }
        }
    }

    private fun startAnimation() {
        animator?.cancel()
        if (!animationsEnabled() || fraction >= 1f) {
            fraction = 1f
            invalidate()
            return
        }
        val remaining = ((1f - fraction) * 450f).roundToInt().coerceAtLeast(1)
        val anim = ValueAnimator.ofFloat(fraction, 1f).setDuration(remaining.toLong())
        anim.interpolator = LinearInterpolator()
        anim.addUpdateListener {
            fraction = it.animatedValue as Float
            invalidate()
        }
        animator = anim
        anim.start()
    }

    private fun animatePress(pressed: Boolean) {
        pressAnimator?.cancel()
        val target = if (pressed) 1f else 0f
        if (!animationsEnabled()) { pressAmount = target; invalidate(); return }
        val anim = ValueAnimator.ofFloat(pressAmount, target).setDuration(200L)
        anim.interpolator = DecelerateInterpolator(1.4f)
        anim.addUpdateListener {
            pressAmount = it.animatedValue as Float
            invalidate()
        }
        pressAnimator = anim
        anim.start()
    }

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        setMeasuredDimension(context.dp(64), context.dp(44))
    }

    fun setForceFocusRing(on: Boolean) {
        forceFocusRing = on
        invalidate()
    }

    override fun onFocusChanged(gainFocus: Boolean, direction: Int, previouslyFocusedRect: android.graphics.Rect?) {
        super.onFocusChanged(gainFocus, direction, previouslyFocusedRect)
        invalidate()
    }

    override fun onDraw(canvas: Canvas) {
        val w = width.toFloat()
        val h = height.toFloat()
        val em = context.dpf(32f)
        val stroke = max(context.dpf(1f), 0.0417f * em)
        val trackW = 1.8333f * em
        val trackH = em
        val left = (w - trackW) / 2f
        val top = (h - trackH) / 2f
        track.set(left, top, left + trackW, top + trackH)
        val t = fraction.coerceIn(0f, 1f)
        val move = if (t >= 1f) 1f else flagCurve.getInterpolation(t)
        val colorT = if (t >= 1f) 1f else fadeCurve.getInterpolation(t)
        val fadeT = if (t >= 1f) 1f else fadeCurve.getInterpolation((t / 0.6f).coerceIn(0f, 1f))
        val on = fromOn + (toOn - fromOn) * move
        val colorOn = colorFrom + (colorTo - colorFrom) * colorT
        val fadeOn = fromOn + (toOn - fromOn) * fadeT
        val light = AppTheme.Light
        val night = AppTheme.Dark
        val ink = blend(light.ink, night.ink, colorOn)
        paint.style = Paint.Style.FILL
        paint.color = withAlpha(ink, 0.08f)
        canvas.drawRoundRect(track, trackH / 2f, trackH / 2f, paint)
        paint.style = Paint.Style.STROKE
        paint.strokeWidth = stroke
        paint.color = withAlpha(ink, 0.22f + 0.23f * (if (isPressed) 1f else pressAmount))
        canvas.drawRoundRect(track, trackH / 2f, trackH / 2f, paint)
        val knobD = 0.75f * em
        // Absolute offsets sit inside the reference's track border; keep the knob symmetric at both ends.
        val knobX = left + stroke + 0.0833f * em + on * 0.8333f * em
        val knobY = top + (trackH - knobD) / 2f
        val cx = knobX + knobD / 2f
        val cy = knobY + knobD / 2f
        paint.style = Paint.Style.FILL
        paint.color = argb(56, 0, 0, 0)
        canvas.drawCircle(cx, cy + context.dpf(1f), knobD / 2f, paint)
        val knob = blend(light.crimson, night.crimson, colorOn)
        val mark = blend(light.emblem, night.emblem, colorOn)
        paint.color = knob
        canvas.drawCircle(cx, cy, knobD / 2f, paint)
        val glyph = 0.58f * em
        val sunOpacity = (1f - fadeOn).coerceIn(0f, 1f)
        if (sunOpacity > 0.001f) {
            val alpha = (sunOpacity * 255f).roundToInt()
            canvas.save()
            canvas.rotate(90f * on, cx, cy)
            val scale = 1f - 0.4f * on
            canvas.scale(scale, scale, cx, cy)
            FlagGlyphs.drawSun(canvas, cx - glyph / 2f, cy - glyph / 2f, glyph, withAlpha(mark, alpha / 255f), paint)
            canvas.restore()
        }
        val moonOpacity = fadeOn.coerceIn(0f, 1f)
        if (moonOpacity > 0.001f) {
            val alpha = (moonOpacity * 255f).roundToInt()
            canvas.save()
            canvas.rotate(-90f * (1f - on), cx, cy)
            val scale = 0.6f + 0.4f * on
            canvas.scale(scale, scale, cx, cy)
            FlagGlyphs.drawMoon(canvas, cx - glyph / 2f, cy - glyph / 2f, glyph, withAlpha(mark, alpha / 255f), paint)
            canvas.restore()
        }
        if (isFocused || forceFocusRing) {
            val inset = context.dpf(2f)
            val ringStroke = context.dpf(2f)
            paint.style = Paint.Style.STROKE
            paint.strokeWidth = ringStroke
            paint.color = AppThemeState.current.ring
            val ring = RectF(track.left - inset - ringStroke / 2f, track.top - inset - ringStroke / 2f,
                track.right + inset + ringStroke / 2f, track.bottom + inset + ringStroke / 2f)
            canvas.drawRoundRect(ring, ring.height() / 2f, ring.height() / 2f, paint)
        }
        paint.style = Paint.Style.FILL
    }

    override fun drawableStateChanged() {
        super.drawableStateChanged()
        if (isPressed != lastPressed) {
            lastPressed = isPressed
            animatePress(isPressed)
        }
        invalidate()
    }

    override fun onDetachedFromWindow() {
        animator?.cancel()
        pressAnimator?.cancel()
        super.onDetachedFromWindow()
    }
}

/** Reference `segmented` variant: three radio options under one sliding crimson pill. */
class FlagSegmentedControl(
    context: Context,
    initialPreference: AppearancePreference,
    fromPreference: AppearancePreference? = null,
    initialDark: Boolean = AppThemeState.current.isDark,
    fromDark: Boolean? = null,
    private val visualSizeDp: Int = 40,
    private val onSelect: (AppearancePreference) -> Unit,
    private val interactive: Boolean = true,
) : ViewGroup(context) {
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val track = RectF()
    private val names = listOf("Light", "System", "Dark")
    private val options = listOf(AppearancePreference.LIGHT, AppearancePreference.SYSTEM, AppearancePreference.DARK)
    private var preference = initialPreference
    private var dark = initialDark
    private var pick = indexOf(fromPreference ?: initialPreference).toFloat()
    private var darkProgress = (fromDark ?: initialDark).let { if (it) 1f else 0f }
    private var fromPick = pick
    private var toPick = indexOf(initialPreference).toFloat()
    private var fromDarkValue = darkProgress
    private var toDarkValue = if (initialDark) 1f else 0f
    private var progressT = 1f
    private var pendingStart = false
    private var animator: ValueAnimator? = null
    private var forceFocusRing = false
    private val children = mutableListOf<SegmentOption>()

    private fun indexOf(preference: AppearancePreference): Int = when (preference) {
        AppearancePreference.LIGHT -> 0
        AppearancePreference.SYSTEM -> 1
        AppearancePreference.DARK -> 2
    }

    private fun sizePx(): Int = context.dp(visualSizeDp)

    init {
        setWillNotDraw(false)
        clipChildren = false
        clipToPadding = false
        importantForAccessibility = if (interactive) IMPORTANT_FOR_ACCESSIBILITY_YES else IMPORTANT_FOR_ACCESSIBILITY_NO
        contentDescription = "Appearance"
        accessibilityDelegate = object : AccessibilityDelegate() {
            override fun onInitializeAccessibilityNodeInfo(host: View, info: AccessibilityNodeInfo) {
                super.onInitializeAccessibilityNodeInfo(host, info)
                info.className = "android.widget.RadioGroup"
                info.contentDescription = "Appearance"
            }
        }
        for (index in options.indices) {
            val option = SegmentOption(context, index)
            option.selectedFraction = if (index == indexOf(fromPreference ?: initialPreference)) 1f else 0f
            addView(option)
            children += option
        }
        updateFocusability()
        val startsAnimating = (fromPreference != null && fromPreference != initialPreference) ||
            (fromDark != null && fromDark != initialDark)
        if (startsAnimating) {
            progressT = 0f
            pendingStart = true
            applyAnimated()
        } else {
            progressT = 1f
            pick = toPick
            darkProgress = toDarkValue
            applyAnimated()
        }
    }

    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        if (pendingStart) {
            pendingStart = false
            postOnAnimation { animateTo(preference, dark) }
        }
    }

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        val cell = context.dp(44)
        val width = max(3 * cell, 3 * sizePx() + context.dp(8))
        val height = max(cell, sizePx() + context.dp(8))
        setMeasuredDimension(width, height)
        val childW = width / 3
        val childSpec = MeasureSpec.makeMeasureSpec(childW, MeasureSpec.EXACTLY)
        val heightSpec = MeasureSpec.makeMeasureSpec(height, MeasureSpec.EXACTLY)
        for (child in children) child.measure(childSpec, heightSpec)
    }

    override fun onLayout(changed: Boolean, l: Int, t: Int, r: Int, b: Int) {
        val cell = width / 3
        for (i in children.indices) {
            val child = children[i]
            child.layout(i * cell, 0, (i + 1) * cell, height)
        }
    }

    private fun select(index: Int, fromUser: Boolean) {
        val next = options[index]
        if (next == preference) return
        preference = next
        dark = next.resolvedDark(context.systemIsDark())
        fromPick = currentPick()
        toPick = index.toFloat()
        fromDarkValue = darkProgress
        toDarkValue = if (dark) 1f else 0f
        progressT = 0f
        applyAnimated()
        updateFocusability()
        animateTo(next, dark)
        invalidate()
        if (fromUser) {
            children[index].sendAccessibilityEvent(AccessibilityEvent.TYPE_VIEW_SELECTED)
            onSelect(next)
        }
    }

    private fun currentPick(): Float {
        if (progressT >= 1f) return toPick
        return fromPick + (toPick - fromPick) * flagCurve.getInterpolation(progressT.coerceIn(0f, 1f))
    }

    private fun animateTo(preference: AppearancePreference, dark: Boolean) {
        animator?.cancel()
        val targetPick = indexOf(preference).toFloat()
        val targetDark = if (dark) 1f else 0f
        if (!animationsEnabled()) {
            pick = targetPick
            darkProgress = targetDark
            progressT = 1f
            applyAnimated()
            invalidate()
            return
        }
        if (progressT >= 1f) {
            applyAnimated()
            invalidate()
            return
        }
        val remaining = ((1f - progressT) * 450f).roundToInt().coerceAtLeast(1)
        val anim = ValueAnimator.ofFloat(progressT, 1f).setDuration(remaining.toLong())
        anim.interpolator = LinearInterpolator()
        anim.addUpdateListener {
            progressT = it.animatedValue as Float
            applyAnimated()
            invalidate()
        }
        animator = anim
        anim.start()
    }

    private fun applyAnimated() {
        val t = progressT.coerceIn(0f, 1f)
        val eased = if (t >= 1f) 1f else flagCurve.getInterpolation(t)
        pick = fromPick + (toPick - fromPick) * eased
        darkProgress = fromDarkValue + (toDarkValue - fromDarkValue) * fadeCurve.getInterpolation(t)
        val optionFraction = fadeCurve.getInterpolation((t * 1.8f).coerceIn(0f, 1f))
        for (i in children.indices) {
            val fraction = when {
                i == toPick.toInt() && i == fromPick.toInt() -> 1f
                i == toPick.toInt() -> optionFraction
                i == fromPick.toInt() -> 1f - optionFraction
                else -> 0f
            }
            children[i].selectedFraction = fraction
            children[i].invalidate()
        }
    }

    fun focusSelected() {
        if (!interactive) return
        children.getOrNull(indexOf(preference))?.requestFocus()
    }

    fun focusSelectedAccessibility() {
        if (!interactive) return
        children.getOrNull(indexOf(preference))?.performAccessibilityAction(AccessibilityNodeInfo.ACTION_ACCESSIBILITY_FOCUS, null)
    }

    fun setForceFocusRing(on: Boolean) {
        forceFocusRing = on
        for (child in children) child.invalidate()
    }

    private fun updateFocusability() {
        val selected = indexOf(preference)
        for (i in children.indices) {
            children[i].isFocusable = interactive && i == selected
            children[i].isSelected = i == selected
        }
    }

    private fun onOptionClick(v: View) {
        val index = children.indexOf(v)
        if (index >= 0) {
            select(index, fromUser = true)
            children[index].requestFocus()
        }
    }

    private fun onOptionKey(code: Int, event: KeyEvent): Boolean {
        if (event.action != KeyEvent.ACTION_DOWN) return false
        val current = indexOf(preference)
        val next = when (code) {
            KeyEvent.KEYCODE_DPAD_LEFT, KeyEvent.KEYCODE_DPAD_UP -> (current - 1).coerceAtLeast(0)
            KeyEvent.KEYCODE_DPAD_RIGHT, KeyEvent.KEYCODE_DPAD_DOWN -> (current + 1).coerceAtMost(options.lastIndex)
            KeyEvent.KEYCODE_MOVE_HOME -> 0
            KeyEvent.KEYCODE_MOVE_END -> options.lastIndex
            KeyEvent.KEYCODE_DPAD_CENTER, KeyEvent.KEYCODE_ENTER, KeyEvent.KEYCODE_SPACE -> current
            else -> -1
        }
        if (next < 0) return false
        if (next != current) {
            select(next, fromUser = true)
            children[next].requestFocus()
        } else if (code == KeyEvent.KEYCODE_DPAD_CENTER || code == KeyEvent.KEYCODE_ENTER || code == KeyEvent.KEYCODE_SPACE) {
            select(current, fromUser = true)
        }
        return true
    }

    private inner class SegmentOption(context: Context, private val index: Int) : View(context) {
        var selectedFraction = if (index == indexOf(preference)) 1f else 0f
        private val p = Paint(Paint.ANTI_ALIAS_FLAG)

        init {
            isClickable = interactive
            isFocusableInTouchMode = false
            if (interactive) {
                setOnClickListener { onOptionClick(it) }
                setOnKeyListener { _, code, event -> onOptionKey(code, event) }
            } else {
                importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO
            }
            accessibilityDelegate = object : AccessibilityDelegate() {
                override fun onInitializeAccessibilityNodeInfo(host: View, info: AccessibilityNodeInfo) {
                    super.onInitializeAccessibilityNodeInfo(host, info)
                    info.className = "android.widget.RadioButton"
                    info.isCheckable = true
                    info.isChecked = index == indexOf(preference)
                    info.contentDescription = names[index]
                }
            }
        }

        override fun onFocusChanged(gainFocus: Boolean, direction: Int, previouslyFocusedRect: android.graphics.Rect?) {
            super.onFocusChanged(gainFocus, direction, previouslyFocusedRect)
            invalidate()
        }

        override fun onDraw(canvas: Canvas) {
            super.onDraw(canvas)
            val em = sizePx().toFloat()
            val parentWidth = (parent as? View)?.width?.toFloat() ?: width.toFloat()
            val trackW = 3f * em
            val trackH = em
            val left = (parentWidth - trackW) / 2f
            val top = (height - trackH) / 2f
            val border = max(context.dpf(1f), 0.0417f * em)
            val pad = 0.0833f * em
            val contentLeft = left + border + pad
            val cellW = (trackW - 2f * (border + pad)) / 3f
            val x = contentLeft + cellW * (index + 0.5f) - this.left
            val cy = top + trackH / 2f
            val glyph = 0.48f * em
            val light = AppTheme.Light
            val night = AppTheme.Dark
            val ink = blend(light.ink, night.ink, darkProgress)
            val emblem = blend(light.emblem, night.emblem, darkProgress)
            val color = blend(withAlpha(ink, 0.62f), emblem, selectedFraction)
            p.style = Paint.Style.FILL
            when (index) {
                0 -> FlagGlyphs.drawSun(canvas, x - glyph / 2f, cy - glyph / 2f, glyph, color, p)
                1 -> FlagGlyphs.drawSystem(canvas, x - glyph / 2f, cy - glyph / 2f, glyph, color, p)
                else -> FlagGlyphs.drawMoon(canvas, x - glyph / 2f, cy - glyph / 2f, glyph, color, p)
            }
            if (isFocused || (forceFocusRing && index == indexOf(preference))) {
                val stroke = context.dpf(2f)
                val radius = 0.46f * em
                p.style = Paint.Style.STROKE
                p.strokeWidth = stroke
                p.color = AppThemeState.current.ring
                canvas.drawCircle(x, cy, radius, p)
            }
            p.style = Paint.Style.FILL
        }
    }

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        val em = sizePx().toFloat()
        val trackW = 3f * em
        val trackH = em
        val left = (width - trackW) / 2f
        val top = (height - trackH) / 2f
        track.set(left, top, left + trackW, top + trackH)
        val light = AppTheme.Light
        val night = AppTheme.Dark
        val ink = blend(light.ink, night.ink, darkProgress)
        paint.style = Paint.Style.FILL
        paint.color = withAlpha(ink, 0.08f)
        canvas.drawRoundRect(track, trackH / 2f, trackH / 2f, paint)
        paint.style = Paint.Style.STROKE
        paint.strokeWidth = max(context.dpf(1f), 0.0417f * em)
        paint.color = withAlpha(ink, 0.22f)
        canvas.drawRoundRect(track, trackH / 2f, trackH / 2f, paint)
        val pillD = 0.8333f * em
        val border = max(context.dpf(1f), 0.0417f * em)
        val pillLeft = left + border + 0.125f * em + pick * 0.9167f * em
        val pillTop = top + (trackH - pillD) / 2f
        paint.style = Paint.Style.FILL
        paint.color = argb(56, 0, 0, 0)
        canvas.drawCircle(pillLeft + pillD / 2f, pillTop + pillD / 2f + context.dpf(1f), pillD / 2f, paint)
        paint.color = blend(light.crimson, night.crimson, darkProgress)
        canvas.drawCircle(pillLeft + pillD / 2f, pillTop + pillD / 2f, pillD / 2f, paint)
    }

    override fun dispatchDraw(canvas: Canvas) {
        super.dispatchDraw(canvas)
    }

    override fun onDetachedFromWindow() {
        animator?.cancel()
        super.onDetachedFromWindow()
    }
}

/** One card used by the setup guide and settings/help for Light / System / Dark. */
fun appearanceCard(
    context: Context,
    preference: AppearancePreference,
    dark: Boolean,
    fromPreference: AppearancePreference? = null,
    fromDark: Boolean? = null,
    controlOut: ((FlagSegmentedControl) -> Unit)? = null,
    onSelect: (AppearancePreference) -> Unit,
): View {
    val theme = AppTheme.of(dark)
    val (stateTitle, stateDetail) = appearanceState(preference, dark)
    val title = context.label("Appearance", 17f, theme.ink).apply { typeface = semibold() }
    val subtitle = context.label("Choose Light, Dark, or follow this device.", 13f, theme.muted)
    val stateName = context.label(stateTitle, 15f, theme.ink).apply { typeface = semibold() }
    val stateText = context.label(stateDetail, 13f, theme.muted)
    val stateColumn = LinearLayout(context).apply {
        orientation = LinearLayout.VERTICAL
        addView(stateName)
        addView(stateText)
    }
    val control = FlagSegmentedControl(
        context, preference, fromPreference = fromPreference, initialDark = dark, fromDark = fromDark, onSelect = onSelect,
    )
    controlOut?.invoke(control)
    val row = LinearLayout(context).apply {
        orientation = LinearLayout.HORIZONTAL
        gravity = Gravity.CENTER_VERTICAL
        addView(stateColumn, LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f))
        addView(control, LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply {
            marginStart = context.dp(8)
        })
        layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply {
            topMargin = context.dp(12)
        }
    }
    val divider = View(context).apply {
        setBackgroundColor(theme.hairline)
        layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 1).apply { topMargin = context.dp(12) }
    }
    val keyboard = ImageView(context).apply {
        setImageResource(app.neptype.keyboard.R.drawable.ic_keyboard)
        imageTintList = android.content.res.ColorStateList.valueOf(theme.muted)
        layoutParams = LinearLayout.LayoutParams(context.dp(18), context.dp(18))
    }
    val note = context.label("App screens only. Your keyboard keeps following the device.", 12f, theme.muted)
    val noteRow = LinearLayout(context).apply {
        orientation = LinearLayout.HORIZONTAL
        gravity = Gravity.TOP
        addView(keyboard, LinearLayout.LayoutParams(context.dp(18), context.dp(18)).apply { topMargin = context.dp(1); marginEnd = context.dp(8) })
        addView(note, LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f))
        layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply {
            topMargin = context.dp(10)
        }
    }
    return LinearLayout(context).apply {
        orientation = LinearLayout.VERTICAL
        background = rounded(theme.surface, context.dpf(16f), context.dp(1), theme.line)
        setPadding(context.dp(14), context.dp(14), context.dp(14), context.dp(14))
        addView(title)
        addView(subtitle, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply { topMargin = context.dp(2) })
        addView(row)
        addView(divider)
        addView(noteRow)
    }
}

fun appearanceState(preference: AppearancePreference, dark: Boolean): Pair<String, String> = when (preference) {
    AppearancePreference.LIGHT -> "Light" to "Always light on this device"
    AppearancePreference.DARK -> "Dark" to "Always dark on this device"
    AppearancePreference.SYSTEM -> "System" to "Following this device (${if (dark) "dark" else "light"} now)"
}
