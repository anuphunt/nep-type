// Word updates through real Microsoft text services: which words the built keyboard types in an app.
// Registers the keyboard, so only on GitHub's own machines. words.py makes the files.
//   <NepTypeTsf.dll> type                          types two words in a new app and prints them
//   <NepTypeTsf.dll> switch <file> <file> <file>   an app that stays open while newer files are saved
#include "native_store.h"
#include "../include/words_folder.h"
#include <condition_variable>
#include <cstdlib>
#include <cstring>
#include <filesystem>
#include <functional>
#include <memory>
#include <mutex>
#include <thread>
#include <vector>
#ifndef TF_IPPMF_FORPROCESS
#define TF_IPPMF_FORPROCESS 0x10000000
#define TF_IPPMF_ENABLEPROFILE 0x00000001
#endif

namespace fs = std::filesystem;
namespace {
constexpr DWORD kApp = TF_IPPMF_FORPROCESS | TF_IPPMF_ENABLEPROFILE;
constexpr GUID kTestProfile{0xb6a68f96,0x5819,0x4b7f,{0x85,0x69,0xa1,0x15,0x90,0xd1,0x20,0x05}};
std::string plain(const std::wstring& text) { return neptype::tsf::utf8(std::u16string(text.begin(), text.end())); }

struct Registered { // the keyboard, with a profile of the tests' own in the current input language
    using Entry = HRESULT (__stdcall*)();
    Library library; ComPtr<ITfInputProcessorProfiles> profiles; LANGID language_id = 0; bool own = false;
    explicit Registered(const fs::path& path) : library(path.c_str()) {
        HKEY key = nullptr; // never over a real installation
        CHECK(RegOpenKeyExW(HKEY_LOCAL_MACHINE, L"SOFTWARE\\Classes\\CLSID\\{B6A68F96-5819-4B7F-8569-A11590D12001}", 0, KEY_READ, &key) == ERROR_FILE_NOT_FOUND);
        require_hr("Register", entry("DllRegisterServer")()); own = true;
        require_hr("Profiles", CoCreateInstance(CLSID_TF_InputProcessorProfiles, nullptr, CLSCTX_INPROC_SERVER, IID_ITfInputProcessorProfiles, reinterpret_cast<void**>(profiles.put())));
        require_hr("Language", profiles->GetCurrentLanguage(&language_id));
        constexpr wchar_t name[] = L"NepType CI words test"; const auto file = path.wstring();
        require_hr("Test profile", profiles->AddLanguageProfile(service_id, language_id, kTestProfile, name, static_cast<ULONG>(std::size(name) - 1), file.c_str(), static_cast<ULONG>(file.size()), 0));
        require_hr("Enable", profiles->EnableLanguageProfile(service_id, language_id, kTestProfile, TRUE));
    }
    Entry entry(const char* name) { const auto found = reinterpret_cast<Entry>(GetProcAddress(library.value, name)); CHECK(found); return found; }
    ~Registered() {
        if (profiles) profiles->RemoveLanguageProfile(service_id, language_id, kTestProfile);
        profiles.reset();
        if (own) entry("DllUnregisterServer")();
    }
};
bool engine_loaded() { // it may take a moment to go
    for (const auto end = GetTickCount64() + 2000; GetTickCount64() < end; Sleep(10)) {
        pump(); if (!GetModuleHandleW(sizeof(void*) == 4 ? L"NepTypeEngine32.dll" : L"NepTypeEngine.dll")) return false;
    }
    return true;
}
// One text field on the calling thread, as a part of an app.
struct Part {
    ComRuntime runtime; Store store; LANGID language_id; HKL plain_layout = GetKeyboardLayout(0); bool on_at_once = false;
    ComPtr<ITfThreadMgr> thread; TfClientId client = TF_CLIENTID_NULL;
    ComPtr<ITfDocumentMgr> document; ComPtr<ITfContext> context;
    ComPtr<ITfInputProcessorProfileMgr> profiles; ComPtr<ITfKeystrokeMgr> keys;
    explicit Part(LANGID language) : language_id(language) {
        store.window = CreateWindowExW(0, L"STATIC", L"NepType words test", WS_OVERLAPPEDWINDOW, 0, 0, 800, 600, nullptr, nullptr, GetModuleHandleW(nullptr), nullptr);
        CHECK(store.window);
        require_hr("Thread manager", CoCreateInstance(CLSID_TF_ThreadMgr, nullptr, CLSCTX_INPROC_SERVER, IID_ITfThreadMgr, reinterpret_cast<void**>(thread.put())));
        require_hr("Activate", thread->Activate(&client));
        require_hr("Keys", thread->QueryInterface(IID_ITfKeystrokeMgr, reinterpret_cast<void**>(keys.put())));
        require_hr("Document", thread->CreateDocumentMgr(document.put()));
        TfEditCookie cookie = 0;
        require_hr("Context", document->CreateContext(client, 0, static_cast<ITextStoreACP*>(&store), context.put(), &cookie));
        require_hr("Push", document->Push(context.get()));
        require_hr("Profile manager", CoCreateInstance(CLSID_TF_InputProcessorProfiles, nullptr, CLSCTX_INPROC_SERVER, IID_ITfInputProcessorProfileMgr, reinterpret_cast<void**>(profiles.put())));
        front(); on_at_once = active();
    }
    void front() { bring_to_front(store.window); require_hr("Focus", thread->SetFocus(document.get())); pump(); }
    bool active() { CLSID now{}; keys->GetForeground(&now); return now == service_id; }
    // Windows may refuse a switch for a moment, with no reason but E_FAIL.
    HRESULT tried(const std::function<HRESULT()>& change) {
        HRESULT done = change();
        for (const auto end = GetTickCount64() + 5000; FAILED(done) && GetTickCount64() < end; done = change()) { pump(); Sleep(50); }
        return done;
    }
    // With flags 0 only this thread changes; with TF_IPPMF_FORPROCESS every one of the app.
    void on(DWORD flags) {
        const auto activate = [&] { return profiles->ActivateProfile(TF_PROFILETYPE_INPUTPROCESSOR, language_id, service_id, kTestProfile, nullptr, flags); };
        auto done = tried(activate);
        if (FAILED(done) && flags != kApp) { // the whole app then: the parts that use NepType already stay as they are
            std::cerr << "NOTE: one thread alone could not switch: " << std::hex << done << ", its language " << LOWORD(GetKeyboardLayout(0)) << ", the keyboard's " << language_id << std::dec << std::endl;
            flags = kApp; done = tried(activate);
        }
        require_hr("Switch to NepType", done);
        require_hr("Focus", thread->SetFocus(document.get()));
        for (const auto end = GetTickCount64() + 5000; !active() && GetTickCount64() < end; Sleep(10)) pump();
        CHECK(active());
    }
    // NepType makes a message window on this thread when it starts, and removes it as soon as it is told to stop,
    // before anything there that can fail.
    static bool running() {
        for (HWND window = nullptr; (window = FindWindowExW(HWND_MESSAGE, window, L"STATIC", nullptr)) != nullptr;) {
            if (GetWindowThreadProcessId(window, nullptr) != GetCurrentThreadId()) continue;
            HMODULE owner = nullptr;
            if (GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT, reinterpret_cast<LPCWSTR>(GetWindowLongPtrW(window, GWLP_WNDPROC)), &owner)
                && owner && owner == GetModuleHandleW(sizeof(void*) == 4 ? L"NepTypeTsf32.dll" : L"NepTypeTsf.dll")) return true;
        }
        return false;
    }
    // The whole app, with no other part that uses NepType, goes to the plain keyboard, as when a person picks another
    // one. False when Windows says that it did but left NepType on or turned it on again, seen where Windows itself had
    // turned it on as the field opened. Only closing the field ends it then. A NepType that was told to stop and kept
    // the engine is a failure.
    bool off() {
        CHECK(running());
        constexpr GUID none{};
        const auto away = tried([&] { return profiles->DeactivateProfile(TF_PROFILETYPE_INPUTPROCESSOR, language_id, service_id, kTestProfile, nullptr, TF_IPPMF_FORPROCESS); });
        const auto to = tried([&] { return profiles->ActivateProfile(TF_PROFILETYPE_KEYBOARDLAYOUT, LOWORD(plain_layout), none, none, plain_layout, TF_IPPMF_FORPROCESS); });
        for (const auto end = GetTickCount64() + 5000; (active() || running()) && GetTickCount64() < end; Sleep(10)) pump();
        const bool loaded = engine_loaded(), on = running();
        if (!on && loaded) throw std::runtime_error("NepType was told to stop, but kept the engine");
        if (on || active()) std::cerr << "NOTE: after switching away (off " << std::hex << away << ", plain keyboard " << to << std::dec << "), NepType "
            << (on ? "still runs" : "has stopped") << " and is " << (active() ? "" : "not ") << "the keyboard for keys; on when the field opened: " << (on_at_once ? "yes" : "no") << std::endl;
        return !on;
    }
    void key(UINT vk) {
        BYTE saved[256]{}, state[256]{}; GetKeyboardState(saved); SetKeyboardState(state);
        const LPARAM flags = static_cast<LPARAM>(MapVirtualKeyW(vk, MAPVK_VK_TO_VSC)) << 16;
        BOOL tested = FALSE, eaten = FALSE;
        CHECK(SUCCEEDED(keys->TestKeyDown(vk, flags, &tested))); if (tested) CHECK(SUCCEEDED(keys->KeyDown(vk, flags, &eaten)));
        CHECK(SUCCEEDED(keys->TestKeyUp(vk, flags, &tested))); if (tested) CHECK(SUCCEEDED(keys->KeyUp(vk, flags, &eaten)));
        SetKeyboardState(saved); pump();
    }
    // What the word becomes in the field.
    std::string type(const char* word) {
        const auto before = store.text.size();
        for (; *word; ++word) key(static_cast<UINT>(*word - 'a' + 'A'));
        key(VK_SPACE);
        auto written = store.text.substr(before);
        while (!written.empty() && written.back() == L' ') written.pop_back();
        return plain(written);
    }
    ~Part() {
        keys.reset(); profiles.reset();
        document->Pop(TF_POPF_ALL); context.reset(); document.reset(); thread->Deactivate(); thread.reset();
        pump(); DestroyWindow(store.window); store.sink.reset();
    }
};

