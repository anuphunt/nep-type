package app.neptype.keyboard.ui

import android.annotation.SuppressLint
import android.app.Activity
import android.content.Context
import android.content.res.ColorStateList
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.Drawable
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.RippleDrawable
import android.os.Build
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.view.WindowInsets
import android.widget.Button
import android.widget.FrameLayout
import android.widget.ImageButton
import android.widget.LinearLayout
import android.widget.TextView

/** Rounded rectangle, optionally outlined. */
fun rounded(color: Int, radius: Float, strokeWidth: Int = 0, strokeColor: Int = Color.TRANSPARENT): GradientDrawable =
    GradientDrawable().apply {
        setColor(color)
        cornerRadius = radius
        if (strokeWidth > 0) setStroke(strokeWidth, strokeColor)
    }

/** A press highlight over [content], clipped to [radius]. */
fun pressable(content: Drawable?, radius: Float, highlight: Int = AppThemeState.current.pressHighlight): RippleDrawable =
    RippleDrawable(ColorStateList.valueOf(highlight), content, rounded(Color.WHITE, radius))

fun Context.label(text: String, sizeSp: Float, color: Int = AppThemeState.current.muted, weight: Int = Typeface.NORMAL): TextView =
    TextView(this).apply {
        this.text = text
        textSize = sizeSp
        setTextColor(color)
        typeface = Typeface.create(Typeface.DEFAULT, weight)
    }

/** Semibold, as iOS headline and title weights. */
fun semibold(): Typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)

/** The small label beside every mention of voice typing. */
fun Context.betaTag(text: String, dark: Boolean? = null): TextView {
    val isDark = dark ?: AppThemeState.current.isDark
    val (textColor, backgroundColor) = betaTagColors(isDark, keyboard = dark != null)
    return label(text, 12f, textColor).apply {
        typeface = semibold()
        background = rounded(backgroundColor, dpf(6f))
        setPadding(dp(7), dp(2), dp(7), dp(2))
    }
}

/** [text] with its Beta label beside it, or under it when large text leaves no room, so that the label is always seen. */
@SuppressLint("ViewConstructor")
class BetaRow(context: Context, private val text: TextView, beta: String, dark: Boolean? = null, centered: Boolean = false) : LinearLayout(context) {
    private val tag = context.betaTag(beta, dark)

    init {
        gravity = if (centered) Gravity.CENTER else Gravity.CENTER_VERTICAL or Gravity.START
        if (centered) text.gravity = Gravity.CENTER_HORIZONTAL
        for (view in listOf(text, tag)) addView(view, LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT))
    }

    /** A hidden text leaves its place empty, so that nothing under the row moves. */
    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        val hidden = text.visibility == GONE
        val any = MeasureSpec.makeMeasureSpec(0, MeasureSpec.UNSPECIFIED)
        val room = if (MeasureSpec.getMode(widthMeasureSpec) == MeasureSpec.UNSPECIFIED) Int.MAX_VALUE
            else MeasureSpec.getSize(widthMeasureSpec) - paddingLeft - paddingRight
        text.measure(any, any)
        tag.measure(any, any)
        val beside = text.measuredWidth + context.dp(8) + tag.measuredWidth <= room
        if (hidden && !beside) text.measure(MeasureSpec.makeMeasureSpec(room, MeasureSpec.AT_MOST), any)
        val textHeight = text.measuredHeight
        orientation = if (beside) HORIZONTAL else VERTICAL
        (tag.layoutParams as LayoutParams).apply {
            marginStart = if (beside && !hidden) context.dp(8) else 0
            topMargin = if (beside) 0 else context.dp(4) + if (hidden) textHeight else 0
            // Android has already turned the start margin into a left or right one, and does not look again by itself.
            resolveLayoutDirection(this@BetaRow.layoutDirection)
        }
        super.onMeasure(widthMeasureSpec, heightMeasureSpec)
        if (hidden && beside) setMeasuredDimension(measuredWidth, maxOf(measuredHeight, textHeight + paddingTop + paddingBottom))
    }
}

