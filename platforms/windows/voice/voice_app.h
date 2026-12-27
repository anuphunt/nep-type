#pragma once
// The helper as one object: the pipe, the desk and the indicator on one window thread. The shipped
// program and the test helper differ only in the engine and the microphone they give it.
#include "voice_server.h"
#include "voice_window.h"
#include "../include/voice_settings.h"
#include <deque>

namespace neptype::voice {
inline constexpr wchar_t kHelperWindow[] = L"NepTypeVoiceHelper"; // the installer asks it to close

class SavedSwitch final : public Switch {
public:
    std::optional<bool> read() override { return voice_switch(); }
    void save(bool on) override { save_choice(kSwitchValue, on); }
};

class VoiceApp {
public:
    struct Parts {
        VoiceEngine& engine; Capture& capture;
        std::wstring pipe; Identity own;
        std::function<bool(const Connection&)> pad;  // whether a practice may come from it
        Limits limits{};
        std::int64_t idle = 10 * 60 * 1000;
    };
    VoiceApp(HINSTANCE module, Parts parts) : module_(module), parts_(std::move(parts)) {}
    ~VoiceApp();
    // False: another helper serves already, or there can be no indicator.
    bool open();
    int run();
    HWND window() const { return window_; }
private:
    static LRESULT CALLBACK procedure(HWND window, UINT message, WPARAM first, LPARAM second);
    LRESULT handle(UINT message, WPARAM first, LPARAM second);
    void post(std::function<void()> work);
    void work();
    void received(const std::shared_ptr<Connection>& from, const Message& message);
    void schedule();
    HINSTANCE module_; Parts parts_;
    HWND window_ = nullptr;
    std::mutex gate_; std::deque<std::function<void()>> posted_;
    SavedSwitch switch_;
    std::unique_ptr<Indicator> indicator_;
    std::unique_ptr<VoiceDesk> desk_;
    std::unique_ptr<PipeServer> server_;
    bool active_ = false, leaving_ = false;
    ULONGLONG quiet_since_ = 0;
};

// The pad that setup recorded, with its window in front: only then may a practice open the
// microphone. `folder`: where this program is.
bool from_installed_pad(const Connection& client, const std::filesystem::path& folder);
}
