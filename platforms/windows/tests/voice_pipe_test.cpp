// The helper's pipe on a real Windows, with the test helper beside this program in voice-helper\.
// Started without arguments it runs as administrator on GitHub's machine: it starts the helper and
// the clients as an ordinary app runs, and one with less.
#include "../voice/voice_link.h"
#include "../include/voice_settings.h"
#include "../include/voice_strings.h"
#include "medium_process.h"
#include <aclapi.h>
#include <userenv.h>
#include <fstream>
#include <functional>
#include <iostream>

using namespace neptype::voice;
using neptype::test::start_as;
namespace {
void require(bool ok, const std::string& what) { if (!ok) throw std::runtime_error(what + " (error " + std::to_string(GetLastError()) + ")"); }
const wchar_t* kMedium = L"S-1-16-8192";
const wchar_t* kLow = L"S-1-16-4096";
std::filesystem::path self() { wchar_t path[MAX_PATH]{}; GetModuleFileNameW(nullptr, path, MAX_PATH); return path; }
std::wstring quoted(const std::filesystem::path& path) { return L"\"" + path.wstring() + L"\""; }
constexpr UINT kReady = WM_APP + 9;

// Raw access to the pipe, as a program that is not NepType would have it.
Owned raw(const std::wstring& name, DWORD access = GENERIC_READ | GENERIC_WRITE) {
    const auto open = [&] { return CreateFileW(name.c_str(), access, 0, nullptr, OPEN_EXISTING, FILE_FLAG_OVERLAPPED | SECURITY_SQOS_PRESENT | SECURITY_IDENTIFICATION, nullptr); };
    Owned pipe(open());
    // The helper takes a moment to put up the pipe for the next one.
    for (int i = 0; !pipe && GetLastError() == ERROR_PIPE_BUSY && i < 50; ++i) { Sleep(20); pipe = Owned(open()); }
    if (pipe) { DWORD mode = PIPE_READMODE_MESSAGE; SetNamedPipeHandleState(pipe.get(), &mode, nullptr, nullptr); }
    return pipe;
}
std::optional<std::string> next(PipeEnd& pipe, DWORD limit) {
    if (!pipe.ask() || WaitForSingleObject(pipe.arrived(), limit) != WAIT_OBJECT_0) return std::nullopt;
    return pipe.take();
}
Message plain(Type type) { Message m; m.type = type; m.token[0] = 7; return m; }

struct Window { // for the link's reports
    HWND window = CreateWindowExW(0, L"STATIC", L"", 0, 0, 0, 0, 0, HWND_MESSAGE, nullptr, nullptr, nullptr);
    ~Window() { DestroyWindow(window); }
};
std::vector<VoiceLink::Report> wait_for(VoiceLink& link, const std::function<bool(const VoiceLink::Report&)>& done, DWORD limit) {
    std::vector<VoiceLink::Report> all;
    for (const auto until = GetTickCount64() + limit; GetTickCount64() < until; Sleep(20)) for (auto& r : link.take()) { all.push_back(r); if (done(r)) return all; }
    std::string came;
    for (const auto& r : all) came += " [event " + std::to_string(static_cast<int>(r.event)) + ", type " + std::to_string(static_cast<int>(r.message.type)) + ", state " + std::to_string(static_cast<int>(r.message.state)) + "]";
    throw std::runtime_error("The expected message did not come, only" + came);
}

// Closes what the indicator shows, as a person would.
void close_shown() {
    const HWND shown = FindWindowW(L"NepTypeVoiceIndicator", nullptr);
    if (!shown || !IsWindowVisible(shown)) return;
    for (HWND button = nullptr; (button = FindWindowExW(shown, button, L"Button", text::close)) != nullptr;) if (IsWindowVisible(button)) PostMessageW(button, BM_CLICK, 0, 0);
}

// ---- in an ordinary process ----
int client(const std::wstring& name, const std::filesystem::path& helper_folder) {
    { // Who may use it, read back from the pipe itself.
        Owned pipe(CreateFileW(name.c_str(), GENERIC_READ | GENERIC_WRITE | READ_CONTROL, 0, nullptr, OPEN_EXISTING, 0, nullptr));
        require(static_cast<bool>(pipe), "The pipe could not be opened");
        PACL list = nullptr; PSECURITY_DESCRIPTOR text = nullptr; LPWSTR sddl = nullptr;
        require(GetSecurityInfo(pipe.get(), SE_KERNEL_OBJECT, DACL_SECURITY_INFORMATION | LABEL_SECURITY_INFORMATION, nullptr, nullptr, &list, nullptr, &text) == ERROR_SUCCESS, "Its access list could not be read");
        require(list && list->AceCount == 1, "Somebody else is on the access list");
        require(ConvertSecurityDescriptorToStringSecurityDescriptorW(text, SDDL_REVISION_1, DACL_SECURITY_INFORMATION | LABEL_SECURITY_INFORMATION, &sddl, nullptr) != FALSE, "No description");
        const std::wstring found = sddl; std::wcout << L"access: " << found << std::endl;
        void* entry = nullptr; LPWSTR person = nullptr; // written out, some accounts are shown by a short name
        require(GetAce(list, 0, &entry) != FALSE && static_cast<ACE_HEADER*>(entry)->AceType == ACCESS_ALLOWED_ACE_TYPE, "The entry is another kind");
        require(ConvertSidToStringSidW(&static_cast<ACCESS_ALLOWED_ACE*>(entry)->SidStart, &person) != FALSE && own_identity()->user == person, "The person is not on the access list");
        LocalFree(person);
        require(found.find(L"NWNR") != std::wstring::npos || found.find(L"NRNW") != std::wstring::npos, "The label is wrong");
        LocalFree(sddl); LocalFree(text);
    }
    { // One that says nothing is closed after two seconds and holds up nobody.
        const auto since = GetTickCount64();
        PipeEnd silent(raw(name)); require(silent.handle() != nullptr, "No second connection");
        PipeEnd other(raw(name)); require(other.write(encode(plain(Type::hello)), 500), "No hello");
        const auto answer = next(other, 1000); require(answer && decode(*answer) && decode(*answer)->type == Type::ready, "No answer beside an idle connection");
        require(!next(silent, 4000) && silent.broken(), "An idle connection stayed open");
        const auto took = GetTickCount64() - since; require(took >= 1500 && took < 3500, "Closed after " + std::to_string(took) + " ms");
    }
    // Too short, too long, and messages that do not come first.
    for (const std::string& bad : {std::string("n"), encode(plain(Type::hello)) + "n", encode(plain(Type::start)), encode(plain(Type::ready))}) {
        PipeEnd pipe(raw(name)); pipe.write(bad, 500);
        require(!next(pipe, 1000) && pipe.broken(), "Something other than hello was answered");
    }
    { // A message only the helper may send.
        PipeEnd pipe(raw(name)); pipe.write(encode(plain(Type::hello)), 500); require(next(pipe, 1000).has_value(), "No answer");
        pipe.write(encode(plain(Type::phrase)), 500); require(!next(pipe, 1000) && pipe.broken(), "A phrase from an app was taken");
    }
    { // Another version is told so.
        PipeEnd pipe(raw(name)); pipe.write(encode(plain(Type::hello), kProtocol + 1), 500);
        const auto answer = next(pipe, 1000); require(answer && version_of(*answer) == kProtocol, "Another version got no answer");
    }
    Window window;
    { // A dictation from the first message to the last.
        VoiceLink link(window.window, kReady, helper_folder, name);
        auto start = plain(Type::start); start.avoid = {100, 100, 102, 120};
        link.send({start});
        auto all = wait_for(link, [](const auto& r) { return r.event == VoiceLink::Event::message && r.message.type == Type::phrase; }, 8000);
        require(all.back().message.text == "म अफिस जान्छु" && all.back().message.token == start.token, "The phrase is another one");
        require(all.back().arrived > 0, "No time of arrival");
        auto result = plain(Type::result); result.phrase = all.back().message.phrase; result.yes = true;
        link.send({result, plain(Type::stop)});
        // What was said up to the stop still comes, and the end waits for its answer.
        all = wait_for(link, [&](const auto& r) {
            if (r.event == VoiceLink::Event::message && r.message.type == Type::phrase) { result.phrase = r.message.phrase; link.send({result}); }
            return r.event == VoiceLink::Event::message && r.message.state == State::ended && r.message.type == Type::state;
        }, 8000);
        require(all.back().message.reason == Reason::stopped, "It ended for another reason");
    }
    { // Cancelled, and gone at once: the helper reads that before it sees that nobody is there, and
      // has nothing to show as not typed.
        PipeEnd pipe(raw(name)); require(pipe.write(encode(plain(Type::hello)), 500) && next(pipe, 1000).has_value(), "No answer");
        require(pipe.write(encode(plain(Type::start)), 500), "No start");
        std::optional<Message> m;
        for (int i = 0; i < 50 && !(m && m->type == Type::phrase); ++i) if (const auto bytes = next(pipe, 3000)) m = decode(*bytes); else break;
        require(m && m->type == Type::phrase, "No phrase");
        pipe.write(encode(plain(Type::cancel)), 500); pipe.close(); Sleep(700);
        const HWND shown = FindWindowW(L"NepTypeVoiceIndicator", nullptr);
        require(!shown || !IsWindowVisible(shown), "A cancelled phrase is shown as not typed");
    }
    { // Leaving never takes long, also in the middle of one.
        auto link = std::make_unique<VoiceLink>(window.window, kReady, helper_folder, name);
        link->send({plain(Type::start)}); Sleep(400);
        const auto since = GetTickCount64(); link.reset();
        require(GetTickCount64() - since < 500, "Closing the connection took too long");
    }
    { // A practice from a program that is not the pad.
        VoiceLink link(window.window, kReady, helper_folder, name);
        auto start = plain(Type::start); start.kind = Kind::practice; link.send({start});
        const auto all = wait_for(link, [](const auto& r) { return r.event == VoiceLink::Event::closed; }, 3000);
        for (const auto& r : all) require(r.event == VoiceLink::Event::closed || r.message.type == Type::ready, "A practice was begun for another program");
    }
    { // Not asked yet: the question comes, and a yes from the app (Enter there) turns it on for good.
        RegDeleteKeyValueW(HKEY_CURRENT_USER, kSettingsKey, kSwitchValue);
        VoiceLink link(window.window, kReady, helper_folder, name);
        const auto start = plain(Type::start); link.send({start});
        const auto state = [](State wanted) { return [wanted](const auto& r) { return r.event == VoiceLink::Event::message && r.message.type == Type::state && r.message.state == wanted; }; };
        wait_for(link, state(State::asking), 5000); require(!read_choice(kSwitchValue), "It was turned on before the answer");
        auto yes = plain(Type::answer); yes.yes = true; link.send({yes});
        wait_for(link, state(State::listening), 5000); require(read_choice(kSwitchValue) == true, "The answer was not saved");
        link.send({plain(Type::cancel)}); wait_for(link, state(State::ended), 5000);
    }
    { // An app that stops answering, with its connection open: the words stay on screen.
        for (int i = 0; i < 20; ++i, Sleep(100)) close_shown(); // words of the clients before
        PipeEnd pipe(raw(name)); require(pipe.write(encode(plain(Type::hello)), 500) && next(pipe, 1000).has_value(), "No answer");
        const auto missed = [] {
            const HWND shown = FindWindowW(L"NepTypeVoiceIndicator", nullptr);
            for (HWND part = nullptr; shown && IsWindowVisible(shown) && (part = FindWindowExW(shown, part, nullptr, nullptr)) != nullptr;) {
                wchar_t shows[600]{}; DWORD_PTR size = 0; SendMessageTimeoutW(part, WM_GETTEXT, 600, reinterpret_cast<LPARAM>(shows), SMTO_ABORTIFHUNG, 1000, &size);
                if (IsWindowVisible(part) && std::wstring(shows).rfind(text::missed_title, 0) == 0) return true;
            }
            return false;
        };
        require(!missed() && pipe.write(encode(plain(Type::start)), 500), "No start");
        std::optional<Message> m;
        for (int i = 0; i < 50 && !(m && m->type == Type::phrase); ++i) if (const auto bytes = next(pipe, 3000)) m = decode(*bytes); else break;
        require(m && m->type == Type::phrase, "No phrase");
        const auto since = GetTickCount64(); bool there = false;
        while (!(there = missed()) && GetTickCount64() - since < 14000) next(pipe, 200);
        const auto took = GetTickCount64() - since; std::cout << "shown after " << took << " ms without an answer" << std::endl;
        require(there && took > 8000 && !pipe.broken(), "The words are not shown for an app that stopped answering");
        pipe.close(); Sleep(700); require(missed(), "They went away with the app");
    }
    std::cout << "PASS: ordinary client" << std::endl;
    return 0;
}
// A server that is not the helper gets nothing, not even hello.
int impostor() {
    const auto name = L"\\\\.\\pipe\\NepType.Voice.Test.False." + std::to_wstring(GetCurrentProcessId());
    PipeEnd server(Owned(CreateNamedPipeW(name.c_str(), PIPE_ACCESS_DUPLEX | FILE_FLAG_OVERLAPPED, PIPE_TYPE_MESSAGE | PIPE_READMODE_MESSAGE, 1, 4096, 4096, 0, nullptr)));
    require(server.handle() != nullptr, "No false server");
    Window window; VoiceLink link(window.window, kReady, self().parent_path(), name);
    link.send({plain(Type::start)});
    const auto all = wait_for(link, [](const auto& r) { return r.event != VoiceLink::Event::message; }, 6000);
    require(all.size() == 1 && all[0].event == VoiceLink::Event::unavailable, "A false server was accepted");
    require(!next(server, 200), "Something was sent to a false server");
    std::cout << "PASS: false server refused, with this program's folder " << (sizeof(void*) == 4 ? "in a 32-bit process" : "in a 64-bit process") << std::endl;
    return 0;
}
// With fewer rights than an ordinary program: refused, or closed before anything is answered.
int refused(const std::wstring& name) {
    for (const DWORD access : {static_cast<DWORD>(GENERIC_READ), static_cast<DWORD>(GENERIC_WRITE), static_cast<DWORD>(GENERIC_READ | GENERIC_WRITE)}) {
        auto pipe = raw(name, access);
        std::cout << "access " << std::hex << access << std::dec << ": " << (pipe ? "opened" : "refused, error " + std::to_string(GetLastError())) << std::endl;
        if (!pipe) continue;
        PipeEnd end(std::move(pipe));
        if (access & GENERIC_WRITE) end.write(encode(plain(Type::hello)), 500);
        require(!(access & GENERIC_READ) || !next(end, 3000), "It was answered");
    }
    std::cout << "PASS: refused at integrity " << std::hex << neptype::test::own_integrity() << std::dec << std::endl;
    return 0;
}

// An app from the Store runs in a container. It may not reach the helper, and voice typing says so.
int contained(const std::wstring& name) {
    const auto own = own_identity();
    require(own && own->container && !may_use_voice(*own), "This is not a container, or it may use voice typing");
    return refused(name);
}
void run_contained(const std::wstring& name) {
    constexpr wchar_t kName[] = L"NepType.VoicePipeTest";
    PSID sid = nullptr;
    DeleteAppContainerProfile(kName);
    require(SUCCEEDED(CreateAppContainerProfile(kName, kName, kName, nullptr, 0, &sid)), "No container");
    // A copy of this program that a container may read.
    const auto folder = std::filesystem::temp_directory_path() / kName; std::filesystem::create_directories(folder);
    const auto program = folder / L"pipe-client.exe";
    std::filesystem::copy_file(self(), program, std::filesystem::copy_options::overwrite_existing);
    PSECURITY_DESCRIPTOR rights = nullptr; PACL list = nullptr; BOOL there = FALSE, usual = FALSE;
    require(ConvertStringSecurityDescriptorToSecurityDescriptorW(L"D:P(A;;FA;;;OW)(A;;FA;;;BA)(A;;FA;;;SY)(A;;FRFX;;;AC)", SDDL_REVISION_1, &rights, nullptr) && GetSecurityDescriptorDacl(rights, &there, &list, &usual), "No access list");
    auto path = program.wstring();
    require(SetNamedSecurityInfoW(path.data(), SE_FILE_OBJECT, DACL_SECURITY_INFORMATION | PROTECTED_DACL_SECURITY_INFORMATION, nullptr, nullptr, list, nullptr) == ERROR_SUCCESS, "The copy could not be shared");
    SECURITY_CAPABILITIES capabilities{}; capabilities.AppContainerSid = sid;
    SIZE_T size = 0; InitializeProcThreadAttributeList(nullptr, 1, 0, &size); std::vector<char> room(size);
    STARTUPINFOEXW startup{}; startup.StartupInfo.cb = sizeof(startup); startup.lpAttributeList = reinterpret_cast<LPPROC_THREAD_ATTRIBUTE_LIST>(room.data());
    startup.StartupInfo.dwFlags = STARTF_USESTDHANDLES; startup.StartupInfo.hStdOutput = GetStdHandle(STD_OUTPUT_HANDLE); startup.StartupInfo.hStdError = GetStdHandle(STD_ERROR_HANDLE);
    require(InitializeProcThreadAttributeList(startup.lpAttributeList, 1, 0, &size) && UpdateProcThreadAttribute(startup.lpAttributeList, 0, PROC_THREAD_ATTRIBUTE_SECURITY_CAPABILITIES, &capabilities, sizeof(capabilities), nullptr, nullptr), "No attributes");
    auto command = quoted(program) + L" contained " + name;
    neptype::test::Started started;
    require(CreateProcessW(nullptr, command.data(), nullptr, nullptr, TRUE, EXTENDED_STARTUPINFO_PRESENT, nullptr, folder.c_str(), &startup.StartupInfo, &started.process) != FALSE, "The container did not start");
    const auto code = started.wait(30000);
    DeleteProcThreadAttributeList(startup.lpAttributeList); LocalFree(rights); FreeSid(sid); DeleteAppContainerProfile(kName);
    std::error_code error; std::filesystem::remove_all(folder, error);
    require(code == 0, "A client in a container failed with " + std::to_string(code));
}

int all() {
    const auto folder = self().parent_path(), helper = folder / L"voice-helper" / kHelperProgram, phrases = folder / L"voice-phrases.txt";
    { std::ofstream out(phrases, std::ios::binary); for (int i = 0; i < 8; ++i) out << "म अफिस जान्छु\nम घर जान्छु\n"; }
    if (!std::filesystem::exists(helper)) { // the 32-bit build, which has no helper of its own
        require(start_as(kMedium, quoted(self()) + L" impostor").wait(60000) == 0, "A false server");
        return 0;
    }
    const auto name = L"\\\\.\\pipe\\NepType.Voice.Test." + std::to_wstring(GetCurrentProcessId());
    // The person's answer, put back afterwards.
    const auto before = read_choice(kSwitchValue);
    require(save_choice(kSwitchValue, true), "The choice could not be saved");
    struct Back { std::optional<bool> before; ~Back() { if (before) save_choice(kSwitchValue, *before); else RegDeleteKeyValueW(HKEY_CURRENT_USER, kSettingsKey, kSwitchValue); } } back{before};

    const auto serve = [&](const std::wstring& more) { return start_as(kMedium, quoted(helper) + L" --pipe " + name + L" --phrases " + quoted(phrases) + more); };
    const auto up = [&](const neptype::test::Started& helper_process) {
        for (int i = 0; i < 250; ++i) {
            if (WaitNamedPipeW(name.c_str(), 1)) return;
            DWORD code = 0; GetExitCodeProcess(helper_process.process.hProcess, &code);
            require(code == STILL_ACTIVE, "The helper ended with " + std::to_string(code));
            Sleep(20);
        }
        throw std::runtime_error("The helper did not open its pipe");
    };
    const auto child = [&](const wchar_t* level, const std::wstring& arguments) {
        const auto code = start_as(level, quoted(self()) + L" " + arguments).wait(60000);
        require(code == 0, "A client at " + neptype::test::narrow(level) + " failed with " + std::to_string(code));
    };
    {
        auto process = serve(L" --idle 3000"); process.ends = true; up(process);
        // A second helper finds the name taken and ends.
        require(serve(L"").wait(5000) == 2, "A second helper served too");
        child(kMedium, L"client " + name + L" " + quoted(helper.parent_path()));
        child(kLow, L"refused " + name);
        run_contained(name);
        // This process is an administrator's, on GitHub's machine.
        if (neptype::test::own_integrity() >= SECURITY_MANDATORY_HIGH_RID) require(refused(name) == 0, "An administrator's program was served");
        else std::cout << "SKIPPED: not started as administrator" << std::endl;
        // Words of the client that left are on screen until they are closed, and so is the helper.
        for (int i = 0; i < 20; ++i, Sleep(100)) close_shown();
        require(WaitForSingleObject(process.process.hProcess, 15000) == WAIT_OBJECT_0, "The helper did not end after its quiet time");
        std::cout << "PASS: one helper, and it ends when nothing happens" << std::endl;
    }
    child(kMedium, L"impostor");
    {
        // A finish that never returns does not hold up an app that leaves.
        auto process = serve(L" --hang"); process.ends = true; up(process);
        child(kMedium, L"leave " + name + L" " + quoted(helper.parent_path()));
        TerminateProcess(process.process.hProcess, 0);
    }
    std::cout << "PASS: voice pipe" << std::endl;
    return 0;
}
int leave(const std::wstring& name, const std::filesystem::path& helper_folder) {
    Window window; auto link = std::make_unique<VoiceLink>(window.window, kReady, helper_folder, name);
    link->send({plain(Type::start)}); Sleep(1500);
    const auto since = GetTickCount64(); link.reset();
    const auto took = GetTickCount64() - since; std::cout << "left in " << took << " ms" << std::endl;
    require(took < 500, "Leaving took too long");
    return 0;
}
}
int wmain(int argc, wchar_t** argv) try {
    SetConsoleOutputCP(CP_UTF8);
    const std::wstring mode = argc > 1 ? argv[1] : L"";
    if (mode == L"client") return client(argv[2], argv[3]);
    if (mode == L"refused") return refused(argv[2]);
    if (mode == L"contained") return contained(argv[2]);
    if (mode == L"impostor") return impostor();
    if (mode == L"leave") return leave(argv[2], argv[3]);
    return all();
} catch (const std::exception& error) { std::cerr << "FAIL: " << error.what() << std::endl; return 1; }
