#include <initguid.h>
#include "practice_window.h"
#include "../include/nepali_digits.h"
#include "../include/voice_settings.h"
#include "../include/appearance_paint.h"
#include "../include/voice_strings.h"
#include <commctrl.h>
#include <dwmapi.h>
#include <oleacc.h>
#include <shellapi.h>
#include <uiautomation.h>
#include <wrl/client.h>
#include <random>

namespace neptype::voice {
namespace {
constexpr wchar_t kClass[] = L"NepTypePracticeWindow";
constexpr UINT kReady = WM_APP + 1, kWritten = WM_APP + 2;
constexpr UINT_PTR kTimer = 1;
constexpr int kBars = 19;
struct Written { std::size_t attempt; std::string text; };
std::wstring wide(const std::string& utf8) {
    const auto length = MultiByteToWideChar(CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()), nullptr, 0);
    std::wstring out(static_cast<std::size_t>(std::max(0, length)), L'\0');
    if (length > 0) MultiByteToWideChar(CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()), out.data(), length);
    return out;
}
struct Words { const wchar_t *title, *instruction, *caption; };
Words words_for(Practice screen, Reason cause) {
    using namespace text;
    switch (screen) {
    case Practice::getting_ready: return {title, instruction, getting_ready};
    case Practice::listening: return {title, instruction, listening};
    case Practice::writing: return {title, instruction, writing};
    case Practice::success: return {success_title, success_text, try_again};
    case Practice::nothing_heard: return {quiet_title, quiet_tip_computer, quiet_again};
    case Practice::microphone_off: return {mic_off_title, mic_off_text_windows, quiet_again};
    case Practice::unavailable: return {unavailable_title, unavailable_text, L""};
    case Practice::failed:
        switch (cause) {
        case Reason::no_microphone: return {no_mic_title, no_mic_tip, quiet_again};
        case Reason::device_lost: return {mic_lost_title, mic_lost_tip, quiet_again};
        case Reason::microphone_busy: return {mic_busy_title, mic_busy_tip, quiet_again};
        case Reason::no_sound: return {no_sound_title, no_sound_tip, quiet_again};
        case Reason::low_memory: return {low_memory_title, low_memory_tip, quiet_again};
        default: return {failed_title, L"", quiet_again};
        }
    default: return {title, instruction, start};
    }
}
Token new_token() {
    Token token{}; std::random_device random;
    for (auto& byte : token) byte = static_cast<std::uint8_t>(random());
    return token;
}
}

