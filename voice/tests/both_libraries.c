/* One program with the typing engine and the voice library, as the Apple and Android apps are.
 * Without arguments it only shows that it starts; with a model and a 16-bit WAV it transcribes. */
#include "neptype_engine.h"
#include "neptype_voice.h"
#include <stdio.h>
#include <stdlib.h>

int main(int count, char **values) {
    printf("engine %u, voice %u, supported %d\n", neptype_engine_abi_version(), neptype_voice_abi_version(), neptype_voice_supported());
    if (count < 3) return 0;
    if (neptype_voice_set_runtime_library(count > 3 ? values[3] : NULL) || neptype_voice_load_path(values[1])) {
        puts(neptype_voice_last_error());
        return 1;
    }
    FILE *file = fopen(values[2], "rb");
    int16_t *samples = malloc(20000000);
    size_t length = file ? fread(samples, 2, 10000000, file) : 0;
    void *session = neptype_voice_session_start(16000);
    /* The 44 bytes of the header are 22 samples. */
    if (length < 23 || neptype_voice_session_feed_i16(session, samples + 22, (int32_t)length - 22) < 0) return 1;
    char *result = neptype_voice_session_finish(session);
    puts(result);
    neptype_voice_string_destroy(result);
    neptype_voice_session_destroy(session);
    return 0;
}
