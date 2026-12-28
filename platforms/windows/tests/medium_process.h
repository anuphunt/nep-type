#pragma once
// GitHub's Windows machine runs everything elevated, which the text service and the helper refuse
// by design. This starts a program as the same person without the administrator rights, as an
// ordinary app runs, or with less.
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <sddl.h>
#include <filesystem>
#include <stdexcept>
#include <string>
#include <vector>

namespace neptype::test {
inline DWORD integrity_of(HANDLE token) {
    BYTE data[128]{}; DWORD size = 0;
    if (!GetTokenInformation(token, TokenIntegrityLevel, data, sizeof(data), &size)) return 0;
    const auto sid = reinterpret_cast<TOKEN_MANDATORY_LABEL*>(data)->Label.Sid;
    return *GetSidSubAuthority(sid, static_cast<DWORD>(*GetSidSubAuthorityCount(sid) - 1));
}
inline DWORD own_integrity() {
    HANDLE token = nullptr;
    if (!OpenProcessToken(GetCurrentProcess(), TOKEN_QUERY, &token)) return 0;
    const auto level = integrity_of(token); CloseHandle(token); return level;
}
inline std::string narrow(const wchar_t* text) { std::string out; for (; *text; ++text) out.push_back(static_cast<char>(*text)); return out; }
// What the tests' helper hears. Not beside the program: a file that an administrator's run or an
// unpacked build left there cannot be replaced from an ordinary one.
inline std::filesystem::path phrase_file() {
    return std::filesystem::temp_directory_path() / (L"NepType-phrases-" + std::to_wstring(GetCurrentProcessId()) + L".txt");
}
struct Started {
    PROCESS_INFORMATION process{};
    bool ends = false; // it does not outlive the test, also when that fails
    Started() = default;
    Started(Started&& other) noexcept : process(other.process), ends(other.ends) { other.process = {}; }
    Started(const Started&) = delete;
    ~Started() { if (ends && process.hProcess) TerminateProcess(process.hProcess, 0); if (process.hThread) CloseHandle(process.hThread); if (process.hProcess) CloseHandle(process.hProcess); }
    // Its exit code; it is ended when it takes longer.
    DWORD wait(DWORD milliseconds) const {
        if (WaitForSingleObject(process.hProcess, milliseconds) != WAIT_OBJECT_0) { TerminateProcess(process.hProcess, 0xdead); return 0xdead; }
        DWORD code = 0xdead; GetExitCodeProcess(process.hProcess, &code); return code;
    }
};
// level is an S-1-16-* label: S-1-16-8192 medium, S-1-16-4096 low.
inline Started start_as(const wchar_t* level, std::wstring command, const wchar_t* folder = nullptr) {
    const auto need = [](bool ok, const char* what) { if (!ok) throw std::runtime_error(std::string(what) + ": error " + std::to_string(GetLastError())); };
    HANDLE own = nullptr, restricted = nullptr; PSID label = nullptr;
    need(OpenProcessToken(GetCurrentProcess(), TOKEN_ALL_ACCESS, &own) != FALSE, "OpenProcessToken");
    need(CreateRestrictedToken(own, LUA_TOKEN, 0, nullptr, 0, nullptr, 0, nullptr, &restricted) != FALSE, "CreateRestrictedToken");
    need(ConvertStringSidToSidW(level, &label) != FALSE, "ConvertStringSidToSid");
    TOKEN_MANDATORY_LABEL integrity{{label, SE_GROUP_INTEGRITY}};
    need(SetTokenInformation(restricted, TokenIntegrityLevel, &integrity, sizeof(integrity) + GetLengthSid(label)) != FALSE, "SetTokenInformation");
    STARTUPINFOW startup{}; startup.cb = sizeof(startup); startup.dwFlags = STARTF_USESTDHANDLES;
    startup.hStdOutput = GetStdHandle(STD_OUTPUT_HANDLE); startup.hStdError = GetStdHandle(STD_ERROR_HANDLE);
    Started started;
    const bool ok = CreateProcessAsUserW(restricted, nullptr, command.data(), nullptr, nullptr, TRUE, 0, nullptr, folder, &startup, &started.process) != FALSE;
    const auto error = GetLastError();
    LocalFree(label); CloseHandle(restricted); CloseHandle(own);
    SetLastError(error); need(ok, "CreateProcessAsUser");
    return started;
}
}
