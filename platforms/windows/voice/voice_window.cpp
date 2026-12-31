#include <initguid.h>
#include "voice_window.h"
#include <commctrl.h>
#include <dwmapi.h>
#include <oleacc.h>
#include <shellapi.h>
#include <shellscalingapi.h>
#include <uiautomation.h>
#include <uxtheme.h>
#include <wrl/client.h>

namespace neptype::voice {
namespace {
constexpr wchar_t kClass[] = L"NepTypeVoiceIndicator";
constexpr int kMissedLines = 5;
bool is_text(int id) { return id >= 1 && id <= 4; } // status, words, missed and hint
}
std::wstring wide(const std::string& utf8) {
    const auto length = MultiByteToWideChar(CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()), nullptr, 0);
    std::wstring out(static_cast<std::size_t>(std::max(0, length)), L'\0');
    if (length > 0) MultiByteToWideChar(CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()), out.data(), length);
    return out;
}
Indicator::~Indicator() { if (window_) DestroyWindow(window_); }

bool Indicator::create() {
    WNDCLASSEXW type{}; type.cbSize = sizeof(type);
    type.style = CS_DROPSHADOW; type.lpfnWndProc = procedure; type.hInstance = module_;
    type.hCursor = LoadCursorW(nullptr, IDC_ARROW); type.lpszClassName = kClass;
    if (!RegisterClassExW(&type) && GetLastError() != ERROR_CLASS_ALREADY_EXISTS) return false;
    window_ = CreateWindowExW(WS_EX_TOPMOST | WS_EX_NOACTIVATE | WS_EX_TOOLWINDOW, kClass, L"NepType voice typing", WS_POPUP | WS_CLIPCHILDREN, 0, 0, 10, 10, nullptr, nullptr, module_, this);
    if (!window_) return false;
    const DWORD corners = DWMWCP_ROUND;
    rounded_ = SUCCEEDED(DwmSetWindowAttribute(window_, DWMWA_WINDOW_CORNER_PREFERENCE, &corners, sizeof(corners))); // Windows 11
    for (int id = status; id < controls; ++id) {
        const wchar_t* label = L"";
        switch (id) {
        case accept: label = text::turn_on; break;
        case decline: label = text::decline; break;
        case stop: label = text::stop; break;
        case cancel: label = text::cancel; break;
        case settings: label = text::microphone_settings; break;
        case close: case dismiss: label = text::close; break;
        case copy: label = text::copy; break;
        default: break;
        }
        const bool plain = is_text(id);
        controls_[id] = CreateWindowExW(0, plain ? L"STATIC" : L"BUTTON", label, WS_CHILD | (plain ? SS_OWNERDRAW : BS_OWNERDRAW), 0, 0, 0, 0, window_,
            reinterpret_cast<HMENU>(static_cast<INT_PTR>(id)), module_, nullptr);
        if (!controls_[id]) return false;
        if (!plain) SetWindowSubclass(controls_[id], press, static_cast<UINT_PTR>(id), reinterpret_cast<DWORD_PTR>(this));
    }
    // Narrator reads the state whenever it changes, although the window is never active.
    Microsoft::WRL::ComPtr<IAccPropServices> properties;
    if (SUCCEEDED(CoCreateInstance(CLSID_AccPropServices, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&properties)))) {
        VARIANT polite; VariantInit(&polite); polite.vt = VT_I4; polite.lVal = Polite;
        properties->SetHwndProp(control(status), static_cast<DWORD>(OBJID_CLIENT), CHILDID_SELF, LiveSetting_Property_GUID, polite);
    }
    return true;
}

void Indicator::show(const View& view) {
    view_ = view;
    if (!view_.visible()) { ShowWindow(window_, SW_HIDE); said_.clear(); return; }
    words_ = indicator_words(view_, wide(model_()));
    partial_ = view_.face == View::Face::listening && !view_.practice ? wide(view_.partial) : std::wstring();
    listed_.clear();
    for (const auto& line : view_.missed) listed_ += (listed_.empty() ? L"" : L"\r\n") + wide(line);
    arrange();
    const auto say = view_.face == View::Face::hidden ? std::wstring(text::missed_title) : words_.spoken;
    if (say != said_) {
        said_ = say;
        SetWindowTextW(control(status), say.c_str());
        NotifyWinEvent(EVENT_OBJECT_LIVEREGIONCHANGED, control(status), OBJID_CLIENT, CHILDID_SELF);
    }
}

