// NepTypeVoice.exe: the one program that opens the microphone and the speech model. It starts at
// the first dictation, has no network code and ends after ten quiet minutes.
#include "voice_app.h"
#include "voice_capture.h"
#include "voice_library.h"
#include <werapi.h>

using namespace neptype::voice;

int WINAPI wWinMain(HINSTANCE module, HINSTANCE, PWSTR, int) {
    if (!restrict_dll_search()) return 1;
    // What was said is in this program's memory: no crash report may hold it.
    SetErrorMode(SEM_FAILCRITICALERRORS | SEM_NOGPFAULTERRORBOX);
    WerSetFlags(WER_FAULT_REPORTING_FLAG_NOHEAP);
    const auto own = own_identity();
    if (!own || !may_use_voice(*own)) return 1;
    Owned one(CreateMutexW(nullptr, FALSE, L"Local\\NepType.Voice"));
    if (!one || GetLastError() == ERROR_ALREADY_EXISTS) return 0;
    std::vector<wchar_t> path(32768);
    const auto length = GetModuleFileNameW(nullptr, path.data(), static_cast<DWORD>(path.size()));
    if (!length || length >= path.size()) return 1;
    const auto folder = std::filesystem::path(real_path(std::wstring(path.data(), length))).parent_path();
    SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
    if (FAILED(CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED | COINIT_DISABLE_OLE1DDE))) return 1;
    int result = 1;
    {
        VoiceLibrary engine(folder); Microphone microphone;
        VoiceApp app(module, {engine, microphone, pipe_name(*own), *own, [folder](const Connection& c) { return from_installed_pad(c, folder); }});
        if (app.open()) result = app.run();
    }
    CoUninitialize();
    return result;
}
