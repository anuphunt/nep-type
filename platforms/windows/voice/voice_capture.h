#pragma once
// The PC's default microphone, as Windows gives it to every app: 16 kHz mono, nothing turned on or off.
#include "voice_windows.h"
#include "../include/voice_desk.h"
#include <memory>
#include <thread>

namespace neptype::voice {
// "Let desktop apps access your microphone", for this person or for the whole PC.
bool microphone_denied();

class Microphone final : public Capture {
public:
    ~Microphone() override { stop(); }
    Reason start(Audio audio, std::function<void()> lost, std::int32_t& code) override;
    void stop() override;
private:
    struct Run;
    std::shared_ptr<Run> run_;
    std::thread thread_;
};
}