bool PracticeWindow::open(bool first_run) {
    if (window_) { SetForegroundWindow(window_); return true; }
    first_run_ = first_run; words_.clear(); written_ = false; said_.clear(); levels_.clear();
    const auto module = GetModuleHandleW(nullptr);
    WNDCLASSW type{}; type.lpfnWndProc = procedure; type.hInstance = module; type.lpszClassName = kClass;
    type.hCursor = LoadCursorW(nullptr, MAKEINTRESOURCEW(32512) /* IDC_ARROW */); type.hIcon = LoadIconW(module, MAKEINTRESOURCEW(101));
    if (!RegisterClassW(&type) && GetLastError() != ERROR_CLASS_ALREADY_EXISTS) return false;
    const HDC screen_dc = GetDC(nullptr); dpi_ = parts_.dpi ? parts_.dpi : static_cast<UINT>(GetDeviceCaps(screen_dc, LOGPIXELSX)); ReleaseDC(nullptr, screen_dc);
    fonts_.scale(dpi_);
    // Room for the indicator is left under the window, also on a small screen.
    MONITORINFO info{}; info.cbSize = sizeof(info);
    GetMonitorInfoW(MonitorFromWindow(parts_.owner, MONITOR_DEFAULTTOPRIMARY), &info);
    const RECT work = info.rcWork; const int width = px(kWidth), height = px(kHeight);
    const int x = work.left + std::max(0, (static_cast<int>(work.right - work.left) - width) / 2), y = top_in(work.top, work.bottom, height, px(kIndicatorRoom));
    com_ = SUCCEEDED(CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED));
    window_ = CreateWindowExW(WS_EX_CONTROLPARENT, kClass, (std::wstring(L"NepType · ") + text::settings_practice).c_str(), WS_POPUP | WS_CAPTION | WS_SYSMENU,
        x, y, width, height, parts_.owner, nullptr, module, this);
    if (!window_) { if (com_) CoUninitialize(); com_ = false; return false; }
    symbols_ = CreateFontW(-px(14), 0, 0, 0, FW_NORMAL, FALSE, FALSE, FALSE, DEFAULT_CHARSET, OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS, CLEARTYPE_QUALITY, DEFAULT_PITCH, L"Segoe MDL2 Assets");
    for (int id = title; id < controls; ++id) {
        const bool button = id == microphone || id == settings || id == leave;
        const DWORD style = button ? WS_TABSTOP | BS_OWNERDRAW : SS_NOPREFIX | (id == caption ? SS_CENTER : SS_LEFT);
        controls_[id] = CreateWindowExW(0, button ? L"BUTTON" : L"STATIC", L"", WS_CHILD | style, 0, 0, 0, 0, window_, reinterpret_cast<HMENU>(static_cast<INT_PTR>(id)), module, nullptr);
        if (!controls_[id]) { close(); return false; }
    }
    SetWindowTextW(control(label), text::say_this); SetWindowTextW(control(sentence), text::sentence);
    SetWindowTextW(control(use_title), text::use_title); SetWindowTextW(control(use_text), text::use_text);
    SetWindowTextW(control(privacy), text::privacy); SetWindowTextW(control(settings), text::open_settings);
    // Narrator reads the heading, and the line under the microphone, whenever they change.
    Microsoft::WRL::ComPtr<IAccPropServices> properties;
    if (SUCCEEDED(CoCreateInstance(CLSID_AccPropServices, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&properties)))) {
        VARIANT polite; VariantInit(&polite); polite.vt = VT_I4; polite.lVal = Polite;
        for (const int id : {static_cast<int>(title), static_cast<int>(caption)}) properties->SetHwndProp(control(id), static_cast<DWORD>(OBJID_CLIENT), CHILDID_SELF, LiveSetting_Property_GUID, polite);
    }
    SendMessageW(window_, WM_THEMECHANGED, 0, 0); // colours, and the first layout
    ShowWindow(window_, SW_SHOW); SetForegroundWindow(window_);
    SetFocus(control(state_.screen() == Practice::unavailable ? leave : microphone));
    return true;
}

void PracticeWindow::close() {
    if (!window_) return;
    stop_work(); state_.leave();
    const HWND window = std::exchange(window_, nullptr);
    MSG message{};
    DestroyWindow(window);
    while (PeekMessageW(&message, window, kWritten, kWritten, PM_REMOVE)) delete reinterpret_cast<Written*>(message.lParam);
    std::fill(std::begin(controls_), std::end(controls_), nullptr);
    for (auto* object : {&surface_, &panel_}) { DeleteObject(*object); *object = nullptr; }
    ambient_.reset();
    DeleteObject(symbols_); symbols_ = nullptr; fonts_.clear();
    words_.clear(); written_ = false;
    if (com_) CoUninitialize();
    com_ = false;
    if (parts_.closed) parts_.closed();
}
// Turns the microphone off at once. Words already on the screen stay.
void PracticeWindow::stop_work() {
    if (!state_.busy() && screen() != Practice::writing) return;
    ++try_; state_.leave();
    auto messages = state_.take_messages(); state_.take_closed();
    if (link_) { link_->send(std::move(messages)); link_.reset(); }
}

