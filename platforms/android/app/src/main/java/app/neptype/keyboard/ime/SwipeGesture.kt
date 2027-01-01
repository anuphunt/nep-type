package app.neptype.keyboard.ime

import kotlin.math.hypot

/** One point of a glide path in view pixels. */
data class SwipePoint(val x: Float, val y: Float)

/**
 * Pure state for one glide over the letter keys. The keyboard owns drawing and
 * editor insertion; this class keeps the raw path for the engine and a lightly
 * smoothed, timed path for the trail.
 */
class SwipeGesture {
    var pointerId = -1
        private set
    var tracing = false
        private set
    var started = false
        private set
    private var pathLength = 0f
    private var previousRaw: SwipePoint? = null
    private var startLeft = Float.NaN
    private var startTop = Float.NaN
    private var startRight = Float.NaN
    private var startBottom = Float.NaN

    private val raw = ArrayList<SwipePoint>()
    private val draw = ArrayList<SwipePoint>()
    private val times = ArrayList<Long>()

    val rawPoints: List<SwipePoint> get() = raw
    val drawPoints: List<SwipePoint> get() = draw
    val drawTimes: List<Long> get() = times
    val isTracking: Boolean get() = pointerId >= 0 && tracing
    val isActive: Boolean get() = pointerId >= 0 && started

    /** Starts tracking a potential glide; [trace] is false on non-letter keys. */
    fun begin(
        id: Int,
        x: Float,
        y: Float,
        now: Long,
        trace: Boolean,
        left: Float = Float.NaN,
        top: Float = Float.NaN,
        right: Float = Float.NaN,
        bottom: Float = Float.NaN,
    ) {
        reset()
        pointerId = id
        tracing = trace
        if (trace) {
            if (left.isFinite() && top.isFinite() && right.isFinite() && bottom.isFinite()) {
                startLeft = left
                startTop = top
                startRight = right
                startBottom = bottom
            }
            val p = SwipePoint(x, y)
            raw.add(p)
            draw.add(SwipePoint(x, y))
            times.add(now)
            previousRaw = p
        }
    }

    /** Adds a move; returns true when the glide threshold was crossed by this move. */
    fun move(id: Int, x: Float, y: Float, now: Long, threshold: Float): Boolean {
        if (id != pointerId || !tracing) return false
        val previous = previousRaw
        val distance = if (previous == null) 0f else hypot(x - previous.x, y - previous.y)
        if (distance < 1f) return false
        val p = SwipePoint(x, y)
        raw.add(p)
        pathLength += distance
        previousRaw = p

        val drawLast = draw.lastOrNull()
        val smoothed = if (drawLast == null) SwipePoint(x, y)
        else SwipePoint(drawLast.x + (x - drawLast.x) * 0.42f, drawLast.y + (y - drawLast.y) * 0.42f)
        if (drawLast == null || hypot(smoothed.x - drawLast.x, smoothed.y - drawLast.y) >= 1.5f) {
            draw.add(smoothed)
            times.add(now)
        }
        if (!started && pathLength >= threshold && leftStartingKey(x, y)) {
            started = true
            return true
        }
        return false
    }

    /** True once the point moves outside the starting key (always true when no frame was given). */
    private fun leftStartingKey(x: Float, y: Float): Boolean {
        if (!startLeft.isFinite()) return true
        return x < startLeft || x > startRight || y < startTop || y > startBottom
    }

    /** Drops visual points older than [lifetimeMs] while keeping the recent curve. */
    fun pruneDraw(now: Long, lifetimeMs: Long) {
        while (draw.size > 2 && now - times[0] > lifetimeMs) {
            draw.removeAt(0)
            times.removeAt(0)
        }
    }

    fun reset() {
        pointerId = -1
        tracing = false
        started = false
        pathLength = 0f
        previousRaw = null
        startLeft = Float.NaN
        startTop = Float.NaN
        startRight = Float.NaN
        startBottom = Float.NaN
        raw.clear()
        draw.clear()
        times.clear()
    }
}

/** Pure swipe eligibility, case and result rules shared by the keyboard and JVM tests. */
object SwipeRules {
    private const val OPENING = "([{<“‘«「『（《〈"

    fun canStart(settingOn: Boolean, literal: Boolean, lettersPage: Boolean, typesDirectly: Boolean,
                 insideWord: Boolean, selection: Boolean, suggestions: Boolean): Boolean =
        settingOn && !literal && lettersPage && !typesDirectly && !insideWord && !selection && suggestions

    /**
     * One leading space is needed before a swiped word after non-whitespace text, except after
     * an opening bracket, curly opening quote, or a straight quote that opens at the start or
     * after whitespace/opening bracket. A straight quote closing a word still needs the space.
     */
    fun needsLeadingSpace(before: String): Boolean {
        val last = before.lastOrNull() ?: return false
        if (last.isWhitespace() || last in OPENING) return false
        if (last != '"' && last != '\'') return true
        val previous = before.dropLast(1).lastOrNull() ?: return false
        return !previous.isWhitespace() && previous !in OPENING
    }

    fun letterCase(shiftLocked: Boolean, shiftOn: Boolean, hasTypedComposition: Boolean, uppercase: Boolean): String = when {
        shiftLocked -> "upper"
        hasTypedComposition -> if (shiftOn) "title" else "lower"
        uppercase -> "title"
        else -> "lower"
    }

    /** Why a decoded result must be dropped, or null when it may apply. */
    fun dropReason(requestStale: Boolean, literal: Boolean, insideWord: Boolean, selection: Boolean,
                   lettersPage: Boolean, sameMode: Boolean, settingOn: Boolean, suggestions: Boolean,
                   generationChanged: Boolean, compositionChanged: Boolean, compositionOwnerInvalid: Boolean): String? = when {
        requestStale -> "request"
        literal -> "literal"
        insideWord -> "inside-word"
        selection -> "selection"
        !lettersPage -> "page"
        !sameMode -> "mode"
        !settingOn -> "setting"
        !suggestions -> "suggestions"
        generationChanged -> "generation"
        compositionChanged -> "composition"
        compositionOwnerInvalid -> "composition-owner"
        else -> null
    }

    /** A caret/selection report invalidates a pending swipe only when it is not our own edit echo. */
    fun selectionEchoInvalidates(moved: Boolean, ownEcho: Boolean): Boolean = moved && !ownEcho

    /** The previous swiped word joins the alternatives after a replacement. */
    fun <T> alternativesAfterReplace(previousWord: T, alternatives: List<T>, value: T): List<T> =
        listOf(previousWord) + alternatives.filter { it != value && it != previousWord }
}
