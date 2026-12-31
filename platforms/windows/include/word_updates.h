#pragma once
// Word updates: reviewed word fixes from neptype.com, looked for about once a day. The engine checks
// each file's signature and keeps it for the next time it is loaded.
//
// Only the typing pad (NepType.exe) includes this file, and only release builds make a request. The
// keyboard reads what was saved and never uses the network. This is separate from the app updater
// (pad_updater.hpp): its switch, settings and key have no part in it.
//
// Everything above the last _WIN32 block runs on any system, so tests/run.sh can check it.
#include "../../../shared/include/neptype_engine.h"
#include <atomic>
#include <chrono>
#include <cstddef>
#include <cstdint>
#include <filesystem>
#include <functional>
#include <memory>
#include <optional>
#include <stdexcept>
#include <string>
#include <utility>
#ifdef _WIN32
#include <windows.h>
#else
#include <dlfcn.h>
#endif

namespace neptype::word_updates {
constexpr std::int64_t kHour = 60 * 60, kDay = 24 * kHour;
// The largest answers the engine reads.
constexpr std::size_t kMostLatestBytes = 1024, kMostBytes = 2 * 1024 * 1024;
constexpr std::chrono::seconds kStep{10}, kWholeCheck{120};

// When the last check succeeded and failed, in seconds since 1970.
struct Times { std::optional<std::int64_t> succeeded, failed; };

// A time later than now comes from a clock that was wrong, and is not counted.
inline bool within(std::optional<std::int64_t> time, std::int64_t now, std::int64_t span) {
    return time && *time >= 0 && *time <= now && now - *time < span;
}
inline bool due(const Times& times, std::int64_t now) {
    return !within(times.succeeded, now, kDay) && !within(times.failed, now, kHour);
}

// The three engine calls of a check. None of them settles the words in use.
struct Calls {
    virtual ~Calls() = default;
    virtual std::uint32_t compatibility() = 0;
    virtual std::int64_t wanted(const std::string& latest) = 0; // 0: nothing newer; below 0: unreadable
    virtual std::int32_t save(const std::string& file) = 0;     // 0: saved
};

struct Parts {
    using Deadline = std::chrono::steady_clock::time_point;
    std::string server;
    std::function<std::int64_t()> now;
    std::function<Times()> times;
    std::function<void(bool succeeded, std::int64_t at)> keep;
    std::function<std::unique_ptr<Calls>()> engine;
    // The answer, or nothing when it is not a plain 200 or is larger than `limit`.
    std::function<std::optional<std::string>(const std::string& address, std::size_t limit, Deadline)> fetch;
};

enum class Result { busy, not_due, nothing_new, saved, failed };
struct Outcome { Result result; std::int64_t revision = 0; }; // the revision is that of a saved file

class Checker {
    Parts parts_;
    std::atomic<bool> running_{false};
    Outcome look() {
        const auto until = std::chrono::steady_clock::now() + kWholeCheck;
        const auto engine = parts_.engine();
        if (!engine) return {Result::failed};
        const auto folder = parts_.server + "/updates/words/v" + std::to_string(engine->compatibility());
        const auto latest = parts_.fetch(folder + "/latest.json", kMostLatestBytes, until);
        if (!latest) return {Result::failed};
        const auto revision = engine->wanted(*latest);
        if (revision == 0) return {Result::nothing_new};
        if (revision < 0) return {Result::failed};
        const auto file = parts_.fetch(folder + "/words-" + std::to_string(revision) + ".txt", kMostBytes, until);
        if (!file || engine->save(*file) != 0) return {Result::failed};
        return {Result::saved, revision};
    }
public:
    explicit Checker(Parts parts) : parts_(std::move(parts)) {}
    bool due() const { return word_updates::due(parts_.times(), parts_.now()); }
    // Checks if a check is due and none is running. The engine library is let go before this returns.
    Outcome check() {
        if (running_.exchange(true)) return {Result::busy};
        struct Done { std::atomic<bool>& running; ~Done() { running = false; } } done{running_};
        Outcome outcome{Result::failed};
        try {
            if (!due()) return {Result::not_due};
            try { outcome = look(); } catch (...) {}
            parts_.keep(outcome.result != Result::failed, parts_.now());
        } catch (...) {}
        return outcome;
    }
};

// The engine library, loaded only for a check: no dictionary, no engine, no words settled.
class EngineCalls final : public Calls {
#ifdef _WIN32
    HMODULE library_ = nullptr;
#else
    void* library_ = nullptr;
#endif
    std::string folder_;
    std::function<void()> before_save_;
    decltype(&neptype_words_compatibility) compatibility_ = nullptr;
    decltype(&neptype_words_wanted) wanted_ = nullptr;
    decltype(&neptype_words_save) save_ = nullptr;
    template<class T> void bind(T& function, const char* name) {
#ifdef _WIN32
        function = reinterpret_cast<T>(reinterpret_cast<void*>(GetProcAddress(library_, name)));
#else
        function = reinterpret_cast<T>(dlsym(library_, name));
#endif
        if (!function) throw std::runtime_error("Shared engine symbol unavailable");
    }
    void unload() noexcept {
#ifdef _WIN32
        if (library_) FreeLibrary(library_);
#else
        if (library_) dlclose(library_);
#endif
        library_ = nullptr;
    }
public:
    // library and folder: UTF-8. before_save: runs before each file is saved.
    EngineCalls(const std::string& library, std::string folder, std::function<void()> before_save = {})
        : folder_(std::move(folder)), before_save_(std::move(before_save)) {
        if (folder_.empty() || (folder_ + library).find('\0') != std::string::npos || !std::filesystem::u8path(library).is_absolute())
            throw std::runtime_error("Invalid engine or words folder");
#ifdef _WIN32
        library_ = LoadLibraryExW(std::filesystem::u8path(library).c_str(), nullptr,
                                  LOAD_LIBRARY_SEARCH_DLL_LOAD_DIR | LOAD_LIBRARY_SEARCH_DEFAULT_DIRS);
#else
        library_ = dlopen(library.c_str(), RTLD_NOW | RTLD_LOCAL);
#endif
        if (!library_) throw std::runtime_error("Shared engine could not be loaded");
        try {
            decltype(&neptype_engine_abi_version) version = nullptr;
            bind(version, "neptype_engine_abi_version");
            if (version() < 6) throw std::runtime_error("Unsupported shared engine ABI");
            bind(compatibility_, "neptype_words_compatibility");
            bind(wanted_, "neptype_words_wanted");
            bind(save_, "neptype_words_save");
        } catch (...) { unload(); throw; }
    }
    ~EngineCalls() override { unload(); }
    EngineCalls(const EngineCalls&) = delete;
    EngineCalls& operator=(const EngineCalls&) = delete;
    std::uint32_t compatibility() override { return compatibility_(); }
    std::int64_t wanted(const std::string& latest) override { return wanted_(folder_.c_str(), latest.data(), latest.size()); }
    std::int32_t save(const std::string& file) override {
        if (before_save_) before_save_();
        return save_(folder_.c_str(), reinterpret_cast<const std::uint8_t*>(file.data()), file.size());
    }
};
}

