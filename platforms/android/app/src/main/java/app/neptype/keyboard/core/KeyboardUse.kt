package app.neptype.keyboard.core

/** Whether the keyboard is on screen. The keyboard only writes it; the app decides what may happen meanwhile. */
object KeyboardUse {
    @Volatile var isShowing = false
}
