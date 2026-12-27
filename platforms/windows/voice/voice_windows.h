#pragma once
// What the app side and the helper side of voice typing share on Windows: who may talk to whom,
// the pipe's name, and reads and writes that can be stopped.
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <sddl.h>
#include "../include/voice_paths.h"
#include "../include/voice_protocol.h"
#include <filesystem>
#include <optional>
#include <string>
#include <utility>
#include <vector>

namespace neptype::voice {
class Owned {
    HANDLE value_ = nullptr;
public:
    Owned() = default;
    explicit Owned(HANDLE value) : value_(value == INVALID_HANDLE_VALUE ? nullptr : value) {}
    Owned(Owned&& other) noexcept : value_(std::exchange(other.value_, nullptr)) {}
    Owned& operator=(Owned&& other) noexcept { if (this != &other) { reset(); value_ = std::exchange(other.value_, nullptr); } return *this; }
    ~Owned() { reset(); }
    void reset() { if (value_) CloseHandle(value_); value_ = nullptr; }
    HANDLE get() const { return value_; }
    explicit operator bool() const { return value_ != nullptr; }
};
inline Owned make_event(bool manual = true) { return Owned(CreateEventW(nullptr, manual, FALSE, nullptr)); }

struct Identity { DWORD session = 0, integrity = 0; std::wstring user; bool container = false; };
inline std::optional<Identity> read_identity(HANDLE token) {
    Identity id; DWORD size = 0, container = 0;
    std::vector<BYTE> user(256), label(256);
    if (!GetTokenInformation(token, TokenSessionId, &id.session, sizeof(id.session), &size) ||
        !GetTokenInformation(token, TokenIsAppContainer, &container, sizeof(container), &size) ||
        !GetTokenInformation(token, TokenUser, user.data(), static_cast<DWORD>(user.size()), &size) ||
        !GetTokenInformation(token, TokenIntegrityLevel, label.data(), static_cast<DWORD>(label.size()), &size)) return std::nullopt;
    id.container = container != 0;
    const auto level = reinterpret_cast<TOKEN_MANDATORY_LABEL*>(label.data())->Label.Sid;
    id.integrity = *GetSidSubAuthority(level, static_cast<DWORD>(*GetSidSubAuthorityCount(level) - 1));
    LPWSTR text = nullptr;
    if (!ConvertSidToStringSidW(reinterpret_cast<TOKEN_USER*>(user.data())->User.Sid, &text)) return std::nullopt;
    id.user = text; LocalFree(text);
    return id;
}
inline std::optional<Identity> own_identity() {
    HANDLE raw = nullptr;
    if (!OpenProcessToken(GetCurrentProcess(), TOKEN_QUERY, &raw)) return std::nullopt;
    Owned token(raw);
    return read_identity(token.get());
}
// Not in apps run as administrator, not in a sandbox and not below an ordinary program.
inline bool may_use_voice(const Identity& id) {
    return !id.container && id.integrity >= SECURITY_MANDATORY_MEDIUM_RID && id.integrity < SECURITY_MANDATORY_HIGH_RID;
}
// Pipe names are shared by everyone signed in to the PC.
inline std::wstring pipe_name(const Identity& id) { return L"\\\\.\\pipe\\NepType.Voice." + std::to_wstring(id.session) + L"." + id.user; }

// The file as it is really called, so that links and short names do not matter.
inline std::wstring real_path(const std::wstring& path) {
    Owned file(CreateFileW(path.c_str(), 0, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, nullptr, OPEN_EXISTING, FILE_FLAG_BACKUP_SEMANTICS, nullptr));
    if (!file) return path;
    std::vector<wchar_t> text(32768);
    const auto length = GetFinalPathNameByHandleW(file.get(), text.data(), static_cast<DWORD>(text.size()), FILE_NAME_NORMALIZED | VOLUME_NAME_DOS);
    return length && length < text.size() ? std::wstring(text.data(), length) : path;
}
inline std::wstring program_of(HANDLE process) {
    std::vector<wchar_t> text(32768);
    auto length = static_cast<DWORD>(text.size());
    return QueryFullProcessImageNameW(process, 0, text.data(), &length) ? real_path(std::wstring(text.data(), length)) : std::wstring();
}
inline std::wstring program_of(DWORD id) {
    Owned process(OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, id));
    return process ? program_of(process.get()) : std::wstring();
}
inline bool same_file(const std::wstring& a, const std::wstring& b) { return !a.empty() && paths::plain(real_path(a)) == paths::plain(real_path(b)); }

// One end of a pipe. One thread uses it; every wait also ends with `stop`.
class PipeEnd {
    Owned pipe_, read_event_ = make_event(), write_event_ = make_event();
    OVERLAPPED reading_{};
    std::vector<char> buffer_ = std::vector<char>(kMessageLimit);
    bool pending_ = false, broken_ = false;
    void settle(OVERLAPPED& operation) { DWORD size = 0; CancelIoEx(pipe_.get(), &operation); GetOverlappedResult(pipe_.get(), &operation, &size, TRUE); }
public:
    explicit PipeEnd(Owned pipe) : pipe_(std::move(pipe)) {}
    ~PipeEnd() { close(); }
    PipeEnd(const PipeEnd&) = delete;
    PipeEnd& operator=(const PipeEnd&) = delete;
    HANDLE handle() const { return pipe_.get(); }
    void close() { if (pending_) { settle(reading_); pending_ = false; } pipe_.reset(); broken_ = true; }
    bool broken() const { return broken_; }
    // Set when a message, or the end of the pipe, is there to take().
    HANDLE arrived() const { return read_event_.get(); }
    // Asks for the next message. False: the pipe is broken.
    bool ask() {
        if (broken_) return false;
        if (pending_) return true;
        reading_ = {}; reading_.hEvent = read_event_.get();
        ResetEvent(read_event_.get());
        if (ReadFile(pipe_.get(), buffer_.data(), static_cast<DWORD>(buffer_.size()), nullptr, &reading_) || GetLastError() == ERROR_IO_PENDING) return pending_ = true;
        broken_ = true; return false; // ERROR_MORE_DATA too: no message is that long
    }
    // After arrived(). Nothing: the pipe is broken.
    std::optional<std::string> take() {
        DWORD size = 0;
        const bool ok = pending_ && GetOverlappedResult(pipe_.get(), &reading_, &size, TRUE);
        pending_ = false;
        if (!ok) { broken_ = true; return std::nullopt; }
        return std::string(buffer_.data(), size);
    }
    // False: nothing more can be sent. What the other end sent before is still there to take().
    bool write(const std::string& bytes, DWORD limit) {
        if (broken_) return false;
        OVERLAPPED writing{}; writing.hEvent = write_event_.get();
        ResetEvent(write_event_.get());
        DWORD size = 0;
        if (!WriteFile(pipe_.get(), bytes.data(), static_cast<DWORD>(bytes.size()), nullptr, &writing) && GetLastError() != ERROR_IO_PENDING) return false;
        if (WaitForSingleObject(write_event_.get(), limit) != WAIT_OBJECT_0) { settle(writing); return false; }
        return GetOverlappedResult(pipe_.get(), &writing, &size, FALSE) && size == bytes.size();
    }
};
}
