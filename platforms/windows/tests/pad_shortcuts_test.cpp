// Native Windows test: real Rich Edit controls, MSG dispatch and shared Rust DLL.
// The production event loop and actions are compiled here, not reimplemented.
#define NEPTYPE_PAD_SHORTCUT_TEST
#include "../main.cpp"
#include <cassert>
#include <chrono>
#include <functional>
#include <iostream>
#include <thread>

namespace {
HWND testWindow{};
void pump() {
    MSG message{};
    while(PeekMessageW(&message,nullptr,0,0,PM_REMOVE)) {
        if(message.message!=WM_QUIT) dispatchPadMessage(testWindow,message);
    }
}
void waitFor(const std::function<bool()>& predicate) {
    const auto deadline=std::chrono::steady_clock::now()+std::chrono::seconds(10);
    while(!predicate() && std::chrono::steady_clock::now()<deadline) {
        pump(); std::this_thread::sleep_for(std::chrono::milliseconds(5));
    }
    assert(predicate());
}
void prepare(const wchar_t* value) {
    SetFocus(source);
    if(worker) worker->forget_learned(); // independent cases; persistence has separate assertions
    // Let the shared composer observe Clear so a previous choice for the same
    // spelling cannot leak into the next independent key-event case.
    SetWindowTextW(source,L""); SendMessageW(source,EM_SETSEL,0,0); updateDocument();
    waitFor([] { return candidateView.ready && candidateView.generation==generation && editorText(result).empty(); });
    SetWindowTextW(source,value);
    const auto length=GetWindowTextLengthW(source);
    SendMessageW(source,EM_SETSEL,length,length);
    updateDocument();
    waitFor([] { return candidateView.ready && candidateView.generation==generation; });
}
void key(HWND editor, UINT value, bool ctrl=false, bool shift=false, bool alt=false, bool repeat=false) {
    BYTE previous[256]{}, state[256]{};
    assert(GetKeyboardState(previous));
    if(ctrl) state[VK_CONTROL]=state[VK_LCONTROL]=0x80;
    if(shift) state[VK_SHIFT]=state[VK_LSHIFT]=0x80;
    if(alt) state[VK_MENU]=state[VK_LMENU]=0x80;
    assert(SetKeyboardState(state));
    MSG event{}; event.hwnd=editor; event.message=WM_KEYDOWN; event.wParam=value;
    event.lParam=1 | (repeat ? (1LL<<30) : 0);
    dispatchPadMessage(testWindow,event);
    pump();
    assert(SetKeyboardState(previous));
}
}
// Words as they stand in the pad, without the clean start of prepare().
void write(const wchar_t* value) {
    SetWindowTextW(source,value);
    const auto length=GetWindowTextLengthW(source); SendMessageW(source,EM_SETSEL,length,length);
    updateDocument();
    waitFor([] { return candidateView.ready && candidateView.generation==generation; });
}
void hidePad() { SendMessageW(testWindow,WM_CLOSE,0,0); pump(); assert(!IsWindowVisible(testWindow)); }
void openPad() { showPad(testWindow); waitFor([] { return candidateView.ready && candidateView.generation==generation && worker->digits_default(neptype::kAllNepali); }); }
void wordsSaved(int64_t revision) { SendMessageW(testWindow,wordsMessage,0,static_cast<LPARAM>(revision)); }
// Newer words were saved: only a hidden pad without text lets its engine go, and nothing a person can see changes.
void newWordsInThePad() {
    backgroundStart=true; savedWords=0; prepare(L"");
    waitFor([] { return worker->words_revision() && worker->digits_default(neptype::kAllNepali); });
    const auto used=*worker->words_revision();
    wordsSaved(used+1); assert(worker); // shown and empty
    prepare(L"pan"); key(source,'I'); // typed, so that it can be undone
    waitFor([] { return candidateView.ready && candidateView.generation==generation && editorText(source)==L"pani"; });
    key(source,'2',true); waitFor([] { return candidateView.ready && editorText(result)==L"पानी"; });
    hidePad(); wordsSaved(used+1); assert(worker); // hidden with text and a chosen spelling
    openPad(); updateDocument();
    waitFor([] { return candidateView.ready && candidateView.generation==generation; });
    assert(editorText(source)==L"pani" && editorText(result)==L"पानी");
    key(source,'2',true); waitFor([] { return candidateView.ready; }); // picked twice, so learned
    key(source,'Z',true); assert(editorText(source)==L"pan"); // undo goes on from before it was hidden
    savedWords=0; write(L""); hidePad();
    wordsSaved(used); assert(worker); // these are in use already
    const auto digitsSaved=neptype::load_nepali_digits(neptype::kAllNepali);
    const bool digits=nepaliDigits(neptype::kAllNepali);
    const int mode=outputMode; allNepaliDigitsDefault=-1;
    wordsSaved(used+1); assert(!worker);
    assert(nepaliDigits(neptype::kAllNepali)==digits && (digitsSaved || digits)); // the menu's item, with no engine
    openPad(); assert(worker && outputMode==mode);
    write(L"pani"); assert(editorText(result)==L"पानी"); // still learned
    // The report names the words in use, not the saved ones.
    assert(reportLink().find("&words="+std::to_string(used)+"&typed=pani")!=std::string::npos);
    write(L""); hidePad(); assert(!worker); // hiding looks too
    openPad(); backgroundStart=false; savedWords=0;
}
// With files of revision 900001 and 900002 that this engine accepts, see words.py.
void savedWordsInThePad(const std::filesystem::path& first, const std::filesystem::path& second, const std::filesystem::path& folder) {
    const auto save=[&](const std::filesystem::path& file) { std::filesystem::create_directories(folder); std::filesystem::copy_file(file,folder/L"words.txt",std::filesystem::copy_options::overwrite_existing); };
    // The menu asks for the digits before the pad was ever opened.
    save(first); assert(!worker && !neptype::load_nepali_digits(neptype::kAllNepali));
    nepaliDigits(neptype::kAllNepali); openPad();
    waitFor([] { return allNepaliDigitsDefault.load()==1; });
    write(L"qwxqz"); assert(editorText(result)==L"नेप्टाइप" && worker->words_revision()==900001);
    save(second); wordsSaved(900002); write(L"qwxqz"); assert(editorText(result)==L"नेप्टाइप"); // in use: nothing changes
    // Something else holds the engine while the pad starts it again: the older words once more, and the
    // newer ones after the next time it is hidden.
    write(L"");
    const auto held=LoadLibraryW(std::filesystem::u8path(engineLibrary()).c_str()); assert(held);
    hidePad(); assert(!worker);
    openPad(); assert(worker->words_revision()==900001);
    FreeLibrary(held);
    hidePad(); assert(!worker);
    openPad(); assert(worker->words_revision()==900002);
    write(L"qwxqz"); assert(editorText(result)==L"दुई");
    std::cout << "The pad uses saved words, and newer ones once it was hidden with no text\n";
}
int main(int argc, char** argv) {
    const auto stateRoot=std::filesystem::temp_directory_path()/(L"NepType-shortcuts-"+std::to_wstring(GetCurrentProcessId())+L"-"+std::to_wstring(GetTickCount64()));
    assert(std::filesystem::create_directory(stateRoot));
    struct Cleanup { std::filesystem::path root; ~Cleanup() { std::error_code ec; std::filesystem::remove_all(root,ec); } } cleanup{stateRoot};
    assert(SetEnvironmentVariableW(L"LOCALAPPDATA",stateRoot.c_str()));
    std::filesystem::create_directory(stateRoot/L"NepType");
    { std::ofstream guide(stateRoot/L"NepType"/L"guide"); guide << "1"; }
    if(argc==3) { backgroundStart=true; testWordsFolder=utf8((stateRoot/L"words").wstring()); }
    const auto richEdit=LoadLibraryW(L"Msftedit.dll"); assert(richEdit);
    INITCOMMONCONTROLSEX common{sizeof(common),ICC_WIN95_CLASSES}; InitCommonControlsEx(&common);
    backgroundBrush=CreateSolidBrush(background); surfaceBrush=CreateSolidBrush(surface);
    bodyFont=inputFont=outputFont=smallFont=brandFont=reinterpret_cast<HFONT>(GetStockObject(DEFAULT_GUI_FONT));
    WNDCLASSW type{}; type.lpfnWndProc=WindowProc; type.hInstance=GetModuleHandleW(nullptr);
    type.lpszClassName=L"NepTypeShortcutTest";
    assert(RegisterClassW(&type));
    testWindow=CreateWindowExW(0,type.lpszClassName,L"NepType shortcut test",WS_OVERLAPPEDWINDOW,
        0,0,720,540,nullptr,nullptr,type.hInstance,nullptr);
    assert(testWindow);
    if(backgroundStart) {
        savedWordsInThePad(argv[1],argv[2],std::filesystem::u8path(testWordsFolder));
        DestroyWindow(testWindow); pump(); return 0;
    }
    ShowWindow(testWindow,SW_SHOWNOACTIVATE); SetActiveWindow(testWindow);

    prepare(L"pani");
    assert(editorText(result)==L"पनि");
    assert(editorText(suggestions[1])==L"पानी  Ctrl+2");
    // A 720-wide window fits more than the old fixed three short choices.
    assert(shownCandidates.size()>=std::min<size_t>(allCandidates.size(),4));
    key(source,'2',true);
    waitFor([] { return candidateView.ready && editorText(result)==L"पानी"; });
    assert(editorText(source)==L"pani");
    // The pick is counted in the engine's table beside the draft; one pick moves nothing yet.
    assert(local && local->save());
    const neptype::LocalExperience restored(stateRoot/L"NepType");
    assert(restored.learned().find("\"pani\"")!=std::string::npos && restored.learned().find("पानी")!=std::string::npos);

    prepare(L"pani");
    SendMessageW(source,EM_SETSEL,0,4);
    waitFor([] { return candidateView.ready && candidateView.selectionStart==0; });
    key(source,'2',true);
    waitFor([] { return candidateView.ready && editorText(result)==L"पानी"; });
    assert(editorText(source)==L"pani");
    assert(shownCandidates[0]=="पनि"); // one pick does not move a word
    key(source,'2',true);
    waitFor([] { return candidateView.ready && editorText(result)==L"पानी" && !shownCandidates.empty() && shownCandidates[0]=="पानी"; });
    // picked twice, the learned alternative moves to slot 1
    key(source,'1',true);
    waitFor([] { return candidateView.ready && editorText(result)==L"पानी"; });
    key(source,'2',true);
    waitFor([] { return candidateView.ready && editorText(result)==L"पनि"; });
    // The row fills its width, so the original's slot depends on how many fit;
    // it is always shown, and its own Ctrl+number restores it.
    const auto original=std::find(shownCandidates.begin(),shownCandidates.end(),std::string("pani"));
    assert(original!=shownCandidates.end());
    const auto originalSlot=static_cast<size_t>(original-shownCandidates.begin());
    assert(originalSlot<neptype::kMaxPadCandidates && editorText(suggestions[originalSlot])==L"pani  Ctrl+"+std::to_wstring(originalSlot+1));
    key(source,static_cast<UINT>('1'+originalSlot),true);
    waitFor([] { return candidateView.ready && editorText(result)==L"pani"; });

    prepare(L"pani");
    SetFocus(result); key(result,'2',true);
    waitFor([] { return candidateView.ready && editorText(result)==L"पानी"; });
    assert(editorText(source)==L"pani");

    prepare(L"pani");
    const auto beforeRepeat=generation;
    key(source,'2',true,false,false,true);
    assert(generation==beforeRepeat && editorText(result)==L"पनि");
    updateDocument(); const auto pending=generation;
    key(source,'2',true);
    assert(generation==pending); // key cannot submit a stale choice during lookup
    waitFor([] { return candidateView.ready; });

    prepare(L"pani");
    const auto oldGeneration=generation;
    SendMessageW(source,EM_SETEVENTMASK,0,0);
    SendMessageW(source,EM_SETSEL,0,0); // notification deliberately delayed
    key(source,'2',true);
    assert(generation==oldGeneration && editorText(result)==L"पनि");
    SetWindowTextW(source,L"mero");
    key(source,'2',true);
    assert(generation==oldGeneration && editorText(source)==L"mero");
    SendMessageW(source,EM_SETEVENTMASK,0,ENM_CHANGE|ENM_SELCHANGE);

    prepare(L"pani");
    SendMessageW(source,WM_IME_STARTCOMPOSITION,0,0);
    const auto composingGeneration=generation;
    key(source,'2',true);
    assert(sourceComposing && generation==composingGeneration && editorText(source)==L"pani");
    SendMessageW(source,WM_IME_ENDCOMPOSITION,0,0);
    assert(!sourceComposing);

    prepare(L"");
    PARAFORMAT2 before{},after{}; before.cbSize=sizeof(before); after.cbSize=sizeof(after);
    SendMessageW(source,EM_GETPARAFORMAT,0,reinterpret_cast<LPARAM>(&before));
    key(source,'2',true);
    SendMessageW(source,EM_GETPARAFORMAT,0,reinterpret_cast<LPARAM>(&after));
    assert(editorText(source).empty() && before.dyLineSpacing==after.dyLineSpacing
        && before.bLineSpacingRule==after.bLineSpacingRule);

    prepare(L"pani");
    key(source,'A',true);
    DWORD start=0,end=0; SendMessageW(source,EM_GETSEL,reinterpret_cast<WPARAM>(&start),reinterpret_cast<LPARAM>(&end));
    assert(start==0 && end==4); // normal Rich Edit editing command still works
    key(source,'7');
    waitFor([] { return editorText(source)==L"7"; });
    key(source,VK_BACK);
    waitFor([] { return editorText(source).empty(); });

    // "Wrong word?" takes the word at the caret, as the result shows it.
    assert(reportLink()=="https://neptype.com/report/#platform=windows&mode=mixed&version=dev");
    prepare(L"ma pani");
    key(source,'2',true);
    waitFor([] { return candidateView.ready && editorText(result)==L"म पानी"; });
    const auto link=reportLink();
    const auto pani=std::string("&typed=pani&gave=")+"%E0%A4%AA%E0%A4%BE%E0%A4%A8%E0%A5%80&choice=";
    assert(link.find(pani)!=std::string::npos && link.find("&sentence=")!=std::string::npos);
    assert(IsWindowVisible(wrongWordButton) && editorText(source)==L"ma pani");

    // Appearance: stored preference, menu radio checks, header control keyboard and caret/draft preservation.
    {
        using neptype::appearance::Preference;
        const auto read_appearance = [&] {
            std::ifstream in(stateRoot / L"NepType" / L"appearance");
            std::string value; in >> value; return value;
        };
        assert(appearanceState.preference == Preference::dark && appearanceState.dark);
        assert(read_appearance() == "dark");
        HMENU menu = CreatePopupMenu();
        appendAppearanceMenu(menu);
        assert(GetMenuItemCount(menu) == 1);
        wchar_t menuName[64]{};
        GetMenuStringW(menu, 0, menuName, 64, MF_BYPOSITION);
        assert(std::wstring(menuName) == L"Appearance");
        const HMENU sub = GetSubMenu(menu, 0);
        assert(sub && GetMenuItemCount(sub) == 3);
        wchar_t systemLabel[64]{};
        GetMenuStringW(sub, appearanceSystemID, systemLabel, 64, MF_BYCOMMAND);
        assert(std::wstring(systemLabel) == (appearanceState.system_dark ? L"System (dark now)" : L"System (light now)"));
        assert((GetMenuState(sub, appearanceDarkID, MF_BYCOMMAND) & MF_CHECKED) != 0);
        assert((GetMenuState(sub, appearanceLightID, MF_BYCOMMAND) & MF_CHECKED) == 0);
        DestroyMenu(menu);

        // Tab types a tab in the Roman input and leaves the read-only output; F6 is the keyboard way to the appearance control and back.
        prepare(L"ma");
        key(source, VK_TAB);
        assert(editorText(source) == L"ma\t" && GetFocus() == source);
        waitFor([] { return candidateView.ready && candidateView.generation == generation; });
        key(source, 'Z', true); // one undo takes the tab out again
        assert(editorText(source) == L"ma");
        key(source, 'Y', true);
        assert(editorText(source) == L"ma\t");
        waitFor([] { return candidateView.ready && candidateView.generation == generation; });
        SetFocus(result);
        const auto outputBefore = editorText(result);
        key(result, VK_TAB);
        assert(editorText(result) == outputBefore && GetFocus() && GetFocus() != result);
        for (const HWND editor : {source, result}) { // Shift+Tab goes back without typing
            const auto before = editorText(editor);
            SetFocus(editor);
            key(editor, VK_TAB, false, true);
            assert(editorText(editor) == before && GetFocus() && GetFocus() != editor);
        }
        for (const HWND editor : {source, result}) {
            const auto textBefore = editorText(editor);
            SetFocus(editor);
            key(editor, VK_F6, true); // only plain F6 is the shortcut
            assert(GetFocus() == editor);
            key(editor, VK_F6);
            assert(GetFocus() == appearanceControl->hwnd() && editorText(editor) == textBefore);
            key(appearanceControl->hwnd(), VK_F6, false, false, false, true); // a held key does not bounce back
            assert(GetFocus() == appearanceControl->hwnd());
            key(appearanceControl->hwnd(), VK_F6);
            assert(GetFocus() == source);
        }

        // UI Automation reads the control as a group; asking for its provider also
        // exercises the disconnect when the window is destroyed at the end.
        {
            auto* root = new neptype::appearance::ui::SegmentedAccessibleRoot(appearanceControl.get());
            VARIANT type{};
            assert(root->GetPropertyValue(UIA_LocalizedControlTypePropertyId, &type) == S_OK);
            assert(type.vt == VT_BSTR && std::wstring(type.bstrVal) == L"group");
            VariantClear(&type); root->detach(); root->Release();
            SendMessageW(appearanceControl->hwnd(), WM_GETOBJECT, 0, static_cast<LPARAM>(UiaRootObjectId));
        }

        // Typed text has an undo buffer we can check after switching appearance.
        prepare(L"");
        key(source, 'A'); key(source, 'B');
        waitFor([] { return editorText(source) == L"ab"; });
        SendMessageW(source, EM_SETSEL, 1, 1);
        key(source, 'X');
        waitFor([] { return editorText(source) == L"axb"; });
        SendMessageW(source, EM_SETSEL, 1, 1);
        const auto sourceBefore = editorText(source);
        key(source, '2', true);
        waitFor([] { return candidateView.ready; });
        const auto resultBefore = editorText(result);
        DWORD selectStart = 0, selectEnd = 0;
        SendMessageW(source, EM_GETSEL, reinterpret_cast<WPARAM>(&selectStart), reinterpret_cast<LPARAM>(&selectEnd));
        const auto generationBefore = generation;
        const bool readyBefore = candidateView.ready;
        const auto candidatesBefore = shownCandidates;
        const bool suggestionEnabledBefore = IsWindowEnabled(suggestions[0]) != FALSE;
        assert(appearanceControl && appearanceControl->hwnd() && IsWindow(appearanceControl->hwnd()));
        RECT appearanceRect{};
        GetWindowRect(appearanceControl->hwnd(), &appearanceRect);
        assert(appearanceRect.right - appearanceRect.left >= MulDiv(96, dpi, 96));
        assert(appearanceRect.bottom - appearanceRect.top >= MulDiv(32, dpi, 96));

        // Home moves the selected option and applies Light immediately.
        SendMessageW(appearanceControl->hwnd(), WM_KEYDOWN, VK_HOME, 0);
        pump();
        appearanceControl->snap_animation();
        assert(appearanceState.preference == Preference::light && !appearanceState.dark);
        assert(background == RGB(0xF4, 0xF4, 0xF2) && surface == RGB(0xFF, 0xFF, 0xFF) && ink == RGB(0x1D, 0x1D, 0x1C));
        assert(appearanceControl->preference() == Preference::light && !appearanceControl->dark());
        assert(read_appearance() == "light");
        assert(editorText(source) == sourceBefore && editorText(result) == resultBefore);
        assert(generation == generationBefore && candidateView.ready == readyBefore && shownCandidates == candidatesBefore);
        assert((IsWindowEnabled(suggestions[0]) != FALSE) == suggestionEnabledBefore);
        DWORD afterStart = 0, afterEnd = 0;
        SendMessageW(source, EM_GETSEL, reinterpret_cast<WPARAM>(&afterStart), reinterpret_cast<LPARAM>(&afterEnd));
        assert(afterStart == selectStart && afterEnd == selectEnd);
        // Undo/redo still walk the typing history after the theme changed.
        key(source, 'Z', true);
        waitFor([&] { return editorText(source) == L"ab"; });
        key(source, 'Y', true);
        waitFor([&] { return editorText(source) == sourceBefore; });
        SendMessageW(source, EM_SETSEL, 1, 1);

        // End selects Dark, and the menu command changes it back through the same path.
        SendMessageW(appearanceControl->hwnd(), WM_KEYDOWN, VK_END, 0);
        pump();
        appearanceControl->snap_animation();
        assert(appearanceState.preference == Preference::dark && appearanceState.dark && read_appearance() == "dark");
        assert(background == RGB(30, 30, 30) && surface == RGB(39, 39, 39) && ink == RGB(232, 232, 232));
        SendMessageW(testWindow, WM_COMMAND, appearanceLightID, 0);
        pump();
        appearanceControl->snap_animation();
        assert(appearanceState.preference == Preference::light && appearanceControl->preference() == Preference::light);
        SendMessageW(testWindow, WM_COMMAND, appearanceLightID, 0); // choosing the same option writes nothing new
        assert(editorText(source) == sourceBefore && editorText(result) == resultBefore);

        // Space and Enter activate through the real message loop; Escape leaves the control.
        chooseAppearance(Preference::dark, testWindow, false);
        SetFocus(appearanceControl->hwnd());
        const auto activations = appearanceControl->activation_count();
        for (const auto key : {VK_RETURN, VK_SPACE}) {
            MSG event{}; event.hwnd = appearanceControl->hwnd(); event.message = WM_KEYDOWN; event.wParam = key; event.lParam = 1;
            dispatchPadMessage(testWindow, event); pump();
            assert(appearanceControl->activation_count() == activations + (key == VK_RETURN ? 1u : 2u));
            assert(GetFocus() == appearanceControl->hwnd());
        }
        SendMessageW(appearanceControl->hwnd(), WM_KEYDOWN, VK_ESCAPE, 0);
        pump();
        assert(GetFocus() == source);
        assert(appearanceState.preference == Preference::dark && editorText(source) == sourceBefore);
    }

    newWordsInThePad();
    DestroyWindow(testWindow); pump();
    DeleteObject(backgroundBrush); DeleteObject(surfaceBrush); FreeLibrary(richEdit);
    std::cout << "Native Rich Edit shortcut, staleness, composition and editing checks passed\n";
}