#ifdef _WIN32
#include <aclapi.h>
#include <winhttp.h>
#include <algorithm>
#include <ctime>
#include <thread>

namespace neptype::word_updates {
constexpr const wchar_t* kTimesKey = L"Software\\NepType\\Words";

namespace detail {
inline std::optional<std::int64_t> time(const wchar_t* name) {
    std::int64_t value = 0; DWORD size = sizeof(value);
    if (RegGetValueW(HKEY_CURRENT_USER, kTimesKey, name, RRF_RT_REG_QWORD, nullptr, &value, &size) != ERROR_SUCCESS) return std::nullopt;
    return value;
}
// WinHTTP from the Windows folder, loaded only when a check is due. The pad has no network library
// among its imports, which installer/verify.ps1 checks.
class Http {
    HMODULE library_ = LoadLibraryExW(L"winhttp.dll", nullptr, LOAD_LIBRARY_SEARCH_SYSTEM32);
    template<class T> void bind(T& function, const char* name) {
        function = library_ ? reinterpret_cast<T>(reinterpret_cast<void*>(GetProcAddress(library_, name))) : nullptr;
        if (!function) complete = false;
    }
public:
    bool complete = true;
#define NEPTYPE_HTTP(name) decltype(&::WinHttp##name) name = nullptr;
    NEPTYPE_HTTP(Open) NEPTYPE_HTTP(CrackUrl) NEPTYPE_HTTP(Connect) NEPTYPE_HTTP(OpenRequest) NEPTYPE_HTTP(SetOption)
    NEPTYPE_HTTP(SetTimeouts) NEPTYPE_HTTP(SendRequest) NEPTYPE_HTTP(ReceiveResponse) NEPTYPE_HTTP(QueryHeaders)
    NEPTYPE_HTTP(QueryDataAvailable) NEPTYPE_HTTP(ReadData) NEPTYPE_HTTP(CloseHandle)
#undef NEPTYPE_HTTP
    Http() {
#define NEPTYPE_HTTP(name) bind(name, "WinHttp" #name);
        NEPTYPE_HTTP(Open) NEPTYPE_HTTP(CrackUrl) NEPTYPE_HTTP(Connect) NEPTYPE_HTTP(OpenRequest) NEPTYPE_HTTP(SetOption)
        NEPTYPE_HTTP(SetTimeouts) NEPTYPE_HTTP(SendRequest) NEPTYPE_HTTP(ReceiveResponse) NEPTYPE_HTTP(QueryHeaders)
        NEPTYPE_HTTP(QueryDataAvailable) NEPTYPE_HTTP(ReadData) NEPTYPE_HTTP(CloseHandle)
#undef NEPTYPE_HTTP
    }
    ~Http() { if (library_) FreeLibrary(library_); }
    Http(const Http&) = delete;
    Http& operator=(const Http&) = delete;
};
}

inline Times saved_times() { return {detail::time(L"LastSuccess"), detail::time(L"LastFailure")}; }
inline void keep_time(bool succeeded, std::int64_t at) {
    RegSetKeyValueW(HKEY_CURRENT_USER, kTimesKey, succeeded ? L"LastSuccess" : L"LastFailure", REG_QWORD, &at, sizeof(at));
}

// The answer, or nothing when it is not a plain 200 or is larger than `limit`. Follows no redirect,
// keeps no cookie, signs in nowhere and never accepts a certificate that Windows does not trust.
inline std::optional<std::string> download(const std::string& address, std::size_t limit, Parts::Deadline until) {
    const detail::Http http;
    if (!http.complete) return std::nullopt;
    const auto close = [&http](HINTERNET handle) { http.CloseHandle(handle); };
    using Handle = std::unique_ptr<void, decltype(close)>;
    const auto step = [until]() -> int { // for the next step, in milliseconds; 0 when the whole check has taken too long
        const auto left = std::chrono::duration_cast<std::chrono::milliseconds>(until - std::chrono::steady_clock::now());
        return static_cast<int>(std::clamp<long long>(left.count(), 0, std::chrono::milliseconds(kStep).count()));
    };
    const std::wstring url(address.begin(), address.end()); // ASCII: a constant and two numbers
    URL_COMPONENTS parts{}; parts.dwStructSize = sizeof(parts);
    parts.dwHostNameLength = parts.dwUrlPathLength = static_cast<DWORD>(-1);
    if (!http.CrackUrl(url.c_str(), 0, 0, &parts)) return std::nullopt;
    const std::wstring host(parts.lpszHostName, parts.dwHostNameLength), path(parts.lpszUrlPath, parts.dwUrlPathLength);

    // The proxy settings of Windows, automatic ones too (from Windows 8.1).
    constexpr DWORD automatic_proxy = 4;
    Handle session(http.Open(L"NepType", automatic_proxy, WINHTTP_NO_PROXY_NAME, WINHTTP_NO_PROXY_BYPASS, 0), close);
    if (!session) session.reset(http.Open(L"NepType", WINHTTP_ACCESS_TYPE_DEFAULT_PROXY, WINHTTP_NO_PROXY_NAME, WINHTTP_NO_PROXY_BYPASS, 0));
    if (!session) return std::nullopt;
    const auto option = [&http](const Handle& handle, DWORD name, DWORD value) { return http.SetOption(handle.get(), name, &value, sizeof(value)) != FALSE; };
    const Handle connection(http.Connect(session.get(), host.c_str(), parts.nPort, 0), close);
    if (!connection) return std::nullopt;
    const Handle request(http.OpenRequest(connection.get(), L"GET", path.c_str(), nullptr, WINHTTP_NO_REFERER, WINHTTP_DEFAULT_ACCEPT_TYPES,
                                          parts.nScheme == INTERNET_SCHEME_HTTPS ? WINHTTP_FLAG_SECURE : 0), close);
    if (!request || !option(request, WINHTTP_OPTION_DISABLE_FEATURE, WINHTTP_DISABLE_COOKIES | WINHTTP_DISABLE_REDIRECTS | WINHTTP_DISABLE_AUTHENTICATION))
        return std::nullopt;
    option(request, WINHTTP_OPTION_CONNECT_RETRIES, 1);
    // WINHTTP_OPTION_DECOMPRESSION, gzip and deflate. Without it the answer comes as it is.
    option(request, 118, 3);
    const auto timeouts = [&] {
        const int time = step();
        return time > 0 && http.SetTimeouts(request.get(), time, time, time, time)
            && option(request, WINHTTP_OPTION_RECEIVE_RESPONSE_TIMEOUT, static_cast<DWORD>(time));
    };
    if (!timeouts() || !http.SendRequest(request.get(), WINHTTP_NO_ADDITIONAL_HEADERS, 0, WINHTTP_NO_REQUEST_DATA, 0, 0, 0)
        || !timeouts() || !http.ReceiveResponse(request.get(), nullptr)) return std::nullopt;
    DWORD status = 0, size = sizeof(status);
    if (!http.QueryHeaders(request.get(), WINHTTP_QUERY_STATUS_CODE | WINHTTP_QUERY_FLAG_NUMBER, WINHTTP_HEADER_NAME_BY_INDEX, &status, &size, WINHTTP_NO_HEADER_INDEX)
        || status != 200) return std::nullopt;
    // One byte more than allowed is enough to refuse it. Reads only what has arrived: a larger read may
    // wait for the rest, and a server that sends a little at a time would then outlast `until`.
    std::string answer;
    char piece[16 * 1024];
    while (answer.size() <= limit) {
        DWORD arrived = 0, read = 0;
        if (!timeouts() || !http.QueryDataAvailable(request.get(), &arrived)) return std::nullopt;
        if (arrived == 0) return answer;
        const auto most = std::min({sizeof(piece), limit + 1 - answer.size(), static_cast<std::size_t>(arrived)});
        if (!timeouts() || !http.ReadData(request.get(), piece, static_cast<DWORD>(most), &read)) return std::nullopt;
        if (read == 0) return answer;
        answer.append(piece, read);
    }
    return std::nullopt;
}

// Makes the words folder, and lets sandboxed apps read it: "ALL APPLICATION PACKAGES" and "ALL
// RESTRICTED APPLICATION PACKAGES", for this folder and the files in it only. The lists are public;
// the folder above holds drafts and learned words and is left alone. False when Windows refused, and
// then those apps use the built-in words.
inline bool share_folder(const std::string& folder) {
    std::error_code error;
    auto path = std::filesystem::u8path(folder);
    std::filesystem::create_directories(path, error);
    if (error) return false;
    const auto name = path.wstring();
    PACL current = nullptr, next = nullptr;
    PSECURITY_DESCRIPTOR descriptor = nullptr;
    if (GetNamedSecurityInfoW(name.c_str(), SE_FILE_OBJECT, DACL_SECURITY_INFORMATION, nullptr, nullptr, &current, nullptr, &descriptor) != ERROR_SUCCESS) return false;
    SID_IDENTIFIER_AUTHORITY packages = {{0, 0, 0, 0, 0, 15}}; // S-1-15-2-1 and S-1-15-2-2
    PSID groups[2]{};
    EXPLICIT_ACCESSW access[2]{};
    bool shared = true;
    for (DWORD i = 0; i < 2; ++i) {
        shared = shared && AllocateAndInitializeSid(&packages, 2, 2, i + 1, 0, 0, 0, 0, 0, 0, &groups[i]);
        access[i].grfAccessPermissions = FILE_GENERIC_READ | FILE_GENERIC_EXECUTE;
        access[i].grfAccessMode = SET_ACCESS;
        access[i].grfInheritance = SUB_CONTAINERS_AND_OBJECTS_INHERIT;
        access[i].Trustee.TrusteeForm = TRUSTEE_IS_SID;
        access[i].Trustee.TrusteeType = TRUSTEE_IS_WELL_KNOWN_GROUP;
        access[i].Trustee.ptstrName = static_cast<LPWSTR>(groups[i]);
    }
    shared = shared && SetEntriesInAclW(2, access, current, &next) == ERROR_SUCCESS
        && SetNamedSecurityInfoW(const_cast<LPWSTR>(name.c_str()), SE_FILE_OBJECT, DACL_SECURITY_INFORMATION, nullptr, nullptr, next, nullptr) == ERROR_SUCCESS;
    for (const auto group : groups) if (group) FreeSid(group);
    LocalFree(next); LocalFree(descriptor);
    return shared;
}

// The check as the pad makes it.
inline Parts windows_parts(std::string server, std::string library, std::string folder) {
    Parts parts;
    parts.server = std::move(server);
    parts.now = [] { return static_cast<std::int64_t>(std::time(nullptr)); };
    parts.times = saved_times;
    parts.keep = keep_time;
    parts.engine = [library = std::move(library), folder = std::move(folder)]() -> std::unique_ptr<Calls> {
        return std::make_unique<EngineCalls>(library, folder, [folder] { share_folder(folder); });
    };
    parts.fetch = download;
    return parts;
}

#if defined(NEPTYPE_WORDS_SERVER) && defined(NEPTYPE_WORDS_FIRST_WAIT) && defined(NEPTYPE_WORDS_WAIT)
constexpr bool kEnabled = true;
constexpr UINT kFirstWait = NEPTYPE_WORDS_FIRST_WAIT * 1000, kWait = NEPTYPE_WORDS_WAIT * 1000;

// Looks whether a check is due, and if so makes it on a thread of its own that nothing waits for:
// ending it with the pad is safe at any point. `window` gets `message` with the revision of a saved file.
inline void look(HWND window, UINT message, const std::string& library, const std::string& folder) {
    if (folder.empty()) return; // before the checker, which keeps the folder it is made with
    try {
        static const auto checker = std::make_shared<Checker>(windows_parts(NEPTYPE_WORDS_SERVER, library, folder));
        if (!checker->due()) return;
        std::thread([window, message, checker = checker] {
            const auto outcome = checker->check();
            if (outcome.result == Result::saved) PostMessageW(window, message, 0, static_cast<LPARAM>(outcome.revision));
        }).detach();
    } catch (...) {}
}
#else
constexpr bool kEnabled = false;
constexpr UINT kFirstWait = 0, kWait = 0;
inline void look(HWND, UINT, const std::string&, const std::string&) {}
#endif
}
#endif
