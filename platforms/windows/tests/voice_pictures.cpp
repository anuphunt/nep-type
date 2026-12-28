// Pictures of the indicator in each state, over a plain text window with sample text. GitHub's
// machine makes them, since no Windows PC is at hand.
//   display <width> <height> <percent>   the screen's size and scale, only on GitHub's own machines
//   <folder> <prefix>
#include "../voice/voice_window.h"
#include "../include/voice_strings.h"
#include "voice_picture.h"
#include <shellscalingapi.h>
#include <cstdlib>
#include <iostream>

using namespace neptype::voice;
namespace {
void pump(DWORD time) { for (const auto end = GetTickCount64() + time; GetTickCount64() < end; Sleep(10)) { MSG m{}; while (PeekMessageW(&m, nullptr, 0, 0, PM_REMOVE)) { TranslateMessage(&m); DispatchMessageW(&m); } } }
int display(int width, int height, int percent) {
    if (!std::getenv("GITHUB_ACTIONS")) return 77;
    DEVMODEW mode{}; mode.dmSize = sizeof(mode); mode.dmPelsWidth = static_cast<DWORD>(width); mode.dmPelsHeight = static_cast<DWORD>(height); mode.dmFields = DM_PELSWIDTH | DM_PELSHEIGHT;
    const auto changed = ChangeDisplaySettingsW(&mode, 0);
    // The scale of the Settings app. It has no documented call; this is the one that Settings uses.
    UINT32 paths = 0, modes = 0; LONG scaled = GetDisplayConfigBufferSizes(QDC_ONLY_ACTIVE_PATHS, &paths, &modes);
    std::vector<DISPLAYCONFIG_PATH_INFO> path(paths); std::vector<DISPLAYCONFIG_MODE_INFO> info(modes);
    if (!scaled) scaled = QueryDisplayConfig(QDC_ONLY_ACTIVE_PATHS, &paths, path.data(), &modes, info.data(), nullptr);
    if (!scaled && paths) {
        struct Get { DISPLAYCONFIG_DEVICE_INFO_HEADER header; INT32 least, now, most; } get{};
        get.header = {static_cast<DISPLAYCONFIG_DEVICE_INFO_TYPE>(-3), sizeof(get), path[0].sourceInfo.adapterId, path[0].sourceInfo.id};
        scaled = DisplayConfigGetDeviceInfo(&get.header);
        const int steps[] = {100, 125, 150, 175, 200}; int step = 0; while (step < 4 && steps[step] < percent) ++step;
        struct Set { DISPLAYCONFIG_DEVICE_INFO_HEADER header; INT32 relative; } set{};
        set.header = {static_cast<DISPLAYCONFIG_DEVICE_INFO_TYPE>(-4), sizeof(set), path[0].sourceInfo.adapterId, path[0].sourceInfo.id};
        set.relative = get.least + step;
        if (!scaled) scaled = DisplayConfigSetDeviceInfo(&set.header);
    }
    Sleep(1500);
    UINT x = 0, y = 0; GetDpiForMonitor(MonitorFromPoint({0, 0}, MONITOR_DEFAULTTOPRIMARY), MDT_EFFECTIVE_DPI, &x, &y);
    std::cout << "size " << changed << ", scale " << scaled << ": " << GetSystemMetrics(SM_CXSCREEN) << " x " << GetSystemMetrics(SM_CYSCREEN) << " at " << x << " DPI" << std::endl;
    return 0;
}
int pictures(const std::filesystem::path& folder, const std::wstring& prefix) {
    std::filesystem::create_directories(folder);
    const int across = GetSystemMetrics(SM_CXSCREEN), down = GetSystemMetrics(SM_CYSCREEN);
    UINT dpi = 96, same = 96; GetDpiForMonitor(MonitorFromPoint({0, 0}, MONITOR_DEFAULTTOPRIMARY), MDT_EFFECTIVE_DPI, &dpi, &same);
    const auto px = [&](int size) { return draw::px(size, dpi); };
    const HWND desk = CreateWindowExW(WS_EX_TOPMOST | WS_EX_TOOLWINDOW, L"STATIC", L"", WS_POPUP | WS_VISIBLE | SS_GRAYRECT, 0, 0, across, down, nullptr, nullptr, nullptr, nullptr);
    const RECT place{px(60), px(50), px(60) + px(760), px(50) + px(430)};
    const HWND editor = CreateWindowExW(WS_EX_TOPMOST, L"EDIT", L"Sample text", WS_OVERLAPPEDWINDOW | WS_VISIBLE | ES_MULTILINE, place.left, place.top, px(760), px(430), desk, nullptr, nullptr, nullptr);
    draw::Fonts fonts; fonts.scale(dpi);
    SendMessageW(editor, WM_SETFONT, reinterpret_cast<WPARAM>(fonts.get(20, FW_NORMAL, true)), TRUE);
    SetWindowTextW(editor, L"\r\n म आज office जान्छु "); SetWindowPos(editor, HWND_TOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE);
    Indicator indicator(GetModuleHandleW(nullptr), {}, [] { return std::string("nepali-voice-sample"); });
    if (!indicator.create()) throw std::runtime_error("No indicator");
    POINT caret{px(205), px(34)}; ClientToScreen(editor, &caret);
    const auto show = [&](const wchar_t* name, View view) {
        view.avoid = {caret.x, caret.y, caret.x + 2, caret.y + px(30)};
        indicator.show(view); pump(300);
        neptype::test::save_screen(folder / (prefix + L"-" + name + L".png"), std::wstring(name) == L"listening" ? RECT{0, 0, across, down} : place);
    };
    View v; v.face = View::Face::asking; show(L"asking", v);
    v = {}; v.face = View::Face::listening; v.partial = "म भोलि बजार जान्छु"; show(L"listening", v);
    v.missed = {"म घर जान्छु"}; show(L"listening-with-words-not-typed", v);
    v = {}; v.face = View::Face::finishing; show(L"writing", v);
    v = {}; v.missed = {"म घर जान्छु", "म भोलि बजार जान्छु"}; show(L"words-not-typed", v);
    v = {}; v.face = View::Face::notice; v.reason = Reason::access_off; show(L"microphone-off", v);
    v.reason = Reason::nothing_heard; show(L"nothing-heard", v);
    v.reason = Reason::load_failed; v.code = -8; show(L"not-available", v);
    DestroyWindow(editor); DestroyWindow(desk);
    return 0;
}
}
int wmain(int argc, wchar_t** argv) try {
    SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
    if (FAILED(CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED))) return 1;
    if (argc == 5) return display(_wtoi(argv[2]), _wtoi(argv[3]), _wtoi(argv[4]));
    return argc == 3 ? pictures(argv[1], argv[2]) : 1;
} catch (const std::exception& error) { std::cerr << "FAIL: " << error.what() << std::endl; return 1; }