/** Primary action: graphite pill, 17 semibold, 13 radius, at least 50 tall. */
fun Context.primaryButton(text: String, onClick: () -> Unit): Button = Button(this).apply {
    val theme = AppThemeState.current
    this.text = text
    isAllCaps = false
    textSize = 17f
    typeface = semibold()
    setTextColor(theme.onAccent)
    stateListAnimator = null
    minHeight = dp(50)
    minimumHeight = dp(50)
    setPadding(dp(16), dp(11), dp(16), dp(11))
    background = pressable(rounded(theme.accent, dpf(13f)), dpf(13f))
    setOnClickListener { onClick() }
}

/** Plain muted text link, at least 44 tall. */
fun Context.linkButton(text: String, color: Int = AppThemeState.current.muted, onClick: () -> Unit): Button = Button(this).apply {
    this.text = text
    isAllCaps = false
    textSize = 17f
    setTextColor(color)
    stateListAnimator = null
    minHeight = dp(44)
    minimumHeight = dp(44)
    minWidth = 0
    minimumWidth = 0
    setPadding(dp(12), 0, dp(12), 0)
    background = pressable(null, dpf(10f))
    setOnClickListener { onClick() }
}

fun Context.iconButton(icon: Int, description: String, tint: Int = AppThemeState.current.muted, onClick: () -> Unit): ImageButton =
    ImageButton(this).apply {
        setImageResource(icon)
        imageTintList = ColorStateList.valueOf(tint)
        contentDescription = description
        background = pressable(null, dpf(22f))
        scaleType = android.widget.ImageView.ScaleType.CENTER
        layoutParams = LinearLayout.LayoutParams(dp(44), dp(44))
        setOnClickListener { onClick() }
    }

fun Context.hairline(): View = View(this).apply {
    setBackgroundColor(AppThemeState.current.hairline)
    layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 1)
}

fun Context.spacer(weight: Float = 1f): View = View(this).apply { layoutParams = LinearLayout.LayoutParams(0, 0, weight) }

fun Context.vertical(spacing: Int = 0, vararg views: View): LinearLayout = LinearLayout(this).apply {
    orientation = LinearLayout.VERTICAL
    views.forEachIndexed { index, view -> addView(view); if (index > 0 && spacing > 0) (view.layoutParams as LinearLayout.LayoutParams).topMargin = spacing }
}

fun Context.horizontal(spacing: Int = 0, vararg views: View): LinearLayout = LinearLayout(this).apply {
    orientation = LinearLayout.HORIZONTAL
    gravity = Gravity.CENTER_VERTICAL
    views.forEachIndexed { index, view -> addView(view); if (index > 0 && spacing > 0) (view.layoutParams as LinearLayout.LayoutParams).marginStart = spacing }
}

/** Adds a top margin before [view] in a vertical LinearLayout. */
fun LinearLayout.addWithSpacing(view: View, before: Int) {
    addView(view)
    (view.layoutParams as LinearLayout.LayoutParams).topMargin = if (childCount > 1) before else 0
}

/** A frame that never grows wider than [maxWidth] pixels, like the iPhone layout's width caps. */
class MaxWidthFrame(context: Context, private val maxWidth: Int) : FrameLayout(context) {
    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        val size = MeasureSpec.getSize(widthMeasureSpec)
        val mode = MeasureSpec.getMode(widthMeasureSpec)
        val spec = if (mode != MeasureSpec.UNSPECIFIED && size > maxWidth) MeasureSpec.makeMeasureSpec(maxWidth, MeasureSpec.EXACTLY) else widthMeasureSpec
        super.onMeasure(spec, heightMeasureSpec)
    }
}

/**
 * The space above a page's body, from the height left over by the heading and
 * the body: a third, but 24 to 110 dp. All of it when less than 24 is left, and
 * 16 when the page does not fit and scrolls.
 */