void PracticeWindow::press() {
    if (screen() == Practice::writing) return;
    RECT area{}; GetWindowRect(window_, &area);
    POINT corners[] = {{area.left, area.top}, {area.right, area.bottom}};
    for (auto& corner : corners) LogicalToPhysicalPointForPerMonitorDPI(window_, &corner); // the pipe speaks real pixels
    if (state_.press(new_token(), {corners[0].x, corners[0].y, corners[1].x, corners[1].y}, static_cast<Milliseconds>(GetTickCount64()))) {
        ++try_; words_.clear(); written_ = false; levels_.clear();
        link_.reset(); link_ = std::make_unique<VoiceLink>(window_, kReady, parts_.folder, parts_.pipe);
    }
    follow();
}
void PracticeWindow::reports() {
    if (!link_) return;
    for (const auto& report : link_->take()) switch (report.event) {
    case VoiceLink::Event::message: state_.received(report.message); break;
    case VoiceLink::Event::closed: state_.disconnected(false); break;
    case VoiceLink::Event::unavailable: case VoiceLink::Event::restart: state_.disconnected(true); break;
    }
    if (state_.screen() == Practice::success && !written_ && !state_.heard().empty()) {
        // Practice is always in Nepali + EN, where Nepali digits are off until they are chosen.
        const auto flags = voice_flags(english_words(), digits(), load_nepali_digits(kNepaliEn).value_or(false));
        parts_.write(state_.heard(), flags, [window = window_, attempt = try_](std::string text) {
            auto* written = new Written{attempt, std::move(text)};
            if (!PostMessageW(window, kWritten, 0, reinterpret_cast<LPARAM>(written))) delete written;
        });
    }
    follow();
}
void PracticeWindow::follow() {
    auto messages = state_.take_messages();
    if (link_) link_->send(std::move(messages));
    if (state_.take_closed()) link_.reset();
    if (screen() == Practice::listening) { levels_.push_back(state_.level()); while (levels_.size() > kBars) levels_.pop_front(); }
    else levels_.clear();
    update();
}

HFONT PracticeWindow::font_of(int id) {
    switch (id) {
    case title: return fonts_.get(21, FW_SEMIBOLD);
    case label: case use_title: return fonts_.get(13, FW_SEMIBOLD);
    case sentence: return fonts_.get(26, FW_SEMIBOLD, true);
    case box: return screen() == Practice::success ? fonts_.get(words_.size() > 40 ? 16 : 24, FW_SEMIBOLD, true) : fonts_.get(14);
    default: return fonts_.get(13);
    }
}
void PracticeWindow::place(int id, int x, int y, int width, int height, bool shown) {
    MoveWindow(control(id), px(x), px(y), px(width), px(height), FALSE);
    ShowWindow(control(id), shown ? SW_SHOWNA : SW_HIDE);
}
void PracticeWindow::update() {
    if (!window_) return;
    const auto now = screen(); const auto words = words_for(now, state_.cause());
    const bool success = now == Practice::success, listening = now == Practice::listening, off = now == Practice::microphone_off, none = now == Practice::unavailable;
    const auto say = [&](int id, const std::wstring& value) {
        const int length = GetWindowTextLengthW(control(id)); std::wstring old(static_cast<std::size_t>(length) + 1, L'\0');
        GetWindowTextW(control(id), old.data(), length + 1); old.resize(static_cast<std::size_t>(length));
        if (old != value) SetWindowTextW(control(id), value.c_str());
    };
    say(title, words.title); say(instruction, words.instruction); say(caption, words.caption);
    say(box, success ? words_ : text::text_box);
    say(microphone, listening ? text::stop_label : success ? text::try_again : text::start_label);
    say(leave, success ? first_run_ ? text::next : text::done : text::not_now);

    RECT client{}; GetClientRect(window_, &client);
    const int width = MulDiv(client.right, 96, static_cast<int>(dpi_)), height = MulDiv(client.bottom, 96, static_cast<int>(dpi_));
    const int right = 234, column = width - right - 24;
    // Only as wide as its words: the pill is painted beside it.
    const int heading = MulDiv(draw::measure(font_of(title), words.title).cx, 96, static_cast<int>(dpi_)) + 6;
    place(title, 24, 16, std::min(heading, width - 24 - 78), 29); place(instruction, 24, 48, width - 48, 22);
    place(microphone, 65, 108, 108, 108); place(caption, 34, 226, 170, 40);
    place(label, right, 88, column, 20, !success && !none && !off);
    place(sentence, right, 110, column, 44, !success && !none && !off);
    place(box, right + 14, success ? 102 : 182, column - 28, success ? 72 : 60, !listening && !none && !off);
    place(use_title, right, 200, column, 20, success); place(use_text, right, 252, column, 40, success);
    place(settings, right, 108, 190, 32, off);
    place(privacy, 46, height - 40, 300, 20); place(leave, width - 24 - 104, height - 46, 104, 32);
    for (int id = title; id < microphone; ++id) SendMessageW(control(id), WM_SETFONT, reinterpret_cast<WPARAM>(font_of(id)), FALSE);
    // A screen reader hears the change once: the whole message, or only the line under the microphone.
    const std::wstring spoken = std::wstring(words.title) + L". " + words.instruction + (success ? L" " + words_ : L"");
    if (spoken + words.caption != said_) {
        const bool same = said_.rfind(spoken, 0) == 0;
        said_ = spoken + words.caption;
        Microsoft::WRL::ComPtr<IAccPropServices> properties;
        if (SUCCEEDED(CoCreateInstance(CLSID_AccPropServices, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&properties))))
            properties->SetHwndPropStr(control(title), static_cast<DWORD>(OBJID_CLIENT), CHILDID_SELF, PROPID_ACC_NAME, spoken.c_str());
        NotifyWinEvent(EVENT_OBJECT_LIVEREGIONCHANGED, control(same ? caption : title), OBJID_CLIENT, CHILDID_SELF);
        const HWND focus = GetFocus(); const bool here = focus && GetParent(focus) == window_;
        EnableWindow(control(microphone), !none);
        if (here && success) SetFocus(control(leave));
        else if (here && off) SetFocus(control(settings));
        else if (here && (none || !IsWindowVisible(focus))) SetFocus(control(none ? leave : microphone));
        RedrawWindow(window_, nullptr, nullptr, RDW_INVALIDATE | RDW_ALLCHILDREN);
    } else if (listening) {
        const RECT bars{px(right), px(170), px(right + column), px(252)};
        InvalidateRect(window_, &bars, FALSE);
    }
}

