#pragma once
// What the helper needs from the speech library: neptype_voice_* behind one interface, so the
// tests can put a library of their own in its place.
#include "voice_json.h"
#include "../../../shared/include/neptype_voice.h"
#include <cstdint>
#include <string>

namespace neptype::voice {
// Beside the library's own codes (-1 to -8).
enum : int32_t { kNoLibrary = -100, kWrongLibrary = -101, kNoModelFile = -102, kNoProcessor = -103 };

struct Finished {
    enum class Status { ok, limit, no_speech, cancelled, error } status = Status::error;
    int32_t code = NEPTYPE_VOICE_RUNTIME;
    std::string text; // only for ok and limit
};
inline Finished read_finished(const std::string& json) {
    Finished result;
    const auto status = json_string(json, "status");
    if (!status) return result;
    if (*status == "no_speech" || *status == "cancelled") {
        result.status = *status == "cancelled" ? Finished::Status::cancelled : Finished::Status::no_speech;
        result.code = 0;
    } else if (*status == "ok" || *status == "limit") {
        auto text = json_string(json, "text");
        if (!text || text->empty()) return result;
        result = {*status == "ok" ? Finished::Status::ok : Finished::Status::limit, 0, std::move(*text)};
    } else if (const auto code = json_number(json, "code"); code && *code) result.code = static_cast<int32_t>(*code);
    return result;
}

class VoiceEngine {
public:
    virtual ~VoiceEngine() = default;
    // Everything that can be checked without loading the model. 0, or why there is no voice typing.
    virtual int32_t ready() = 0;
    // Slow the first time. A failure is remembered and not tried again in this process.
    virtual int32_t load() = 0;
    virtual std::string model() = 0;
    // One session at a time. Null when it cannot start; then last_error() says why.
    virtual void* start(uint32_t rate) = 0;
    virtual int32_t feed(void* session, const int16_t* samples, int32_t count) = 0;
    virtual std::string partial(void* session) = 0; // the words so far, for display
    virtual Finished finish(void* session) = 0;     // waits for the transcription
    virtual void cancel(void* session) = 0;         // from any thread, also during finish
    virtual void destroy(void* session) = 0;
    virtual int32_t last_error() = 0;
};
}