void type_in_new_app(LANGID language) {
    auto part = std::make_unique<Part>(language);
    LARGE_INTEGER rate{}, start{}, end{}; QueryPerformanceFrequency(&rate); QueryPerformanceCounter(&start);
    require_hr("Switch to NepType", part->profiles->ActivateProfile(TF_PROFILETYPE_INPUTPROCESSOR, language, service_id, kTestProfile, nullptr, kApp));
    while (!part->active()) { CHECK((QueryPerformanceCounter(&end), (end.QuadPart - start.QuadPart) / rate.QuadPart < 10)); pump(); }
    QueryPerformanceCounter(&end);
    const auto known = part->type("ghar"), tested = part->type("qwxqz");
    std::cout << known << "\n" << tested << "\n" << (part->on_at_once ? -1.0 : (end.QuadPart - start.QuadPart) * 1000.0 / rate.QuadPart) << std::endl; // -1: it was on before the clock started
    if (!part->off()) part.reset();
    CHECK(!engine_loaded());
}

// Another part of the app: does one thing at a time on its own thread, and handles messages meanwhile.
class Other {
    std::mutex mutex_; std::condition_variable changed_; std::function<void(Part&)> next_; std::string error_; bool busy_ = true, end_ = false;
    std::thread thread_;
public:
    explicit Other(LANGID language) : thread_([this, language] {
        try {
            Part part(language);
            for (;;) {
                std::function<void(Part&)> now;
                {
                    std::unique_lock<std::mutex> lock(mutex_);
                    busy_ = false; changed_.notify_all();
                    while (!next_ && !end_) { lock.unlock(); pump(); Sleep(5); lock.lock(); }
                    if (end_) return;
                    now = std::move(next_); next_ = nullptr;
                }
                now(part);
            }
        } catch (const std::exception& error) {
            std::lock_guard<std::mutex> lock(mutex_); error_ = error.what(); busy_ = false; changed_.notify_all();
        }
    }) {}
    void run(std::function<void(Part&)> what) {
        const auto wait = [this](std::unique_lock<std::mutex>& lock) {
            while (busy_) { lock.unlock(); pump(); Sleep(5); lock.lock(); }
            if (!error_.empty()) throw std::runtime_error("The other thread: " + error_);
        };
        std::unique_lock<std::mutex> lock(mutex_); wait(lock);
        next_ = std::move(what); busy_ = true; wait(lock);
    }
    ~Other() {
        { std::lock_guard<std::mutex> lock(mutex_); end_ = true; }
        while (WaitForSingleObject(thread_.native_handle(), 5) == WAIT_TIMEOUT) pump(); // its window may need an answer to close
        thread_.join();
    }
};

