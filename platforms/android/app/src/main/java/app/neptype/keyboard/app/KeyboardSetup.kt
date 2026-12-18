package app.neptype.keyboard.app

import android.content.ComponentName
import android.content.Context
import android.provider.Settings
import android.view.inputmethod.InputMethodManager

/**
 * What this app knows about its keyboard, kept on this device.
 *
 * Unlike iOS, Android says whether a keyboard is turned on and which one is
 * chosen, so progress comes from the system. It still only moves forward:
 * a person who finished is not asked again.
 */
class KeyboardSetup(private val context: Context, private val now: () -> Long = System::currentTimeMillis) {
    enum class State(val raw: String) { NOT_ON("notOn"), ON("on"), DONE("done") }

    private val prefs = context.getSharedPreferences("neptype", Context.MODE_PRIVATE)
    private val component = ComponentName(context.packageName, "app.neptype.keyboard.ime.NepTypeInputMethodService")

    val state: State get() = State.entries.firstOrNull { it.raw == prefs.getString(STATE, null) } ?: State.NOT_ON

    fun markOn() { if (state == State.NOT_ON) prefs.edit().putString(STATE, State.ON.raw).apply() }
    fun markDone() { prefs.edit().putString(STATE, State.DONE.raw).apply() }

    /**
     * Closing the guide unfinished means not now: the guide does not reopen by itself,
     * but the pad keeps its setup button until setup is done.
     */
    val wasClosed: Boolean get() = prefs.getBoolean(CLOSED, false)
    fun markClosed() { prefs.edit().putBoolean(CLOSED, true).apply() }
    val showsBanner: Boolean get() = state != State.DONE

    /** NepType is turned on in the system keyboard list. */
    val isEnabled: Boolean get() = runCatching {
        val manager = context.getSystemService(InputMethodManager::class.java)
        manager.enabledInputMethodList.any { it.component == component }
    }.getOrDefault(false)

    /** NepType is the keyboard in use. */
    val isSelected: Boolean get() = runCatching {
        val current = Settings.Secure.getString(context.contentResolver, Settings.Secure.DEFAULT_INPUT_METHOD)
        current != null && ComponentName.unflattenFromString(current) == component
    }.getOrDefault(false)

    /** Moves progress forward from what the system reports. */
    fun refresh() {
        if (isEnabled) markOn()
        if (isEnabled && isSelected) markDone()
    }

    /** The pages on how to use the keyboard count as seen once the last one is reached. */
    val tipsSeen: Boolean get() = prefs.getBoolean(TIPS_SEEN, false)
    fun markTipsSeen() { prefs.edit().putBoolean(TIPS_SEEN, true).apply() }

    /**
     * Someone who left the guide early and turned the keyboard on later gets those
     * pages once, by themselves, the next time the app opens.
     */
    fun claimTips(): Boolean {
        if (tipsSeen || prefs.getBoolean(TIPS_OFFERED, false) || !isEnabled) return false
        prefs.edit().putBoolean(TIPS_OFFERED, true).apply()
        return true
    }

    /** After the second copy, once a day and three times in all. */
    fun shouldPromptAfterCopy(): Boolean {
        refresh()
        if (state != State.NOT_ON) return false
        val copies = prefs.getInt(COPIES, 0) + 1
        prefs.edit().putInt(COPIES, copies).apply()
        val day = (now() / 86_400_000L).toInt()
        val prompts = prefs.getInt(PROMPTS, 0)
        if (copies < 2 || prompts >= MAXIMUM_PROMPTS || (prefs.contains(PROMPT_DAY) && prefs.getInt(PROMPT_DAY, -1) == day)) return false
        prefs.edit().putInt(PROMPTS, prompts + 1).putInt(PROMPT_DAY, day).apply()
        return true
    }

    companion object {
        const val MAXIMUM_PROMPTS = 3
        private const val STATE = "neptype.keyboardSetup.state"
        private const val CLOSED = "neptype.keyboardSetup.closed"
        private const val COPIES = "neptype.keyboardSetup.copies"
        private const val PROMPTS = "neptype.keyboardSetup.copyPrompts"
        private const val PROMPT_DAY = "neptype.keyboardSetup.copyPromptDay"
        private const val TIPS_SEEN = "neptype.keyboardSetup.tipsSeen"
        private const val TIPS_OFFERED = "neptype.keyboardSetup.tipsOffered"
    }
}