void Indicator::arrange() {
    // The monitor the person types on.
    const RECT avoid{view_.avoid.left, view_.avoid.top, view_.avoid.right, view_.avoid.bottom};
    const auto monitor = view_.avoid.empty() ? MonitorFromWindow(GetForegroundWindow(), MONITOR_DEFAULTTOPRIMARY) : MonitorFromRect(&avoid, MONITOR_DEFAULTTONEAREST);
    UINT dpi = 96, same = 96;
    if (FAILED(GetDpiForMonitor(monitor, MDT_EFFECTIVE_DPI, &dpi, &same))) dpi = 96;
    MONITORINFO info{}; info.cbSize = sizeof(info); GetMonitorInfoW(monitor, &info);
    dpi_ = dpi; fonts_.scale(dpi); colours_ = draw::current_colours();
    const auto px = [dpi](int size) { return draw::px(size, dpi); };
    const int work = info.rcWork.right - info.rcWork.left;
    const bool asking = view_.face == View::Face::asking, line = view_.face == View::Face::listening || view_.face == View::Face::finishing;
    const int width = std::min(px(asking ? 420 : 360), work), pad = px(asking ? 16 : 12), inner = width - 2 * pad;
    struct Put { int id, x, y, w, h; };
    std::vector<Put> puts;
    const auto button_width = [&](int id) {
        wchar_t label[64]{}; GetWindowTextW(controls_[id], label, 64);
        return static_cast<int>(draw::measure(fonts_.get(13, FW_SEMIBOLD), label).cx) + px(28);
    };
    const auto buttons = [&](std::initializer_list<int> ids, int x, int y) { for (const int id : ids) { const int w = button_width(id); puts.push_back({id, x, y, w, px(30)}); x += w + px(8); } };
    int y = 0;
    if (line) {
        int right = width - px(7);
        if (words_.cancel) { const int w = button_width(cancel); right -= w; puts.push_back({cancel, right, px(7), w, px(30)}); right -= px(9); }
        if (words_.stop) { const int w = button_width(stop); right -= w; puts.push_back({stop, right, px(7), w, px(30)}); right -= px(9); }
        puts.push_back({status, pad, px(2), right - pad, px(40)}); // inside the border
        y = px(44);
        if (!words_.hint.empty()) { puts.push_back({hint, pad, y - px(6), inner, px(18)}); y += px(18); }
        if (!partial_.empty()) {
            // The last words, on at most two lines.
            const auto font = fonts_.get(17, FW_NORMAL, true);
            const int row = px(28);
            while (draw::measure(font, partial_, inner).cy > 2 * row + row / 2) {
                const auto space = partial_.find(L' ', 2);
                if (space == std::wstring::npos) break;
                partial_ = L"… " + partial_.substr(space + 1);
            }
            const int height = std::min<int>(2 * row, std::max<int>(row, draw::measure(font, partial_, inner).cy + px(4)));
            puts.push_back({words, pad, y, inner, height});
            y += height + px(10);
        }
    } else if (view_.face != View::Face::hidden) {
        const int title = asking ? 15 : 13;
        int height = draw::measure(fonts_.get(title, FW_SEMIBOLD), words_.title, inner - px(29)).cy + px(2);
        if (!words_.detail.empty()) height += px(asking ? 12 : 6) + draw::measure(fonts_.get(13), words_.detail, inner).cy;
        if (!words_.footnote.empty()) height += px(6) + draw::measure(fonts_.get(11), words_.footnote, inner).cy;
        puts.push_back({status, pad, pad, inner, height});
        y = pad + height + pad;
        if (words_.ask || words_.settings || words_.close) {
            y -= pad - px(12);
            if (words_.ask) buttons({accept, decline}, pad, y);
            else if (words_.settings) buttons({settings, close}, pad, y);
            else buttons({close}, pad, y);
            y += px(30) + pad;
        }
    }
    if (!view_.missed.empty()) {
        const int rows = std::min<int>(kMissedLines, static_cast<int>(view_.missed.size()));
        const int height = px(26) + rows * px(26) + (static_cast<int>(view_.missed.size()) > rows ? px(20) : 0);
        const int id = view_.face == View::Face::hidden ? status : missed;
        y += px(10);
        puts.push_back({id, pad, y, inner, height});
        if (id == status) SetWindowTextW(control(missed), L""); else SetWindowTextW(control(missed), (std::wstring(text::missed_title) + L"\r\n" + listed_).c_str());
        y += height + px(8);
        buttons({copy, dismiss}, pad, y);
        y += px(30) + px(12);
    }
    // Two "Close" side by side would say the same: the lower one closes both.
    if (!view_.missed.empty()) puts.erase(std::remove_if(puts.begin(), puts.end(), [](const Put& p) { return p.id == close; }), puts.end());
    const auto place = place_indicator(width, y, view_.avoid, view_.choice, {info.rcWork.left, info.rcWork.top, info.rcWork.right, info.rcWork.bottom}, view_.practice, px(6));
    for (int id = status; id < controls; ++id) {
        const auto put = std::find_if(puts.begin(), puts.end(), [&](const Put& p) { return p.id == id; });
        if (put == puts.end()) { ShowWindow(controls_[id], SW_HIDE); continue; }
        SetWindowPos(controls_[id], nullptr, put->x, put->y, put->w, put->h, SWP_NOZORDER | SWP_NOACTIVATE | SWP_SHOWWINDOW);
        InvalidateRect(controls_[id], nullptr, FALSE);
    }
    if (words_.close && !view_.missed.empty()) words_.close = false;
    if (!rounded_) { // Windows 10: the window takes the region over
        const HRGN shape = CreateRoundRectRgn(0, 0, width + 1, y + 1, px(8) * 2, px(8) * 2);
        if (shape && !SetWindowRgn(window_, shape, TRUE)) DeleteObject(shape);
    }
    SetWindowPos(window_, HWND_TOPMOST, place.left, place.top, width, y, SWP_NOACTIVATE | SWP_SHOWWINDOW | SWP_NOOWNERZORDER);
    InvalidateRect(window_, nullptr, FALSE);
    // On screen before the microphone is opened.
    RedrawWindow(window_, nullptr, nullptr, RDW_UPDATENOW | RDW_ALLCHILDREN);
}

