package app.neptype.keyboard

import java.io.File
import org.json.JSONObject
import org.junit.Assert.assertEquals

/** Runs the repository's own check of what a platform sends or shows about voice typing. */
object SharedCheck {
    val root: File = File("../../..").canonicalFile
    val strings = JSONObject(File(root, "shared/voice/strings.json").readText())

    fun event(properties: Map<String, String>) =
        run(JSONObject().put("event", "voice_dictation").put("properties", JSONObject(properties)), "event")
    fun texts(values: Map<String, String>, texts: Map<String, String>, unused: List<String>) =
        run(JSONObject().put("values", JSONObject(values)).put("texts", JSONObject(texts)).put("unused", unused), "texts", "--platform", "android")

    private fun run(data: JSONObject, vararg command: String) {
        val file = File.createTempFile("neptype", ".json")
        try {
            file.writeText(data.toString())
            val process = ProcessBuilder("python3", File(root, "shared/voice/check.py").path, *command, file.path).redirectErrorStream(true).start()
            val said = process.inputStream.bufferedReader().readText()
            assertEquals(said, 0, process.waitFor())
        } finally { file.delete() }
    }
}