fun balancedGap(free: Int, dp: (Int) -> Int): Int =
    if (free < dp(16)) dp(16) else minOf(free, (free / 3).coerceIn(dp(24), dp(110)))

/** A column that places [body], its first view after the heading, by [balancedGap]. */
class BalancedColumn(context: Context) : LinearLayout(context) {
    /** Null keeps every view at the top, with its own margins. */
    var body: View? = null
        set(value) { field = value; requestLayout() }

    init { orientation = VERTICAL }

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        val params = body?.layoutParams as? LayoutParams
        if (params != null) {
            params.topMargin = 0
            super.onMeasure(widthMeasureSpec, MeasureSpec.makeMeasureSpec(0, MeasureSpec.UNSPECIFIED))
            // The scroll view gives an exact height only to a page shorter than itself.
            val free = if (MeasureSpec.getMode(heightMeasureSpec) == MeasureSpec.EXACTLY) MeasureSpec.getSize(heightMeasureSpec) - measuredHeight else 0
            params.topMargin = balancedGap(free, context::dp)
        }
        super.onMeasure(widthMeasureSpec, heightMeasureSpec)
    }
}

/**
 * Draws behind the system bars and pads [root] by the bars, cutouts and the
 * soft keyboard, so the bottom of the layout rides on top of the keyboard.
 */
@Suppress("DEPRECATION")
fun Activity.edgeToEdge(root: View) {
    if (Build.VERSION.SDK_INT >= 30) {
        window.setDecorFitsSystemWindows(false)
        root.setOnApplyWindowInsetsListener { view, insets ->
            val i = insets.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.ime() or WindowInsets.Type.displayCutout())
            view.setPadding(i.left, i.top, i.right, i.bottom)
            WindowInsets.CONSUMED
        }
    } else {
        root.systemUiVisibility = View.SYSTEM_UI_FLAG_LAYOUT_STABLE or View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN or View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
        root.setOnApplyWindowInsetsListener { view, insets ->
            view.setPadding(insets.systemWindowInsetLeft, insets.systemWindowInsetTop, insets.systemWindowInsetRight, insets.systemWindowInsetBottom)
            insets.consumeSystemWindowInsets()
        }
    }
    root.requestApplyInsets()
}

/** Lays views out like words: the next one moves to a new line when it does not fit. */
@SuppressLint("ViewConstructor")
class WrapLayout(context: Context, private val spacing: Int) : ViewGroup(context) {
    private fun place(width: Int, visit: (View, Int, Int) -> Unit): Int {
        val room = width - paddingLeft - paddingRight
        var x = 0; var y = 0; var tallest = 0
        for (index in 0 until childCount) {
            val view = getChildAt(index)
            if (view.visibility == View.GONE) continue
            if (x > 0 && x + view.measuredWidth > room) { x = 0; y += tallest + spacing; tallest = 0 }
            visit(view, paddingLeft + x, paddingTop + y)
            x += view.measuredWidth + spacing
            tallest = maxOf(tallest, view.measuredHeight)
        }
        return y + tallest + paddingTop + paddingBottom
    }

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        val width = MeasureSpec.getSize(widthMeasureSpec)
        val room = MeasureSpec.makeMeasureSpec(maxOf(0, width - paddingLeft - paddingRight), MeasureSpec.AT_MOST)
        val any = MeasureSpec.makeMeasureSpec(0, MeasureSpec.UNSPECIFIED)
        for (index in 0 until childCount) getChildAt(index).measure(room, any)
        setMeasuredDimension(width, resolveSize(place(width) { _, _, _ -> }, heightMeasureSpec))
    }

    override fun onLayout(changed: Boolean, l: Int, t: Int, r: Int, b: Int) {
        place(r - l) { view, x, y -> view.layout(x, y, x + view.measuredWidth, y + view.measuredHeight) }
    }
}