void PracticeWindow::paint(HDC target) {
    RECT client{}; GetClientRect(window_, &client);
    const HDC dc = CreateCompatibleDC(target); const HBITMAP bitmap = CreateCompatibleBitmap(target, client.right, client.bottom);
    const auto old = SelectObject(dc, bitmap);
    ambient_.draw(dc, colours_.palette, client.right, client.bottom);
    const auto now = screen(); const bool success = now == Practice::success;
    const float one = static_cast<float>(dpi_) / 96;
    const auto width = static_cast<float>(client.right) / one, height = static_cast<float>(client.bottom) / one, column = width - 234 - 24;
    const auto line = colours_.line;
    {
        draw::Canvas canvas(dc);
        const auto card = [&](float x, float y, float w, float h, float radius, COLORREF inside, COLORREF edge) { canvas.box(x * one, y * one, w * one, h * one, radius * one, &inside, &edge, one); };
        card(24, 84, 190, 190, 9, colours_.panel, line);
        if (success) card(234, 84, column, 104, 9, colours_.panel, line);
        else if (now != Practice::unavailable && now != Practice::microphone_off) card(234, 166, column, 92, 9, colours_.panel, now == Practice::listening ? colours_.accent : line);
        if (now == Practice::listening) for (int i = 0; i < kBars; ++i) {
            const auto from = static_cast<std::size_t>(i) + levels_.size();
            const float level = from >= kBars ? static_cast<float>(levels_[from - kBars]) / 100 : 0, tall = 5 + level * 55;
            const float x = 234 + column / 2 + (static_cast<float>(i) - kBars / 2.0f) * 12;
            canvas.box(x * one, (212 - tall / 2) * one, 5 * one, tall * one, 2.5f * one, &colours_.accent, nullptr);
        }
        if (success) { float x = 234; for (const float w : {44.0f, 44.0f, 36.0f, 28.0f}) { card(x, 224, w, 24, 4, colours_.button, colours_.button_border); x += w + 6; } }
    }
    if (success) {
        int x = 234;
        for (const auto& [name, w] : {std::pair{L"Ctrl", 44}, {L"Shift", 44}, {L"Alt", 36}, {L"M", 28}}) { draw::text(dc, fonts_.get(12), colours_.text, {px(x), px(224), px(x + w), px(248)}, name, DT_CENTER | DT_VCENTER | DT_SINGLELINE); x += w + 6; }
    }
    if (now != Practice::success) { // the pill beside the heading
        const auto size = draw::measure(fonts_.get(21, FW_SEMIBOLD), words_for(now, state_.cause()).title);
        const RECT pill{px(24) + size.cx + px(10), px(22), px(24) + size.cx + px(54), px(42)};
        const COLORREF inside = colours_.high_contrast ? colours_.surface : colours_.badge_bg, ink = colours_.high_contrast ? colours_.text : colours_.badge_text;
        { draw::Canvas canvas(dc); canvas.box(static_cast<float>(pill.left), static_cast<float>(pill.top), 44 * one, 20 * one, 10 * one, &inside, &ink, colours_.high_contrast ? one : 0.01f); }
        draw::text(dc, fonts_.get(12, FW_SEMIBOLD), ink, pill, text::beta, DT_CENTER | DT_VCENTER | DT_SINGLELINE);
    }
    const int foot = static_cast<int>(height) - 40;
    draw::text(dc, symbols_, colours_.secondary, {px(24), px(foot), px(44), px(foot + 18)}, L"\uE72E", DT_LEFT | DT_VCENTER | DT_SINGLELINE);
    BitBlt(target, 0, 0, client.right, client.bottom, dc, 0, 0, SRCCOPY);
    SelectObject(dc, old); DeleteObject(bitmap); DeleteDC(dc);
}
void PracticeWindow::draw_microphone(const DRAWITEMSTRUCT& item) {
    const RECT r = item.rcItem; const HDC dc = item.hDC;
    draw::fill(dc, r, colours_.panel);
    const float size = static_cast<float>(r.right), middle = size / 2, one = static_cast<float>(dpi_) / 96;
    const auto now = screen(); const bool listening = now == Practice::listening, idle = now == Practice::getting_ready || now == Practice::writing || (item.itemState & ODS_DISABLED);
    const auto inside = idle ? colours_.button : colours_.primary, glyph = idle ? colours_.secondary : colours_.on_accent;
    {
        draw::Canvas canvas(dc);
        if (listening && !colours_.high_contrast) { canvas.circle(middle, middle, 54 * one, colours_.halo_outer); canvas.circle(middle, middle, 48 * one, colours_.halo_inner); }
        if (idle) canvas.circle(middle, middle, 42 * one, colours_.button_border);
        canvas.circle(middle, middle, (idle ? 41 : item.itemState & ODS_SELECTED ? 40 : 42) * one, inside);
        if (listening) canvas.box(middle - 11 * one, middle - 11 * one, 22 * one, 22 * one, 3 * one, &glyph, nullptr);
        else canvas.microphone(middle - 18 * one, middle - 18 * one, 36 * one, glyph);
    }
    if ((item.itemState & ODS_FOCUS) && !(item.itemState & ODS_NOFOCUSRECT)) {
        draw::Canvas canvas(dc);
        canvas.ring(static_cast<float>(r.right) / 2, static_cast<float>(r.bottom) / 2, 46 * one,
                     colours_.ring, static_cast<float>(std::max(1, px(2))));
    }
}

