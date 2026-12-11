package app.neptype.keyboard.core

import android.content.SharedPreferences
import org.json.JSONObject
import java.io.File

/** Local, bounded typing-pad state: the draft and chosen spellings. Never sent anywhere. */
class LocalExperience(private val prefs: SharedPreferences, private val draftFile: File?) {
    data class Draft(val source: String, val mode: String, val choices: Map<Int, String>)

    private val key = "neptype.experience.v1."

    val spellings: Map<String, String> get() {
        val json = prefs.getString(key + "spellings", null) ?: return emptyMap()
        return runCatching {
            val obj = JSONObject(json)
            obj.keys().asSequence().mapNotNull { k -> (obj.opt(k) as? String)?.let { k to it } }
                .filter { validRoman(it.first) && it.second.toByteArray().size <= 1024 }.toMap()
        }.getOrDefault(emptyMap())
    }

    fun remember(roman: String, value: String, candidates: List<String>) {
        val first = candidates.firstOrNull()
        if (!validRoman(roman) || value !in candidates || first == null) return
        val values = spellings.toMutableMap()
        val k = roman.lowercase()
        if (value == first) values.remove(k)
        else {
            if (values.size >= 256 && k !in values) values.remove(values.keys.sorted().first())
            values[k] = value
        }
        prefs.edit().putString(key + "spellings", JSONObject(values as Map<*, *>).toString()).apply()
    }

    fun resetSpellings() { prefs.edit().remove(key + "spellings").apply() }

    fun loadDraft(): Draft? = runCatching {
        val file = draftFile ?: return null
        if (!file.exists() || file.length() > 2_000_000) return null
        val json = JSONObject(file.readText())
        val source = json.getString("source")
        val mode = json.getString("mode")
        val choicesJson = json.optJSONObject("choices") ?: JSONObject()
        val choices = choicesJson.keys().asSequence().mapNotNull { k -> k.toIntOrNull()?.let { it to choicesJson.getString(k) } }.toMap()
        if (source.toByteArray().size > 1_048_576 || mode !in setOf("nepali", "allNepali", "english") || choices.size > 2048) null
        else Draft(source, mode, choices)
    }.getOrNull()

    fun saveDraft(state: CompositionSnapshot): Boolean {
        val file = draftFile ?: return true
        if (state.source.isEmpty()) return clearDraft()
        if (state.source.toByteArray().size > 1_048_576) return false
        return runCatching {
            file.parentFile?.mkdirs()
            val json = JSONObject()
                .put("source", state.source)
                .put("mode", state.language.raw)
                .put("choices", JSONObject(state.overrides.mapKeys { it.key.toString() } as Map<*, *>))
            val temp = File(file.parentFile, file.name + ".tmp")
            temp.writeText(json.toString())
            check(temp.renameTo(file))
        }.isSuccess
    }

    fun clearDraft(): Boolean {
        val file = draftFile ?: return true
        return !file.exists() || file.delete()
    }

    fun restore(composer: Composer): Boolean {
        composer.setPreferredSpellings(spellings)
        val draft = loadDraft() ?: return false
        composer.setLanguage(TypingLanguage.ofRaw(draft.mode) ?: TypingLanguage.NEPALI)
        composer.setSource(draft.source)
        for (token in composer.engine.tokens(draft.source)) {
            if (token.isLiteral) continue
            draft.choices[token.start]?.let { composer.choose(it, token) }
        }
        return true
    }

    companion object {
        fun validRoman(value: String) = value.isNotEmpty() && value.length <= 64 && value.all { it in 'a'..'z' || it in 'A'..'Z' }
    }
}
