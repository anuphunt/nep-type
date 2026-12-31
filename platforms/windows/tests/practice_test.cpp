// The practice screen in the real pad: when it opens, what the menus hold, and one phrase through
// the real pipe, the test helper and the shared engine.   <test helper> [--shots <folder> [dpi]]
// With --shots it only takes pictures of each state.
// The helper refuses an administrator's program, which is what GitHub starts, so this program runs
// itself again as an ordinary one. It answers the setup guide's messages by itself.
#define NEPTYPE_PAD_SHORTCUT_TEST
#include "../main.cpp"
#include "../include/voice_indicator.h"
#include "medium_process.h"
#include "voice_picture.h"
#include "voice_wav.h"
#include <cassert>
#include <cstdlib>
#include <iostream>

namespace {
namespace voice = neptype::voice;
namespace fs = std::filesystem;
using voice::Practice; using voice::PracticeWindow;
#define CHECK(value) do { if(!(value)) throw std::runtime_error(std::string(#value)+" (line "+std::to_string(__LINE__)+")"); } while(false)
HWND padWindow{};
fs::path self() { wchar_t path[32768]{}; GetModuleFileNameW(nullptr,path,32768); return path; }
std::wstring inQuotes(const fs::path& path) { return L"\""+path.wstring()+L"\""; }
void pump() { MSG message{}; while(PeekMessageW(&message,nullptr,0,0,PM_REMOVE)) if(message.message!=WM_QUIT) dispatchPadMessage(padWindow,message); }
bool until(const std::function<bool()>& done, DWORD limit) { for(const auto end=GetTickCount64()+limit;;Sleep(10)) { pump(); if(done()) return true; if(GetTickCount64()>=end) return false; } }
void rest(DWORD time) { until([]{return false;},time); }
HWND shown(const wchar_t* type) { const HWND window=FindWindowW(type,nullptr); return window && IsWindowVisible(window)?window:nullptr; }
HWND indicator() { return shown(L"NepTypeVoiceIndicator"); }
bool helperRuns() { return WaitNamedPipeW(voice::pipe_name(*voice::own_identity()).c_str(),1) || GetLastError()==ERROR_SEM_TIMEOUT; }

std::atomic<DWORD> installedPad{0};
// Closes every message box of this program, or of the installed pad, without agreeing to anything.
// Where a box has Cancel, No can do something too: in the guide it opens Windows Settings, which
// then stays in front of the tests that follow.
struct Answers {
    std::atomic<bool> stop{false}; std::atomic<int> count{0}; std::thread thread;
    Answers() : thread([this]{ while(!stop) { Sleep(40); EnumWindows([](HWND window,LPARAM data)->BOOL {
        DWORD process=0; GetWindowThreadProcessId(window,&process); wchar_t type[32]{}; GetClassNameW(window,type,32);
        if((process==GetCurrentProcessId() || process==installedPad) && IsWindowVisible(window) && !wcscmp(type,L"#32770")) { ++*reinterpret_cast<std::atomic<int>*>(data); SendMessageW(window,WM_COMMAND,GetDlgItem(window,IDNO) && !GetDlgItem(window,IDCANCEL)?IDNO:IDCANCEL,0); }
        return TRUE; },reinterpret_cast<LPARAM>(&count)); } }) {}
    ~Answers() { stop=true; thread.join(); }
};
struct Helper {
    PROCESS_INFORMATION process{};
    explicit Helper(const std::string& phrases, const std::wstring& more={}) {
        const auto file=neptype::test::phrase_file(); neptype::test::write_file(file,phrases);
        auto command=inQuotes(testVoiceFolder/voice::kHelperProgram)+L" --phrases "+inQuotes(file)+L" --pad "+inQuotes(self())+more;
        STARTUPINFOW startup{}; startup.cb=sizeof(startup);
        CHECK(CreateProcessW(nullptr,command.data(),nullptr,nullptr,FALSE,0,nullptr,nullptr,&startup,&process));
        CHECK(until(helperRuns,8000));
    }
    void end() { if(!process.hProcess) return; TerminateProcess(process.hProcess,0); WaitForSingleObject(process.hProcess,5000); CloseHandle(process.hThread); CloseHandle(process.hProcess); process={}; }
    ~Helper() { end(); std::error_code error; fs::remove(neptype::test::phrase_file(),error); }
};
// The pad with an account's files of its own.
struct Pad {
    fs::path folder;
    Pad(bool guideSeen, bool background=false, const char* draft="mero ghar") {
        static int number=0;
        folder=fs::temp_directory_path()/(L"NepType-practice-"+std::to_wstring(GetCurrentProcessId())+L"-"+std::to_wstring(++number));
        fs::create_directories(folder/L"NepType");
        { std::ofstream out(folder/L"NepType"/L"guide"); out<<(guideSeen?"1":"0"); }
        { std::ofstream out(folder/L"NepType"/L"draft.txt",std::ios::binary); out<<draft; }
        { std::ofstream out(folder/L"NepType"/L"mode"); out<<"2"; }
        SetEnvironmentVariableW(L"LOCALAPPDATA",folder.c_str());
        backgroundStart=background; guidePending=false;
        padWindow=CreateWindowExW(0,L"NepTypePracticeTest",L"NepType",WS_OVERLAPPEDWINDOW,40,40,720,540,nullptr,nullptr,GetModuleHandleW(nullptr),nullptr);
        CHECK(padWindow); if(!background) { ShowWindow(padWindow,SW_SHOW); SetForegroundWindow(padWindow); }
    }
    ~Pad() { DestroyWindow(padWindow); pump(); std::error_code error; fs::remove_all(folder,error); }
    std::map<std::wstring,std::string> files() const {
        std::map<std::wstring,std::string> all;
        for(const auto& entry:fs::recursive_directory_iterator(folder)) if(entry.is_regular_file()) { std::ifstream in(entry.path(),std::ios::binary); all[entry.path().filename().wstring()]=std::string(std::istreambuf_iterator<char>(in),{}); }
        return all;
    }
};
bool practising() { return practice && practice->window() && IsWindowVisible(practice->window()); }
std::wstring reads(int id) { return editorText(practice->control(id)); }
bool on(int id) { return IsWindowVisible(practice->control(id))!=FALSE; }
void click(int id) { SendMessageW(practice->control(id),BM_CLICK,0,0); }
bool comes(Practice screen, DWORD limit=8000) {
    if(until([&]{return practice->screen()==screen;},limit)) return true;
    std::cout<<"  the screen is "<<static_cast<int>(practice->screen())<<", not "<<static_cast<int>(screen);
    wchar_t front[64]{}; GetClassNameW(GetForegroundWindow(),front,64); std::wcout<<L"; in front is "<<front<<std::endl; return false;
}
void press(UINT key) { const HWND to=GetFocus(); MSG message{}; message.hwnd=to; message.message=WM_KEYDOWN; message.wParam=key; message.lParam=1; dispatchPadMessage(padWindow,message); pump(); }
std::vector<std::pair<std::wstring,UINT>> menuItems() {
    std::vector<std::pair<std::wstring,UINT>> items; HMENU menu=CreatePopupMenu(); appendVoiceItems(menu);
    for(int i=0;i<GetMenuItemCount(menu);++i) { wchar_t name[200]{}; GetMenuStringW(menu,static_cast<UINT>(i),name,200,MF_BYPOSITION); if(name[0]) items.push_back({name,GetMenuState(menu,static_cast<UINT>(i),MF_BYPOSITION)&(MF_CHECKED|MF_GRAYED)}); }
    DestroyMenu(menu); return items;
}
void clearChoices() { for(const auto* name:{voice::kSwitchValue,voice::kEnglishWordsValue,voice::kDigitsValue}) RegDeleteKeyValueW(HKEY_CURRENT_USER,voice::kSettingsKey,name); for(const int mode:{neptype::kNepaliEn,neptype::kAllNepali}) RegDeleteKeyValueW(HKEY_CURRENT_USER,neptype::kKeyboardSettingsKey,neptype::nepali_digits_value(mode)); }

// A window as it is on the screen, with what is over it.
void picture(const fs::path& folder, const wchar_t* name, HWND window, bool desktop=false) {
    if(folder.empty()) return;
    RedrawWindow(window,nullptr,nullptr,RDW_INVALIDATE|RDW_UPDATENOW|RDW_ALLCHILDREN); rest(300);
    RECT area{}; if(desktop) area={0,0,GetSystemMetrics(SM_CXSCREEN),GetSystemMetrics(SM_CYSCREEN)}; else GetWindowRect(window,&area);
    neptype::test::save_screen(folder/(std::wstring(name)+L".png"),area);
}

int app(const fs::path& folder, const fs::path& shots) {
    const auto step=[](const char* name){ std::cout<<"- "<<name<<std::endl; };
    testVoiceFolder=folder;
    dpi=[]{ const HDC dc=GetDC(nullptr); const int value=GetDeviceCaps(dc,LOGPIXELSX); ReleaseDC(nullptr,dc); return value; }();
    CHECK(LoadLibraryW(L"Msftedit.dll"));
    INITCOMMONCONTROLSEX common{sizeof(common),ICC_WIN95_CLASSES}; InitCommonControlsEx(&common);
    backgroundBrush=CreateSolidBrush(background); surfaceBrush=CreateSolidBrush(surface);
    bodyFont=font(13,L"Segoe UI"); smallFont=font(11,L"Segoe UI"); inputFont=font(18,L"Consolas"); outputFont=font(24,L"Nirmala UI"); brandFont=font(25,L"Nirmala UI");
    WNDCLASSW type{}; type.lpfnWndProc=WindowProc; type.hInstance=GetModuleHandleW(nullptr); type.lpszClassName=L"NepTypePracticeTest"; type.hbrBackground=backgroundBrush; CHECK(RegisterClassW(&type));
    Answers answers; clearChoices();
    CHECK(PRIMARYLANGID(LOWORD(GetKeyboardLayout(0)))==LANG_ENGLISH); // the practice needs no NepType keyboard
    const std::string phrase="म अफिस जान्छु\n"; const std::wstring written=L"म office जान्छु ";

    if(!shots.empty()) { // only the pictures
        const std::wstring prefix=L"practice-"+std::to_wstring(GetSystemMetrics(SM_CXSCREEN))+L"-"+std::to_wstring(testPracticeScale?testPracticeScale*100/96:100);
        const auto take=[&](const wchar_t* name, HWND window){ picture(shots,(prefix+L"-"+name).c_str(),window); };
        const HWND desk=CreateWindowExW(WS_EX_TOPMOST|WS_EX_TOOLWINDOW,L"STATIC",L"",WS_POPUP|WS_VISIBLE|SS_GRAYRECT,0,0,GetSystemMetrics(SM_CXSCREEN),GetSystemMetrics(SM_CYSCREEN),nullptr,nullptr,nullptr,nullptr);
        const auto front=[]{ SetWindowPos(practice->window(),HWND_TOPMOST,0,0,0,0,SWP_NOMOVE|SWP_NOSIZE|SWP_NOACTIVATE); SetActiveWindow(practice->window()); }; // a button of a window that is not active may ignore BM_CLICK
        const auto done=[]{ if(practising()) SendMessageW(practice->window(),WM_CLOSE,0,0); CHECK(!practising()); };
        Pad pad(true); SetWindowPos(padWindow,HWND_TOPMOST,0,0,0,0,SWP_NOMOVE|SWP_NOSIZE); CHECK(until([]{return candidateView.ready;},10000));
        {
            static std::function<void()> shoot; shoot=[&]{ picture(shots,(prefix+L"-menu").c_str(),nullptr,true); EndMenu(); };
            HMENU menu=CreatePopupMenu(); appendVoiceItems(menu); SetForegroundWindow(padWindow);
            SetTimer(padWindow,99,600,[](HWND window,UINT,UINT_PTR id,DWORD){ KillTimer(window,id); shoot(); });
            TrackPopupMenu(menu,TPM_RETURNCMD,120,120,0,padWindow,nullptr); DestroyMenu(menu);
        }
        { Helper helper(phrase,L" --slow-load 900 --slow-finish 900"); openPractice(padWindow,false); front(); take(L"start",practice->window());
          click(PracticeWindow::microphone); take(L"getting-ready",practice->window()); CHECK(comes(Practice::listening)); CHECK(until([]{return indicator()!=nullptr;},2000)); picture(shots,(prefix+L"-listening").c_str(),practice->window(),true);
          CHECK(comes(Practice::success)); take(L"success",practice->window()); done(); }
        { Helper helper(""); openPractice(padWindow,false); front(); click(PracticeWindow::microphone); CHECK(comes(Practice::nothing_heard,14000)); take(L"nothing-heard",practice->window()); done(); }
        openPractice(padWindow,false); front(); fs::rename(folder/voice::kHelperProgram,folder/L"aside"); click(PracticeWindow::microphone); CHECK(comes(Practice::unavailable)); take(L"unavailable",practice->window()); fs::rename(folder/L"aside",folder/voice::kHelperProgram); done();
        DestroyWindow(desk); return 0;
    }
    step("menus: what they hold, and nothing without the voice files");
    {
        Pad pad(true); CHECK(voiceOffered());
        const auto items=menuItems(); CHECK(items.size()==5);
        CHECK(items[0]==std::make_pair(std::wstring(L"Voice typing (Beta)"),UINT(MF_CHECKED)));
        CHECK(items[1]==std::make_pair(std::wstring(L"Press Ctrl+Shift+Alt+M while the NepType keyboard is selected."),UINT(MF_GRAYED)));
        CHECK(items[2]==std::make_pair(std::wstring(L"Practice voice typing"),UINT(0)));
        CHECK(items[3]==std::make_pair(std::wstring(L"English words in English"),UINT(MF_CHECKED)) && items[4]==std::make_pair(std::wstring(L"Numbers as digits"),UINT(MF_CHECKED)));
        SendMessageW(padWindow,WM_COMMAND,voiceWordsID,0); CHECK(!voice::english_words() && voice::digits());
        SendMessageW(padWindow,WM_COMMAND,voiceNumbersID,0); CHECK(!voice::digits() && menuItems()[4].second==0);
        SendMessageW(padWindow,WM_COMMAND,voiceSwitchID,0); CHECK(voice::voice_switch()==false);
        CHECK(menuItems().size()==1 && menuItems()[0].second==0);
        SendMessageW(padWindow,WM_COMMAND,practiceID,0); pump(); CHECK(!practising());
        SendMessageW(padWindow,WM_COMMAND,voiceSwitchID,0); CHECK(voice::voice_switch()==true && menuItems().size()==5);
        for(const auto* name:{L"NepTypeVoice.exe",L"neptype_voice.dll",L"libcactus.dll",L"voice-model.bin"}) {
            fs::rename(folder/name,folder/L"aside"); CHECK(!voiceOffered() && menuItems().empty());
            SendMessageW(padWindow,WM_COMMAND,practiceID,0); pump(); CHECK(!practising()); fs::rename(folder/L"aside",folder/name);
        }
        clearChoices();
    }
    step("first run: the guide, then the practice screen, with no helper");
    {
        Pad pad(false); const int before=answers.count;
        CHECK(until(practising,8000)); CHECK(answers.count>before && local->guide_seen);
        CHECK(practice->screen()==Practice::start && !helperRuns()); CHECK(reads(PracticeWindow::title)==voice::text::title && reads(PracticeWindow::caption)==voice::text::start);
        CHECK(GetFocus()==practice->control(PracticeWindow::microphone)); press(VK_TAB); CHECK(GetFocus()==practice->control(PracticeWindow::leave)); press(VK_TAB); CHECK(GetFocus()==practice->control(PracticeWindow::microphone));
        press(VK_ESCAPE); CHECK(!practising()); CHECK(GetFocus()==source); CHECK(!helperRuns()); rest(300); CHECK(!practising());
        SendMessageW(padWindow,WM_COMMAND,helpID,reinterpret_cast<LPARAM>(helpButton)); rest(300); CHECK(!practising()); // the guide by hand
    }
    step("first run in the notification area: when the pad is first opened");
    { Pad pad(false,true); const int before=answers.count; rest(400); CHECK(!practising() && answers.count==before); showPad(padWindow); CHECK(until(practising,8000)); CHECK(answers.count>before); backgroundStart=true; SendMessageW(padWindow,WM_CLOSE,0,0); CHECK(!practising()); }
    step("no screen by itself: guide seen before, switched off, no voice files");
    { Pad pad(true); rest(400); CHECK(!practising()); }
    { voice::save_choice(voice::kSwitchValue,false); Pad pad(false); const int before=answers.count; CHECK(until([&]{return answers.count>before;},5000)); rest(400); CHECK(!practising()); clearChoices(); }
    { fs::rename(folder/L"voice-model.bin",folder/L"aside"); Pad pad(false); const int before=answers.count; CHECK(until([&]{return answers.count>before;},5000)); rest(400); CHECK(!practising()); fs::rename(folder/L"aside",folder/L"voice-model.bin"); }

    step("one phrase: the engine's words, on this screen only");
    {
        Pad pad(true); CHECK(until([]{return candidateView.ready;},10000)); saveDraft(); const auto files=pad.files(); const auto clipboard=GetClipboardSequenceNumber(); const auto shownBefore=editorText(result);
        Helper helper(phrase+"म घर जान्छु\n",L" --slow-load 1200");
        SendMessageW(padWindow,WM_COMMAND,practiceID,0); CHECK(until(practising,3000));
        press(VK_RETURN); // on the microphone
        CHECK(practice->screen()==Practice::getting_ready && reads(PracticeWindow::caption)==voice::text::getting_ready); rest(500);
        CHECK(practice->screen()==Practice::getting_ready && !indicator());
        CHECK(comes(Practice::listening)); CHECK(reads(PracticeWindow::microphone)==voice::text::stop_label);
        CHECK(until([]{return indicator()!=nullptr;},2000));
        {
            RECT a{},b{},both{},work{}; GetWindowRect(practice->window(),&a); GetWindowRect(indicator(),&b); SystemParametersInfoW(SPI_GETWORKAREA,0,&work,0);
            CHECK(!IntersectRect(&both,&a,&b)); for(const auto& r:{a,b}) CHECK(r.left>=work.left && r.top>=work.top && r.right<=work.right && r.bottom<=work.bottom);
            // The same on 1366 x 768 at 150%, in 96 DPI pixels.
            const auto scale=[&](int value){return MulDiv(value,96,dpi);}; const int width=scale(b.right-b.left),height=scale(b.bottom-b.top);
            const int top=PracticeWindow::top_in(0,464,PracticeWindow::kHeight,PracticeWindow::kIndicatorRoom); const voice::Rect window{135,top,135+PracticeWindow::kWidth,top+PracticeWindow::kHeight};
            const auto place=voice::place_indicator(width,height,window,{}, {0,0,910,464},true,6);
            std::cout<<"  indicator "<<width<<" x "<<height<<std::endl; CHECK(window.bottom<=464 && place.top>=window.bottom && place.bottom<=464);
        }
        CHECK(comes(Practice::success)); CHECK(reads(PracticeWindow::box)==written && reads(PracticeWindow::title)==voice::text::success_title && reads(PracticeWindow::use_text)==voice::text::use_text);
        CHECK(reads(PracticeWindow::leave)==voice::text::done && GetFocus()==practice->control(PracticeWindow::leave)); CHECK(until([]{return !indicator();},3000));
        click(PracticeWindow::microphone); CHECK(reads(PracticeWindow::box)!=written); CHECK(comes(Practice::success)); CHECK(reads(PracticeWindow::box)==L"म घर जान्छु ");
        press(VK_RETURN); CHECK(!practising() && GetFocus()==source);
        saveDraft(); CHECK(pad.files()==files && outputMode==2 && editorText(source)==L"mero ghar" && editorText(result)==shownBefore); CHECK(GetClipboardSequenceNumber()==clipboard);
        SendMessageW(padWindow,WM_COMMAND,practiceID,0); CHECK(until(practising,3000)); CHECK(practice->screen()==Practice::start && reads(PracticeWindow::box)==voice::text::text_box);
    }
    step("Nepali digits: practice follows the Nepali + EN choice, not the All Nepali one");
    {
        CHECK(neptype::save_nepali_digits(neptype::kNepaliEn,true) && neptype::save_nepali_digits(neptype::kAllNepali,false));
        Pad pad(true); CHECK(until([]{return candidateView.ready;},10000)); Helper helper("म 5 बजे आउँछु\n"); openPractice(padWindow,false);
        click(PracticeWindow::microphone); CHECK(comes(Practice::success)); CHECK(reads(PracticeWindow::box)==L"म ५ बजे आउँछु ");
        clearChoices();
    }
    step("after the first run the last button is Next");
    { Helper helper(phrase); Pad pad(false); CHECK(until(practising,8000)); click(PracticeWindow::microphone); CHECK(comes(Practice::success)); CHECK(reads(PracticeWindow::leave)==voice::text::next); }
    step("turned away while listening: the microphone goes off, and nothing is shown");
    {
        Helper helper(phrase); Pad pad(true); openPractice(padWindow,false);
        click(PracticeWindow::microphone); CHECK(comes(Practice::listening)); CHECK(until([]{return indicator()!=nullptr;},2000));
        SendMessageW(practice->window(),WM_ACTIVATE,WA_INACTIVE,0); CHECK(practice->screen()==Practice::start); CHECK(until([]{return !indicator();},3000)); rest(1200); CHECK(practice->screen()==Practice::start);
        click(PracticeWindow::microphone); CHECK(comes(Practice::listening)); click(PracticeWindow::leave); CHECK(!practising()); CHECK(until([]{return !indicator();},3000));
    }
    step("newer words: a hidden pad keeps its engine while the practice screen is open");
    {
        Pad pad(true,true,""); showPad(padWindow); CHECK(until([]{return worker && worker->words_revision() && worker->digits_default(neptype::kAllNepali);},10000));
        openPractice(padWindow,false); CHECK(practising()); ShowWindow(padWindow,SW_HIDE); const auto newer=static_cast<LPARAM>(*worker->words_revision()+1);
        SendMessageW(padWindow,wordsMessage,0,newer); CHECK(worker);
        practice->close(); SendMessageW(padWindow,wordsMessage,0,newer); CHECK(!worker); savedWords=0;
    }
    step("nothing said");
    { Helper helper(""); Pad pad(true); openPractice(padWindow,false); click(PracticeWindow::microphone); CHECK(comes(Practice::nothing_heard,14000)); CHECK(reads(PracticeWindow::instruction)==voice::text::quiet_tip_computer && reads(PracticeWindow::caption)==voice::text::quiet_again); }
    step("the helper ends while it listens, and another try starts it again");
    {
        Helper helper(phrase); Pad pad(true); openPractice(padWindow,false); click(PracticeWindow::microphone); CHECK(comes(Practice::listening)); helper.end();
        CHECK(comes(Practice::failed)); CHECK(reads(PracticeWindow::title)==voice::text::failed_title && IsWindowEnabled(practice->control(PracticeWindow::microphone)));
    }
    step("no helper to be had: not available, until the pad is started again");
    {
        Pad pad(true); openPractice(padWindow,false); const auto real=folder/voice::kHelperProgram; fs::rename(real,folder/L"aside");
        click(PracticeWindow::microphone); CHECK(comes(Practice::unavailable)); fs::rename(folder/L"aside",real);
        CHECK(!IsWindowEnabled(practice->control(PracticeWindow::microphone)) && GetFocus()==practice->control(PracticeWindow::leave));
        press(VK_ESCAPE); CHECK(!practising()); openPractice(padWindow,false); CHECK(practice->screen()==Practice::unavailable && !IsWindowEnabled(practice->control(PracticeWindow::microphone)));
    }
    step("the pad ends while it listens");
    { Helper helper(phrase); { Pad pad(true); openPractice(padWindow,false); click(PracticeWindow::microphone); CHECK(comes(Practice::listening)); } CHECK(until([]{return !indicator();},3000)); CHECK(helperRuns()); }
    std::cout<<"PASS: the practice screen in the pad"<<std::endl;
    return 0;
}
// The installed pad as an ordinary program, on a machine with no microphone.
// `copied`: a copy of it in another folder. `behind`: it is not the window in front. The helper refuses both.
int installed(const fs::path& program, const fs::path& shots, bool withVoice, bool copied=false, bool behind=false) {
    const auto state=self().parent_path()/L"installed-pad-state"; fs::remove_all(state); fs::create_directories(state);
    SetEnvironmentVariableW(L"LOCALAPPDATA",state.c_str());
    Answers answers; auto pad=neptype::test::start_as(L"S-1-16-8192",inQuotes(program)); installedPad=pad.process.dwProcessId;
    pad.ends=true; // after a failure it would keep this program's output open, and the job would wait for it
    HWND main=nullptr,screen=nullptr; const auto read=[&](int id){ wchar_t text[600]{}; DWORD_PTR size=0; SendMessageTimeoutW(GetDlgItem(screen,id),WM_GETTEXT,600,reinterpret_cast<LPARAM>(text),SMTO_ABORTIFHUNG,1000,&size); return std::wstring(text); };
    CHECK(until([&]{return answers.count>0;},30000)); main=shown(L"NepTypePrototypeWindow"); CHECK(main);
    const bool appeared=until([&]{return (screen=shown(L"NepTypePracticeWindow"))!=nullptr;},withVoice?8000:3000); CHECK(appeared==withVoice);
    if(withVoice) {
        CHECK(read(PracticeWindow::title)==voice::text::title && read(PracticeWindow::caption)==voice::text::start);
        const auto padThread=[&]{ GUITHREADINFO info{}; info.cbSize=sizeof(info); GetGUIThreadInfo(pad.process.dwThreadId,&info); return info; };
        if(behind) CHECK(until([&]{const HWND focus=padThread().hwndFocus; return focus && GetParent(focus)==screen;},3000)); // it has finished opening
        const HWND other=behind?CreateWindowExW(WS_EX_TOPMOST,L"STATIC",L"Another app",WS_POPUP|WS_VISIBLE,0,0,200,100,nullptr,nullptr,nullptr,nullptr):nullptr;
        const HWND front=behind?other:screen; SetForegroundWindow(front); CHECK(until([&]{return GetForegroundWindow()==front;},3000));
        // The pad must know that it is behind before the click: turning away after one cancels it, with no answer to wait for.
        if(behind) CHECK(until([&]{return padThread().hwndActive!=screen;},3000));
        if(behind) PostMessageW(screen,WM_COMMAND,PracticeWindow::microphone,0); else PostMessageW(GetDlgItem(screen,PracticeWindow::microphone),BM_CLICK,0,0);
        const auto answer=[&]{ const auto title=read(PracticeWindow::title); return title==voice::text::no_mic_title || title==voice::text::unavailable_title || title==voice::text::failed_title; };
        CHECK(until(answer,20000)); const auto title=read(PracticeWindow::title);
        std::wcout<<L"The practice screen says ["<<title<<L"]"<<std::endl; if(!copied && !behind) picture(shots,L"practice-no-microphone",screen);
        // "No microphone" would mean that the helper tried to open one.
        CHECK((title==voice::text::no_mic_title)==(!copied && !behind)); if(behind) { CHECK(GetForegroundWindow()==other); DestroyWindow(other); }
        PostMessageW(screen,WM_COMMAND,PracticeWindow::leave,0); CHECK(until([&]{return !IsWindow(screen);},5000));
    }
    PostMessageW(main,WM_CLOSE,0,0); CHECK(pad.wait(15000)==0);
    std::error_code error; fs::remove_all(state,error);
    std::cout<<"PASS: the installed pad"<<std::endl; return 0;
}
int run(int argc, wchar_t** argv) {
    SetConsoleOutputCP(CP_UTF8); SetProcessDPIAware();
    if(argc>2 && std::wstring(argv[1])==L"app") { if(argc>4) testPracticeScale=static_cast<UINT>(_wtoi(argv[4])); return app(argv[2],argc>3?argv[3]:L""); }
    const auto actions=std::getenv("GITHUB_ACTIONS");
    if(!actions || std::strcmp(actions,"true")!=0) { std::cout<<"SKIPPED: changes this account's voice typing choices; only on GitHub's own machines"<<std::endl; return 77; }
    CHECK(argc>1);
    const std::wstring kind=argv[1];
    if(argc>3 && (kind==L"installed" || kind==L"copied" || kind==L"behind" || kind==L"without-voice")) return installed(argv[2],argv[3],kind!=L"without-voice",kind==L"copied",kind==L"behind");
    // Where an ordinary program may rename and remove files.
    const auto folder=fs::temp_directory_path()/L"NepType-practice-keyboard"; fs::remove_all(folder); fs::create_directories(folder);
    fs::copy_file(argv[1],folder/voice::kHelperProgram);
    for(const auto* name:{L"neptype_voice.dll",L"libcactus.dll",L"voice-model.bin"}) { std::ofstream out(folder/name); out<<"not used by the test helper"; }
    testVoiceFolder=folder;
    if(neptype::test::own_integrity()>=SECURITY_MANDATORY_HIGH_RID) CHECK(!voiceOffered()); // a pad run as administrator
    auto command=inQuotes(self())+L" app "+inQuotes(folder);
    if(argc>3) { fs::create_directories(argv[3]); command+=L" "+inQuotes(fs::absolute(argv[3])); if(argc>4) command+=std::wstring(L" ")+argv[4]; }
    const auto result=static_cast<int>(neptype::test::start_as(L"S-1-16-8192",command).wait(200000));
    std::error_code error; fs::remove_all(folder,error);
    if(result) std::cerr<<"The pad ended with "<<result<<std::endl;
    return result;
}
}
int wmain(int argc, wchar_t** argv) {
    try { return run(argc,argv); }
    catch(const std::exception& error) { std::cerr<<"FAIL: "<<error.what()<<std::endl; return 1; }
}