void Indicator::paint() {
    PAINTSTRUCT paint{}; HDC dc = BeginPaint(window_, &paint);
    RECT area{}; GetClientRect(window_, &area);
    draw::fill(dc, area, colours_.surface);
    draw::Canvas(dc).box(0, 0, static_cast<float>(area.right), static_cast<float>(area.bottom), static_cast<float>(draw::px(8, dpi_)), nullptr, &colours_.border, static_cast<float>(std::max(1, draw::px(1, dpi_))));
    EndPaint(window_, &paint);
}
void Indicator::draw(const DRAWITEMSTRUCT& item) {
    const auto id = static_cast<int>(item.CtlID);
    if (!is_text(id)) {
        wchar_t label[64]{}; GetWindowTextW(item.hwndItem, label, 64);
        DRAWITEMSTRUCT plain = item; plain.itemState &= ~static_cast<UINT>(ODS_FOCUS);
        draw::button(plain, label, fonts_.get(13, id == accept || id == stop ? FW_SEMIBOLD : FW_NORMAL), colours_, dpi_, id == accept || id == stop);
        return;
    }
    HDC dc = nullptr; RECT area = item.rcItem;
    const auto buffer = BeginBufferedPaint(item.hDC, &area, BPBF_COMPATIBLEBITMAP, nullptr, &dc);
    if (!buffer) dc = item.hDC;
    const auto px = [this](int size) { return draw::px(size, dpi_); };
    draw::fill(dc, area, colours_.surface);
    if (id == hint) draw::text(dc, fonts_.get(11), colours_.secondary, area, words_.hint, DT_SINGLELINE | DT_VCENTER | DT_END_ELLIPSIS);
    else if (id == words) draw::text(dc, fonts_.get(17, FW_NORMAL, true), colours_.text, area, partial_, DT_WORDBREAK);
    else if (id == missed || view_.face == View::Face::hidden) {
        RECT row = area; row.bottom = row.top + px(24);
        draw::text(dc, fonts_.get(13, FW_SEMIBOLD), colours_.text, row, text::missed_title, DT_SINGLELINE | DT_VCENTER);
        row.top = area.top + px(26);
        const auto rows = std::min<std::size_t>(kMissedLines, view_.missed.size());
        for (std::size_t i = 0; i < rows; ++i) {
            row.bottom = row.top + px(26);
            draw::text(dc, fonts_.get(16, FW_NORMAL, true), colours_.text, row, wide(view_.missed[view_.missed.size() - rows + i]), DT_SINGLELINE | DT_VCENTER | DT_END_ELLIPSIS);
            row.top = row.bottom;
        }
        if (view_.missed.size() > rows) { row.bottom = row.top + px(20); draw::text(dc, fonts_.get(12), colours_.secondary, row, L"and " + std::to_wstring(view_.missed.size() - rows) + L" more", DT_SINGLELINE | DT_VCENTER); }
    } else {
        const bool asking = view_.face == View::Face::asking, line = view_.face == View::Face::listening || view_.face == View::Face::finishing;
        const int icon = px(asking ? 20 : 18);
        RECT title = area;
        if (line) {
            const int middle = (area.top + area.bottom) / 2;
            draw::Canvas canvas(dc);
            canvas.microphone(static_cast<float>(area.left), static_cast<float>(middle - icon / 2), static_cast<float>(icon), colours_.accent);
            title.left += icon + px(9);
            if (view_.face == View::Face::listening) {
                for (const int height : {7, 13, 18, 10, 15}) {
                    canvas.box(static_cast<float>(title.left), static_cast<float>(middle) - static_cast<float>(px(height)) / 2, static_cast<float>(px(3)), static_cast<float>(px(height)), static_cast<float>(px(2)), &colours_.accent, nullptr);
                    title.left += px(5);
                }
                title.left += px(7);
            }
        } else {
            draw::Canvas(dc).microphone(static_cast<float>(area.left), static_cast<float>(area.top), static_cast<float>(icon), colours_.accent);
            title.left += px(29);
        }
        const auto font = fonts_.get(asking ? 15 : 13, FW_SEMIBOLD);
        draw::text(dc, font, colours_.text, title, words_.title, line ? DT_SINGLELINE | DT_VCENTER | DT_END_ELLIPSIS : DT_WORDBREAK);
        if (!line) {
            RECT rest = area;
            rest.top += draw::measure(font, words_.title, area.right - title.left).cy + px(2);
            if (!words_.detail.empty()) {
                rest.top += px(asking ? 12 : 6);
                draw::text(dc, fonts_.get(13), colours_.secondary, rest, words_.detail, DT_WORDBREAK);
                rest.top += draw::measure(fonts_.get(13), words_.detail, area.right - area.left).cy;
            }
            if (!words_.footnote.empty()) { rest.top += px(6); draw::text(dc, fonts_.get(11), colours_.secondary, rest, words_.footnote, DT_WORDBREAK); }
        }
    }
    if (buffer) EndBufferedPaint(buffer, TRUE);
}