void stay_open(LANGID language, const std::vector<fs::path>& files) {
    const auto folder = fs::u8path(neptype::words_folder()); CHECK(!folder.empty());
    const auto save = [&](std::size_t i) { fs::copy_file(files[i], folder / L"words.txt", fs::copy_options::overwrite_existing); };
    const auto is = [](Part& part, const char* word) {
        const auto got = part.type("qwxqz");
        if (got != word) throw std::runtime_error("It typed " + got + ", not " + word);
    };
    const char *first = "नेप्टाइप", *second = "दुई", *third = "तीन";
    fs::create_directories(folder); save(0);
    auto part = std::make_unique<Part>(language); part->on(kApp); is(*part, first);
    save(1); is(*part, first);
    std::cout << "PASS: an app that stays open keeps its words" << std::endl;
    const bool switched = part->off(); if (!switched) part.reset();
    CHECK(!engine_loaded());
    if (!part) part = std::make_unique<Part>(language);
    if (!part->active()) part->on(kApp);
    is(*part, second);
    std::cout << "PASS: " << (switched ? "switched away and back" : "closed and opened again") << ", it uses the newer ones" << std::endl;
    {
        Other other(language);
        other.run([&](Part& its) { if (!its.active()) its.on(0); is(its, second); });
        save(2);
        // Windows can leave NepType on in a thread asked to switch away alone. Closing that part of the app
        // makes the same call to the keyboard, to let go.
        part.reset();
        other.run([](Part& its) { CHECK(its.active()); });
        CHECK(engine_loaded());
        part = std::make_unique<Part>(language);
        if (!part->active()) part->on(0);
        is(*part, second);
        other.run([&](Part& its) { its.front(); is(its, second); });
        std::cout << "PASS: while another part of the app uses NepType, both keep the older words" << std::endl;
    }
    part->front(); if (!part->off()) part.reset();
    CHECK(!engine_loaded());
    if (!part) part = std::make_unique<Part>(language);
    if (!part->active()) part->on(kApp);
    is(*part, third);
    if (!part->off()) part.reset();
    std::cout << "PASS: once every part has let go, the newest are used" << std::endl;
}
}
int wmain(int argc, wchar_t** argv) {
    try {
        const auto actions = std::getenv("GITHUB_ACTIONS"), environment = std::getenv("RUNNER_ENVIRONMENT");
        if (!actions || std::strcmp(actions, "true") != 0 || !environment || std::strcmp(environment, "github-hosted") != 0) {
            std::cout << "SKIPPED: registers a keyboard; only on GitHub's own machines" << std::endl; return 77;
        }
        const std::wstring command = argc > 2 ? argv[2] : L"";
        CHECK((command == L"type" && argc == 3) || (command == L"switch" && argc == 6));
        ComRuntime runtime;
        {
            Registered keyboard(fs::absolute(argv[1]));
            if (command == L"type") type_in_new_app(keyboard.language_id);
            else stay_open(keyboard.language_id, {argv[3], argv[4], argv[5]});
        }
        return 0;
    } catch (const std::exception& error) { std::cerr << "FAIL: " << error.what() << std::endl; return 1; }
}
