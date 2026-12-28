#pragma once
// The indicator: always on screen while the microphone is on, and never the active window.
#include "../include/voice_draw.h"
#include "../include/voice_indicator.h"
#include <array>
#include <functional>

namespace neptype::voice {
std::wstring wide(const std::string& utf8);

class Indicator final : public Display {
public:
    struct Actions { std::function<void(bool)> answer; std::function<void()> stop, cancel, dismiss, hide_notice; };
    // `model`: what to call the model in a bug report; asked when it is shown.
    Indicator(HINSTANCE module, Actions actions, std::function<std::string()> model) : module_(module), actions_(std::move(actions)), model_(std::move(model)) {}
    ~Indicator() override;
    // False: there is no window, and so there must be no microphone.
    bool create();
    void show(const View& view) override;
    HWND window() const { return window_; }
private:
    enum Control { status = 1, words, missed, hint, accept, decline, stop, cancel, settings, close, copy, dismiss, controls };
    static LRESULT CALLBACK procedure(HWND window, UINT message, WPARAM first, LPARAM second);
    static LRESULT CALLBACK press(HWND button, UINT message, WPARAM first, LPARAM second, UINT_PTR id, DWORD_PTR self);
    LRESULT handle(UINT message, WPARAM first, LPARAM second);
    void arrange();
    void draw(const DRAWITEMSTRUCT& item);
    void paint();
    void copy_missed();
    HWND control(Control c) const { return controls_[c]; }
    HINSTANCE module_; Actions actions_; std::function<std::string()> model_;
    bool rounded_ = false; // by Windows itself
    HWND window_ = nullptr; std::array<HWND, controls> controls_{};
    View view_; Words words_; std::wstring partial_, said_, listed_;
    UINT dpi_ = 96; draw::Fonts fonts_; draw::Colours colours_{};
};
}
