#ifndef UNICODE
#define UNICODE
#endif
#ifndef _UNICODE
#define _UNICODE
#endif
#ifndef _WIN32_WINNT
#define _WIN32_WINNT 0x0601
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <commctrl.h>
#include <richedit.h>
#include <commdlg.h>
#include <shellapi.h>
#include "../../shared/cpp/local_experience.hpp"
#include <algorithm>
#include <cstring>
#include <initializer_list>
#include <string>
#include <atomic>
#include <memory>
#include <thread>
#include "include/pad_document_worker.hpp"
#include "include/nepali_digits.h"
#include "include/pad_candidate_view.hpp"
#include "include/pad_updater.hpp"
#include "include/word_updates.h"
#include "include/words_folder.h"
#include "include/report_link.hpp"
#include "include/start_with_windows.hpp"
#include "include/voice_settings.h"
#include "include/voice_strings.h"
#include "include/appearance.h"
#include "include/appearance_control.h"
#include "voice/practice_window.h"
#include <dwmapi.h>
#include <gdiplus.h>

// Standalone Graphite UI. The separate TSF keyboard is installed explicitly.
namespace {
COLORREF background = RGB(30,30,30), surface = RGB(39,39,39);
COLORREF ink = RGB(232,232,232), muted = RGB(170,170,170);
COLORREF line = RGB(61,61,61), silver = RGB(215,215,215);
neptype::appearance::State appearanceState{};
bool appearanceLoaded = false;
bool applyingEditorTheme = false;
std::unique_ptr<neptype::appearance::ui::SegmentedControl> appearanceControl;
void appendAppearanceMenu(HMENU menu);
void refreshAppearance(HWND window, bool animate);
bool chooseAppearance(neptype::appearance::Preference preference, HWND window, bool animate);
constexpr int appearanceControlID = 320;
constexpr int appearanceSystemID = 321, appearanceLightID = 322, appearanceDarkID = 323;
constexpr int inputID = 101, outputID = 102, clearID = 103, copyID = 104;
constexpr int mixedID = 105, nepaliID = 106, helpID = 107;
HWND source{}, result{}, sourceLabel{}, resultLabel{}, statusLabel{};
HWND clearButton{}, copyButton{}, mixedButton{}, nepaliButton{}, helpButton{};
HFONT bodyFont{}, inputFont{}, outputFont{}, smallFont{}, brandFont{};
HBRUSH backgroundBrush{}, surfaceBrush{};
int dpi = 96;
bool copied = false;
constexpr UINT engineMessage = WM_APP + 18;
// Started by Windows at sign-in (--background): no window until the user asks
// for it, and closing the window hides it back to the notification area.
constexpr UINT trayMessage = WM_APP + 19;
// Sent by a second copy of the pad: show this one instead.
constexpr UINT showMessage = WM_APP + 20;
// The setup guide this pad opened by itself, on the account's first run.
constexpr UINT firstRunMessage = WM_APP + 22; // WM_APP + 21 is the updater's and setup's quit message
// A check saved word updates; the LPARAM is their revision.
constexpr UINT wordsMessage = WM_APP + 23;
constexpr UINT_PTR wordsTimer = 5;
constexpr const wchar_t* wordsNote = L"Word fixes are checked at neptype.com about once a day";
constexpr int startWithWindowsID = 311, openPadID = 310, quitID = 312, nepaliDigitsID = 313, rememberAppsID = 314, purnabiramSpaceID = 319, trayRetryTimer = 3;
constexpr int reportID = 305, wrongWordID = 111;
constexpr int voiceSwitchID = 315, practiceID = 316, voiceWordsID = 317, voiceNumbersID = 318;
bool backgroundStart = false, trayShown = false, trayExplain = false, guidePending = false;
int trayAttempts = 0;
UINT taskbarCreated = 0;
NOTIFYICONDATAW trayIcon{};
struct PadMessage { uint64_t generation; neptype::Document document; bool success; };
std::unique_ptr<neptype::PadDocumentWorker> worker;
int64_t savedWords = 0; // the last revision saved while this pad runs
// The engine's All Nepali digits default when the pad's worker has not loaded yet:
// -1 until a background thread has asked the engine.
std::atomic<int> allNepaliDigitsDefault{-1};
std::atomic<bool> askingDigitsDefault{false};
std::shared_ptr<std::atomic<bool>> windowAlive;
uint64_t generation = 0;
int32_t outputMode = 0;
HWND suggestions[neptype::kMaxPadCandidates]{};
HWND tools[6]{};
HWND keyboardSetupLink{}, keyboardSetupInfo{}, wrongWordButton{};
std::unique_ptr<neptype::LocalExperience> local;
std::string shownToken;
std::vector<std::string> shownCandidates;
std::vector<std::string> allCandidates; // the engine's full list for the shown word
bool candidatesReady = false;
neptype::PadCandidateView candidateView;
std::wstring requestedSource;
DWORD requestedStart = 0, requestedEnd = 0;
bool sourceComposing = false, resultComposing = false;
constexpr const wchar_t* suggestionHints[]={L"Choose visible suggestion · Ctrl+1",
    L"Choose visible suggestion · Ctrl+2",L"Choose visible suggestion · Ctrl+3",
    L"Choose visible suggestion · Ctrl+4",L"Choose visible suggestion · Ctrl+5",
    L"Choose visible suggestion · Ctrl+6",L"Choose visible suggestion · Ctrl+7",
    L"Choose visible suggestion · Ctrl+8",L"Choose visible suggestion · Ctrl+9"};
static_assert(std::size(suggestionHints)==neptype::kMaxPadCandidates);
std::string utf8(const std::wstring& value) {
    if(value.empty()) return {};
    int n=WideCharToMultiByte(CP_UTF8,WC_ERR_INVALID_CHARS,value.data(),static_cast<int>(value.size()),nullptr,0,nullptr,nullptr);
    if(n<=0) throw std::runtime_error("Invalid UTF-16");
    std::string out(n,'\0');
    WideCharToMultiByte(CP_UTF8,WC_ERR_INVALID_CHARS,value.data(),static_cast<int>(value.size()),out.data(),n,nullptr,nullptr);
    return out;
}
std::wstring wide(const std::string& value) {
    if(value.empty()) return {};
    int n=MultiByteToWideChar(CP_UTF8,MB_ERR_INVALID_CHARS,value.data(),static_cast<int>(value.size()),nullptr,0);
    if(n<=0) throw std::runtime_error("Invalid UTF-8");
    std::wstring out(n,L'\0');
    MultiByteToWideChar(CP_UTF8,MB_ERR_INVALID_CHARS,value.data(),static_cast<int>(value.size()),out.data(),n);
    return out;
}
std::wstring editorText(HWND editor) {
    int size=GetWindowTextLengthW(editor);
    std::wstring text(size+1,L'\0'); GetWindowTextW(editor,text.data(),size+1); text.resize(size); return text;
}
std::string setting(const wchar_t* name, const std::filesystem::path& fallback) {
    wchar_t buffer[32768]{};
    DWORD n=GetEnvironmentVariableW(name,buffer,32768);
    return utf8(n>0 && n<32768 ? std::wstring(buffer,n) : fallback.wstring());
}
// The registered keyboard's DLL; empty when there is none.
std::filesystem::path registeredKeyboard() {
    HKEY key=nullptr;
    if(RegOpenKeyExW(HKEY_LOCAL_MACHINE,L"SOFTWARE\\Classes\\CLSID\\{B6A68F96-5819-4B7F-8569-A11590D12001}\\InprocServer32",0,KEY_QUERY_VALUE|KEY_WOW64_64KEY,&key)!=ERROR_SUCCESS) return {};
    wchar_t path[32768]{}; DWORD type=0,size=sizeof(path);
    const auto error=RegQueryValueExW(key,nullptr,nullptr,&type,reinterpret_cast<BYTE*>(path),&size); RegCloseKey(key);
    if(error==ERROR_SUCCESS && type==REG_SZ && size>=sizeof(wchar_t) && size<=sizeof(path) && path[std::size(path)-1]==0 && path[0] && GetFileAttributesW(path)!=INVALID_FILE_ATTRIBUTES) return path;
    return {};
}
bool keyboardRegistered() { return !registeredKeyboard().empty(); }
std::unique_ptr<neptype::voice::PracticeWindow> practice;
#ifdef NEPTYPE_PAD_SHORTCUT_TEST
std::filesystem::path testVoiceFolder; // stands for a registered keyboard's folder
UINT testPracticeScale{};                // the practice window as on a screen with this DPI
#endif
std::filesystem::path voiceFolder() {
#ifdef NEPTYPE_PAD_SHORTCUT_TEST
    if(!testVoiceFolder.empty()) return testVoiceFolder;
#endif
    return registeredKeyboard().parent_path();
}
// Whether anything about voice typing is shown. Never in a build without voice typing, which has no voice files.
bool voiceOffered() {
    const auto folder=voiceFolder();
    if(folder.empty() || !neptype::voice::voice_possible(folder)) return false;
    const auto own=neptype::voice::own_identity();
    return own && neptype::voice::may_use_voice(*own);
}
void appendVoiceItems(HMENU menu) {
    namespace voice=neptype::voice;
    if(!voiceOffered()) return;
    const bool on=!voice::switched_off();
    AppendMenuW(menu,MF_STRING|(on?MF_CHECKED:MF_UNCHECKED),voiceSwitchID,voice::text::menu_switch);
    if(on) {
        AppendMenuW(menu,MF_STRING|MF_GRAYED,0,voice::text::settings_text);
        AppendMenuW(menu,MF_STRING,practiceID,voice::text::settings_practice);
        AppendMenuW(menu,MF_STRING|(voice::english_words()?MF_CHECKED:MF_UNCHECKED),voiceWordsID,voice::text::settings_loanwords);
        AppendMenuW(menu,MF_STRING|(voice::digits()?MF_CHECKED:MF_UNCHECKED),voiceNumbersID,voice::text::settings_digits);
    }
    AppendMenuW(menu,MF_SEPARATOR,0,nullptr);
}
void openPractice(HWND window, bool firstRun) {
    if(!voiceOffered() || neptype::voice::switched_off()) return;
    if(!practice) {
        neptype::voice::PracticeWindow::Parts parts;
        parts.owner=window; parts.folder=voiceFolder();
#ifdef NEPTYPE_PAD_SHORTCUT_TEST
        parts.dpi=testPracticeScale;
#endif
        parts.write=[](std::string raw,std::uint32_t flags,std::function<void(std::string)> done){
            if(worker) worker->voice(std::move(raw),flags,std::move(done)); else done(std::move(raw));
        };
        parts.closed=[window]{ if(IsWindowVisible(window)){SetForegroundWindow(window);SetFocus(source);} };
        practice=std::make_unique<neptype::voice::PracticeWindow>(std::move(parts));
    }
    practice->open(firstRun);
}
// Runs the installed helper as this user (no administrator rights needed) to
// put NepType in the account's keyboard list. True when Windows confirms it.
bool addKeyboardForAccount() {
    wchar_t executable[32768]{}; GetModuleFileNameW(nullptr,executable,32768);
    const auto helper=std::filesystem::path(executable).parent_path()/L"NepTypeKeyboardSetup.exe";
    if(!std::filesystem::exists(helper)) return false;
    std::wstring command=L"\""+helper.wstring()+L"\" enable-user";
    STARTUPINFOW startup{sizeof(startup)}; PROCESS_INFORMATION process{};
    if(!CreateProcessW(helper.c_str(),command.data(),nullptr,nullptr,FALSE,CREATE_NO_WINDOW,nullptr,helper.parent_path().c_str(),&startup,&process)) return false;
    DWORD code=1;
    if(WaitForSingleObject(process.hProcess,20000)==WAIT_OBJECT_0) GetExitCodeProcess(process.hProcess,&code);
    CloseHandle(process.hThread); CloseHandle(process.hProcess);
    return code==0;
}
void saveDraft();
void updateDocument(const char* choice);
// Where the pad keeps its draft and learned word choices; empty when Windows gives no folder.
std::filesystem::path stateFolder() {
    wchar_t appData[32768]{};
    const DWORD length=GetEnvironmentVariableW(L"LOCALAPPDATA",appData,32768);
    return length>0&&length<32768?std::filesystem::path(appData)/L"NepType":std::filesystem::path{};
}
// The learned word choices file, read and written on the worker's thread only. It has its
// own copy of the store, which touches no file the window's copy writes.
neptype::PadDocumentWorker::Learning learnedFiles() {
    const auto files=std::make_shared<neptype::LocalExperience>(stateFolder());
    return {[files]{return files->learned();},
            [files](const std::string& table){return files->store_learned(table);},
            [files]{return files->earlier_spellings();},
            [files]{files->forget_earlier_spellings();}};
}
#ifdef NEPTYPE_PAD_SHORTCUT_TEST
std::string testWordsFolder; // stands for the account's own
#endif
std::string wordsFolder() {
#ifdef NEPTYPE_PAD_SHORTCUT_TEST
    return testWordsFolder;
#else
    return neptype::words_folder();
#endif
}
std::string engineLibrary() {
    wchar_t executable[32768]{}; GetModuleFileNameW(nullptr,executable,32768);
    return setting(L"NEPTYPE_ENGINE_LIBRARY",std::filesystem::path(executable).parent_path()/L"NepTypeEngine.dll");
}
void startEngine(HWND window) {
    if(worker) return;
    wchar_t executable[32768]{}; GetModuleFileNameW(nullptr,executable,32768);
    auto directory=std::filesystem::path(executable).parent_path();
    worker=std::make_unique<neptype::PadDocumentWorker>(
        engineLibrary(),
        setting(L"NEPTYPE_DICTIONARY_DIR",directory/L"dictionaries"),
        [window,alive=windowAlive](uint64_t id, neptype::Document doc, bool success) {
            if(!alive->load()) return;
            auto message=new PadMessage{id,std::move(doc),success};
            if(!PostMessageW(window,engineMessage,0,reinterpret_cast<LPARAM>(message))) delete message;
        },
        learnedFiles(),wordsFolder());
}
// Looks for word updates now if a check is due, and again after the wait. Release builds only.
void checkWords(HWND window) {
    if constexpr(neptype::word_updates::kEnabled) {
        SetTimer(window,wordsTimer,neptype::word_updates::kWait,nullptr);
        try { neptype::word_updates::look(window,wordsMessage,engineLibrary(),wordsFolder()); } catch(...) {}
    }
}
// Words stay the same while the engine is loaded. A hidden pad with no text lets it go when newer
// ones were saved, and the next showing starts it again. With text it stays, as the spellings chosen
// there are kept in it.
void dropEngineForNewWords(HWND window) {
    if(!worker || IsWindowVisible(window) || GetWindowTextLengthW(source)>0 || (practice && practice->window())) return;
    const auto used=worker->words_revision();
    const auto digits=worker->digits_default(neptype::kAllNepali);
    if(!used || !digits || *used>=savedWords) return;
    allNepaliDigitsDefault=*digits?1:0; // the notification-area menu goes on showing it
    worker.reset();
}
void addTrayIcon(HWND window) {
    trayIcon={}; trayIcon.cbSize=sizeof(trayIcon); trayIcon.hWnd=window; trayIcon.uID=1;
    trayIcon.uFlags=NIF_ICON|NIF_TIP|NIF_MESSAGE; trayIcon.uCallbackMessage=trayMessage;
    trayIcon.hIcon=LoadIconW(GetModuleHandleW(nullptr),MAKEINTRESOURCEW(101));
    lstrcpynW(trayIcon.szTip,L"NepType",static_cast<int>(std::size(trayIcon.szTip)));
    if(trayExplain) {
        trayIcon.uFlags|=NIF_INFO; trayIcon.dwInfoFlags=NIIF_INFO;
        lstrcpynW(trayIcon.szInfoTitle,L"NepType starts with Windows",static_cast<int>(std::size(trayIcon.szInfoTitle)));
        lstrcpynW(trayIcon.szInfo,L"It stays here to keep the NepType keyboard up to date. Click to open the typing pad; right-click to turn this off.",static_cast<int>(std::size(trayIcon.szInfo)));
    }
    trayShown=Shell_NotifyIconW(NIM_ADD,&trayIcon)!=FALSE;
    if(trayShown) trayExplain=false; // the notice is shown once, not again after an Explorer restart
    // At sign-in the notification area may not be ready yet; try again for a minute.
    if(!trayShown && ++trayAttempts<30) SetTimer(window,trayRetryTimer,2000,nullptr);
}
void showPad(HWND window) {
    if(!worker) { startEngine(window); updateDocument(nullptr); }
    ShowWindow(window,IsIconic(window)?SW_RESTORE:SW_SHOW);
    SetForegroundWindow(window); SetFocus(source);
    if(guidePending) { guidePending=false; PostMessageW(window,firstRunMessage,0,0); }
}
// The voice items of both menus. True when it was one of them.
bool voiceCommand(HWND window, int id) {
    namespace voice=neptype::voice;
    switch(id) {
    case voiceSwitchID: voice::save_choice(voice::kSwitchValue,voice::switched_off()); return true;
    case voiceWordsID: voice::save_choice(voice::kEnglishWordsValue,!voice::english_words()); return true;
    case voiceNumbersID: voice::save_choice(voice::kDigitsValue,!voice::digits()); return true;
    case practiceID: {
        // On the first run the practice screen follows the setup guide by itself.
        const bool guide=guidePending; showPad(window);
        if(!guide) openPractice(window,false);
        return true;
    }
    default: return false;
    }
}
// The word whose suggestions are shown, ready for the form; just the form when there is none.
std::string reportLink() {
    neptype::report::Word word;
    try {
        if(candidateView.ready && candidateView.tokenStart>=0 && !allCandidates.empty()) {
            std::vector<std::wstring> choices;
            for(const auto& choice:allCandidates) choices.push_back(wide(choice));
            const auto shown=neptype::report::shown(candidateView.source,static_cast<size_t>(candidateView.tokenStart),editorText(result),choices);
            word={shownToken,utf8(shown.gave),utf8(shown.sentence),allCandidates};
        }
    } catch(...) { word={}; }
    const auto words=worker?worker->words_revision():std::nullopt;
#ifdef NEPTYPE_DISPLAY_VERSION
    return neptype::report::link(word,outputMode,NEPTYPE_DISPLAY_VERSION,words);
#else
    return neptype::report::link(word,outputMode,"dev",words);
#endif
}
void openReport(HWND window) {
    const auto opened=reinterpret_cast<INT_PTR>(ShellExecuteW(window,L"open",wide(reportLink()).c_str(),nullptr,nullptr,SW_SHOWNORMAL));
    if(opened<=32) MessageBoxW(window,L"Your browser did not open. You can report a wrong word at neptype.com/report.",L"NepType",MB_OK|MB_ICONINFORMATION);
}
// "Nepali digits (१२३)" in `mode` for the menus: the saved choice, else that
// mode's default. The engine is never loaded on this (UI) thread: until the pad's
// worker or a background thread knows the default, the menu shows it off.
bool nepaliDigits(int mode) {
    return neptype::nepali_digits_for(mode,neptype::load_nepali_digits(mode),[](int value) {
        if(worker) if(const auto known=worker->digits_default(value)) return *known;
        if(value!=neptype::kAllNepali) return false;
        if(const int known=allNepaliDigitsDefault.load(); known>=0) return known==1;
        if(!askingDigitsDefault.exchange(true)) {
            std::thread([library=engineLibrary(),words=wordsFolder()] {
                try { neptype::NepaliDigitsDefaults defaults(library,words); allNepaliDigitsDefault=defaults(neptype::kAllNepali)?1:0; }
                catch(...) { askingDigitsDefault=false; }
            }).detach();
        }
        return false;
    });
}
void showTrayMenu(HWND window) {
    HMENU menu=CreatePopupMenu();
    AppendMenuW(menu,MF_STRING,openPadID,L"Open typing pad");
    AppendMenuW(menu,MF_STRING,reportID,L"⚑ Report a wrong word…");
    if(neptype::updater::available()) AppendMenuW(menu,MF_STRING,306,L"Check for updates…");
    AppendMenuW(menu,MF_SEPARATOR,0,nullptr);
    appendVoiceItems(menu);
    appendAppearanceMenu(menu);
    // The tray stands for the keyboard, so the item is the choice of its saved Nepali mode.
    const int keyboardMode=neptype::load_keyboard_mode();
    AppendMenuW(menu,MF_STRING|(nepaliDigits(keyboardMode)?MF_CHECKED:MF_UNCHECKED),nepaliDigitsID,neptype::kNepaliDigitsLabel);
    const bool purnabiramSpace=neptype::load_purnabiram_space();
    AppendMenuW(menu,MF_STRING|(purnabiramSpace?MF_CHECKED:MF_UNCHECKED),purnabiramSpaceID,neptype::kPurnabiramSpaceLabel);
    // As in the Mac input menu: English is per app, and keeping it across restarts is opt-in.
    const bool rememberApps=neptype::remember_apps();
    AppendMenuW(menu,MF_STRING|(rememberApps?MF_CHECKED:MF_UNCHECKED),rememberAppsID,neptype::kRememberAppsLabel);
    AppendMenuW(menu,MF_STRING|MF_GRAYED,0,neptype::kRememberAppsNote);
    AppendMenuW(menu,MF_STRING|(neptype::startup::enabled()?MF_CHECKED:MF_UNCHECKED),startWithWindowsID,L"Start with Windows");
    AppendMenuW(menu,MF_SEPARATOR,0,nullptr);
    const auto shortcuts=neptype::shortcuts_hint();
    AppendMenuW(menu,MF_STRING|MF_GRAYED,0,shortcuts.c_str());
    AppendMenuW(menu,MF_SEPARATOR,0,nullptr);
    AppendMenuW(menu,MF_STRING,quitID,L"Quit NepType");
    SetMenuDefaultItem(menu,openPadID,FALSE);
    POINT at{}; GetCursorPos(&at);
    SetForegroundWindow(window); // lets the menu close when the user clicks elsewhere
    const UINT choice=TrackPopupMenu(menu,TPM_RETURNCMD|TPM_RIGHTBUTTON|TPM_BOTTOMALIGN,at.x,at.y,0,window,nullptr);
    PostMessageW(window,WM_NULL,0,0);
    DestroyMenu(menu);
    if(choice==nepaliDigitsID) { neptype::save_nepali_digits(keyboardMode,!nepaliDigits(keyboardMode)); updateDocument(nullptr); }
    else if(choice==purnabiramSpaceID) { neptype::save_purnabiram_space(!purnabiramSpace); updateDocument(nullptr); }
    else if(choice==rememberAppsID) neptype::set_remember_apps(!rememberApps);
    else if(choice) PostMessageW(window,WM_COMMAND,choice,0);
}
void updateDocument(const char* choice=nullptr) {
    if(!worker) return;
    try {
        auto text=editorText(source);
        DWORD start=0, end=0; SendMessageW(source,EM_GETSEL,reinterpret_cast<WPARAM>(&start),reinterpret_cast<LPARAM>(&end));
        ++generation; copied=false;
        candidateView.ready=false; shownCandidates.clear(); candidatesReady=false;
        requestedSource=text; requestedStart=start; requestedEnd=end;
        for(auto button:suggestions) EnableWindow(button,FALSE);
        EnableWindow(copyButton,FALSE);
        worker->submit(generation,utf8(text),outputMode,static_cast<int32_t>(end),choice,"{}",neptype::load_nepali_digits(outputMode),neptype::load_purnabiram_space());
        SetTimer(GetParent(source),2,400,nullptr);
    } catch(...) { SetWindowTextW(statusLabel,L"Shared engine rejected text"); }
}
void chooseCandidate(size_t index) {
    DWORD start=0, end=0;
    SendMessageW(source,EM_GETSEL,reinterpret_cast<WPARAM>(&start),reinterpret_cast<LPARAM>(&end));
    if(sourceComposing || resultComposing || index>=std::size(suggestions) || index>=shownCandidates.size()
        || !IsWindowEnabled(suggestions[index])
        || !candidateView.matches(generation,editorText(source),start,end)) return;
    const auto choice=shownCandidates[index]; // updateDocument invalidates the displayed row.
    if(local && worker) worker->picked(shownToken,choice,outputMode);
    updateDocument(choice.c_str());
}
LRESULT CALLBACK EditorProc(HWND editor, UINT message, WPARAM wParam, LPARAM lParam,
                            UINT_PTR, DWORD_PTR) {
    bool& composing=editor==source ? sourceComposing : resultComposing;
    if(message==WM_IME_STARTCOMPOSITION) composing=true;
    if(message==WM_IME_ENDCOMPOSITION) composing=false;
    const LRESULT result=DefSubclassProc(editor,message,wParam,lParam);
    if(message==WM_GETDLGCODE && lParam) {
        const auto* event=reinterpret_cast<const MSG*>(lParam);
        // Rich Edit claims Tab but then ignores it here. Let IsDialogMessage move focus
        // with it; consumeInputTab has already taken the Tab that types in the Roman input.
        if(event->message==WM_KEYDOWN && event->wParam==VK_TAB)
            return result & ~static_cast<LRESULT>(DLGC_WANTTAB|DLGC_WANTALLKEYS|DLGC_WANTMESSAGE);
    }
    return result;
}
bool consumeCandidateShortcut(const MSG& message) {
    if(message.message!=WM_KEYDOWN || (message.hwnd!=source && message.hwnd!=result)
        || GetFocus()!=message.hwnd || !(GetKeyState(VK_CONTROL)&0x8000)
        || (GetKeyState(VK_MENU)&0x8000) || (GetKeyState(VK_SHIFT)&0x8000)
        || (GetKeyState(VK_LWIN)&0x8000) || (GetKeyState(VK_RWIN)&0x8000)) return false;
    const auto key=message.wParam;
    const int index=key>='1' && key<='9' ? static_cast<int>(key-'1')
        : key>=VK_NUMPAD1 && key<=VK_NUMPAD9 ? static_cast<int>(key-VK_NUMPAD1) : -1;
    if(index<0) return false;
    // Reserve these pad commands even when unavailable. Do not let Rich Edit
    // interpret Ctrl+1/2 as paragraph formatting, or repeat a held selection.
    if(!(message.lParam&(1LL<<30))) chooseCandidate(static_cast<size_t>(index));
    return true;
}
// Plain Tab types a tab in the Roman input, as one undoable edit. The Nepali
// output is read-only, so Tab moves on from it; Shift+Tab moves back from either.
bool consumeInputTab(const MSG& message) {
    if(message.message!=WM_KEYDOWN || message.wParam!=VK_TAB || message.hwnd!=source
        || GetFocus()!=source || sourceComposing) return false;
    for(const int modifier:{VK_CONTROL,VK_MENU,VK_SHIFT,VK_LWIN,VK_RWIN})
        if(GetKeyState(modifier)&0x8000) return false;
    SendMessageW(source,EM_REPLACESEL,TRUE,reinterpret_cast<LPARAM>(L"\t"));
    return true;
}
// Tab types a tab in the Roman input, so F6 is the direct keyboard way to the
// appearance control. F6 there goes back to the Roman input, as Escape does.
bool consumeAppearanceShortcut(HWND window, const MSG& message) {
    if(message.message!=WM_KEYDOWN || message.wParam!=VK_F6 || !IsChild(window,message.hwnd)
        || !appearanceControl || !appearanceControl->hwnd()) return false;
    for(const int modifier:{VK_CONTROL,VK_MENU,VK_SHIFT,VK_LWIN,VK_RWIN})
        if(GetKeyState(modifier)&0x8000) return false;
    if(!(message.lParam&(1LL<<30))) SetFocus(appearanceControl->focused()?source:appearanceControl->hwnd());
    return true;
}
void dispatchPadMessage(HWND window, MSG& message) {
    if(practice && practice->handles(message)) return;
    if(!consumeCandidateShortcut(message) && !consumeAppearanceShortcut(window,message) && !consumeInputTab(message)
        && !IsDialogMessageW(window,&message)) {
        TranslateMessage(&message); DispatchMessageW(&message);
    }
}
int px(int value) { return MulDiv(value, dpi, 96); }
HFONT font(int size, const wchar_t* family) {
    return CreateFontW(-px(size),0,0,0,FW_NORMAL,FALSE,FALSE,FALSE,DEFAULT_CHARSET,
                       OUT_DEFAULT_PRECIS,CLIP_DEFAULT_PRECIS,CLEARTYPE_QUALITY,DEFAULT_PITCH,family);
}
RECT sourceRect{}, resultRect{};
void place(HWND control, int x, int y, int width, int height) {
    MoveWindow(control,px(x),px(y),px(width),px(height),TRUE);
}
std::wstring suggestionTitle(const std::string& value, size_t index) {
    return wide(value)+L"  Ctrl+"+std::to_wstring(index+1);
}
// Fills the suggestion row as far as its width allows (up to Ctrl+9), each
// button sized to its word. `width` is the client width in 96-DPI units.
void layoutSuggestions(int width) {
    const int available=width-32, spacing=6, padding=24;
    std::vector<int> widths;
    if(candidatesReady) {
        HDC dc=GetDC(suggestions[0]);
        const auto previous=SelectObject(dc,smallFont);
        for(const auto& value:allCandidates) {
            // Measure with the widest shortcut so a choice never grows when it moves.
            const auto title=suggestionTitle(value,8);
            SIZE size{}; GetTextExtentPoint32W(dc,title.c_str(),static_cast<int>(title.size()),&size);
            widths.push_back(MulDiv(size.cx,96,dpi)+padding);
        }
        SelectObject(dc,previous); ReleaseDC(suggestions[0],dc);
        shownCandidates=neptype::visible_pad_candidates(allCandidates,shownToken,widths,available,spacing);
    }
    int x=16;
    for(size_t i=0;i<std::size(suggestions);++i) {
        const bool present=candidatesReady && i<shownCandidates.size();
        if(!present) {
            SetWindowTextW(suggestions[i],L""); EnableWindow(suggestions[i],FALSE);
            ShowWindow(suggestions[i],i==0?SW_SHOW:SW_HIDE); // keep one placeholder for focus order
            if(i==0) place(suggestions[0],16,256,std::min(available,160),34);
            continue;
        }
        const auto at=std::find(allCandidates.begin(),allCandidates.end(),shownCandidates[i]);
        const int buttonWidth=std::min(available-(x-16),widths[static_cast<size_t>(at-allCandidates.begin())]);
        SetWindowTextW(suggestions[i],suggestionTitle(shownCandidates[i],i).c_str());
        EnableWindow(suggestions[i],TRUE); ShowWindow(suggestions[i],SW_SHOW);
        place(suggestions[i],x,256,buttonWidth,34);
        x+=buttonWidth+spacing;
    }
}
void layout(HWND window) {
    RECT client{}; GetClientRect(window,&client);
    const int width = MulDiv(client.right,96,dpi), height = MulDiv(client.bottom,96,dpi);
    sourceRect = {px(16),px(136),px(width-16),px(244)};
    resultRect = {px(16),px(302),px(width-16),px(height-46)};
    place(sourceLabel,28,136,width-110,36);
    place(resultLabel,28,302,width-226,36);
    place(statusLabel,18,height-34,width-34,22);
    place(source,28,178,width-56,54);
    place(result,28,344,width-56,std::max(52,height-402));
    place(clearButton,width-70,138,44,32);
    place(copyButton,width-66,304,36,32);
    place(wrongWordButton,width-186,304,112,32);
    // Header order mirrors the Mac pad: typing mode first, then appearance, then actions.
    // Future spec idea: on desktop the appearance switcher could live only in settings/menus;
    // the header is dense (mode + appearance + save/help above the setup row) and mobile is
    // the place where a one-tap theme switch matters most.
    place(mixedButton,width-365,16,86,28);
    place(nepaliButton,width-279,16,76,28);
    if(appearanceControl && appearanceControl->hwnd()) appearanceControl->place(px(width-199),px(10),px(108),px(36),dpi);
    place(tools[2],width-84,12,30,36);
    place(helpButton,width-46,12,30,36);
    layoutSuggestions(width);
    const int actionWidth=(width-32)/3;
    place(tools[0],16,54,actionWidth-3,28);
    place(tools[1],16+actionWidth,54,actionWidth-3,28);
    place(tools[3],16+2*actionWidth,54,actionWidth-3,28);
    place(keyboardSetupLink,16,88,width-76,30);
    place(keyboardSetupInfo,width-50,88,34,30);
    InvalidateRect(window,nullptr,FALSE);
}
void text(HDC dc, const wchar_t* value, RECT rect, HFONT type, COLORREF color, UINT align=DT_LEFT) {
    const auto previous = SelectObject(dc,type);
    SetTextColor(dc,color); SetBkMode(dc,TRANSPARENT);
    DrawTextW(dc,value,-1,&rect,align|DT_VCENTER|DT_SINGLELINE|DT_END_ELLIPSIS);
    SelectObject(dc,previous);
}
void panel(HDC dc, RECT rect) {
    const auto pen = CreatePen(PS_SOLID,1,line);
    const auto oldPen = SelectObject(dc,pen), oldBrush = SelectObject(dc,surfaceBrush);
    RoundRect(dc,rect.left,rect.top,rect.right,rect.bottom,px(18),px(18));
    MoveToEx(dc,rect.left+1,rect.top+px(36),nullptr);
    LineTo(dc,rect.right-1,rect.top+px(36));
    SelectObject(dc,oldBrush); SelectObject(dc,oldPen); DeleteObject(pen);
}
HWND control(HWND parent, const wchar_t* kind, const wchar_t* title, DWORD style, int id) {
    return CreateWindowExW(0,kind,title,WS_CHILD|WS_VISIBLE|style,0,0,0,0,parent,
                          reinterpret_cast<HMENU>(static_cast<INT_PTR>(id)),GetModuleHandleW(nullptr),nullptr);
}
void configureEditor(HWND editor, HFONT type) {
    SendMessageW(editor,WM_SETFONT,reinterpret_cast<WPARAM>(type),TRUE);
    SendMessageW(editor,EM_SETTEXTMODE,TM_PLAINTEXT,0);
    SendMessageW(editor,EM_SETBKGNDCOLOR,0,surface);
    CHARFORMAT2W format{}; format.cbSize=sizeof(format); format.dwMask=CFM_COLOR; format.crTextColor=ink;
    SendMessageW(editor,EM_SETCHARFORMAT,SCF_ALL,reinterpret_cast<LPARAM>(&format));
    SendMessageW(editor,EM_SETLIMITTEXT,1024*1024,0);
}
void rebuildBrushes() {
    if(backgroundBrush) DeleteObject(backgroundBrush);
    if(surfaceBrush) DeleteObject(surfaceBrush);
    backgroundBrush=CreateSolidBrush(background);
    surfaceBrush=CreateSolidBrush(surface);
}
void applyPaletteColors(const neptype::appearance::Palette& palette) {
    background=palette.background; surface=palette.surface;
    ink=palette.ink; muted=palette.muted; line=palette.line; silver=palette.accent;
}
void applyTitleBar(HWND window) {
    if(!window) return;
    const BOOL dark=appearanceState.palette.is_dark && !appearanceState.palette.high_contrast;
    if(FAILED(DwmSetWindowAttribute(window,20,&dark,sizeof(dark))))
        DwmSetWindowAttribute(window,19,&dark,sizeof(dark));
    const DWORD corners=2; // DWMWCP_ROUND on Windows 11
    DwmSetWindowAttribute(window,33,&corners,sizeof(corners));
}
void drawAppLogo(HDC dc,int x,int y,int size) {
    neptype::appearance::ui::ensure_gdiplus();
    HICON icon=static_cast<HICON>(LoadImageW(GetModuleHandleW(nullptr),MAKEINTRESOURCEW(101),IMAGE_ICON,size,size,LR_DEFAULTCOLOR));
    if(!icon) return;
    std::unique_ptr<Gdiplus::Bitmap> bitmap(Gdiplus::Bitmap::FromHICON(icon));
    DestroyIcon(icon);
    if(!bitmap || bitmap->GetLastStatus()!=Gdiplus::Ok) return;
    Gdiplus::Graphics graphics(dc);
    graphics.SetSmoothingMode(Gdiplus::SmoothingModeAntiAlias);
    graphics.SetInterpolationMode(Gdiplus::InterpolationModeHighQualityBicubic);
    graphics.SetPixelOffsetMode(Gdiplus::PixelOffsetModeHalf);
    const float w=static_cast<float>(size), h=static_cast<float>(size), d=w*0.44f;
    Gdiplus::GraphicsPath clip;
    clip.AddArc(static_cast<float>(x),static_cast<float>(y),d,d,180,90);
    clip.AddArc(static_cast<float>(x)+w-d,static_cast<float>(y),d,d,270,90);
    clip.AddArc(static_cast<float>(x)+w-d,static_cast<float>(y)+h-d,d,d,0,90);
    clip.AddArc(static_cast<float>(x),static_cast<float>(y)+h-d,d,d,90,90);
    clip.CloseFigure();
    const auto state=graphics.Save();
    graphics.SetClip(&clip);
    graphics.DrawImage(bitmap.get(),static_cast<float>(x),static_cast<float>(y),w,h);
    graphics.Restore(state);
}
void applyEditorTheme(HWND editor) {
    if(!editor) return;
    DWORD start=0, end=0;
    SendMessageW(editor,EM_GETSEL,reinterpret_cast<WPARAM>(&start),reinterpret_cast<LPARAM>(&end));
    const int first=static_cast<int>(SendMessageW(editor,EM_GETFIRSTVISIBLELINE,0,0));
    SendMessageW(editor,EM_SETBKGNDCOLOR,0,surface);
    CHARFORMAT2W format{}; format.cbSize=sizeof(format); format.dwMask=CFM_COLOR; format.crTextColor=ink;
    SendMessageW(editor,EM_SETCHARFORMAT,SCF_ALL,reinterpret_cast<LPARAM>(&format));
    SendMessageW(editor,EM_SETSEL,start,end);
    const int now=static_cast<int>(SendMessageW(editor,EM_GETFIRSTVISIBLELINE,0,0));
    if(first!=now) SendMessageW(editor,EM_LINESCROLL,0,first-now);
    InvalidateRect(editor,nullptr,TRUE);
}
void appendAppearanceMenu(HMENU menu) {
    HMENU sub=CreatePopupMenu();
    const std::wstring systemLabel=std::wstring(L"System (")+(appearanceState.system_dark?L"dark":L"light")+L" now)";
    AppendMenuW(sub,MF_STRING,appearanceSystemID,systemLabel.c_str());
    AppendMenuW(sub,MF_STRING,appearanceLightID,L"Light");
    AppendMenuW(sub,MF_STRING,appearanceDarkID,L"Dark");
    const UINT selected=appearanceState.preference==neptype::appearance::Preference::light?appearanceLightID
        :appearanceState.preference==neptype::appearance::Preference::dark?appearanceDarkID:appearanceSystemID;
    CheckMenuRadioItem(sub,appearanceSystemID,appearanceDarkID,selected,MF_BYCOMMAND);
    AppendMenuW(menu,MF_POPUP,reinterpret_cast<UINT_PTR>(sub),L"Appearance");
}
void notifyPracticeAppearance() {
    if(practice && practice->window()) PostMessageW(practice->window(),WM_THEMECHANGED,0,0);
    if(HWND indicator=FindWindowW(L"NepTypeVoiceIndicator",nullptr)) PostMessageW(indicator,WM_SETTINGCHANGE,0,0);
}
constexpr UINT_PTR appearanceFadeTimer=4;
struct AppearanceFade {
    HWND window=nullptr, wash=nullptr;
    HBITMAP bitmap=nullptr;
    COLORREF washColour=0;
    int width=0, height=0;
    ULONGLONG started=0;
};
AppearanceFade appearanceFade;
neptype::appearance::ui::AmbientCache appearanceAmbient;
void cancelAppearanceFade(HWND owner) {
    if(appearanceFade.wash) { HWND wash=appearanceFade.wash; appearanceFade.wash=nullptr; DestroyWindow(wash); }
    if(appearanceFade.window) { HWND overlay=appearanceFade.window; appearanceFade.window=nullptr; DestroyWindow(overlay); }
    if(appearanceFade.bitmap) { DeleteObject(appearanceFade.bitmap); appearanceFade.bitmap=nullptr; }
    appearanceFade.width=appearanceFade.height=0;
    if(owner) KillTimer(owner,appearanceFadeTimer);
}
LRESULT CALLBACK appearanceFadeProc(HWND overlay, UINT message, WPARAM wParam, LPARAM lParam) {
    switch(message) {
    case WM_NCDESTROY:
        if(appearanceFade.window==overlay) appearanceFade.window=nullptr;
        return 0;
    case WM_ERASEBKGND: return 1;
    case WM_MOUSEACTIVATE: return MA_NOACTIVATE;
    case WM_NCHITTEST: return HTTRANSPARENT;
    case WM_PAINT: {
        PAINTSTRUCT paint{}; HDC dc=BeginPaint(overlay,&paint);
        if(appearanceFade.bitmap) {
            HDC memory=CreateCompatibleDC(dc);
            if(memory) {
                HGDIOBJ old=SelectObject(memory,appearanceFade.bitmap);
                BitBlt(dc,0,0,appearanceFade.width,appearanceFade.height,memory,0,0,SRCCOPY);
                SelectObject(memory,old); DeleteDC(memory);
            }
        }
        EndPaint(overlay,&paint); return 0;
    }
    default: return DefWindowProcW(overlay,message,wParam,lParam);
    }
}
LRESULT CALLBACK appearanceWashProc(HWND wash, UINT message, WPARAM wParam, LPARAM lParam) {
    switch(message) {
    case WM_NCDESTROY:
        if(appearanceFade.wash==wash) appearanceFade.wash=nullptr;
        return 0;
    case WM_ERASEBKGND: return 1;
    case WM_MOUSEACTIVATE: return MA_NOACTIVATE;
    case WM_NCHITTEST: return HTTRANSPARENT;
    case WM_PAINT: {
        PAINTSTRUCT paint{}; HDC dc=BeginPaint(wash,&paint);
        RECT area{}; GetClientRect(wash,&area);
        const HBRUSH brush=CreateSolidBrush(appearanceFade.washColour);
        if(brush) { FillRect(dc,&area,brush); DeleteObject(brush); }
        EndPaint(wash,&paint); return 0;
    }
    default: return DefWindowProcW(wash,message,wParam,lParam);
    }
}
HBITMAP captureAppearanceSnapshot(HWND window, int width, int height) {
    HDC screen=GetDC(nullptr);
    if(!screen) return nullptr;
    BITMAPINFO info{}; info.bmiHeader.biSize=sizeof(BITMAPINFOHEADER);
    info.bmiHeader.biWidth=width; info.bmiHeader.biHeight=-height;
    info.bmiHeader.biPlanes=1; info.bmiHeader.biBitCount=32; info.bmiHeader.biCompression=BI_RGB;
    void* bits=nullptr;
    HBITMAP bitmap=CreateDIBSection(screen,&info,DIB_RGB_COLORS,&bits,nullptr,0);
    if(!bitmap) { ReleaseDC(nullptr,screen); return nullptr; }
    HDC memory=CreateCompatibleDC(screen);
    if(!memory) { DeleteObject(bitmap); ReleaseDC(nullptr,screen); return nullptr; }
    const HGDIOBJ old=SelectObject(memory,bitmap);
    POINT origin{0,0}; ClientToScreen(window,&origin);
    const bool copied=BitBlt(memory,0,0,width,height,screen,origin.x,origin.y,SRCCOPY|CAPTUREBLT)!=FALSE;
    GdiFlush();
    SelectObject(memory,old); DeleteDC(memory); ReleaseDC(nullptr,screen);
    if(!copied) { DeleteObject(bitmap); return nullptr; }
    return bitmap;
}
void applyFadeHole(HWND overlay, POINT origin, int width, int height) {
    if(!overlay) return;
    HRGN region=CreateRectRgn(0,0,width,height);
    if(!region) return;
    if(appearanceControl && appearanceControl->hwnd() && IsWindowVisible(appearanceControl->hwnd())) {
        RECT controlRect{}; GetWindowRect(appearanceControl->hwnd(),&controlRect);
        const RECT outer{0,0,width,height};
        const RECT hole{controlRect.left-origin.x,controlRect.top-origin.y,controlRect.right-origin.x,controlRect.bottom-origin.y};
        RECT clipped{};
        if(IntersectRect(&clipped,&outer,&hole)) {
            HRGN holeRegion=CreateRectRgn(clipped.left,clipped.top,clipped.right,clipped.bottom);
            if(holeRegion) { CombineRgn(region,region,holeRegion,RGN_DIFF); DeleteObject(holeRegion); }
        }
    }
    if(!SetWindowRgn(overlay,region,TRUE)) DeleteObject(region);
}
void startAppearanceFade(HWND window, bool towardLight) {
    if(!window || !IsWindowVisible(window) || IsIconic(window)) return;
    if(!neptype::appearance::animations_enabled()) return;
    if(GetForegroundWindow()!=window) return; // screen capture needs the pad unobscured
    cancelAppearanceFade(window);
    RedrawWindow(window,nullptr,nullptr,RDW_UPDATENOW|RDW_ALLCHILDREN);
    RECT client{}; GetClientRect(window,&client);
    const int width=client.right, height=client.bottom; if(width<=0 || height<=0) return;
    const HBITMAP bitmap=captureAppearanceSnapshot(window,width,height);
    if(!bitmap) return;
    static const ATOM fadeAtom=[] {
        WNDCLASSEXW type{}; type.cbSize=sizeof(type); type.lpfnWndProc=appearanceFadeProc;
        type.hInstance=GetModuleHandleW(nullptr); type.lpszClassName=L"NepTypeAppearanceFade";
        type.hCursor=LoadCursorW(nullptr,IDC_ARROW); return RegisterClassExW(&type);
    }();
    static const ATOM washAtom=[] {
        WNDCLASSEXW type{}; type.cbSize=sizeof(type); type.lpfnWndProc=appearanceWashProc;
        type.hInstance=GetModuleHandleW(nullptr); type.lpszClassName=L"NepTypeAppearanceWash";
        type.hCursor=LoadCursorW(nullptr,IDC_ARROW); return RegisterClassExW(&type);
    }();
    if(!fadeAtom || !washAtom) { DeleteObject(bitmap); return; }
    POINT origin{0,0}; ClientToScreen(window,&origin);
    const DWORD ex=WS_EX_LAYERED|WS_EX_TRANSPARENT|WS_EX_NOACTIVATE|WS_EX_TOOLWINDOW;
    HWND overlay=CreateWindowExW(ex,L"NepTypeAppearanceFade",L"",WS_POPUP,origin.x,origin.y,width,height,window,nullptr,GetModuleHandleW(nullptr),nullptr);
    HWND wash=overlay?CreateWindowExW(ex,L"NepTypeAppearanceWash",L"",WS_POPUP,origin.x,origin.y,width,height,window,nullptr,GetModuleHandleW(nullptr),nullptr):nullptr;
    if(!overlay || !wash) {
        if(wash) DestroyWindow(wash); if(overlay) DestroyWindow(overlay);
        DeleteObject(bitmap); return;
    }
    appearanceFade.window=overlay; appearanceFade.wash=wash; appearanceFade.bitmap=bitmap;
    appearanceFade.washColour=towardLight?RGB(255,196,92):RGB(190,210,255);
    appearanceFade.width=width; appearanceFade.height=height; appearanceFade.started=GetTickCount64();
    applyFadeHole(overlay,origin,width,height);
    applyFadeHole(wash,origin,width,height);
    SetLayeredWindowAttributes(overlay,0,255,LWA_ALPHA);
    SetLayeredWindowAttributes(wash,0,60,LWA_ALPHA);
    ShowWindow(overlay,SW_SHOWNOACTIVATE);
    ShowWindow(wash,SW_SHOWNOACTIVATE);
    SetWindowPos(overlay,HWND_TOP,origin.x,origin.y,width,height,SWP_NOACTIVATE|SWP_SHOWWINDOW);
    SetWindowPos(wash,HWND_TOP,origin.x,origin.y,width,height,SWP_NOACTIVATE|SWP_SHOWWINDOW);
    SetTimer(window,appearanceFadeTimer,15,nullptr);
}
void stepAppearanceFade(HWND owner) {
    if(!appearanceFade.window) { KillTimer(owner,appearanceFadeTimer); return; }
    if(!neptype::appearance::animations_enabled()) { cancelAppearanceFade(owner); return; }
    const double t=std::clamp(static_cast<double>(GetTickCount64()-appearanceFade.started)/600.0,0.0,1.0);
    if(t>=1.0) { cancelAppearanceFade(owner); return; }
    const double eased=1.0-std::pow(1.0-t,3.0);
    const int alpha=static_cast<int>(std::lround(255.0*(1.0-eased)));
    SetLayeredWindowAttributes(appearanceFade.window,0,static_cast<BYTE>(std::max(0,alpha)),LWA_ALPHA);
    if(appearanceFade.wash) {
        const double wash_t=std::clamp(t*2.2,0.0,1.0);
        const int washAlpha=static_cast<int>(std::lround(60.0*(1.0-wash_t)*(1.0-wash_t)));
        if(washAlpha<=0) { HWND wash=appearanceFade.wash; appearanceFade.wash=nullptr; DestroyWindow(wash); }
        else SetLayeredWindowAttributes(appearanceFade.wash,0,static_cast<BYTE>(washAlpha),LWA_ALPHA);
    }
}
void refreshAppearance(HWND window, bool animate) {
    using namespace neptype::appearance;
    const State previous=appearanceState;
    const bool had=appearanceLoaded;
    const State next=load_state(stateFolder());
    const bool paletteChanged=!had || previous.palette!=next.palette;
    const bool changed=paletteChanged || previous.preference!=next.preference || previous.dark!=next.dark || previous.system_dark!=next.system_dark;
    if(!changed) return;
    const bool resolvedChanged=had && previous.dark!=next.dark && !previous.palette.high_contrast && !next.palette.high_contrast;
    if(animate && resolvedChanged && window) startAppearanceFade(window,!next.dark);
    appearanceState=next;
    appearanceLoaded=true;
    applyPaletteColors(appearanceState.palette);
    if(paletteChanged) rebuildBrushes();
    if(!window) return;
    applyTitleBar(window);
    if(paletteChanged) {
        applyingEditorTheme=true;
        applyEditorTheme(source);
        applyEditorTheme(result);
        applyingEditorTheme=false;
        notifyPracticeAppearance();
    }
    if(appearanceControl) appearanceControl->set_state(appearanceState.preference,appearanceState.dark,appearanceState.system_dark,
        appearanceState.palette.high_contrast,appearanceState.palette,animate && had && previous.palette.high_contrast==appearanceState.palette.high_contrast);
    if(source || result) {
        InvalidateRect(window,nullptr,FALSE);
        RedrawWindow(window,nullptr,nullptr,RDW_INVALIDATE|RDW_ALLCHILDREN|RDW_UPDATENOW);
    }
}
bool chooseAppearance(neptype::appearance::Preference preference, HWND window, bool animate) {
    if(preference==appearanceState.preference) return true;
    if(!neptype::appearance::write_preference(stateFolder(),preference)) return false;
    refreshAppearance(window,animate);
    return true;
}
void addTip(HWND parent, HWND target, const wchar_t* label) {
    HWND tooltip = CreateWindowExW(WS_EX_TOPMOST,TOOLTIPS_CLASSW,nullptr,WS_POPUP|TTS_ALWAYSTIP,
                                  CW_USEDEFAULT,CW_USEDEFAULT,CW_USEDEFAULT,CW_USEDEFAULT,parent,nullptr,nullptr,nullptr);
    TOOLINFOW info{}; info.cbSize=sizeof(info); info.hwnd=parent;
    info.uFlags=TTF_IDISHWND|TTF_SUBCLASS; info.uId=reinterpret_cast<UINT_PTR>(target);
    info.lpszText=const_cast<wchar_t*>(label);
    SendMessageW(tooltip,TTM_ADDTOOLW,0,reinterpret_cast<LPARAM>(&info));
}
void copyOutput(HWND window) {
    const int length=GetWindowTextLengthW(result);
    if(length==0) return;
    std::wstring value(static_cast<size_t>(length)+1,L'\0');
    GetWindowTextW(result,value.data(),length+1);
    const SIZE_T bytes=(static_cast<SIZE_T>(length)+1)*sizeof(wchar_t);
    HGLOBAL memory=GlobalAlloc(GMEM_MOVEABLE,bytes);
    if(!memory) return;
    void* buffer=GlobalLock(memory);
    if(!buffer) { GlobalFree(memory); return; }
    std::memcpy(buffer,value.c_str(),bytes); GlobalUnlock(memory);
    if(!OpenClipboard(window)) { GlobalFree(memory); return; }
    bool success=false;
    if(EmptyClipboard()) success=SetClipboardData(CF_UNICODETEXT,memory)!=nullptr;
    CloseClipboard();
    if(!success) { GlobalFree(memory); return; }
    copied=true; InvalidateRect(copyButton,nullptr,TRUE); SetTimer(window,1,1800,nullptr);
}
void saveDraft() {
    if(local){local->source=utf8(editorText(source));local->mode=outputMode;local->save();}
}
LRESULT CALLBACK WindowProc(HWND window, UINT message, WPARAM wParam, LPARAM lParam) {
    // Explorer restarted: put the notification-area icon back.
    if(taskbarCreated && message==taskbarCreated && backgroundStart) { addTrayIcon(window); return 0; }
    switch(message) {
    case WM_CREATE: {
        refreshAppearance(window,false);
        sourceLabel=control(window,L"STATIC",L"Roman input",SS_CENTERIMAGE,108);
        source=control(window,MSFTEDIT_CLASS,L"",WS_TABSTOP|ES_MULTILINE|ES_AUTOVSCROLL|ES_WANTRETURN|WS_VSCROLL,inputID);
        resultLabel=control(window,L"STATIC",L"नेपाली",SS_CENTERIMAGE,109);
        result=control(window,MSFTEDIT_CLASS,L"",WS_TABSTOP|ES_MULTILINE|ES_READONLY|ES_AUTOVSCROLL|WS_VSCROLL,outputID);
        if(!source || !result) return -1;
        if(!SetWindowSubclass(source,EditorProc,1,0) || !SetWindowSubclass(result,EditorProc,1,0)) return -1;
        configureEditor(source,inputFont); configureEditor(result,outputFont);
        statusLabel=control(window,L"STATIC",L"Loading shared offline engine…",SS_CENTERIMAGE,110);
        for(auto label:{sourceLabel,resultLabel,statusLabel}) SendMessageW(label,WM_SETFONT,reinterpret_cast<WPARAM>(smallFont),TRUE);
        clearButton=control(window,L"BUTTON",L"Clear",WS_TABSTOP|BS_OWNERDRAW,clearID);
        copyButton=control(window,L"BUTTON",L"Copy text",WS_TABSTOP|BS_OWNERDRAW,copyID);
        wrongWordButton=control(window,L"BUTTON",L"⚑ Wrong word?",WS_TABSTOP|BS_OWNERDRAW,wrongWordID);
        mixedButton=control(window,L"BUTTON",L"Nepali + EN",BS_OWNERDRAW,mixedID);
        nepaliButton=control(window,L"BUTTON",L"All Nepali",BS_OWNERDRAW,nepaliID);
        helpButton=control(window,L"BUTTON",L"?",WS_TABSTOP|BS_OWNERDRAW,helpID);
        appearanceControl=std::make_unique<neptype::appearance::ui::SegmentedControl>();
        appearanceControl->on_select=[window](neptype::appearance::Preference preference){ chooseAppearance(preference,window,true); };
        appearanceControl->on_escape=[window]{ SetFocus(source); };
        if(!appearanceControl->create(window,appearanceControlID)) return -1;
        addTip(window,appearanceControl->hwnd(),L"Appearance (F6)");
        appearanceControl->on_paint_background=[window](HDC dc,const RECT& local) {
            RECT parentClient{}; GetClientRect(window,&parentClient);
            POINT origin{0,0}; MapWindowPoints(appearanceControl->hwnd(),window,&origin,1);
            appearanceAmbient.draw(dc,appearanceState.palette,parentClient.right,parentClient.bottom,origin,&local);
        };
        appearanceControl->set_state(appearanceState.preference,appearanceState.dark,appearanceState.system_dark,appearanceState.palette.high_contrast,appearanceState.palette,false);
        EnableWindow(copyButton,FALSE);
        for(int i=0;i<static_cast<int>(std::size(suggestions));++i) {
            suggestions[i]=control(window,L"BUTTON",L"",WS_TABSTOP|BS_OWNERDRAW,201+i);
            EnableWindow(suggestions[i],FALSE);
            addTip(window,suggestions[i],suggestionHints[i]);
        }
        const wchar_t* titles[]={L"Keyboard setup",L"Try typing",L"↗",L"More",L"",L""};
        for(int i=0;i<4;++i){tools[i]=control(window,L"BUTTON",titles[i],WS_TABSTOP|BS_OWNERDRAW,301+i);SendMessageW(tools[i],WM_SETFONT,reinterpret_cast<WPARAM>(smallFont),TRUE);}
        keyboardSetupLink=control(window,L"BUTTON",L"NepType for your Windows keyboard - setup",WS_TABSTOP|BS_OWNERDRAW,307);
        keyboardSetupInfo=control(window,L"BUTTON",L"ⓘ",WS_TABSTOP|BS_OWNERDRAW,308);
        SendMessageW(keyboardSetupLink,WM_SETFONT,reinterpret_cast<WPARAM>(smallFont),TRUE);
        addTip(window,keyboardSetupInfo,L"How to add a keyboard on Windows");
        SendMessageW(source,EM_SETEVENTMASK,0,ENM_CHANGE|ENM_SELCHANGE);
        windowAlive=std::make_shared<std::atomic<bool>>(true);
        // A sign-in start stays light: the engine and dictionary load when the pad is first opened.
        if(!backgroundStart) startEngine(window);
        addTip(window,copyButton,L"Copy text"); addTip(window,wrongWordButton,L"Opens a form in your browser with this word filled in"); addTip(window,helpButton,L"About this typing pad"); addTip(window,tools[2],L"Save output to share");
        local=std::make_unique<neptype::LocalExperience>(stateFolder());
        outputMode=local->mode;try{SetWindowTextW(source,wide(local->source).c_str());}catch(...){local->source.clear();SetWindowTextW(source,L"");}
        SendMessageW(source,EM_SETSEL,static_cast<WPARAM>(-1),static_cast<LPARAM>(-1));

        layout(window); SetFocus(source); updateDocument();
        // A background start shows the setup guide when the pad is first opened.
        if(!local->guide_seen){ if(backgroundStart) guidePending=true; else PostMessageW(window,firstRunMessage,0,0); }
        return 0;
    }
    case WM_GETMINMAXINFO: {
        auto info=reinterpret_cast<MINMAXINFO*>(lParam);
        RECT minimum{0,0,px(560),px(490)};
        AdjustWindowRectEx(&minimum,WS_OVERLAPPEDWINDOW,FALSE,0);
        info->ptMinTrackSize={minimum.right-minimum.left,minimum.bottom-minimum.top}; return 0;
    }
    case WM_ERASEBKGND: return 1;
    case WM_SETTINGCHANGE: case WM_THEMECHANGED: case WM_SYSCOLORCHANGE:
        refreshAppearance(window,true);
        return DefWindowProcW(window,message,wParam,lParam);
    case WM_PAINT: {
        PAINTSTRUCT paint{}; HDC dc=BeginPaint(window,&paint);
        RECT client{}; GetClientRect(window,&client);
        appearanceAmbient.draw(dc,appearanceState.palette,client.right,client.bottom);
        panel(dc,sourceRect); panel(dc,resultRect);
        drawAppLogo(dc,px(16),px(14),px(32));
        text(dc,L"NepType",{px(72),px(12),px(132),px(48)},bodyFont,ink);
        EndPaint(window,&paint); return 0;
    }
    case WM_CTLCOLORSTATIC: {
        HDC dc=reinterpret_cast<HDC>(wParam);
        const bool inPanel=reinterpret_cast<HWND>(lParam)!=statusLabel;
        SetTextColor(dc,muted); SetBkColor(dc,inPanel?surface:background);
        return reinterpret_cast<LRESULT>(inPanel?surfaceBrush:backgroundBrush);
    }
    case WM_DRAWITEM: {
        const auto item=reinterpret_cast<DRAWITEMSTRUCT*>(lParam);
        HDC dc=item->hDC;
        const int id=static_cast<int>(item->CtlID);
        const auto& palette=appearanceState.palette;
        const bool inPanel=id==clearID || id==copyID || id==wrongWordID;
        if(inPanel) {
            FillRect(dc,&item->rcItem,surfaceBrush);
        } else {
            RECT parentClient{}; GetClientRect(window,&parentClient);
            RECT itemWindow{}; GetWindowRect(item->hwndItem,&itemWindow);
            POINT origin{itemWindow.left,itemWindow.top}; ScreenToClient(window,&origin);
            const RECT local=item->rcItem;
            appearanceAmbient.draw(dc,appearanceState.palette,parentClient.right,parentClient.bottom,origin,&local);
        }
        const auto rounded=[&](const RECT& area,COLORREF fill,COLORREF border,int radius) {
            const auto pen=CreatePen(PS_SOLID,std::max(1,px(1)),border);
            const auto brush=CreateSolidBrush(fill);
            const auto oldPen=SelectObject(dc,pen), oldBrush=SelectObject(dc,brush);
            RoundRect(dc,area.left,area.top,area.right,area.bottom,px(radius),px(radius));
            SelectObject(dc,oldBrush); SelectObject(dc,oldPen); DeleteObject(brush); DeleteObject(pen);
        };
        const auto focusRing=[&](const RECT& area) {
            RECT ring=area; InflateRect(&ring,-px(2),-px(2));
            const auto pen=CreatePen(PS_SOLID,std::max(1,px(2)),palette.ring);
            const auto oldPen=SelectObject(dc,pen), oldBrush=SelectObject(dc,GetStockObject(HOLLOW_BRUSH));
            RoundRect(dc,ring.left,ring.top,ring.right,ring.bottom,px(6),px(6));
            SelectObject(dc,oldBrush); SelectObject(dc,oldPen); DeleteObject(pen);
        };
        const auto buttonTitle=[&] {
            std::wstring title(static_cast<size_t>(GetWindowTextLengthW(item->hwndItem))+1,L'\0');
            GetWindowTextW(item->hwndItem,title.data(),static_cast<int>(title.size()));
            if(!title.empty() && title.back()==L'\0') title.pop_back();
            return title;
        };
        if(id==copyID) {
            HPEN pen=CreatePen(PS_SOLID,px(1),(item->itemState&ODS_DISABLED)?palette.faint:palette.muted);
            auto oldPen=SelectObject(dc,pen), oldBrush=SelectObject(dc,GetStockObject(HOLLOW_BRUSH));
            const int x=(item->rcItem.right-px(13))/2, y=(item->rcItem.bottom-px(15))/2;
            if(copied) { MoveToEx(dc,x,y+px(8),nullptr); LineTo(dc,x+px(4),y+px(12)); LineTo(dc,x+px(13),y+px(2)); }
            else { Rectangle(dc,x+px(4),y,x+px(13),y+px(11)); Rectangle(dc,x,y+px(4),x+px(9),y+px(15)); }
            SelectObject(dc,oldPen); SelectObject(dc,oldBrush); DeleteObject(pen);
        } else if(id>=201 && id<201+static_cast<int>(std::size(suggestions))) {
            const auto title=buttonTitle();
            if(!title.empty() && IsWindowEnabled(item->hwndItem)) {
                rounded(item->rcItem,palette.surface,palette.line,6);
                text(dc,title.c_str(),item->rcItem,smallFont,palette.ink,DT_CENTER);
            }
        } else if(id==mixedID || id==nepaliID) {
            const bool selected=(id==mixedID && outputMode==0) || (id==nepaliID && outputMode==2);
            if(selected) rounded(item->rcItem,palette.surface,palette.line,5);
            text(dc,buttonTitle().c_str(),item->rcItem,smallFont,selected?palette.ink:palette.muted,DT_CENTER);
        } else if(id==clearID || id==wrongWordID) {
            text(dc,buttonTitle().c_str(),item->rcItem,smallFont,id==clearID?palette.muted:palette.ink,DT_CENTER);
        } else if(id==helpID || id==308) {
            text(dc,buttonTitle().c_str(),item->rcItem,smallFont,palette.muted,DT_CENTER);
        } else if(id==307) {
            text(dc,buttonTitle().c_str(),item->rcItem,smallFont,palette.link,DT_CENTER);
        } else if(id==301 || id==302 || id==304) {
            const bool pressed=(item->itemState&ODS_SELECTED)!=0;
            rounded(item->rcItem,pressed?palette.surface2:palette.surface,palette.line,6);
            text(dc,buttonTitle().c_str(),item->rcItem,smallFont,palette.ink,DT_CENTER);
        } else if(id==303) {
            text(dc,buttonTitle().c_str(),item->rcItem,smallFont,palette.muted,DT_CENTER);
        } else {
            text(dc,buttonTitle().c_str(),item->rcItem,smallFont,palette.muted,DT_CENTER);
        }
        if((item->itemState&ODS_FOCUS) && !(item->itemState&ODS_NOFOCUSRECT)) focusRing(item->rcItem);
        return TRUE;
    }
    case engineMessage: {
        std::unique_ptr<PadMessage> reply(reinterpret_cast<PadMessage*>(lParam));
        if(!reply || reply->generation!=generation) return 0;
        SetWindowTextW(result,reply->success ? wide(reply->document.output).c_str() : L"");
        SetWindowTextW(statusLabel,reply->success ? L"Local · Shared offline engine" : L"Shared engine unavailable · Check library and dictionaries");
        shownToken=reply->document.token;
        candidateView={reply->generation,requestedSource,requestedStart,requestedEnd,
            reply->document.start,reply->document.length,reply->success};
        allCandidates=reply->success ? reply->document.candidates : std::vector<std::string>{};
        candidatesReady=reply->success && !allCandidates.empty();
        shownCandidates.clear();
        { RECT client{}; GetClientRect(window,&client); layoutSuggestions(MulDiv(client.right,96,dpi)); }
        EnableWindow(copyButton,reply->success && !reply->document.output.empty());
        return 0;
    }
    case WM_NOTIFY:
        if(!applyingEditorTheme && reinterpret_cast<NMHDR*>(lParam)->hwndFrom==source && reinterpret_cast<NMHDR*>(lParam)->code==EN_SELCHANGE) updateDocument();
        return 0;
    case WM_COMMAND:
        if(!applyingEditorTheme && LOWORD(wParam)==inputID && HIWORD(wParam)==EN_CHANGE) updateDocument();
        if(LOWORD(wParam)>=appearanceSystemID && LOWORD(wParam)<=appearanceDarkID) {
            const auto preference=LOWORD(wParam)==appearanceLightID?neptype::appearance::Preference::light
                :LOWORD(wParam)==appearanceDarkID?neptype::appearance::Preference::dark:neptype::appearance::Preference::system;
            chooseAppearance(preference,window,true);
            return 0;
        }
        if(LOWORD(wParam)==mixedID) { outputMode=0; InvalidateRect(mixedButton,nullptr,TRUE); InvalidateRect(nepaliButton,nullptr,TRUE); updateDocument(); }
        if(LOWORD(wParam)==nepaliID) { outputMode=2; InvalidateRect(mixedButton,nullptr,TRUE); InvalidateRect(nepaliButton,nullptr,TRUE); updateDocument(); }
        if(LOWORD(wParam)>=201 && LOWORD(wParam)<201+std::size(suggestions)) chooseCandidate(LOWORD(wParam)-201);
        if(LOWORD(wParam)==clearID) { SetWindowTextW(source,L""); SetWindowTextW(result,L""); copied=false; EnableWindow(copyButton,FALSE); SetFocus(source); }
        if(LOWORD(wParam)==copyID) copyOutput(window);
        if(LOWORD(wParam)==301 || LOWORD(wParam)==307 || LOWORD(wParam)==308 || LOWORD(wParam)==helpID) {
            if(local){local->guide_seen=true;local->save();}
            if(keyboardRegistered()) {
                const auto answer=MessageBoxW(window,L"The Windows keyboard is installed.\n\nAdd NepType Nepali Keyboard to your keyboards now? You can then switch to it in any app with Windows+Space. Your default keyboard stays the same.\n\nSpace accepts a conversion, Esc keeps Roman, Ctrl+1–4 chooses a candidate, Ctrl+Shift+Space turns English on and off, and Ctrl+Shift+Alt+Space switches between Nepali + EN and All Nepali.\n\nThe pad remains available for drafts and copy/paste.",L"NepType keyboard setup",MB_YESNO|MB_ICONINFORMATION|MB_DEFBUTTON1);
                if(answer!=IDYES) return 0;
                if(addKeyboardForAccount()) {
                    MessageBoxW(window,L"NepType Nepali Keyboard is in your keyboard list.\n\nPress Windows+Space to switch to it.",L"NepType keyboard setup",MB_OK|MB_ICONINFORMATION);
                    return 0;
                }
                if(MessageBoxW(window,L"Windows did not add the keyboard.\n\nAdd Nepali in Settings > Time & language > Language & region. In its Language options, add NepType Nepali Keyboard, then choose it with Windows+Space.\n\nOpen Windows language settings now?",L"NepType keyboard setup",MB_YESNO|MB_ICONINFORMATION)==IDYES)
                    ShellExecuteW(window,L"open",L"ms-settings:regionlanguage",nullptr,nullptr,SW_SHOWNORMAL);
                return 0;
            }
            wchar_t executable[32768]{}; GetModuleFileNameW(nullptr,executable,32768);
            if(std::filesystem::exists(std::filesystem::path(executable).parent_path()/L"NepTypeKeyboardSetup.exe") && !std::filesystem::exists(std::filesystem::path(executable).parent_path()/L"install-keyboard.ps1")) {
                MessageBoxW(window,L"The keyboard registration needs repair. Run the NepType installer again, then add NepType Nepali Keyboard in Windows language settings. Your local draft and spelling preferences are kept.",L"NepType keyboard setup",MB_OK|MB_ICONINFORMATION);
                return 0;
            }
            const auto script=std::filesystem::path(executable).parent_path()/L"install-keyboard.ps1";
            const int answer=MessageBoxW(window,L"The Windows keyboard types Nepali in other apps using the same offline engine. Install it once, then add NepType Nepali Keyboard under Nepali in Windows language settings and select it with Win+Space. A sign-out may be needed.\n\nKeyboard: Space accepts a conversion, Esc keeps Roman, Ctrl+1–4 chooses a candidate, Ctrl+Shift+Space turns English on and off, and Ctrl+Shift+Alt+Space switches between Nepali + EN and All Nepali.\n\nYes: install the development keyboard (administrator approval).\nNo: open Windows language settings.\nCancel: keep typing in the pad.\n\nThis build still needs Windows application acceptance testing before release.",L"NepType keyboard setup",MB_YESNOCANCEL|MB_ICONINFORMATION|MB_DEFBUTTON3);
            if(answer==IDYES) {
                if(!std::filesystem::exists(script)) {
                    MessageBoxW(window,L"The keyboard installer is missing. Build or extract the complete Windows keyboard package before installing.",L"Keyboard installer unavailable",MB_OK|MB_ICONINFORMATION);
                } else {
                    const std::wstring arguments=L"-NoProfile -File \""+script.wstring()+L"\" -Action Install";
                    const auto opened=reinterpret_cast<INT_PTR>(ShellExecuteW(window,L"runas",L"powershell.exe",arguments.c_str(),script.parent_path().c_str(),SW_SHOWNORMAL));
                    if(opened<=32) MessageBoxW(window,L"Installation did not start. You can run install-keyboard.ps1 from a native PowerShell as Administrator.",L"Keyboard installation",MB_OK|MB_ICONINFORMATION);
                }
            } else if(answer==IDNO) {
                const auto opened=reinterpret_cast<INT_PTR>(ShellExecuteW(window,L"open",L"ms-settings:regionlanguage",nullptr,nullptr,SW_SHOWNORMAL));
                if(opened<=32)MessageBoxW(window,L"Open Windows Settings manually, then Time & language > Language & region.",L"Open keyboard settings",MB_OK|MB_ICONINFORMATION);
            }
        }
        if(LOWORD(wParam)==302){SetWindowTextW(statusLabel,L"Try: ma office janchu - Your draft stays here");SetFocus(source);}
        if(LOWORD(wParam)==304){
            HMENU menu=CreatePopupMenu();AppendMenuW(menu,MF_STRING,reportID,L"⚑ Report a wrong word…");
            if(neptype::updater::available()){
                AppendMenuW(menu,MF_SEPARATOR,0,nullptr);
                AppendMenuW(menu,MF_STRING,306,L"Check for updates…");
                AppendMenuW(menu,MF_STRING|(neptype::updater::automaticChecks()?MF_CHECKED:MF_UNCHECKED),309,L"Check for updates automatically");
            }
            if(neptype::word_updates::kEnabled) {
                if(!neptype::updater::available()) AppendMenuW(menu,MF_SEPARATOR,0,nullptr);
                AppendMenuW(menu,MF_STRING|MF_GRAYED,0,wordsNote);
            }
            AppendMenuW(menu,MF_SEPARATOR,0,nullptr);
            appendVoiceItems(menu);
            appendAppearanceMenu(menu);
            AppendMenuW(menu,MF_STRING|(nepaliDigits(outputMode)?MF_CHECKED:MF_UNCHECKED),nepaliDigitsID,neptype::kNepaliDigitsLabel);
            const bool purnabiramSpace=neptype::load_purnabiram_space();
            AppendMenuW(menu,MF_STRING|(purnabiramSpace?MF_CHECKED:MF_UNCHECKED),purnabiramSpaceID,neptype::kPurnabiramSpaceLabel);
            AppendMenuW(menu,MF_STRING|(neptype::startup::enabled()?MF_CHECKED:MF_UNCHECKED),startWithWindowsID,L"Start with Windows");
            RECT rect{};GetWindowRect(tools[3],&rect);
            const UINT choice=TrackPopupMenu(menu,TPM_RETURNCMD|TPM_RIGHTALIGN,rect.right,rect.bottom,0,window,nullptr);
            DestroyMenu(menu);
            if(choice==nepaliDigitsID){neptype::save_nepali_digits(outputMode,!nepaliDigits(outputMode));updateDocument();}
            else if(choice==purnabiramSpaceID){neptype::save_purnabiram_space(!purnabiramSpace);updateDocument();}
            else if(choice==reportID||choice==306||choice==309||choice==startWithWindowsID||(choice>=voiceSwitchID&&choice<=voiceNumbersID)||(choice>=appearanceSystemID&&choice<=appearanceDarkID))PostMessageW(window,WM_COMMAND,choice,0);
        }
        if(LOWORD(wParam)==startWithWindowsID && !neptype::startup::set(!neptype::startup::enabled()))
            MessageBoxW(window,L"Start with Windows could not be changed. You can turn NepType on or off in Task Manager > Startup apps.",L"NepType",MB_OK|MB_ICONINFORMATION);
        if(voiceCommand(window,LOWORD(wParam))) return 0;
        if(LOWORD(wParam)==openPadID) showPad(window);
        if(LOWORD(wParam)==quitID) { DestroyWindow(window); return 0; }
        if(LOWORD(wParam)==306)neptype::updater::checkNow();
        if(LOWORD(wParam)==309)neptype::updater::setAutomaticChecks(!neptype::updater::automaticChecks());
        if(LOWORD(wParam)==reportID || LOWORD(wParam)==wrongWordID) openReport(window);
        if(LOWORD(wParam)==303){
            wchar_t path[32768]=L"NepType.txt";
            OPENFILENAMEW file{};file.lStructSize=sizeof(file);file.hwndOwner=window;file.lpstrFile=path;file.nMaxFile=32768;file.lpstrFilter=L"Text files\0*.txt\0\0";file.lpstrDefExt=L"txt";file.Flags=OFN_OVERWRITEPROMPT|OFN_PATHMUSTEXIST;
            if(GetSaveFileNameW(&file)){std::ofstream out(std::filesystem::path(path),std::ios::binary);auto value=utf8(editorText(result));out.write(value.data(),value.size());SetWindowTextW(statusLabel,out?L"Output saved - Share the file from Explorer":L"Output could not be saved");}
        }
        return 0;
    case trayMessage:
        if(lParam==WM_LBUTTONUP || lParam==WM_LBUTTONDBLCLK) showPad(window);
        else if(lParam==WM_RBUTTONUP || lParam==WM_CONTEXTMENU) showTrayMenu(window);
        return 0;
    case showMessage: showPad(window); return 0;
    case firstRunMessage:
        SendMessageW(window,WM_COMMAND,301,0); // returns when the guide's last message is answered
        if(IsWindow(window)) openPractice(window,true);
        return 0;
    case neptype::updater::quitMessage: DestroyWindow(window); return 0;
    case wordsMessage: savedWords=std::max<int64_t>(savedWords,lParam); dropEngineForNewWords(window); return 0;
    case WM_CLOSE:
        cancelAppearanceFade(window);
        // Started at sign-in: keep running in the notification area for update and word checks.
        if(backgroundStart) { saveDraft(); ShowWindow(window,SW_HIDE); if(practice) practice->close(); dropEngineForNewWords(window); return 0; }
        DestroyWindow(window); return 0;
    case WM_MOVE: case WM_SIZE:
        cancelAppearanceFade(window);
        if(message==WM_SIZE) layout(window);
        return 0;
    case WM_TIMER:
        if(wParam==appearanceFadeTimer){stepAppearanceFade(window);return 0;}
        if(wParam==trayRetryTimer){KillTimer(window,trayRetryTimer);if(!trayShown)addTrayIcon(window);return 0;}
        if(wParam==wordsTimer){checkWords(window);return 0;}
        if(wParam==2){KillTimer(window,2);if(local){local->source=utf8(editorText(source));local->mode=outputMode;if(!local->save())SetWindowTextW(statusLabel,L"Draft could not be saved - Copy text you need");}return 0;}
        copied=false; KillTimer(window,1); InvalidateRect(copyButton,nullptr,TRUE); return 0;
    case WM_DESTROY: {
        cancelAppearanceFade(window);
        appearanceAmbient.reset();
        saveDraft();
        if(appearanceControl) { appearanceControl->destroy(); appearanceControl.reset(); }
        practice.reset();
        if(trayShown) { Shell_NotifyIconW(NIM_DELETE,&trayIcon); trayShown=false; }
        if(windowAlive) windowAlive->store(false);
        worker.reset();
        MSG pending{};
        while(PeekMessageW(&pending,window,engineMessage,engineMessage,PM_REMOVE))
            delete reinterpret_cast<PadMessage*>(pending.lParam);
        PostQuitMessage(0); return 0;
    }
    default: return DefWindowProcW(window,message,wParam,lParam);
    }
}
}
#ifndef NEPTYPE_PAD_SHORTCUT_TEST
int WINAPI wWinMain(HINSTANCE instance,HINSTANCE,PWSTR arguments,int show) {
    backgroundStart=neptype::startup::isBackgroundLaunch(arguments?arguments:L"");
    // One pad per sign-in session. Opening NepType again shows the running copy
    // (for example the one Windows started in the notification area).
    HANDLE single=CreateMutexW(nullptr,FALSE,L"Local\\NepType.Pad");
    if(single && GetLastError()==ERROR_ALREADY_EXISTS) {
        if(HWND running=FindWindowW(L"NepTypePrototypeWindow",nullptr); running && !backgroundStart) {
            DWORD process=0; GetWindowThreadProcessId(running,&process);
            AllowSetForegroundWindow(process);
            PostMessageW(running,showMessage,0,0);
        }
        CloseHandle(single); return 0;
    }
    SetProcessDPIAware();
    const auto dc=GetDC(nullptr); dpi=GetDeviceCaps(dc,LOGPIXELSX); ReleaseDC(nullptr,dc);
    HMODULE richEdit=LoadLibraryW(L"Msftedit.dll"); if(!richEdit) return 1;
    INITCOMMONCONTROLSEX common{sizeof(common),ICC_WIN95_CLASSES}; InitCommonControlsEx(&common);
    refreshAppearance(nullptr,false);
    bodyFont=font(13,L"Segoe UI"); smallFont=font(11,L"Segoe UI");
    inputFont=font(18,L"Consolas"); outputFont=font(24,L"Nirmala UI"); brandFont=font(25,L"Nirmala UI");
    WNDCLASSW type{}; type.lpfnWndProc=WindowProc; type.hInstance=instance;
    type.lpszClassName=L"NepTypePrototypeWindow"; type.hCursor=LoadCursor(nullptr,IDC_ARROW);
    type.hIcon=LoadIconW(instance,MAKEINTRESOURCEW(101));
    if(!RegisterClassW(&type)) return 1;
    RECT size{0,0,px(680),px(500)}; AdjustWindowRectEx(&size,WS_OVERLAPPEDWINDOW,FALSE,0);
    HWND window=CreateWindowExW(0,type.lpszClassName,L"NepType · Typing pad",WS_OVERLAPPEDWINDOW,
        CW_USEDEFAULT,CW_USEDEFAULT,size.right-size.left,size.bottom-size.top,nullptr,nullptr,instance,nullptr);
    if(!window) return 1;
    applyTitleBar(window);
    taskbarCreated=RegisterWindowMessageW(L"TaskbarCreated");
    if(backgroundStart) { trayExplain=neptype::startup::firstBackgroundStart(); addTrayIcon(window); }
    else { ShowWindow(window,show); UpdateWindow(window); }
    // Release builds only: signed updates for the pad and the system keyboard.
    neptype::updater::start(window);
    // Release builds only: word updates, with or without WinSparkle. At sign-in the network may need a while.
    if constexpr(neptype::word_updates::kEnabled) {
        if(backgroundStart) SetTimer(window,wordsTimer,neptype::word_updates::kFirstWait,nullptr);
        else checkWords(window);
    }
    // Release builds only: start with Windows so those checks keep running, also when only word checks can.
    if(neptype::updater::available() || neptype::word_updates::kEnabled) neptype::startup::enableOnce();
    MSG message{}; int code=0;
    while((code=GetMessageW(&message,nullptr,0,0))>0) dispatchPadMessage(window,message);
    neptype::updater::stop();
    for(auto handle:{bodyFont,inputFont,outputFont,smallFont,brandFont}) DeleteObject(handle);
    DeleteObject(backgroundBrush); DeleteObject(surfaceBrush); FreeLibrary(richEdit);
    if(single) CloseHandle(single);
    return code<0?1:static_cast<int>(message.wParam);
}
#endif