LRESULT CALLBACK PracticeWindow::procedure(HWND window, UINT message, WPARAM w, LPARAM l) {
    if (message == WM_NCCREATE) SetWindowLongPtrW(window, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(reinterpret_cast<CREATESTRUCTW*>(l)->lpCreateParams));
    auto* self = reinterpret_cast<PracticeWindow*>(GetWindowLongPtrW(window, GWLP_USERDATA));
    return self && self->window_ == window ? self->handle(message, w, l) : DefWindowProcW(window, message, w, l);
}
LRESULT PracticeWindow::handle(UINT message, WPARAM w, LPARAM l) {
    switch (message) {
    case WM_THEMECHANGED: case WM_SYSCOLORCHANGE: case WM_SETTINGCHANGE: {
        colours_ = draw::current_colours();
        const BOOL dark = colours_.dark && !colours_.high_contrast;
        if (FAILED(DwmSetWindowAttribute(window_, 20, &dark, sizeof(dark))))
            DwmSetWindowAttribute(window_, 19, &dark, sizeof(dark));
        const DWORD corners = 2; // DWMWCP_ROUND on Windows 11
        DwmSetWindowAttribute(window_, 33, &corners, sizeof(corners));
        for (auto* object : {&surface_, &panel_}) if (*object) DeleteObject(*object);
        surface_ = CreateSolidBrush(colours_.surface); panel_ = CreateSolidBrush(colours_.panel);
        update(); RedrawWindow(window_, nullptr, nullptr, RDW_INVALIDATE | RDW_ALLCHILDREN);
        SetTimer(window_, kTimer, 100, nullptr);
        return DefWindowProcW(window_, message, w, l);
    }
    case WM_ERASEBKGND: return 1;
    case WM_PAINT: {
        PAINTSTRUCT area{}; const HDC dc = BeginPaint(window_, &area);
        RECT client{}; GetClientRect(window_, &client);
        const bool full = area.rcPaint.left <= 0 && area.rcPaint.top <= 0 && area.rcPaint.right >= client.right && area.rcPaint.bottom >= client.bottom;
        paint(dc); EndPaint(window_, &area);
        // Without WS_CLIPCHILDREN the parent paints under its children; redraw
        // every visible child after a full paint so transparent labels stay clean.
        if (full) for (int id = title; id < controls; ++id)
            if (controls_[id] && IsWindowVisible(controls_[id]))
                RedrawWindow(controls_[id], nullptr, nullptr, RDW_INVALIDATE | RDW_UPDATENOW | RDW_NOERASE);
        return 0;
    }
    case WM_CTLCOLORSTATIC: {
        const auto id = GetDlgCtrlID(reinterpret_cast<HWND>(l)); const auto dc = reinterpret_cast<HDC>(w);
        const bool card = id == caption || id == box;
        SetTextColor(dc, id == title || id == sentence || id == use_title || (id == box && screen() == Practice::success) || (id == caption && screen() == Practice::listening) ? colours_.text : colours_.secondary);
        if (card) { SetBkColor(dc, colours_.panel); return reinterpret_cast<LRESULT>(panel_); }
        SetBkMode(dc, TRANSPARENT);
        return reinterpret_cast<LRESULT>(GetStockObject(HOLLOW_BRUSH));
    }
    case WM_DRAWITEM: {
        const auto& item = *reinterpret_cast<DRAWITEMSTRUCT*>(l);
        if (item.CtlID == microphone) draw_microphone(item);
        else draw::button(item, item.CtlID == settings ? text::open_settings : screen() != Practice::success ? text::not_now : first_run_ ? text::next : text::done, fonts_.get(13), colours_, dpi_, false);
        return TRUE;
    }
    case WM_ACTIVATE:
        // A microphone the person has turned away from is off. Back from Windows Settings, the next press tells.
        if (LOWORD(w) == WA_INACTIVE) { stop_work(); }
        else state_.returned();
        if (LOWORD(w) != WA_INACTIVE) { if (controls_[leave] && !GetFocus()) SetFocus(control(screen() == Practice::unavailable ? leave : microphone)); }
        if (controls_[leave]) update();
        return DefWindowProcW(window_, message, w, l);
    case WM_COMMAND: {
        auto id = LOWORD(w);
        if (id == IDOK && !l) id = static_cast<WORD>(GetDlgCtrlID(GetFocus())); // Enter presses the button with the focus
        if (id == IDCANCEL && !l) { close(); return 0; }
        if (id == microphone) press();
        else if (id == leave) close();
        else if (id == settings && IsWindowVisible(control(settings))) ShellExecuteW(window_, L"open", L"ms-settings:privacy-microphone", nullptr, nullptr, SW_SHOWNORMAL);
        return 0;
    }
    case WM_CLOSE: close(); return 0;
    case WM_DESTROY: { // the pad is ending
        stop_work(); window_ = nullptr; return 0;
    }
    case WM_TIMER: if (state_.busy()) { state_.tick(static_cast<Milliseconds>(GetTickCount64())); follow(); } return 0;
    case kReady: reports(); return 0;
    case kWritten: {
        const std::unique_ptr<Written> written(reinterpret_cast<Written*>(l));
        if (written && written->attempt == try_ && state_.screen() == Practice::success && !written_) { words_ = wide(written->text); written_ = true; update(); }
        return 0;
    }
    default: return DefWindowProcW(window_, message, w, l);
    }
}
}
