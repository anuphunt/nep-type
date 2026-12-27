#include "voice_app.h"
#include <wtsapi32.h>

namespace neptype::voice {
namespace {
constexpr UINT kWork = WM_APP + 1;
constexpr UINT_PTR kTimer = 1;
constexpr UINT kTick = 200;
}

VoiceApp::~VoiceApp() {
    // The apps first, then the microphone and the library's worker, then what they draw on.
    server_.reset(); desk_.reset(); indicator_.reset();
    if (window_) { WTSUnRegisterSessionNotification(window_); DestroyWindow(window_); }
}
bool VoiceApp::open() {
    WNDCLASSEXW type{}; type.cbSize = sizeof(type);
    type.lpfnWndProc = procedure; type.hInstance = module_; type.lpszClassName = kHelperWindow;
    if (!RegisterClassExW(&type) && GetLastError() != ERROR_CLASS_ALREADY_EXISTS) return false;
    // Never shown. Not a message-only window: those are not told that the session ends.
    window_ = CreateWindowExW(WS_EX_TOOLWINDOW, kHelperWindow, L"", WS_POPUP, 0, 0, 0, 0, nullptr, nullptr, module_, this);
    if (!window_) return false;
    WTSRegisterSessionNotification(window_, NOTIFY_FOR_THIS_SESSION);
    indicator_ = std::make_unique<Indicator>(module_, Indicator::Actions{
        [this](bool yes) { desk_->answer(yes); schedule(); }, [this] { desk_->stop(); schedule(); },
        [this] { desk_->cancel(); schedule(); }, [this] { desk_->dismiss(); schedule(); }}, [this] { return parts_.engine.model(); });
    if (!indicator_->create()) return false;
    desk_ = std::make_unique<VoiceDesk>(parts_.engine, parts_.capture, *indicator_, switch_, [this](std::function<void()> f) { post(std::move(f)); },
        [] { return static_cast<std::int64_t>(GetTickCount64()); }, parts_.limits);
    server_ = std::make_unique<PipeServer>(parts_.pipe, parts_.own, [this](std::function<void()> f) { post(std::move(f)); }, PipeServer::Handler{
        [this](const std::shared_ptr<Connection>& from, const Message& m) { received(from, m); },
        [this](const std::shared_ptr<Connection>& from) { desk_->gone(from.get()); },
        [this] { return parts_.engine.ready(); }});
    if (!server_->open()) return false;
    quiet_since_ = GetTickCount64();
    SetTimer(window_, kTimer, static_cast<UINT>(parts_.idle), nullptr);
    return true;
}
int VoiceApp::run() {
    MSG message{};
    while (GetMessageW(&message, nullptr, 0, 0) > 0) { TranslateMessage(&message); DispatchMessageW(&message); }
    return static_cast<int>(message.wParam);
}

void VoiceApp::post(std::function<void()> f) {
    { std::lock_guard<std::mutex> lock(gate_); posted_.push_back(std::move(f)); }
    PostMessageW(window_, kWork, 0, 0);
}
void VoiceApp::work() {
    std::deque<std::function<void()>> now;
    { std::lock_guard<std::mutex> lock(gate_); now.swap(posted_); }
    for (auto& f : now) f();
    schedule();
}
void VoiceApp::received(const std::shared_ptr<Connection>& from, const Message& m) {
    switch (m.type) {
    case Type::start:
        if (m.kind == Kind::practice && !parts_.pad(*from)) { from->close(); return; }
        desk_->start(from, m); break;
    case Type::answer: desk_->answer(from.get(), m.token, m.yes); break;
    case Type::stop: desk_->stop(from.get(), m.token); break;
    case Type::cancel: desk_->cancel(from.get(), m.token); break;
    case Type::result: desk_->result(from.get(), m); break;
    default: break;
    }
}
// Ticks while something runs or shows, and otherwise one long wait before this program ends.
void VoiceApp::schedule() {
    const bool active = !desk_->idle();
    if (active == active_) { if (!active && leaving_) PostQuitMessage(0); return; }
    active_ = active;
    if (active) { SetTimer(window_, kTimer, kTick, nullptr); return; }
    if (leaving_) { PostQuitMessage(0); return; }
    quiet_since_ = GetTickCount64();
    SetTimer(window_, kTimer, static_cast<UINT>(parts_.idle), nullptr);
}

LRESULT CALLBACK VoiceApp::procedure(HWND window, UINT message, WPARAM first, LPARAM second) {
    if (message == WM_NCCREATE) SetWindowLongPtrW(window, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(reinterpret_cast<CREATESTRUCTW*>(second)->lpCreateParams));
    auto* self = reinterpret_cast<VoiceApp*>(GetWindowLongPtrW(window, GWLP_USERDATA));
    return self && self->desk_ ? self->handle(message, first, second) : DefWindowProcW(window, message, first, second);
}
LRESULT VoiceApp::handle(UINT message, WPARAM first, LPARAM second) {
    switch (message) {
    case kWork: work(); return 0;
    case WM_TIMER:
        if (active_) {
            // Turned off in a menu, in this program's sight at once.
            if (desk_->microphone_on() && switched_off()) desk_->switched_off();
            desk_->tick(); schedule();
        } else if (GetTickCount64() - quiet_since_ >= static_cast<ULONGLONG>(parts_.idle)) PostQuitMessage(0);
        return 0;
    case WM_WTSSESSION_CHANGE:
        if (first == WTS_SESSION_LOCK || first == WTS_CONSOLE_DISCONNECT || first == WTS_REMOTE_DISCONNECT) { desk_->lock(); schedule(); }
        return 0;
    case WM_QUERYENDSESSION: return TRUE;
    case WM_ENDSESSION: if (first) { parts_.capture.stop(); PostQuitMessage(0); } return 0;
    // Setup asks. Not in the middle of a dictation and not over text that was not inserted: setup
    // then leaves the files for the next restart.
    case WM_CLOSE: leaving_ = true; schedule(); return 0;
    }
    return DefWindowProcW(window_, message, first, second);
}

bool from_installed_pad(const Connection& client, const std::filesystem::path& folder) {
    if (paths::name(paths::plain(folder.parent_path().wstring())) != L"versions") return false;
    const auto record = folder.parent_path().parent_path() / L"setup.ini";
    std::vector<wchar_t> pad(32768);
    const auto length = GetPrivateProfileStringW(L"setup", L"Pad", L"", pad.data(), static_cast<DWORD>(pad.size()), record.c_str());
    if (!length || !same_file(client.program(), std::wstring(pad.data(), length))) return false;
    DWORD front = 0;
    GetWindowThreadProcessId(GetForegroundWindow(), &front);
    return front && front == client.process();
}
}
