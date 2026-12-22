#pragma once
#include "windows_support.h"
#include "candidate_rows.h"
#include "input_mode.h"
#include <vector>
#include <algorithm>

namespace neptype::tsf {
// No activation, hooks, clipboard access or typed-text logging. Standard STATIC
// controls expose the visible choices to Windows accessibility clients.
class CandidateWindow {
public:
    ~CandidateWindow() { hide(); }
    void hide() { if (window_) DestroyWindow(window_); window_ = nullptr; notice_ = false; }
    void show(ITfContext* context, TfEditCookie cookie,
              const std::vector<std::u16string>& choices, std::size_t selected, int mode,
              const wchar_t* keys = L"Space: accept  ·  ↑/↓: choose  ·  Esc: keep Roman") {
        if (choices.empty()) { hide(); return; }
        arrange(choices, selected);
        const std::wstring more = candidate_more_line(rows_, expanded_);
        RECT caret{};
        const auto placement = caret_rect(context, cookie, caret);
        if (placement == CaretResult::Clipped || placement == CaretResult::Unavailable) { hide(); return; }
        bool keep = false; int keep_x = 0, keep_y = 0;
        if (placement == CaretResult::NoLayout) {
            // Chromium's TSF view can briefly report TF_E_NOLAYOUT while a key is
            // being composed. Keep an already-visible box where it is; a box that
            // is opening fresh waits for real layout instead of using a stale caret.
            RECT shown{};
            if (!window_ || notice_ || !GetWindowRect(window_, &shown)) { hide(); return; }
            keep = true; keep_x = shown.left; keep_y = shown.top; caret = shown;
        }
        hide();
        const auto monitor = MonitorFromRect(&caret, MONITOR_DEFAULTTONEAREST);
        MONITORINFO info{}; info.cbSize = sizeof(info); GetMonitorInfoW(monitor, &info);
        const int width = std::min<int>(480, info.rcWork.right - info.rcWork.left);
        const int more_height = more.empty() ? 0 : 22;
        const int height = 30 + static_cast<int>(rows_.count) * 24 + more_height + 30;
        // A kept box reuses its own top-left; its rect is not a caret to place below.
        const int x = keep ? keep_x : std::max(info.rcWork.left, std::min(caret.left, info.rcWork.right - width));
        const int y = keep ? keep_y : (caret.bottom + height < info.rcWork.bottom ? caret.bottom + 3 : std::max(info.rcWork.top, caret.top - height));
        window_ = CreateWindowExW(WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE | WS_EX_TOPMOST,
            L"STATIC", L"NepType keyboard choices", WS_POPUP | WS_BORDER,
            x, y, width, height, nullptr, nullptr, module, nullptr);
        if (!window_) return;
        auto label = [&](const std::wstring& caption, int y, int row_height) {
            auto text = CreateWindowExW(0, L"STATIC", caption.c_str(), WS_CHILD | WS_VISIBLE | SS_LEFT | SS_ENDELLIPSIS | SS_NOPREFIX,
                8, y, width - 16, row_height, window_, nullptr, module, nullptr);
            SendMessageW(text, WM_SETFONT, reinterpret_cast<WPARAM>(GetStockObject(DEFAULT_GUI_FONT)), FALSE);
        };
        label(mode_line(mode), 6, 22);
        for (std::size_t row = 0; row < rows_.count; ++row) {
            const std::size_t i = rows_.first + row;
            std::wstring caption = i == selected ? L"▶ " : L"   ";
            caption += L"Ctrl+" + std::to_wstring(row + 1) + L"  ";
            caption.append(reinterpret_cast<const wchar_t*>(choices[i].data()), choices[i].size());
            label(caption, 30 + static_cast<int>(row) * 24, 24);
        }
        const int below = 30 + static_cast<int>(rows_.count) * 24;
        if (!more.empty()) label(more, below, 22);
        label(keys, below + more_height + 2, 22);
        ShowWindow(window_, SW_SHOWNOACTIVATE);
    }
    // A one-line note by the caret naming the new mode after Ctrl+Shift+Space. It hides
    // itself after 2 seconds, or with the next key. Its text is read by Narrator as a
    // live region (EVENT_OBJECT_LIVEREGIONCHANGED needs no focus).
    void show_mode(ITfContext* context, TfEditCookie cookie, int mode) {
        hide();
        RECT caret{};
        if (caret_rect(context, cookie, caret) != CaretResult::Ok) return;
        const std::wstring text = mode_notice(mode);
        const int width = 320, height = 26;
        const auto monitor = MonitorFromRect(&caret, MONITOR_DEFAULTTONEAREST);
        MONITORINFO info{}; info.cbSize = sizeof(info); GetMonitorInfoW(monitor, &info);
        const int x = std::max(info.rcWork.left, std::min(caret.left, info.rcWork.right - width));
        const int y = caret.bottom + height < info.rcWork.bottom ? caret.bottom + 3 : std::max(info.rcWork.top, caret.top - height);
        window_ = CreateWindowExW(WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE | WS_EX_TOPMOST,
            L"STATIC", text.c_str(), WS_POPUP | WS_BORDER | SS_LEFT | SS_NOPREFIX | SS_CENTERIMAGE,
            x, y, width, height, nullptr, nullptr, module, nullptr);
        if (!window_) return;
        SendMessageW(window_, WM_SETFONT, reinterpret_cast<WPARAM>(GetStockObject(DEFAULT_GUI_FONT)), FALSE);
        ShowWindow(window_, SW_SHOWNOACTIVATE);
        NotifyWinEvent(EVENT_OBJECT_LIVEREGIONCHANGED, window_, OBJID_CLIENT, CHILDID_SELF);
        // Only hides; hide() still owns destroying it, so the handle is never reused.
        SetTimer(window_, 1, 2000, hide_note);
        notice_ = true;
    }
    bool showing_mode() const { return window_ && notice_; }
    // Lays out the rows for these choices without drawing them, so Ctrl+N picks what the
    // window is about to show when a key comes before it.
    void arrange(const std::vector<std::u16string>& choices, std::size_t selected) {
        // A new word starts collapsed; PgDn expands it for that word.
        if (choices != shown_) { shown_ = choices; expanded_ = false; }
        rows_ = candidate_rows(choices.size(), selected, expanded_);
    }
    // PgDn shows up to 9 rows for the current word; PgUp goes back to 4.
    void expand(bool expanded) { expanded_ = expanded; }
    // The suggestion Ctrl+N (0-based) picks in what is on screen, or `total` for an empty row.
    std::size_t choice_for_row(std::size_t total, std::size_t n) const { return candidate_for_row(rows_, total, n); }
private:
    static void CALLBACK hide_note(HWND note, UINT, UINT_PTR id, DWORD) { KillTimer(note, id); ShowWindow(note, SW_HIDE); }
    enum class CaretResult { Ok, Clipped, NoLayout, Unavailable };
    static CaretResult caret_rect(ITfContext* context, TfEditCookie cookie, RECT& caret) {
        ComPtr<ITfContextView> view;
        TF_SELECTION selection{}; ULONG count = 0; BOOL clipped = FALSE;
        if (FAILED(context->GetActiveView(view.put())) || !view) return CaretResult::Unavailable;
        const auto selected = context->GetSelection(cookie, TF_DEFAULT_SELECTION, 1, &selection, &count);
        if (FAILED(selected) || !selection.range || count == 0) {
            if (selection.range) selection.range->Release();
            return CaretResult::Unavailable;
        }
        const auto hr = view->GetTextExt(cookie, selection.range, &caret, &clipped);
        selection.range->Release();
        if (hr == TF_E_NOLAYOUT) return CaretResult::NoLayout;
        if (FAILED(hr)) return CaretResult::Unavailable;
        return clipped ? CaretResult::Clipped : CaretResult::Ok;
    }
    HWND window_ = nullptr;
    bool notice_ = false;
    std::vector<std::u16string> shown_;
    bool expanded_ = false;
    CandidateRows rows_;
};
}
