// Voice typing through real Microsoft text services: the built keyboard, the real engine, the real
// pipe and the test helper, in a text store of the tests' own.
//   <NepTypeTsf.dll> <test helper> [--clip <wav> <words> <library folder>]
//       makes an installation of its own, registers it and removes it again
//   <NepTypeTsf.dll> <test helper> --scaled   where the indicator is, for an app that Windows enlarges
//   <installed NepTypeTsf.dll> --existing      the shipped helper, on a machine with no microphone
// Voice typing refuses an administrator's program, and GitHub's machine starts everything as one. So
// this program registers the keyboard and then runs itself again as an ordinary app.
#include "native_store.h"
#include "../include/voice_indicator.h"
#include "../include/voice_settings.h"
#include "../include/voice_strings.h"
#include "../voice/voice_windows.h"
#include "medium_process.h"
#include "voice_wav.h"
#include <tlhelp32.h>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <functional>
#include <memory>
#include <vector>
#ifndef TF_IPPMF_FORPROCESS
#define TF_IPPMF_FORPROCESS 0x10000000
#define TF_IPPMF_ENABLEPROFILE 0x00000001
#endif

namespace voice = neptype::voice;
namespace fs = std::filesystem;
namespace {
constexpr GUID kTestProfile{0xb6a68f96,0x5819,0x4b7f,{0x85,0x69,0xa1,0x15,0x90,0xd1,0x20,0x04}};
constexpr LANGID kGerman = 0x407;
constexpr wchar_t kModes[] = L"Software\\NepType\\Keyboard";
fs::path self() { wchar_t path[32768]{}; GetModuleFileNameW(nullptr, path, 32768); return path; }
std::wstring in_quotes(const fs::path& path) { return L"\"" + path.wstring() + L"\""; }
bool until(const std::function<bool()>& done, DWORD limit) {
    for (const auto end = GetTickCount64() + limit;; Sleep(10)) { pump(); if (done()) return true; if (GetTickCount64() >= end) return false; }
}
void rest(DWORD time) { until([] { return false; }, time); }
using neptype::test::write_file;

// The helper as this app's text service finds it: started already, or started by the service.
struct Helper {
    PROCESS_INFORMATION process{};
    Helper(const fs::path& program, const std::wstring& arguments) {
        auto command = in_quotes(program) + L" " + arguments;
        STARTUPINFOW startup{}; startup.cb = sizeof(startup);
        CHECK(CreateProcessW(nullptr, command.data(), nullptr, nullptr, FALSE, 0, nullptr, nullptr, &startup, &process));
        const auto name = voice::pipe_name(*voice::own_identity());
        CHECK(until([&] { return WaitNamedPipeW(name.c_str(), 1) != FALSE; }, 8000));
    }
    // Stops it where it is, as a program that no longer answers.
    void freeze() {
        const auto stop = reinterpret_cast<LONG (NTAPI*)(HANDLE)>(reinterpret_cast<void*>(GetProcAddress(GetModuleHandleW(L"ntdll.dll"), "NtSuspendProcess")));
        CHECK(stop && stop(process.hProcess) >= 0);
    }
    ~Helper() { TerminateProcess(process.hProcess, 0); WaitForSingleObject(process.hProcess, 5000); CloseHandle(process.hThread); CloseHandle(process.hProcess); }
};
bool helper_runs() { return WaitNamedPipeW(voice::pipe_name(*voice::own_identity()).c_str(), 1) != FALSE || GetLastError() == ERROR_SEM_TIMEOUT; }

struct Field { // one document of the app
    Store store; ComPtr<ITfDocumentMgr> document; ComPtr<ITfContext> context;
};
struct App {
    ComRuntime runtime; ComPtr<ITfThreadMgr> thread; TfClientId client = TF_CLIENTID_NULL; LANGID language_id = 0;
    ComPtr<ITfInputProcessorProfileMgr> profiles; ComPtr<ITfKeystrokeMgr> keys;
    HWND window = nullptr; std::vector<std::unique_ptr<Field>> fields; Field* field = nullptr;
    explicit App(LANGID language = 0) {
        window = CreateWindowExW(0, L"STATIC", L"NepType voice typing test", WS_OVERLAPPEDWINDOW, 0, 0, 800, 600, nullptr, nullptr, GetModuleHandleW(nullptr), nullptr);
        CHECK(window);
        require_hr("Thread manager", CoCreateInstance(CLSID_TF_ThreadMgr, nullptr, CLSCTX_INPROC_SERVER, IID_ITfThreadMgr, reinterpret_cast<void**>(thread.put())));
        require_hr("Activate", thread->Activate(&client));
        require_hr("Keys", thread->QueryInterface(IID_ITfKeystrokeMgr, reinterpret_cast<void**>(keys.put())));
        bring_to_front(window);
        open(L"");
        ComPtr<ITfInputProcessorProfiles> all;
        require_hr("Profiles", CoCreateInstance(CLSID_TF_InputProcessorProfiles, nullptr, CLSCTX_INPROC_SERVER, IID_ITfInputProcessorProfiles, reinterpret_cast<void**>(all.put())));
        require_hr("Profile manager", all->QueryInterface(IID_ITfInputProcessorProfileMgr, reinterpret_cast<void**>(profiles.put())));
        if (language) language_id = language; else require_hr("Language", all->GetCurrentLanguage(&language_id));
        switch_on();
    }
    void switch_on() {
        HRESULT done = E_FAIL;
        const auto since = GetTickCount64();
        until([&] { return SUCCEEDED(done = profiles->ActivateProfile(TF_PROFILETYPE_INPUTPROCESSOR, language_id, service_id, kTestProfile, nullptr, TF_IPPMF_FORPROCESS | TF_IPPMF_ENABLEPROFILE)); }, 10000);
        if (const auto took = GetTickCount64() - since; took > 200 || FAILED(done)) {
            TF_INPUTPROCESSORPROFILE profile{}; const auto got = profiles->GetProfile(TF_PROFILETYPE_INPUTPROCESSOR, language_id, service_id, kTestProfile, nullptr, &profile);
            std::cout << "  switching took " << took << " ms; language " << std::hex << language_id << ", profile " << got << ", flags " << profile.dwFlags << std::dec << std::endl;
        }
        require_hr("Switch to NepType", done);
        focus(*field);
        CHECK(until([&] { CLSID front{}; keys->GetForeground(&front); return front == service_id; }, 5000));
    }
    void switch_off() { require_hr("Switch away", profiles->DeactivateProfile(TF_PROFILETYPE_INPUTPROCESSOR, language_id, service_id, kTestProfile, nullptr, TF_IPPMF_FORPROCESS)); pump(); }
    void focus(Field& next) { field = &next; require_hr("Focus", thread->SetFocus(next.document.get())); pump(); }
    // A new text field with the caret at its end.
    Field& open(const std::wstring& text) {
        fields.push_back(std::make_unique<Field>()); auto& f = *fields.back();
        f.store.window = window; f.store.text = text; f.store.start = f.store.end = static_cast<LONG>(text.size());
        require_hr("Document", thread->CreateDocumentMgr(f.document.put()));
        TfEditCookie cookie = 0;
        require_hr("Context", f.document->CreateContext(client, 0, static_cast<ITextStoreACP*>(&f.store), f.context.put(), &cookie));
        require_hr("Push", f.document->Push(f.context.get()));
        focus(f); return f;
    }
    void close(Field& f) { f.document->Pop(TF_POPF_ALL); f.context.reset(); f.document.reset(); pump(); }
    ~App() {
        try { switch_off(); } catch (...) {}
        for (auto& f : fields) if (f->document) close(*f);
        keys.reset(); profiles.reset(); thread->Deactivate(); thread.reset(); pump(); DestroyWindow(window);
        for (auto& f : fields) f->store.sink.reset();
    }
    bool key(UINT vk, const char* with = "", bool repeat = false) {
        BYTE saved[256]{}, state[256]{}; GetKeyboardState(saved);
        for (; *with; ++with) state[*with == 'c' ? VK_CONTROL : *with == 's' ? VK_SHIFT : VK_MENU] = 0x80;
        SetKeyboardState(state);
        LPARAM flags = static_cast<LPARAM>(MapVirtualKeyW(vk, MAPVK_VK_TO_VSC)) << 16;
        if (repeat) flags |= LPARAM(1) << 30;
        BOOL eaten = FALSE, tested = FALSE, up = FALSE;
        CHECK(SUCCEEDED(keys->TestKeyDown(vk, flags, &tested)));
        if (tested) CHECK(SUCCEEDED(keys->KeyDown(vk, flags, &eaten)));
        CHECK(SUCCEEDED(keys->TestKeyUp(vk, flags, &tested))); if (tested) CHECK(SUCCEEDED(keys->KeyUp(vk, flags, &up)));
        SetKeyboardState(saved); pump();
        return eaten != FALSE;
    }
    bool speak() { return key('M', "csa"); }
    bool speak_preserved() { // the shortcut as an app gives it that leaves keys to Windows (Rich Edit)
        const TF_PRESERVEDKEY wanted{'M', TF_MOD_CONTROL | TF_MOD_SHIFT | TF_MOD_ALT};
        GUID id{}; CHECK(keys->GetPreservedKey(field->context.get(), &wanted, &id) == S_OK);
        BYTE saved[256]{}, state[256]{}; GetKeyboardState(saved);
        state[VK_CONTROL] = state[VK_SHIFT] = state[VK_MENU] = 0x80; SetKeyboardState(state);
        BOOL eaten = FALSE; CHECK(SUCCEEDED(keys->SimulatePreservedKey(field->context.get(), id, &eaten)));
        SetKeyboardState(saved);
        return eaten != FALSE;
    }
    void type(const char* text) { for (; *text; ++text) key(*text == ' ' ? VK_SPACE : *text == ',' ? VK_OEM_COMMA : *text == '.' ? VK_OEM_PERIOD : static_cast<UINT>(*text - 'a' + 'A')); }
    std::wstring& text() { return field->store.text; }
    bool composing() { // whether a word is still open in the field
        ComPtr<ITfContextComposition> all; ComPtr<IEnumITfCompositionView> list; ComPtr<ITfCompositionView> one; ULONG count = 0;
        require_hr("Compositions", field->context->QueryInterface(IID_ITfContextComposition, reinterpret_cast<void**>(all.put())));
        require_hr("List of them", all->EnumCompositions(list.put()));
        return list->Next(1, one.put(), &count) == S_OK && count == 1;
    }
    bool shows(const std::wstring& wanted, DWORD limit = 8000) {
        if (until([&] { return text() == wanted; }, limit)) return true;
        const auto plain = [](const std::wstring& t) { return utf8(std::u16string(t.begin(), t.end())); };
        std::cout << "  the field holds [" << plain(text()) << "], not [" << plain(wanted) << "]" << std::endl; return false;
    }
};
// A note of the keyboard, the way it is drawn: a STATIC of this thread that is on screen.
std::wstring note(const App& app) {
    struct Find { HWND window; std::wstring text; } find{app.window, {}};
    EnumThreadWindows(GetCurrentThreadId(), [](HWND window, LPARAM data) -> BOOL {
        auto& f = *reinterpret_cast<Find*>(data); wchar_t kind[32]{}, text[600]{};
        GetClassNameW(window, kind, 32);
        if (window == f.window || !IsWindowVisible(window) || _wcsicmp(kind, L"Static") != 0) return TRUE;
        GetWindowTextW(window, text, 600); f.text = text; return FALSE;
    }, reinterpret_cast<LPARAM>(&find));
    return find.text;
}
HWND choices() { HWND window = FindWindowW(L"NepTypeCandidateBox", nullptr); return window && IsWindowVisible(window) ? window : nullptr; }
HWND indicator() { HWND window = FindWindowW(L"NepTypeVoiceIndicator", nullptr); return window && IsWindowVisible(window) ? window : nullptr; }

// ---- in an ordinary process ----
// From here on a failed check is counted and the rest still runs: a run on GitHub's machine is long.
int failures = 0;
void soft(bool value, const char* expression, int line) {
    if (value) return;
    ++failures; std::cout << "  FAIL at line " << line << ": " << expression << std::endl;
}
#undef CHECK
#define CHECK(expression) soft(!!(expression), #expression, __LINE__)
int app(const fs::path& helper) {
    CHECK(voice::may_use_voice(*voice::own_identity()));
    const auto folder = helper.parent_path(), lines = neptype::test::phrase_file();
    const auto said = [&](const std::string& text, const std::wstring& more = {}) { write_file(lines, text); return std::make_unique<Helper>(helper, L"--phrases " + in_quotes(lines) + more); };
    const auto put = [](const wchar_t* name, DWORD value) { RegSetKeyValueW(HKEY_CURRENT_USER, kModes, name, REG_DWORD, &value, sizeof(value)); };
    put(L"NepaliMode", 0); put(voice::kSwitchValue, 1); put(voice::kEnglishWordsValue, 1); put(voice::kDigitsValue, 1);
    App a;
    const auto step = [](const char* name) { std::cout << "- " << name << std::endl; };
    const std::wstring ghar = L"म घर जान्छु ", bazaar = L"म बजार जान्छु ";
    const std::wstring slow = L" --slow-finish 900"; // time to type while a phrase is being written
    const std::string both = "म घर जान्छु\nम बजार जान्छु\n";

    step("no pipe while typing, and none for the shortcut when voice typing is off");
    a.type("ma"); CHECK(a.text() == L"ma"); CHECK(a.composing()); a.key(VK_ESCAPE); CHECK(!a.composing());
    put(voice::kSwitchValue, 0); a.open(L""); CHECK(!a.speak()); CHECK(!helper_runs());
    put(voice::kSwitchValue, 1);

    step("two phrases, each in one edit");
    {
        auto h = said(both); a.open(L""); const auto edits = a.field->store.edits; const auto clipboard = GetClipboardSequenceNumber();
        CHECK(a.speak()); CHECK(until([] { return indicator() != nullptr; }, 3000));
        CHECK(a.shows(ghar)); CHECK(a.field->store.edits == edits + 1);
        CHECK(a.shows(ghar + bazaar)); CHECK(a.field->store.edits == edits + 2);
        CHECK(a.field->store.start == static_cast<LONG>(a.text().size()) && a.field->store.end == a.field->store.start);
        CHECK(a.speak()); // stops it
        CHECK(until([] { return !indicator(); }, 4000)); // the microphone and its window go together
        CHECK(!a.composing()); CHECK(GetClipboardSequenceNumber() == clipboard);
        a.type("ma "); CHECK(a.text() == ghar + bazaar + L"म ");
    }
    step("the shortcut as a preserved key");
    {
        auto h = said("म घर जान्छु\n"); a.open(L"");
        CHECK(a.speak_preserved()); a.speak_preserved(); // held down: it goes on listening
        CHECK(until([] { return indicator() != nullptr; }, 3000)); CHECK(a.shows(ghar));
        CHECK(a.speak_preserved()); CHECK(until([] { return !indicator(); }, 4000)); // pressed again: it stops
    }
    step("an open word stays as it was typed");
    { auto h = said("म घर जान्छु\n"); a.open(L""); a.type("ghar"); CHECK(a.speak()); CHECK(until([&] { return a.text().size() > 6; }, 8000)); CHECK(a.text().rfind(L"ghar", 0) == 0); CHECK(a.speak()); }
    step("over a selection");
    {
        put(voice::kEnglishWordsValue, 0); auto h = said("अफिस\n"); a.open(L"म घर जान्छु"); a.field->store.select(2, 4); const auto edits = a.field->store.edits;
        CHECK(a.speak()); CHECK(a.shows(L"म अफिस जान्छु")); CHECK(a.field->store.edits == edits + 1); CHECK(!a.composing()); CHECK(a.speak());
        put(voice::kEnglishWordsValue, 1);
    }
    step("a selection that is too long is left alone");
    { auto h = said("बजार\n"); a.open(std::wstring(5000, L'x')); a.field->store.select(0, 5000); CHECK(a.speak()); rest(1500); CHECK(a.text() == std::wstring(5000, L'x')); CHECK(!a.composing()); a.key(VK_ESCAPE); }
    step("a long phrase");
    {
        std::string text; std::wstring expected; for (int i = 0; i < 75; ++i) { text += i ? " बजार घर" : "बजार घर"; expected += L"बजार घर "; }
        auto h = said(text + "\n"); a.open(L""); CHECK(a.speak()); CHECK(a.shows(expected)); CHECK(a.speak());
    }
    step("what is typed meanwhile comes after the phrase");
    {
        auto h = said(both, slow); a.open(L""); CHECK(a.speak()); CHECK(a.shows(ghar)); rest(250);
        a.type("ghar, ma"); CHECK(a.text() == ghar); // held
        CHECK(note(a) == voice::text::waiting + std::wstring(L"ghar, ma"));
        CHECK(a.key(VK_BACK)); CHECK(note(a) == voice::text::waiting + std::wstring(L"ghar, m")); a.type("a");
        CHECK(a.shows(ghar + bazaar + L"घर, ma")); CHECK(note(a).empty());
        a.key(VK_SPACE); CHECK(a.text() == ghar + bazaar + L"घर, म ");
    }
    step("Backspace takes back a held letter, and Enter writes the others first");
    {
        a.open(L""); a.type("ma"); const bool taken = a.key(VK_RETURN); const auto usual = a.text(); // with no dictation
        auto h = said("म घर जान्छु\n", slow); a.open(L""); CHECK(a.speak()); rest(200);
        a.type("mai"); CHECK(a.key(VK_BACK)); CHECK(note(a) == voice::text::waiting + std::wstring(L"ma")); CHECK(a.key(VK_RETURN) == taken); CHECK(a.text() == usual); rest(1500); CHECK(a.text() == usual);
    }
    step("Esc with letters held: they go in, the phrase does not");
    {
        auto h = said(both, slow); a.open(L""); CHECK(a.speak()); CHECK(a.shows(ghar)); rest(250);
        a.type("ma"); CHECK(a.text() == ghar); CHECK(a.key(VK_ESCAPE)); CHECK(a.shows(ghar + L"ma", 1000)); rest(1500); CHECK(a.text() == ghar + L"ma");
    }
    step("the field takes only some of the held letters: the others are shown");
    {
        auto h = said(both, slow); a.open(L""); CHECK(a.speak()); CHECK(a.shows(ghar)); rest(250);
        a.type("ghar, ma"); a.field->store.refuse = L'm'; CHECK(a.key(VK_ESCAPE)); CHECK(a.shows(ghar + L"घर, ", 1000));
        CHECK(note(a) == voice::text::not_entered + std::wstring(L"ma"));
        a.field->store.refuse = 0; CHECK(!a.key(VK_SPACE)); a.type("ma "); // the app gets the Space, and the word that failed is over
        CHECK(a.shows(ghar + L"घर, म ", 500));
    }
    step("the app refuses the phrase: the held letters go in all the same");
    {
        auto h = said(both, slow); a.open(L""); CHECK(a.speak()); CHECK(a.shows(ghar)); rest(250);
        a.type("ma"); a.field->store.deny_next = 1; CHECK(a.shows(ghar + L"ma")); CHECK(a.field->store.deny_next == 0);
        CHECK(indicator()); rest(1000); CHECK(a.text() == ghar + L"ma"); // the phrase is there, to be copied
    }
    step("nothing was heard: a letter typed meanwhile begins a word");
    {
        auto h = said(""); a.open(L""); CHECK(a.speak()); CHECK(until([] { return indicator() != nullptr; }, 3000)); rest(150);
        a.type("k"); CHECK(a.shows(L"k", 5000)); CHECK(a.composing()); CHECK(!indicator());
        a.type("itab "); CHECK(a.shows(L"किताब ", 500));
    }
    step("English typed while a phrase is being written");
    {
        auto h = said(both, slow); a.open(L""); CHECK(a.speak()); CHECK(a.shows(ghar)); rest(250);
        CHECK(a.key(VK_SPACE, "cs")); a.type("ok then"); CHECK(a.text() == ghar); CHECK(a.shows(ghar + bazaar + L"ok then")); CHECK(!a.composing());
        CHECK(a.key(VK_SPACE, "cs"));
    }
    step("the helper no longer answers: held letters go in after 30 seconds");
    {
        auto h = said(both, slow); a.open(L""); CHECK(a.speak()); CHECK(until([] { return indicator() != nullptr; }, 3000)); rest(150); h->freeze();
        const auto since = GetTickCount64(); a.type("ma"); CHECK(a.text().empty()); CHECK(a.shows(L"ma", 35000));
        const auto took = GetTickCount64() - since; std::cout << "  " << took << " ms" << std::endl; CHECK(took > 25000);
        a.key(VK_SPACE); CHECK(a.text() == L"म ");
    }
    step("Esc and nothing is written");
    { auto h = said(both); a.open(L""); CHECK(a.speak()); rest(150); CHECK(a.key(VK_ESCAPE)); rest(1500); CHECK(a.text().empty()); }
    step("English: a note, and no recording");
    {
        a.open(L""); CHECK(a.key(VK_SPACE, "cs")); CHECK(a.speak()); CHECK(note(a) == voice::text::english_mode); CHECK(!helper_runs());
        a.key('X'); CHECK(note(a).empty()); CHECK(a.key(VK_SPACE, "cs"));
    }
    step("English while it listens: the phrase follows the mode it was started in");
    { auto h = said("म घर जान्छु\n"); a.open(L""); CHECK(a.speak()); rest(150); a.key(VK_SPACE, "cs"); CHECK(a.shows(ghar)); CHECK(a.speak()); CHECK(until([] { return !indicator(); }, 4000)); CHECK(!a.key('X')); CHECK(a.key(VK_SPACE, "cs")); }
    step("not in a password or number field");
    for (const auto scope : {IS_PASSWORD, IS_NUMBER, IS_NUMERIC_PASSWORD}) { a.open(L""); a.field->store.set_scope(scope); pump(); CHECK(!a.speak()); CHECK(!a.key('M', "csa", true)); rest(100); CHECK(!helper_runs()); CHECK(a.text().empty()); }
    step("letters inside a link stay as they are");
    {
        const std::wstring link = L"https://neptype.com/";
        auto h = said(""); a.open(link); CHECK(a.speak()); CHECK(until([] { return indicator() != nullptr; }, 3000)); rest(150);
        a.type("ghar"); CHECK(a.shows(link + L"ghar", 5000)); rest(300);
    }
    step("the helper is still being started when the shortcut is pressed again");
    {
        a.open(L"");
        for (int i = 0; i < 3; ++i) {
            auto since = GetTickCount64(); CHECK(a.speak()); a.key(VK_ESCAPE);
            const auto took = GetTickCount64() - since; std::cout << "  " << took << " ms" << std::endl; CHECK(took < 100);
        }
        rest(2000); CHECK(a.text().empty());
        if (const HWND window = FindWindowW(L"NepTypeVoiceHelper", nullptr)) PostMessageW(window, WM_CLOSE, 0, 0);
        CHECK(until([] { return !helper_runs(); }, 5000));
    }
    step("the caret goes elsewhere");
    { auto h = said(both); a.open(L"घर  घर"); CHECK(a.speak()); rest(150); a.field->store.select(3, 3); rest(1500); CHECK(a.text() == L"घर  घर"); a.type("ma "); CHECK(a.shows(L"घर म  घर", 500) || a.shows(L"घर म घर", 500)); }
    step("another field gets the focus: the letters stay where they were typed");
    {
        auto h = said(both, slow); auto& first = a.open(L""); CHECK(a.speak()); CHECK(a.shows(ghar)); rest(250);
        a.type("ma"); a.open(L""); rest(1500);
        CHECK(first.store.text == ghar + L"ma"); CHECK(a.text().empty());
    }
    step("another document of the app closes");
    { auto h = said(both); auto& other = a.open(L"other"); a.open(L""); CHECK(a.speak()); CHECK(a.shows(ghar)); a.close(other); CHECK(a.shows(ghar + bazaar)); CHECK(a.speak()); }
    step("a field that takes no text, and typing afterwards");
    {
        auto h = said(both); a.open(L""); CHECK(a.speak()); rest(100); a.field->store.set_readonly(true); rest(1500); CHECK(a.text().empty());
        a.field->store.set_readonly(false); a.open(L""); a.type("ma "); CHECK(a.text() == L"म ");
    }
    step("an app that answers too late");
    {
        auto h = said(both); a.open(L""); CHECK(a.speak()); a.field->store.late = true; rest(11000);
        a.field->store.grant(); rest(300); CHECK(a.text().empty());
        a.type("ma "); CHECK(a.text() == L"म ");
    }
    step("the two forms of a phrase");
    {
        const std::wstring written = L"म office जान्छु ", heard = L"म अफिस जान्छु ";
        auto h = said("म अफिस जान्छु\nम घर जान्छु\n"); a.open(L""); CHECK(a.speak()); CHECK(a.shows(written)); CHECK(choices());
        CHECK(a.key('2', "c")); CHECK(a.text() == heard); CHECK(choices());
        CHECK(a.key('1', "c")); CHECK(a.text() == written);
        CHECK(a.key(VK_DOWN)); CHECK(a.text() == heard);
        CHECK(a.shows(heard + ghar)); CHECK(!choices()); // it went on listening, and the next phrase closes the choice
        CHECK(a.speak()); rest(300);
    }
    {
        auto h = said("म अफिस जान्छु\n"); a.open(L""); CHECK(a.speak()); CHECK(a.shows(L"म office जान्छु ")); CHECK(a.speak()); rest(500);
        CHECK(choices()); CHECK(a.key(VK_ESCAPE)); CHECK(!choices()); CHECK(a.text() == L"म office जान्छु "); CHECK(!a.key(VK_ESCAPE));
        CHECK(a.key(VK_OEM_PERIOD)); CHECK(a.text().find(L"।") != std::wstring::npos);
    }
    step("the two forms of a long phrase");
    {
        std::string text = "म अफिस जान्छु"; std::wstring more; for (int i = 0; i < 75; ++i) { text += " बजार घर"; more += L"बजार घर "; }
        const auto written = L"म office जान्छु " + more, heard = L"म अफिस जान्छु " + more; CHECK(written.size() > 600);
        auto h = said(text + "\n"); a.open(L""); CHECK(a.speak()); CHECK(a.shows(written)); CHECK(choices());
        CHECK(a.key('2', "c")); CHECK(a.text() == heard); CHECK(a.key('1', "c")); CHECK(a.text() == written); CHECK(!a.composing()); CHECK(a.speak()); rest(300);
    }
    step("switching to another keyboard while a helper hangs");
    {
        auto h = said(both, L" --hang"); a.open(L""); CHECK(a.speak()); rest(1200);
        const auto since = GetTickCount64(); a.switch_off(); const auto took = GetTickCount64() - since;
        std::cout << "  " << took << " ms" << std::endl; CHECK(took < 500);
        a.switch_on(); a.open(L""); a.type("ma "); CHECK(a.text() == L"म ");
    }
    step("the service starts the helper by itself, and the clipboard is never used");
    {
        CHECK(!helper_runs()); const auto clipboard = GetClipboardSequenceNumber();
        a.open(L""); CHECK(a.speak()); CHECK(until([] { return helper_runs(); }, 5000)); rest(300); a.key(VK_ESCAPE);
        CHECK(GetClipboardSequenceNumber() == clipboard);
        const HWND window = FindWindowW(L"NepTypeVoiceHelper", nullptr); CHECK(window); PostMessageW(window, WM_CLOSE, 0, 0);
        CHECK(until([] { return !FindWindowW(L"NepTypeVoiceHelper", nullptr); }, 5000));
    }
    step("no voice library in the app");
    {
        const HANDLE list = CreateToolhelp32Snapshot(TH32CS_SNAPMODULE, 0); MODULEENTRY32W entry{}; entry.dwSize = sizeof(entry); int seen = 0;
        for (BOOL more = Module32FirstW(list, &entry); more; more = Module32NextW(list, &entry)) { ++seen; CHECK(_wcsicmp(entry.szModule, L"neptype_voice.dll") != 0 && _wcsicmp(entry.szModule, L"libcactus.dll") != 0); }
        CloseHandle(list); CHECK(seen > 5);
    }
    DeleteFileW(lines.c_str());
    if (failures) return 1;
    std::cout << "PASS: voice typing through native TSF, " << sizeof(void*) * 8 << "-bit app" << std::endl;
    return 0;
}
// With NepType added to German, Windows gives this process the German layout under it.
int layout(const fs::path& helper) {
    const auto lines = neptype::test::phrase_file(); write_file(lines, "म घर जान्छु\nम बजार जान्छु\n");
    LoadKeyboardLayoutW(L"00000407", KLF_NOTELLSHELL);
    App a(kGerman); a.open(L"");
    std::cout << "- AltGr and a dead key, layout " << std::hex << reinterpret_cast<uintptr_t>(GetKeyboardLayout(0)) << std::dec << std::endl;
    CHECK(HIWORD(GetKeyboardLayout(0)) == kGerman);
    Helper h(helper, L"--phrases " + in_quotes(lines) + L" --slow-finish 900");
    CHECK(a.speak()); CHECK(a.shows(L"म घर जान्छु ")); rest(250);
    CHECK(a.key('Q', "ca")); CHECK(a.key(VK_OEM_6)); CHECK(a.key('E')); // @, then ´ and e
    CHECK(note(a) == voice::text::waiting + std::wstring(L"@é"));
    CHECK(a.shows(L"म घर जान्छु म बजार जान्छु @é"));
    DeleteFileW(lines.c_str());
    if (failures) return 1;
    std::cout << "PASS: AltGr and dead keys, " << sizeof(void*) * 8 << "-bit app" << std::endl;
    return 0;
}
// An app that knows nothing of the screen's scale gives places in pixels of its own. This runs with
// the screen at 150%.
int scaled(const fs::path& helper) {
    App a; const DWORD on = 1; RegSetKeyValueW(HKEY_CURRENT_USER, kModes, voice::kSwitchValue, REG_DWORD, &on, sizeof(on));
    const auto lines = neptype::test::phrase_file(); write_file(lines, "");
    a.open(L""); a.field->store.area = {300, 200, 302, 220};
    Helper h(helper, L"--phrases " + in_quotes(lines));
    CHECK(a.speak()); CHECK(until([] { return indicator() != nullptr; }, 5000)); rest(300);
    const auto before = SetThreadDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
    RECT box{}; GetWindowRect(indicator(), &box); const auto scale = GetDpiForWindow(indicator());
    MONITORINFO screen{}; screen.cbSize = sizeof(screen); GetMonitorInfoW(MonitorFromWindow(indicator(), MONITOR_DEFAULTTOPRIMARY), &screen);
    SetThreadDpiAwarenessContext(before);
    std::cout << "- an enlarged app: scale " << scale * 100 / 96 << "%, indicator " << box.left << "," << box.top << " to " << box.right << "," << box.bottom << std::endl;
    CHECK(scale == 144);
    const auto& work = screen.rcWork;
    const auto place = voice::place_indicator(box.right - box.left, box.bottom - box.top, {450, 300, 453, 330}, {}, {work.left, work.top, work.right, work.bottom}, false, 9);
    CHECK(std::abs(place.left - box.left) <= 2 && std::abs(place.top - box.top) <= 2);
    DeleteFileW(lines.c_str());
    if (failures) return 1;
    std::cout << "PASS: beside the caret of an enlarged app, " << sizeof(void*) * 8 << "-bit app" << std::endl;
    return 0;
}
// The real speech library, with a public recording as the microphone.
int clip(const fs::path& helper, const std::wstring& wav, const std::wstring& words, const std::wstring& library) {
    App a; const DWORD on = 1; RegSetKeyValueW(HKEY_CURRENT_USER, kModes, voice::kSwitchValue, REG_DWORD, &on, sizeof(on));
    Helper h(helper, L"--library " + in_quotes(library) + L" --clip " + in_quotes(wav));
    CHECK(a.speak()); CHECK(until([&] { return !a.text().empty(); }, 60000)); until([] { return !indicator(); }, 15000);
    std::istringstream list(neptype::test::read_file(words)); int all = 0, found = 0;
    const auto text = utf8(std::u16string(a.text().begin(), a.text().end()));
    for (std::string word; list >> word; ++all) found += text.find(word) != std::string::npos;
    std::cout << "The field holds " << found << " of the clip's " << all << " words" << std::endl;
    CHECK(all && found * 10 >= all * 5);
    if (failures) return 1;
    std::cout << "PASS: speech to text field, " << sizeof(void*) * 8 << "-bit app" << std::endl;
    return 0;
}

// What was installed, as it was installed. GitHub's machine has no microphone.
int shipped() {
    App a; const DWORD on = 1; RegSetKeyValueW(HKEY_CURRENT_USER, kModes, voice::kSwitchValue, REG_DWORD, &on, sizeof(on));
    CHECK(a.speak()); std::wstring said; // all it said, in the order in which it said it
    const bool found = until([&] {
        const HWND window = indicator();
        for (HWND part = nullptr; window && (part = FindWindowExW(window, part, L"Static", nullptr)) != nullptr;) {
            wchar_t text[600]{}; DWORD_PTR length = 0;
            if (IsWindowVisible(part)) SendMessageTimeoutW(part, WM_GETTEXT, 600, reinterpret_cast<LPARAM>(text), SMTO_ABORTIFHUNG, 1000, &length);
            if (text[0] && said.find(text) == std::wstring::npos) said += (said.empty() ? L"" : L" | ") + std::wstring(text);
        }
        return said.find(voice::text::no_mic_title) != std::wstring::npos;
    }, 20000);
    std::wcout << L"The helper says [" << said << L"]" << std::endl; CHECK(found);
    a.type("ma "); CHECK(a.text() == L"म ");
    if (failures) return 1;
    std::cout << "PASS: the installed helper answers the installed keyboard, " << sizeof(void*) * 8 << "-bit app" << std::endl;
    return 0;
}

#undef CHECK
#define CHECK(expression) require(!!(expression),#expression,__LINE__)
// ---- as administrator ----
struct Installed {
    HMODULE dll = nullptr; bool own = false; ComPtr<ITfInputProcessorProfiles> profiles; LANGID language_id = 0;
    using Entry = HRESULT (__stdcall*)();
    Installed(const fs::path& path, bool existing) {
        HKEY key = nullptr;
        const bool there = RegOpenKeyExW(HKEY_LOCAL_MACHINE, L"SOFTWARE\\Classes\\CLSID\\{B6A68F96-5819-4B7F-8569-A11590D12001}", 0, KEY_READ, &key) == ERROR_SUCCESS;
        if (there) RegCloseKey(key);
        CHECK(there == existing); // never over a real installation
        dll = LoadLibraryExW(path.c_str(), nullptr, LOAD_LIBRARY_SEARCH_DLL_LOAD_DIR | LOAD_LIBRARY_SEARCH_DEFAULT_DIRS); CHECK(dll);
        if (!existing) { require_hr("Register", reinterpret_cast<Entry>(GetProcAddress(dll, "DllRegisterServer"))()); own = true; }
        require_hr("Profiles", CoCreateInstance(CLSID_TF_InputProcessorProfiles, nullptr, CLSCTX_INPROC_SERVER, IID_ITfInputProcessorProfiles, reinterpret_cast<void**>(profiles.put())));
        require_hr("Language", profiles->GetCurrentLanguage(&language_id));
        add(language_id, path);
    }
    void add(LANGID language, const fs::path& path) {
        constexpr wchar_t name[] = L"NepType CI voice typing test"; const auto file = path.wstring();
        // Ordinary programs see a list of the keyboards that are on, which only this one can bring up to date.
        require_hr("Test profile", profiles->AddLanguageProfile(service_id, language, kTestProfile, name, static_cast<ULONG>(std::size(name) - 1), file.c_str(), static_cast<ULONG>(file.size()), 0));
        require_hr("Enable", profiles->EnableLanguageProfile(service_id, language, kTestProfile, TRUE));
    }
    ~Installed() {
        if (profiles) for (const auto language : {language_id, kGerman}) profiles->RemoveLanguageProfile(service_id, language, kTestProfile);
        profiles.reset();
        if (own) reinterpret_cast<Entry>(GetProcAddress(dll, "DllUnregisterServer"))();
        if (dll) FreeLibrary(dll);
    }
};
int run(int argc, wchar_t** argv) {
    SetConsoleOutputCP(CP_UTF8);
    const std::wstring first = argc > 1 ? argv[1] : L"";
    if (first == L"app") return app(argv[2]);
    if (first == L"layout") return layout(argv[2]);
    if (first == L"scaled") return scaled(argv[2]);
    if (first == L"shipped") return shipped();
    if (first == L"clip") return clip(argv[2], argv[3], argv[4], argv[5]);
    const auto actions = std::getenv("GITHUB_ACTIONS"), environment = std::getenv("RUNNER_ENVIRONMENT");
    if (!actions || std::strcmp(actions, "true") != 0 || !environment || std::strcmp(environment, "github-hosted") != 0) { std::cout << "SKIPPED: registers a keyboard; only on GitHub's own machines" << std::endl; return 77; }
    CHECK(argc >= 3);
    const fs::path keyboard = fs::absolute(argv[1]); const bool existing = std::wstring(argv[2]) == L"--existing";
    // An installation as setup lays it out: the keyboard, its engine and the four voice files.
    const auto root = self().parent_path() / L"voice-installation"; auto dll = keyboard;
    if (!existing) {
        fs::remove_all(root); const auto version = root / L"versions" / L"test"; fs::create_directories(version);
        for (const auto* name : {L"NepTypeTsf.dll", L"NepTypeTsf32.dll", L"NepTypeEngine.dll", L"NepTypeEngine32.dll"}) if (fs::exists(keyboard.parent_path() / name)) fs::copy_file(keyboard.parent_path() / name, version / name);
        fs::create_hard_link(keyboard.parent_path() / L"neptype.pack", version / L"neptype.pack");
        fs::copy_file(argv[2], version / voice::kHelperProgram);
        for (const auto* name : {L"neptype_voice.dll", L"libcactus.dll", L"voice-model.bin"}) write_file(version / name, "not used by the test helper");
        dll = version / keyboard.filename();
    }
    ComRuntime runtime; int result = 0;
    {
        Installed installed(dll, existing);
        std::wstring command = in_quotes(self());
        command += existing ? L" shipped" : argc == 7 ? L" clip" : argc == 4 ? L" scaled" : L" app";
        command += L" " + in_quotes(dll.parent_path() / voice::kHelperProgram);
        if (argc == 7) for (int i = 4; i < argc; ++i) command += L" " + in_quotes(fs::absolute(argv[i]));
        result = static_cast<int>(neptype::test::start_as(L"S-1-16-8192", command).wait(300000));
        if (!existing && argc == 3) {
            installed.add(kGerman, dll);
            const auto more = static_cast<int>(neptype::test::start_as(L"S-1-16-8192", in_quotes(self()) + L" layout " + in_quotes(dll.parent_path() / voice::kHelperProgram)).wait(60000));
            if (!result) result = more;
        }
    }
    if (!existing) { std::error_code error; fs::remove_all(root, error); }
    if (result) std::cerr << "The app ended with " << result << std::endl;
    return result;
}
}
int wmain(int argc, wchar_t** argv) {
    try { return run(argc, argv); }
    catch (const std::exception& error) { std::cerr << "FAIL: " << error.what() << std::endl; return 1; }
}
