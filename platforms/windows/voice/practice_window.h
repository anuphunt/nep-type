#pragma once
// The pad's practice screen: one phrase, asked from the helper over the keyboard's own pipe. The
// words are only on this screen: not in the draft, a file, the clipboard or the learned words.
#include "voice_link.h"
#include "../include/voice_draw.h"
#include "../include/appearance_paint.h"
#include "../include/voice_practice_state.h"
#include <deque>
#include <functional>
#include <memory>

namespace neptype::voice {
class PracticeWindow {
public:
    // From 3: Esc and Enter arrive with the control numbered 2 and 1, when there is one.
    enum Control { title = 3, instruction, caption, label, sentence, box, use_title, use_text, privacy, microphone, settings, leave, controls };
    struct Parts {
        HWND owner = nullptr;
        std::filesystem::path folder;                           // the registered keyboard's
        // Has the pad's engine write a transcript, on its own thread; `done` may run there.
        std::function<void(std::string raw, std::uint32_t flags, std::function<void(std::string)> done)> write;
        std::function<void()> closed;                           // the pad is ready for typing
        std::wstring pipe;                                      // the tests' own
        UINT dpi = 0;                                           // the tests' own
    };
    explicit PracticeWindow(Parts parts) : parts_(std::move(parts)) {}
    ~PracticeWindow() { close(); }
    PracticeWindow(const PracticeWindow&) = delete;
    PracticeWindow& operator=(const PracticeWindow&) = delete;
    // In its start state, with no helper started. `first_run`: "Next" stands where a menu has "Done".
    bool open(bool first_run);
    void close();
    HWND window() const { return window_; }
    HWND control(int id) const { return controls_[id]; }
    // What the screen shows: success only once the words are there.
    Practice screen() const { return state_.screen() == Practice::success && !written_ ? Practice::writing : state_.screen(); }
    // Where its top edge goes: in the middle, but with room for the indicator under it.
    static int top_in(int top, int bottom, int height, int room) { const int spare = bottom - top - height; return top + std::max(0, std::min(spare / 2, spare - room)); }
    static constexpr int kWidth = 640, kHeight = 396, kIndicatorRoom = 56; // at 96 DPI
    // Tab, Enter and Escape, before the pad's own handling.
    bool handles(MSG& message) { return window_ && IsDialogMessageW(window_, &message); }
private:
    static LRESULT CALLBACK procedure(HWND window, UINT message, WPARAM w, LPARAM l);
    LRESULT handle(UINT message, WPARAM w, LPARAM l);
    void press();
    void reports();
    void follow();      // after anything that may have changed the state
    void stop_work();   // ends a try under way
    void update();
    void place(int id, int x, int y, int width, int height, bool shown = true);
    void paint(HDC dc);
    void draw_microphone(const DRAWITEMSTRUCT& item);
    int px(int size) const { return draw::px(size, dpi_); }
    HFONT font_of(int id);
    Parts parts_;
    PracticeState state_;
    std::unique_ptr<VoiceLink> link_;
    HWND window_ = nullptr;
    HWND controls_[controls]{};
    HBRUSH surface_ = nullptr, panel_ = nullptr;
    draw::Colours colours_{};
    neptype::appearance::ui::AmbientCache ambient_;
    draw::Fonts fonts_;
    HFONT symbols_ = nullptr;
    UINT dpi_ = 96;
    std::deque<int> levels_;
    std::wstring words_, said_;
    std::size_t try_ = 0;
    bool written_ = false, first_run_ = false, com_ = false;
};
}
