/* Uses every function of the voice library, so that its linked imports can be listed. */
#include "neptype_voice.h"
#include <stddef.h>

int main(void) {
    int16_t integers[1] = {0};
    float floats[1] = {0};
    neptype_voice_set_runtime_library(NULL);
    neptype_voice_load_path(NULL);
    neptype_voice_load_fd(-1, 0, 0);
    void *session = neptype_voice_session_start(16000);
    neptype_voice_session_feed_i16(session, integers, 1);
    neptype_voice_session_feed_f32(session, floats, 1);
    neptype_voice_string_destroy(neptype_voice_session_partial(session));
    neptype_voice_session_cancel(session);
    neptype_voice_string_destroy(neptype_voice_session_finish(session));
    neptype_voice_session_destroy(session);
    neptype_voice_unload();
    return (int)neptype_voice_abi_version() - 1 + neptype_voice_loaded() + (neptype_voice_supported() > 1) + !neptype_voice_model_id()
        + !neptype_voice_last_error() + (neptype_voice_last_error_code() == 1);
}
