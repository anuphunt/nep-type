#pragma once
// One dictation's connection to the helper, on a thread of its own so that a key never waits for
// it. The text service uses it in every app, and the pad for its practice screen.
#include "voice_windows.h"
#include <mutex>
#include <thread>

namespace neptype::voice {
class VoiceLink {
public:
    enum class Event { message, closed, unavailable, restart };
    struct Report { Event event = Event::message; Message message; std::int64_t arrived = 0; };
    // `folder`: where the keyboard DLL and the helper are. Each report posts `ready` to `window`.
    // `pipe`: only the tests give another name.
    VoiceLink(HWND window, UINT ready, std::filesystem::path folder, std::wstring pipe = {});
    // Sends what is queued, closes and waits for the thread: at most about half a second, also
    // when the helper does not answer.
    ~VoiceLink();
    VoiceLink(const VoiceLink&) = delete;
    VoiceLink& operator=(const VoiceLink&) = delete;
    // Ends it without waiting. Once over() the thread is done and removing this takes no time.
    void close() { SetEvent(quit_.get()); }
    bool over() { return WaitForSingleObject(static_cast<HANDLE>(thread_.native_handle()), 0) == WAIT_OBJECT_0; }
    void send(std::vector<Message> messages);
    std::vector<Report> take();
private:
    void run();
    Owned connect(Event& problem);
    bool start_helper(Owned& process);
    void report(Event event, Message message = {});
    HWND window_; UINT ready_;
    const std::filesystem::path folder_;
    std::wstring pipe_;
    Owned quit_ = make_event(), queued_ = make_event();
    std::mutex gate_;
    std::vector<Message> out_;
    std::vector<Report> reports_;
    std::thread thread_;
};
}
