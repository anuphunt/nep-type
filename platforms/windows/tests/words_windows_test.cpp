// Word updates on Windows itself: the folder, its permissions, the download, and the engine in every kind
// of process. words.py starts it with one of the commands at the end and compares what it prints.
#include "../include/word_updates.h"
#include "../include/words_folder.h"
#include "../../../shared/cpp/engine.hpp"
#include "medium_process.h"
#include "voice_picture.h"
#include <userenv.h>
#include <fstream>
#include <iostream>
#include <iterator>

namespace fs = std::filesystem;
namespace words = neptype::word_updates;
namespace {
#define CHECK(value) do { if (!(value)) throw std::runtime_error(std::string(#value) + " (line " + std::to_string(__LINE__) + ", error " + std::to_string(GetLastError()) + ")"); } while (false)
constexpr std::int64_t kFirst = 900001, kSecond = 900002; // of the files that words.py makes
fs::path self() { wchar_t path[32768]{}; GetModuleFileNameW(nullptr, path, 32768); return path; }
std::string utf8(const fs::path& path) { return path.u8string(); }
std::string read(const fs::path& path) { std::ifstream file(path, std::ios::binary); CHECK(file); return {std::istreambuf_iterator<char>(file), {}}; }

int folder() {
    static PWSTR nothing = nullptr;
    CHECK(neptype::words_folder([](REFKNOWNFOLDERID, DWORD, HANDLE, PWSTR* path) -> HRESULT { *path = nothing; return E_FAIL; }).empty());
    CHECK(neptype::words_folder([](REFKNOWNFOLDERID, DWORD, HANDLE, PWSTR* path) -> HRESULT { *path = nothing; return S_OK; }).empty());
    std::cout << neptype::words_folder() << std::endl;
    return 0;
}
// The revision in use and the word for the tests' spelling.
int use(const fs::path& engine, const std::string& from) {
    neptype::Engine loaded(utf8(engine), "", from);
    std::cout << loaded.words_revision() << " " << loaded.candidates("qwxqz", 0).at(0) << std::endl;
    return 0;
}
// Saves a file for this account as the pad does.
int save(const fs::path& engine, const fs::path& file) {
    const auto place = neptype::words_folder(); CHECK(!place.empty());
    {
        words::EngineCalls calls(utf8(engine), place, [&] { CHECK(words::share_folder(place)); });
        CHECK(calls.save(read(file)) == 0);
    }
    CHECK(!GetModuleHandleW(engine.filename().c_str()));
    return 0;
}
// An engine that does not accept the test key: it saves nothing, and a file put there by hand is not used.
int refuse(const fs::path& engine, const fs::path& file) {
    const auto place = fs::temp_directory_path() / (L"NepType-refused-" + std::to_wstring(GetCurrentProcessId()));
    fs::create_directories(place);
    {
        words::EngineCalls calls(utf8(engine), utf8(place));
        CHECK(calls.save(read(file)) == 1 && fs::is_empty(place));
    }
    CHECK(!GetModuleHandleW(engine.filename().c_str()));
    fs::copy_file(file, place / L"words.txt");
    neptype::Engine by_hand(utf8(engine), "", utf8(place));
    fs::remove_all(place);
    CHECK(by_hand.words_revision() < kFirst && by_hand.candidates("qwxqz", 0).at(0) != "नेप्टाइप");
    std::cout << "refused" << std::endl;
    return 0;
}

// The access of a group in a folder's or file's own list: flags and mask, or nothing.
std::string granted(const fs::path& path, const wchar_t* group) {
    PSID sid = nullptr; CHECK(ConvertStringSidToSidW(group, &sid));
    PACL list = nullptr; PSECURITY_DESCRIPTOR descriptor = nullptr;
    CHECK(GetNamedSecurityInfoW(path.c_str(), SE_FILE_OBJECT, DACL_SECURITY_INFORMATION, nullptr, nullptr, &list, nullptr, &descriptor) == ERROR_SUCCESS);
    std::string found;
    for (WORD i = 0; list && i < list->AceCount; ++i) {
        void* entry = nullptr; CHECK(GetAce(list, i, &entry));
        const auto ace = static_cast<ACCESS_ALLOWED_ACE*>(entry);
        if (!EqualSid(reinterpret_cast<PSID>(&ace->SidStart), sid)) continue;
        CHECK(ace->Header.AceType == ACCESS_ALLOWED_ACE_TYPE && ace->Mask == (FILE_GENERIC_READ | FILE_GENERIC_EXECUTE));
        const auto flags = ace->Header.AceFlags;
        found += flags & INHERITED_ACE ? "inherited;" : (flags & (OBJECT_INHERIT_ACE | CONTAINER_INHERIT_ACE)) == (OBJECT_INHERIT_ACE | CONTAINER_INHERIT_ACE) ? "own;" : "other;";
    }
    LocalFree(descriptor); LocalFree(sid);
    return found;
}
void check_access(const fs::path& path, const char* wanted) {
    for (const wchar_t* group : {L"S-1-15-2-1", L"S-1-15-2-2"}) // all application packages, and all restricted ones
        if (const auto got = granted(path, group); got != wanted) throw std::runtime_error(utf8(path.filename()) + ": access [" + got + "], not [" + wanted + "]");
}
int permissions(const fs::path& engine, const fs::path& first, const fs::path& second) {
    const auto account = fs::temp_directory_path() / (L"नेपाली खाता " + std::to_wstring(GetCurrentProcessId()));
    const auto place = account / L"NepType" / L"words", file = place / L"words.txt";
    struct Remove { fs::path path; ~Remove() { std::error_code error; fs::remove_all(path, error); } } remove{account};
    fs::create_directories(account);
    const auto save = [&](const fs::path& from) {
        words::EngineCalls calls(utf8(engine), utf8(place), [&] { words::share_folder(utf8(place)); });
        return calls.save(read(from));
    };
    CHECK(save(first) == 0 && read(file) == read(first));
    check_access(place, "own;"); check_access(file, "inherited;"); check_access(account / L"NepType", "");
    CHECK(save(second) == 0 && read(file) == read(second)); // the folder is there already
    check_access(place, "own;"); check_access(file, "inherited;"); check_access(account / L"NepType", "");
    CHECK(save(first) == 2); // not newer
    CHECK(neptype::Engine(utf8(engine), "", utf8(place)).words_revision() == kSecond);

    // A folder whose permissions this account may not change: saved all the same.
    fs::remove_all(place);
    HANDLE token = nullptr; CHECK(OpenProcessToken(GetCurrentProcess(), TOKEN_QUERY, &token));
    BYTE user[256]; DWORD size = 0; CHECK(GetTokenInformation(token, TokenUser, user, sizeof(user), &size)); CloseHandle(token);
    LPWSTR name = nullptr; CHECK(ConvertSidToStringSidW(reinterpret_cast<TOKEN_USER*>(user)->User.Sid, &name));
    const std::wstring rights = std::wstring(L"D:P(A;OICI;0x1301bf;;;OW)(A;OICI;0x1301bf;;;") + name + L")"; LocalFree(name);
    SECURITY_ATTRIBUTES attributes{sizeof(attributes), nullptr, FALSE};
    CHECK(ConvertStringSecurityDescriptorToSecurityDescriptorW(rights.c_str(), SDDL_REVISION_1, &attributes.lpSecurityDescriptor, nullptr));
    CHECK(CreateDirectoryW(place.c_str(), &attributes)); LocalFree(attributes.lpSecurityDescriptor);
    CHECK(!words::share_folder(utf8(place)));
    CHECK(save(first) == 0 && read(file) == read(first));
    check_access(place, "");
    std::cout << "permissions" << std::endl;
    return 0;
}

// Inside a process of one kind: what the engine uses, and what this process may do to the files.
int inside(const fs::path& engine) {
    const auto own = neptype::words_folder();
    std::cout << "folder " << own << std::endl;
    if (own.empty()) return 0;
    use(engine, own);
    const auto place = fs::u8path(own), file = place / L"words.txt";
    const auto say = [](const char* what, bool done) {
        const auto error = GetLastError();
        std::cout << what << " " << (done ? "done" : error == ERROR_ACCESS_DENIED ? "refused" : "failed " + std::to_string(error)) << std::endl;
    };
    const auto open = [](const fs::path& path, DWORD access, DWORD how) {
        const HANDLE handle = CreateFileW(path.c_str(), access, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, nullptr, how, 0, nullptr);
        if (handle == INVALID_HANDLE_VALUE) return false;
        CloseHandle(handle); return true;
    };
    say("write", open(file, GENERIC_WRITE, OPEN_EXISTING));
    say("create", open(place / L"other.txt", GENERIC_WRITE, CREATE_NEW));
    say("rename", MoveFileW(file.c_str(), (place / L"moved.txt").c_str()) != FALSE);
    say("delete", DeleteFileW(file.c_str()) != FALSE);
    say("draft", open(place.parent_path() / L"draft.txt", GENERIC_READ, OPEN_EXISTING));
    say("learned", open(place.parent_path() / L"learned.json", GENERIC_READ, OPEN_EXISTING));
    return 0;
}
// Runs `inside` in a container, or in one that also gives up "ALL APPLICATION PACKAGES".
int contained(const fs::path& engine, bool restricted) {
    constexpr wchar_t kName[] = L"NepType.WordsTest";
    PSID sid = nullptr; DeleteAppContainerProfile(kName);
    CHECK(SUCCEEDED(CreateAppContainerProfile(kName, kName, kName, nullptr, 0, &sid)));
    SECURITY_CAPABILITIES capabilities{}; capabilities.AppContainerSid = sid;
    DWORD policy = 1; // PROCESS_CREATION_ALL_APPLICATION_PACKAGES_OPT_OUT
    const DWORD count = restricted ? 2 : 1;
    SIZE_T size = 0; InitializeProcThreadAttributeList(nullptr, count, 0, &size); std::vector<char> room(size);
    STARTUPINFOEXW startup{}; startup.StartupInfo.cb = sizeof(startup); startup.lpAttributeList = reinterpret_cast<LPPROC_THREAD_ATTRIBUTE_LIST>(room.data());
    startup.StartupInfo.dwFlags = STARTF_USESTDHANDLES; startup.StartupInfo.hStdOutput = GetStdHandle(STD_OUTPUT_HANDLE); startup.StartupInfo.hStdError = GetStdHandle(STD_ERROR_HANDLE);
    CHECK(InitializeProcThreadAttributeList(startup.lpAttributeList, count, 0, &size));
    CHECK(UpdateProcThreadAttribute(startup.lpAttributeList, 0, PROC_THREAD_ATTRIBUTE_SECURITY_CAPABILITIES, &capabilities, sizeof(capabilities), nullptr, nullptr));
    if (restricted) CHECK(UpdateProcThreadAttribute(startup.lpAttributeList, 0, PROC_THREAD_ATTRIBUTE_ALL_APPLICATION_PACKAGES_POLICY, &policy, sizeof(policy), nullptr, nullptr));
    auto command = L"\"" + self().wstring() + L"\" inside \"" + engine.wstring() + L"\"";
    neptype::test::Started started; started.ends = true;
    const bool ran = CreateProcessW(nullptr, command.data(), nullptr, nullptr, TRUE, EXTENDED_STARTUPINFO_PRESENT, nullptr, self().parent_path().c_str(), &startup.StartupInfo, &started.process) != FALSE;
    const auto error = GetLastError();
    const DWORD code = ran ? started.wait(60000) : 0;
    DeleteProcThreadAttributeList(startup.lpAttributeList); FreeSid(sid); DeleteAppContainerProfile(kName);
    if (!ran) { std::cout << "did not start: error " << error << std::endl; return 1; }
    return static_cast<int>(code);
}
int in(const std::wstring& kind, const fs::path& engine) {
    if (kind == L"elevated") { CHECK(neptype::test::own_integrity() >= SECURITY_MANDATORY_HIGH_RID); return inside(engine); }
    if (kind == L"container" || kind == L"restricted") return contained(engine, kind == L"restricted");
    CHECK(kind == L"medium" || kind == L"low");
    auto started = neptype::test::start_as(kind == L"low" ? L"S-1-16-4096" : L"S-1-16-8192", L"\"" + self().wstring() + L"\" inside \"" + engine.wstring() + L"\"", self().parent_path().c_str());
    started.ends = true;
    return static_cast<int>(started.wait(60000));
}

// Each address, one after another in this process: the size of the answer or "none".
int download(double seconds, std::size_t limit, int count, wchar_t** addresses) {
    for (int i = 0; i < count; ++i) {
        const auto until = std::chrono::steady_clock::now() + std::chrono::milliseconds(static_cast<long long>(seconds * 1000));
        const auto answer = words::download(neptype::test::narrow(addresses[i]), limit, until);
        std::cout << (answer ? std::to_string(answer->size()) : "none") << std::endl;
    }
    return 0;
}
// The running pad's More menu: the line about word fixes is there, greyed, and the arrow keys stop on it.
int menu(const fs::path& picture) {
    SetProcessDPIAware(); // the picture is of real pixels
    const HWND pad = FindWindowW(L"NepTypePrototypeWindow", nullptr); CHECK(pad && IsWindowVisible(pad));
    SetForegroundWindow(pad);
    CHECK(PostMessageW(pad, WM_COMMAND, 304, 0)); // More
    HWND popup = nullptr;
    for (int i = 0; i < 100 && !(popup && IsWindowVisible(popup)); ++i) { Sleep(50); popup = FindWindowW(L"#32768", nullptr); }
    CHECK(popup && IsWindowVisible(popup));
    const auto items = reinterpret_cast<HMENU>(SendMessageW(popup, 0x01E1 /* MN_GETHMENU */, 0, 0)); CHECK(items);
    int found = -1;
    for (int i = 0; i < GetMenuItemCount(items); ++i) {
        wchar_t text[200]{}; GetMenuStringW(items, static_cast<UINT>(i), text, 200, MF_BYPOSITION);
        if (!wcscmp(text, L"Word fixes are checked at neptype.com about once a day")) { CHECK(found < 0); found = i; }
    }
    CHECK(found >= 0 && (GetMenuState(items, static_cast<UINT>(found), MF_BYPOSITION) & (MF_GRAYED | MF_DISABLED)));
    bool reached = false;
    for (int i = 0; i < GetMenuItemCount(items) + 1 && !reached; ++i) {
        PostMessageW(pad, WM_KEYDOWN, VK_DOWN, 1); Sleep(100);
        reached = (GetMenuState(items, static_cast<UINT>(found), MF_BYPOSITION) & MF_HILITE) != 0;
    }
    RECT area{}, list{}; GetWindowRect(pad, &area); GetWindowRect(popup, &list); UnionRect(&area, &area, &list);
    neptype::test::save_screen(picture, area);
    PostMessageW(pad, WM_KEYDOWN, VK_ESCAPE, 1);
    CHECK(reached);
    return 0;
}
// Keeps a file open that nothing else may open, until the input ends.
int hold(const fs::path& file) {
    const HANDLE handle = CreateFileW(file.c_str(), GENERIC_READ, 0, nullptr, OPEN_EXISTING, 0, nullptr);
    CHECK(handle != INVALID_HANDLE_VALUE);
    std::cout << "held" << std::endl;
    std::cin.get(); CloseHandle(handle);
    return 0;
}
}

int wmain(int argc, wchar_t** argv) {
    try {
        const std::wstring command = argc > 1 ? argv[1] : L"";
        if (command == L"folder") return folder();
        if (command == L"use" && argc == 3) return use(argv[2], neptype::words_folder());
        if (command == L"save" && argc == 4) return save(argv[2], argv[3]);
        if (command == L"menu" && argc == 3) return menu(argv[2]);
        if (command == L"refuse" && argc == 4) return refuse(argv[2], argv[3]);
        if (command == L"permissions" && argc == 5) return permissions(argv[2], argv[3], argv[4]);
        if (command == L"inside" && argc == 3) return inside(argv[2]);
        if (command == L"in" && argc == 4) return in(argv[2], argv[3]);
        if (command == L"download" && argc >= 5) return download(_wtof(argv[2]), static_cast<std::size_t>(_wtoi64(argv[3])), argc - 4, argv + 4);
        if (command == L"hold" && argc == 3) return hold(argv[2]);
        std::cerr << "See words.py" << std::endl; return 2;
    } catch (const std::exception& error) {
        const auto code = GetLastError();
        std::cerr << "FAIL: " << error.what() << " (last error " << code << ")" << std::endl; return 1;
    }
}
