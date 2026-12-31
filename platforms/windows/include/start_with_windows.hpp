#pragma once
// "Start with Windows" for the NepType pad (NepType.exe).
//
// When it is on, Windows starts the pad at sign-in with --background: no
// window, only a notification-area icon. That keeps the daily checks for updates
// (pad_updater.hpp) and word fixes (word_updates.h) running for people who only
// use the system keyboard and never open the pad. It is a per-account Run entry, so it needs no
// administrator rights, and Task Manager's Startup apps page can turn it off.
//
// The helpers above the _WIN32 block are plain C++ so tests/run.sh can check
// them on any system.
#include <cstddef>
#include <string>

namespace neptype::startup {
constexpr const wchar_t* backgroundArgument = L"--background";
constexpr const wchar_t* runValueName = L"NepType";

// The Run entry's command line for the pad at `executable`.
inline std::wstring command(const std::wstring& executable) {
    return L"\"" + executable + L"\" " + backgroundArgument;
}

// Whether the pad's arguments (wWinMain's command line, without the program
// name) ask for a background start.
inline bool isBackgroundLaunch(const std::wstring& arguments) {
    const std::wstring wanted(backgroundArgument);
    std::size_t at = 0;
    while (at < arguments.size()) {
        while (at < arguments.size() && (arguments[at] == L' ' || arguments[at] == L'\t')) ++at;
        std::size_t end = at;
        while (end < arguments.size() && arguments[end] != L' ' && arguments[end] != L'\t') ++end;
        if (end > at && arguments.compare(at, end - at, wanted) == 0) return true;
        at = end;
    }
    return false;
}

// Task Manager and Settings > Apps > Startup record their own on/off switch in
// StartupApproved\Run: the first byte is odd (03) when the user turned the
// entry off and even (02, 06) when it is on. No record means on.
inline bool approvedByWindows(const unsigned char* data, std::size_t size) {
    return size == 0 || (data[0] & 1) == 0;
}
}

#ifdef _WIN32
#include <windows.h>

namespace neptype::startup {
namespace detail {
constexpr const wchar_t* runKey = L"Software\\Microsoft\\Windows\\CurrentVersion\\Run";
constexpr const wchar_t* approvedKey = L"Software\\Microsoft\\Windows\\CurrentVersion\\Explorer\\StartupApproved\\Run";
constexpr const wchar_t* padKey = L"Software\\NepType\\Pad";

inline std::wstring executablePath() {
    std::wstring path(32768, L'\0');
    const DWORD length = GetModuleFileNameW(nullptr, path.data(), static_cast<DWORD>(path.size()));
    if (length == 0 || length >= path.size()) return {};
    path.resize(length);
    return path;
}
inline bool flag(const wchar_t* name) {
    DWORD value = 0, size = sizeof(value);
    return RegGetValueW(HKEY_CURRENT_USER, padKey, name, RRF_RT_REG_DWORD, nullptr, &value, &size) == ERROR_SUCCESS
        && value != 0;
}
inline void setFlag(const wchar_t* name) {
    const DWORD one = 1;
    RegSetKeyValueW(HKEY_CURRENT_USER, padKey, name, REG_DWORD, &one, sizeof(one));
}
}

// On when the Run entry exists and the user has not turned it off in Task Manager.
inline bool enabled() {
    if (RegGetValueW(HKEY_CURRENT_USER, detail::runKey, runValueName, RRF_RT_ANY, nullptr, nullptr, nullptr) != ERROR_SUCCESS)
        return false;
    unsigned char data[64]{};
    DWORD size = sizeof(data);
    if (RegGetValueW(HKEY_CURRENT_USER, detail::approvedKey, runValueName, RRF_RT_REG_BINARY, nullptr, data, &size) != ERROR_SUCCESS)
        return true;
    return approvedByWindows(data, size);
}

inline bool set(bool on) {
    if (!on) {
        const LSTATUS status = RegDeleteKeyValueW(HKEY_CURRENT_USER, detail::runKey, runValueName);
        return status == ERROR_SUCCESS || status == ERROR_FILE_NOT_FOUND;
    }
    const auto executable = detail::executablePath();
    if (executable.empty()) return false;
    const auto value = command(executable);
    if (RegSetKeyValueW(HKEY_CURRENT_USER, detail::runKey, runValueName, REG_SZ, value.c_str(),
                        static_cast<DWORD>((value.size() + 1) * sizeof(wchar_t))) != ERROR_SUCCESS)
        return false;
    // Clear an "off" switch from Task Manager, so turning it on here takes effect.
    RegDeleteKeyValueW(HKEY_CURRENT_USER, detail::approvedKey, runValueName);
    return true;
}

// Turns Start with Windows on the first time a release pad runs for this
// account, like Open at Login on the Mac. Never repeated, so a user who turns
// it off keeps it off. Returns whether it was turned on now.
inline bool enableOnce() {
    if (detail::flag(L"StartWithWindowsOffered")) return false;
    detail::setFlag(L"StartWithWindowsOffered");
    return !enabled() && set(true);
}

// True only the first time the pad starts in the background for this account,
// to explain the new notification-area icon once.
inline bool firstBackgroundStart() {
    if (detail::flag(L"BackgroundNoticeShown")) return false;
    detail::setFlag(L"BackgroundNoticeShown");
    return true;
}
}
#endif
