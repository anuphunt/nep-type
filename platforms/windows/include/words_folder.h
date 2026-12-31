#pragma once
// Where word updates are kept for this Windows account: %LOCALAPPDATA%\NepType\words. The typing pad
// saves them there and the keyboard, in every app, reads them. Nothing here writes or uses the network.
#ifdef _WIN32
#include <windows.h>
#include <objbase.h>
#include <shlobj.h>
#include <string>

namespace neptype {
// UTF-8, as the engine takes it; empty when Windows gives no folder, and then the built-in words
// are used. Windows is asked rather than the environment, which differs in sandboxed apps.
inline std::string words_folder(decltype(&SHGetKnownFolderPath) lookup = &SHGetKnownFolderPath) {
    // KF_FLAG_NO_APPCONTAINER_REDIRECTION, which older Windows headers lack: in a sandboxed app
    // too, the account's own folder and not the app's.
    constexpr DWORD real_folder = 0x00010000;
    PWSTR path = nullptr;
    const HRESULT found = lookup(FOLDERID_LocalAppData, KF_FLAG_DONT_VERIFY | real_folder, nullptr, &path);
    std::wstring folder = SUCCEEDED(found) && path ? path : L"";
    CoTaskMemFree(path);
    if (folder.empty()) return {};
    folder += L"\\NepType\\words";
    const int size = WideCharToMultiByte(CP_UTF8, WC_ERR_INVALID_CHARS, folder.data(), static_cast<int>(folder.size()), nullptr, 0, nullptr, nullptr);
    if (size <= 0) return {};
    std::string text(static_cast<std::size_t>(size), '\0');
    WideCharToMultiByte(CP_UTF8, WC_ERR_INVALID_CHARS, folder.data(), static_cast<int>(folder.size()), text.data(), size, nullptr, nullptr);
    return text;
}
}
#endif