// Only the Copy control, and only when the person presses it, writes to the clipboard.
void Indicator::copy_missed() {
    if (listed_.empty() || !OpenClipboard(window_)) return;
    const auto bytes = (listed_.size() + 1) * sizeof(wchar_t);
    if (const auto memory = GlobalAlloc(GMEM_MOVEABLE, bytes)) {
        bool given = false;
        if (auto* target = GlobalLock(memory)) {
            memcpy(target, listed_.c_str(), bytes); GlobalUnlock(memory);
            given = EmptyClipboard() && SetClipboardData(CF_UNICODETEXT, memory);
        }
        if (!given) GlobalFree(memory);
    }
    CloseClipboard();
}

LRESULT CALLBACK Indicator::press(HWND button, UINT message, WPARAM first, LPARAM second, UINT_PTR id, DWORD_PTR) {
    // As a button does it, without taking the focus.
    switch (message) {
    case WM_MOUSEACTIVATE: return MA_NOACTIVATE;
    case WM_LBUTTONDOWN: case WM_LBUTTONDBLCLK: SetCapture(button); SendMessageW(button, BM_SETSTATE, TRUE, 0); return 0;
    case WM_CAPTURECHANGED: SendMessageW(button, BM_SETSTATE, FALSE, 0); return 0;
    case WM_LBUTTONUP: {
        if (GetCapture() != button) return 0;
        ReleaseCapture();
        RECT area{}; GetClientRect(button, &area);
        const POINT at{static_cast<short>(LOWORD(second)), static_cast<short>(HIWORD(second))};
        if (PtInRect(&area, at)) PostMessageW(GetParent(button), WM_COMMAND, MAKEWPARAM(id, BN_CLICKED), reinterpret_cast<LPARAM>(button));
        return 0;
    }
    case BM_CLICK: PostMessageW(GetParent(button), WM_COMMAND, MAKEWPARAM(id, BN_CLICKED), reinterpret_cast<LPARAM>(button)); return 0; // screen readers
    case WM_NCDESTROY: RemoveWindowSubclass(button, press, id); break;
    }
    return DefSubclassProc(button, message, first, second);
}
LRESULT CALLBACK Indicator::procedure(HWND window, UINT message, WPARAM first, LPARAM second) {
    if (message == WM_NCCREATE) {
        auto* self = static_cast<Indicator*>(reinterpret_cast<CREATESTRUCTW*>(second)->lpCreateParams);
        self->window_ = window; SetWindowLongPtrW(window, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(self));
    }
    auto* self = reinterpret_cast<Indicator*>(GetWindowLongPtrW(window, GWLP_USERDATA));
    if (message == WM_NCDESTROY && self) { self->window_ = nullptr; SetWindowLongPtrW(window, GWLP_USERDATA, 0); }
    return self && self->window_ ? self->handle(message, first, second) : DefWindowProcW(window, message, first, second);
}
LRESULT Indicator::handle(UINT message, WPARAM first, LPARAM second) {
    switch (message) {
    case WM_MOUSEACTIVATE: return MA_NOACTIVATE;
    case WM_ERASEBKGND: return 1;
    case WM_PAINT: paint(); return 0;
    case WM_DRAWITEM: draw(*reinterpret_cast<const DRAWITEMSTRUCT*>(second)); return TRUE;
    case WM_DPICHANGED: case WM_DISPLAYCHANGE: case WM_SETTINGCHANGE: case WM_SYSCOLORCHANGE: case WM_THEMECHANGED:
        // Laid out again after this message: moving the window can cause one.
        if (view_.visible()) SetTimer(window_, 1, 50, nullptr);
        return DefWindowProcW(window_, message, first, second);
    case WM_TIMER: KillTimer(window_, 1); if (view_.visible()) arrange(); return 0;
    case WM_CLOSE: return 0;
    case WM_COMMAND:
        // Only what is on screen.
        if (!IsWindowVisible(reinterpret_cast<HWND>(second))) return 0;
        switch (LOWORD(first)) {
        case accept: actions_.answer(true); break;
        case decline: actions_.answer(false); break;
        case stop: actions_.stop(); break;
        case cancel: actions_.cancel(); break;
        case settings: ShellExecuteW(nullptr, L"open", L"ms-settings:privacy-microphone", nullptr, nullptr, SW_SHOWNORMAL); actions_.hide_notice(); break;
        case close: case dismiss: actions_.dismiss(); break;
        case copy: copy_missed(); break;
        }
        return 0;
    }
    return DefWindowProcW(window_, message, first, second);
}
}
