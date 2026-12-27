package app.neptype.keyboard.app

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class MicPermissionTest {
    private fun off(before: Boolean, after: Boolean, refused: Boolean, tookMs: Long) =
        MicPermissionActivity.noLongerAsks(before, after, refused, tookMs)

    @Test fun aPersonsOwnRefusalGetsNoSecondMessage() {
        assertFalse("first refusal", off(before = false, after = true, refused = false, tookMs = 3_000))
        assertFalse("second refusal", off(before = true, after = false, refused = true, tookMs = 3_000))
        assertFalse("question closed", off(before = false, after = false, refused = false, tookMs = 3_000))
    }

    @Test fun anAnswerWithoutAQuestionSendsThePersonToSettings() {
        assertTrue("on a slow phone", off(before = false, after = false, refused = true, tookMs = 2_500))
        assertTrue("after a restart", off(before = false, after = false, refused = false, tookMs = 200))
    }
}
