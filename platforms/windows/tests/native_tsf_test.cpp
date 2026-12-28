// Windows SDK + real Microsoft TSF context and text store. This exercises the
// production DLL/engine, not fake_tsf.h. On a disposable CI VM (or explicit
// clean-desktop opt-in), it registers a process-scoped profile, routes keys
// through TSF, restores the previous profile and unregisters. It does not claim
// testing the product installer, Office, browsers or app-specific undo.
#include "windows_support.h"
#include "field_policy.h"
#include <textstor.h>
#include <uiautomation.h>
#include <oleauto.h>
#include <cstdlib>
#include <cstring>
#include <cwchar>
#include <sstream>
#include <algorithm>
#include <iostream>
#include <vector>

using namespace neptype::tsf;
static void require(bool value,const char* expression,int line) {
    if (!value) throw std::runtime_error(std::string("Native TSF check at line ")+std::to_string(line)+": "+expression);
}
#define CHECK(expression) require(!!(expression),#expression,__LINE__)
static void require_hr(const char* name,HRESULT value) {
    if (FAILED(value)) { std::ostringstream message; message<<name<<": HRESULT 0x"<<std::hex<<static_cast<unsigned long>(value); throw std::runtime_error(message.str()); }
}
struct ComRuntime {
    bool initialized=false;
    ComRuntime() { require_hr("CoInitializeEx",CoInitializeEx(nullptr,COINIT_APARTMENTTHREADED)); initialized=true; }
    void close() { if(initialized) CoUninitialize(); initialized=false; }
    ~ComRuntime() { close(); }
};
struct Library {
    HMODULE value=nullptr;
    explicit Library(const wchar_t* path):value(LoadLibraryW(path)) { CHECK(value); }
    ~Library() { if(value) FreeLibrary(value); }
};
#ifndef TF_IPPMF_FORPROCESS
#define TF_IPPMF_FORPROCESS 0x10000000
#define TF_IPPMF_ENABLEPROFILE 0x00000001
#endif
struct RegisteredProfile {
    using Entry=HRESULT (__stdcall*)();
    inline static constexpr GUID test_profile{0xb6a68f96,0x5819,0x4b7f,{0x85,0x69,0xa1,0x15,0x90,0xd1,0x20,0x03}};
    Entry unregister=nullptr;
    ComPtr<ITfInputProcessorProfiles> profiles;
    ComPtr<ITfInputProcessorProfileMgr> manager;
    TF_INPUTPROCESSORPROFILE previous{};
    LANGID test_language=0;
    bool registered=false,active=false,restore=false,added_test=false;
    void begin(HMODULE library,bool use_existing) {
        // Refuse to overwrite a real user installation, even with explicit opt-in.
        HKEY existing=nullptr;
        auto error=RegOpenKeyExW(HKEY_LOCAL_MACHINE,L"SOFTWARE\\Classes\\CLSID\\{B6A68F96-5819-4B7F-8569-A11590D12001}",0,KEY_READ,&existing);
        if(error==ERROR_SUCCESS) { RegCloseKey(existing); CHECK(use_existing); }
        else { CHECK(error==ERROR_FILE_NOT_FOUND); CHECK(!use_existing); }
        auto registration=reinterpret_cast<Entry>(GetProcAddress(library,"DllRegisterServer"));
        unregister=reinterpret_cast<Entry>(GetProcAddress(library,"DllUnregisterServer")); CHECK(registration && unregister);
        if(use_existing) {
            wchar_t actual[32768]{},expected[32768]{}; DWORD size=sizeof(actual);
            CHECK(RegGetValueW(HKEY_LOCAL_MACHINE,L"SOFTWARE\\Classes\\CLSID\\{B6A68F96-5819-4B7F-8569-A11590D12001}\\InprocServer32",nullptr,RRF_RT_REG_SZ|(sizeof(void*)==8?RRF_SUBKEY_WOW6464KEY:RRF_SUBKEY_WOW6432KEY),nullptr,actual,&size)==ERROR_SUCCESS);
            CHECK(GetModuleFileNameW(library,expected,32768)>0); CHECK(_wcsicmp(actual,expected)==0);
        } else { require_hr("DllRegisterServer",registration()); registered=true; }
        require_hr("Create profiles",CoCreateInstance(CLSID_TF_InputProcessorProfiles,nullptr,CLSCTX_INPROC_SERVER,IID_ITfInputProcessorProfiles,reinterpret_cast<void**>(profiles.put())));
        require_hr("Query profile manager",profiles->QueryInterface(IID_ITfInputProcessorProfileMgr,reinterpret_cast<void**>(manager.put())));
        restore=manager->GetActiveProfile(GUID_TFCAT_TIP_KEYBOARD,&previous)==S_OK;
        require_hr("Get current language",profiles->GetCurrentLanguage(&test_language));
        BSTR prior_test=nullptr;
        const auto prior_result=profiles->GetLanguageProfileDescription(service_id,test_language,test_profile,&prior_test);
        const bool test_exists=prior_result==S_OK && prior_test; SysFreeString(prior_test);
        CHECK(!test_exists);
        // Exercise real profile activation in the current input language. The
        // production Nepali profile is also registered, without installing a
        // language pack or changing the runner's default input language.
        constexpr wchar_t name[]=L"NepType CI native input test";
        wchar_t path[32768]{}; const auto length=GetModuleFileNameW(library,path,32768); CHECK(length && length<32768);
        require_hr("Add test profile",profiles->AddLanguageProfile(service_id,test_language,test_profile,name,static_cast<ULONG>(std::size(name)-1),path,length,0));
        added_test=true;
        require_hr("Enable test profile",profiles->EnableLanguageProfile(service_id,test_language,test_profile,TRUE));
        const auto result=manager->ActivateProfile(TF_PROFILETYPE_INPUTPROCESSOR,test_language,service_id,test_profile,nullptr,TF_IPPMF_FORPROCESS|TF_IPPMF_ENABLEPROFILE);
        require_hr("Activate test profile",result); CHECK(result==S_OK); active=true;
    }
    HRESULT finish() {
        HRESULT result=S_OK;
        if(active && manager) {
            result=manager->DeactivateProfile(TF_PROFILETYPE_INPUTPROCESSOR,test_language,service_id,test_profile,nullptr,TF_IPPMF_FORPROCESS);
            active=false;
        }
        if(restore && manager) {
            const auto hr=manager->ActivateProfile(previous.dwProfileType,previous.langid,previous.clsid,previous.guidProfile,
                previous.dwProfileType==TF_PROFILETYPE_KEYBOARDLAYOUT ? previous.hkl : nullptr,TF_IPPMF_FORPROCESS);
            if(FAILED(hr)) result=hr;
            restore=false;
        }
        if(added_test && profiles) { const auto hr=profiles->RemoveLanguageProfile(service_id,test_language,test_profile); if(FAILED(hr)) result=hr; added_test=false; }
        manager.reset(); profiles.reset();
        if(registered && unregister) { const auto hr=unregister(); if(FAILED(hr)) result=hr; registered=false; }
        return result;
    }
    ~RegisteredProfile() { if(FAILED(finish())) std::cerr<<"Native TSF profile cleanup failed"<<std::endl; }
};
struct Store final : ITextStoreACP, ITfInputScope {
    ULONG refs = 1;
    ComPtr<ITextStoreACPSink> sink;
    std::wstring text;
    LONG start = 0, end = 0;
    bool locked = false, deny = false, readonly = false;
    bool scope_requested = false;
    InputScope scope = IS_DEFAULT;
    HWND window = nullptr;
    HRESULT STDMETHODCALLTYPE QueryInterface(REFIID iid, void** out) override {
        if (!out) return E_POINTER; *out = nullptr;
        if (iid == IID_IUnknown || iid == IID_ITextStoreACP) *out = static_cast<ITextStoreACP*>(this);
        else if (iid == IID_ITfInputScope) *out = static_cast<ITfInputScope*>(this);
        else return E_NOINTERFACE;
        AddRef(); return S_OK;
    }
    ULONG STDMETHODCALLTYPE AddRef() override { return ++refs; }
    ULONG STDMETHODCALLTYPE Release() override { return --refs; }
    HRESULT STDMETHODCALLTYPE AdviseSink(REFIID iid, IUnknown* value, DWORD) override {
        if (iid != IID_ITextStoreACPSink) return E_NOINTERFACE;
        return value->QueryInterface(iid,reinterpret_cast<void**>(sink.put()));
    }
    HRESULT STDMETHODCALLTYPE UnadviseSink(IUnknown*) override { sink.reset(); return S_OK; }
    HRESULT STDMETHODCALLTYPE RequestLock(DWORD flags, HRESULT* result) override {
        if (deny || locked || !sink) { *result = TS_E_SYNCHRONOUS; return S_OK; }
        locked = true; *result = sink->OnLockGranted(flags); locked = false; return S_OK;
    }
    HRESULT STDMETHODCALLTYPE GetStatus(TS_STATUS* status) override {
        status->dwDynamicFlags = readonly ? TS_SD_READONLY : 0;
        status->dwStaticFlags = TS_SS_NOHIDDENTEXT; return S_OK;
    }
    HRESULT STDMETHODCALLTYPE QueryInsert(LONG a, LONG b, ULONG n, LONG* first, LONG* last) override {
        if (a < 0 || b < a || b > static_cast<LONG>(text.size())) return TS_E_INVALIDPOS;
        *first = a; *last = a + static_cast<LONG>(n); return S_OK;
    }
    HRESULT STDMETHODCALLTYPE GetSelection(ULONG index, ULONG capacity, TS_SELECTION_ACP* selection, ULONG* count) override {
        *count = 0; if (!capacity || (index != 0 && index != TS_DEFAULT_SELECTION)) return E_INVALIDARG;
        selection->acpStart = start; selection->acpEnd = end; selection->style = {TS_AE_END,FALSE}; *count = 1; return S_OK;
    }
    HRESULT STDMETHODCALLTYPE SetSelection(ULONG count, const TS_SELECTION_ACP* selection) override {
        if (count != 1) return E_INVALIDARG;
        start = selection->acpStart; end = selection->acpEnd; return S_OK;
    }
    HRESULT STDMETHODCALLTYPE GetText(LONG a, LONG b, WCHAR* out, ULONG capacity, ULONG* read,
        TS_RUNINFO* runs, ULONG run_capacity, ULONG* run_count, LONG* next) override {
        if (b == -1) b = static_cast<LONG>(text.size());
        if (a < 0 || b < a || b > static_cast<LONG>(text.size())) return TS_E_INVALIDPOS;
        *read = std::min<ULONG>(capacity, static_cast<ULONG>(b-a));
        if (*read) std::copy_n(text.data()+a,*read,out);
        *next = a + static_cast<LONG>(*read); *run_count = 0;
        if (run_capacity && *read) { runs[0] = {*read,TS_RT_PLAIN}; *run_count = 1; }
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE SetText(DWORD, LONG a, LONG b, const WCHAR* value, ULONG size, TS_TEXTCHANGE* change) override {
        if (readonly) return TS_E_READONLY;
        if (a < 0 || b < a || b > static_cast<LONG>(text.size())) return TS_E_INVALIDPOS;
        *change = {a,b,a+static_cast<LONG>(size)};
        text.replace(static_cast<std::size_t>(a),static_cast<std::size_t>(b-a),value,size);
        start = end = a+static_cast<LONG>(size); return S_OK;
    }
    HRESULT STDMETHODCALLTYPE GetFormattedText(LONG,LONG,IDataObject**) override { return E_NOTIMPL; }
    HRESULT STDMETHODCALLTYPE GetEmbedded(LONG,REFGUID,REFIID,IUnknown**) override { return E_NOTIMPL; }
    HRESULT STDMETHODCALLTYPE QueryInsertEmbedded(const GUID*,const FORMATETC*,BOOL* allowed) override { *allowed=FALSE; return S_OK; }
    HRESULT STDMETHODCALLTYPE InsertEmbedded(DWORD,LONG,LONG,IDataObject*,TS_TEXTCHANGE*) override { return E_NOTIMPL; }
    HRESULT STDMETHODCALLTYPE InsertTextAtSelection(DWORD flags,const WCHAR* value,ULONG size,LONG* a,LONG* b,TS_TEXTCHANGE* change) override {
        if (a) *a=start; if (b) *b=start+static_cast<LONG>(size);
        if (flags & TS_IAS_QUERYONLY) return S_OK;
        return SetText(0,start,end,value,size,change);
    }
    HRESULT STDMETHODCALLTYPE InsertEmbeddedAtSelection(DWORD,IDataObject*,LONG*,LONG*,TS_TEXTCHANGE*) override { return E_NOTIMPL; }
    HRESULT request_scope(ULONG count,const TS_ATTRID* attributes) {
        scope_requested=count==0;
        for(ULONG i=0;i<count;++i) if(attributes[i]==GUID_PROP_INPUTSCOPE) scope_requested=true;
        return scope_requested ? S_OK : S_FALSE;
    }
    HRESULT STDMETHODCALLTYPE RequestSupportedAttrs(DWORD,ULONG count,const TS_ATTRID* attributes) override { return request_scope(count,attributes); }
    HRESULT STDMETHODCALLTYPE RequestAttrsAtPosition(LONG,ULONG count,const TS_ATTRID* attributes,DWORD) override { return request_scope(count,attributes); }
    HRESULT STDMETHODCALLTYPE RequestAttrsTransitioningAtPosition(LONG,ULONG,const TS_ATTRID*,DWORD) override { scope_requested=false; return S_FALSE; }
    HRESULT STDMETHODCALLTYPE FindNextAttrTransition(LONG,LONG halt,ULONG,const TS_ATTRID*,DWORD,LONG* next,BOOL* found,LONG* offset) override { *next=halt; *found=FALSE; *offset=0; return S_OK; }
    HRESULT STDMETHODCALLTYPE RetrieveRequestedAttrs(ULONG capacity,TS_ATTRVAL* values,ULONG* count) override {
        *count=0;
        if(capacity && scope_requested) {
            values[0].idAttr=GUID_PROP_INPUTSCOPE; values[0].dwOverlapId=1;
            VariantInit(&values[0].varValue); values[0].varValue.vt=VT_UNKNOWN;
            values[0].varValue.punkVal=static_cast<ITfInputScope*>(this); AddRef(); *count=1;
        }
        scope_requested=false; return S_OK;
    }
    HRESULT STDMETHODCALLTYPE GetInputScopes(InputScope** values,UINT* count) override {
        *values=static_cast<InputScope*>(CoTaskMemAlloc(sizeof(InputScope)));
        if(!*values) { *count=0; return E_OUTOFMEMORY; }
        **values=scope; *count=1; return S_OK;
    }
    HRESULT STDMETHODCALLTYPE GetPhrase(BSTR** values,UINT* count) override { *values=nullptr; *count=0; return S_OK; }
    HRESULT STDMETHODCALLTYPE GetRegularExpression(BSTR* value) override { *value=nullptr; return S_FALSE; }
    HRESULT STDMETHODCALLTYPE GetSRGS(BSTR* value) override { *value=nullptr; return S_FALSE; }
    HRESULT STDMETHODCALLTYPE GetXML(BSTR* value) override { *value=nullptr; return S_FALSE; }
    HRESULT STDMETHODCALLTYPE GetEndACP(LONG* length) override { *length=static_cast<LONG>(text.size()); return S_OK; }
    HRESULT STDMETHODCALLTYPE GetActiveView(TsViewCookie* view) override { *view=1; return S_OK; }
    HRESULT STDMETHODCALLTYPE GetACPFromPoint(TsViewCookie,const POINT*,DWORD,LONG*) override { return E_NOTIMPL; }
    bool fail_ext = false;
    HRESULT STDMETHODCALLTYPE GetTextExt(TsViewCookie,LONG,LONG,RECT* rect,BOOL* clipped) override {
        if (fail_ext) { *rect={0,0,0,0}; *clipped=FALSE; return TF_E_NOLAYOUT; }
        *rect={10,10,20,30}; *clipped=FALSE; return S_OK;
    }
    HRESULT STDMETHODCALLTYPE GetScreenExt(TsViewCookie,RECT* rect) override { *rect={0,0,800,600}; return S_OK; }
    HRESULT STDMETHODCALLTYPE GetWnd(TsViewCookie,HWND* out) override { *out=window; return S_OK; }
    void select(LONG a, LONG b) { start=a; end=b; if(sink) sink->OnSelectionChange(); }
    void replace(const wchar_t* value, LONG caret) {
        const TS_TEXTCHANGE change{0,static_cast<LONG>(text.size()),static_cast<LONG>(std::wcslen(value))};
        text=value; start=end=caret;
        if(sink) { sink->OnTextChange(0,&change); sink->OnSelectionChange(); }
    }
    void set_readonly(bool value) { readonly=value; if(sink) sink->OnStatusChange(TS_SD_READONLY); }
    void set_scope(InputScope value) { scope=value; if(sink) sink->OnAttrsChange(0,static_cast<LONG>(text.size()),1,&GUID_PROP_INPUTSCOPE); }
};
static void pump() { MSG message; while (PeekMessageW(&message,nullptr,0,0,PM_REMOVE)) { TranslateMessage(&message); DispatchMessageW(&message); } }
static std::wstring bstr_text(BSTR value) {
    if (!value) return {};
    std::wstring text(value, SysStringLen(value));
    SysFreeString(value);
    return text;
}
struct UiaCandidates {
    CONTROLTYPEID control_type = 0;
    std::wstring name;
    std::wstring automation_id;
    std::vector<std::wstring> rows;
    std::vector<bool> selected_rows;
    int selected = -1;
    int selected_count = 0;
};
static UiaCandidates read_uia_candidates(IUIAutomation* uia, HWND box) {
    UiaCandidates state;
    ComPtr<IUIAutomationElement> root;
    require_hr("UIA ElementFromHandle", uia->ElementFromHandle(box, root.put()));
    require_hr("UIA current control type", root->get_CurrentControlType(&state.control_type));
    BSTR root_name = nullptr;
    require_hr("UIA current name", root->get_CurrentName(&root_name));
    state.name = bstr_text(root_name);
    BSTR automation_id = nullptr;
    require_hr("UIA automation id", root->get_CurrentAutomationId(&automation_id));
    state.automation_id = bstr_text(automation_id);
    ComPtr<IUIAutomationCondition> all;
    require_hr("UIA CreateTrueCondition", uia->CreateTrueCondition(all.put()));
    ComPtr<IUIAutomationElementArray> children;
    require_hr("UIA FindAll children", root->FindAll(TreeScope_Children, all.get(), children.put()));
    int count = 0;
    require_hr("UIA child count", children->get_Length(&count));
    for (int i = 0; i < count; ++i) {
        ComPtr<IUIAutomationElement> child;
        require_hr("UIA GetElement", children->GetElement(i, child.put()));
        CONTROLTYPEID control_type = 0;
        require_hr("UIA child control type", child->get_CurrentControlType(&control_type));
        BSTR child_name = nullptr;
        require_hr("UIA child name", child->get_CurrentName(&child_name));
        const auto child_text = bstr_text(child_name);
        if (control_type == UIA_ButtonControlTypeId) {
            CHECK(child_text == L"Shortcut hints");
            continue;
        }
        CHECK(control_type == UIA_ListItemControlTypeId);
        state.rows.push_back(child_text);
        ComPtr<IUIAutomationSelectionItemPattern> item_pattern;
        require_hr("UIA SelectionItemPattern", child->GetCurrentPatternAs(UIA_SelectionItemPatternId,
            IID_IUIAutomationSelectionItemPattern, reinterpret_cast<void**>(item_pattern.put())));
        BOOL selected = FALSE;
        require_hr("UIA CurrentIsSelected", item_pattern->get_CurrentIsSelected(&selected));
        state.selected_rows.push_back(selected != FALSE);
    }
    ComPtr<IUIAutomationSelectionPattern> selection;
    require_hr("UIA SelectionPattern", root->GetCurrentPatternAs(UIA_SelectionPatternId,
        IID_IUIAutomationSelectionPattern, reinterpret_cast<void**>(selection.put())));
    ComPtr<IUIAutomationElementArray> selected;
    require_hr("UIA GetCurrentSelection", selection->GetCurrentSelection(selected.put()));
    require_hr("UIA selection count", selected->get_Length(&state.selected_count));
    if (state.selected_count == 1) {
        ComPtr<IUIAutomationElement> chosen;
        require_hr("UIA selected GetElement", selected->GetElement(0, chosen.put()));
        BSTR chosen_name = nullptr;
        require_hr("UIA selected name", chosen->get_CurrentName(&chosen_name));
        const auto name = bstr_text(chosen_name);
        for (std::size_t i = 0; i < state.rows.size(); ++i) {
            if (state.rows[i] == name) { state.selected = static_cast<int>(i); break; }
        }
    }
    return state;
}
static UiaCandidates wait_uia_selected(IUIAutomation* uia, HWND box, int expected_row, DWORD timeout_ms = 2000) {
    UiaCandidates state;
    const auto until = GetTickCount64() + timeout_ms;
    do {
        pump();
        state = read_uia_candidates(uia, box);
        if (state.selected == expected_row) return state;
        Sleep(10);
    } while (GetTickCount64() < until);
    return state;
}
struct Probe final : ITfEditSession {
    ITfContext* context; ULONG refs=1;
    explicit Probe(ITfContext* value):context(value) {}
    HRESULT STDMETHODCALLTYPE QueryInterface(REFIID iid,void** out) override {
        if (!out) return E_POINTER; *out=nullptr;
        if (iid!=IID_IUnknown && iid!=IID_ITfEditSession) return E_NOINTERFACE;
        *out=static_cast<ITfEditSession*>(this); AddRef(); return S_OK;
    }
    ULONG STDMETHODCALLTYPE AddRef() override { return ++refs; }
    ULONG STDMETHODCALLTYPE Release() override { return --refs; }
    HRESULT STDMETHODCALLTYPE DoEditSession(TfEditCookie cookie) override {
        TF_STATUS status{}; const auto hr=context->GetStatus(&status);
        std::cerr << "TSF probe: status=" << std::hex << static_cast<unsigned long>(hr)
            << " dynamic=" << status.dwDynamicFlags << std::dec
            << " disabled=" << disabled_compartment(context,GUID_COMPARTMENT_KEYBOARD_DISABLED)
            << " empty=" << disabled_compartment(context,GUID_COMPARTMENT_EMPTYCONTEXT)
            << " prose-allowed=" << allows_conversion(context,cookie) << std::endl;
        TF_SELECTION selected{}; ULONG count=0;
        const auto selection=context->GetSelection(cookie,TF_DEFAULT_SELECTION,1,&selected,&count);
        std::cerr<<"Scope probe selection="<<std::hex<<static_cast<unsigned long>(selection)<<std::dec<<" count="<<count;
        if(selected.range) {
            ComPtr<ITfReadOnlyProperty> property;
            const auto get=context->GetAppProperty(GUID_PROP_INPUTSCOPE,property.put());
            std::cerr<<" property="<<std::hex<<static_cast<unsigned long>(get)<<std::dec;
            if(property) { VARIANT value; VariantInit(&value); const auto read=property->GetValue(cookie,selected.range,&value);
                std::cerr<<" value-result="<<std::hex<<static_cast<unsigned long>(read)<<std::dec<<" type="<<value.vt; VariantClear(&value); }
            selected.range->Release();
        }
        std::cerr<<std::endl;
        return S_OK;
    }
};
static int run(int argc,wchar_t** argv) {
    CHECK(argc>=2 && argc<=4);
    const auto actions=std::getenv("GITHUB_ACTIONS"), environment=std::getenv("RUNNER_ENVIRONMENT");
    const bool hosted=actions && std::strcmp(actions,"true")==0 && environment && std::strcmp(environment,"github-hosted")==0;
    bool opted_in=false,use_existing=false;
    for(int i=2;i<argc;++i) {
        if(std::wcscmp(argv[i],L"--register-profile")==0) opted_in=true;
        else if(std::wcscmp(argv[i],L"--existing-registration")==0) use_existing=true;
        else CHECK(false);
    }
    if(!hosted && !opted_in) {
        std::cerr<<"Native profile test requires a clean elevated test desktop and explicit --register-profile, or an ephemeral GitHub-hosted runner."<<std::endl;
        return actions ? 1 : 77;
    }
    ComRuntime runtime;
    Store store;
    store.window = CreateWindowExW(0,L"STATIC",L"NepType native TSF integration",WS_OVERLAPPEDWINDOW,0,0,800,600,nullptr,nullptr,GetModuleHandleW(nullptr),nullptr);
    CHECK(store.window);
    ComPtr<ITfThreadMgr> thread;
    CHECK(SUCCEEDED(CoCreateInstance(CLSID_TF_ThreadMgr,nullptr,CLSCTX_INPROC_SERVER,IID_ITfThreadMgr,reinterpret_cast<void**>(thread.put()))));
    TfClientId client=TF_CLIENTID_NULL; CHECK(SUCCEEDED(thread->Activate(&client)));
    ComPtr<ITfDocumentMgr> document; CHECK(SUCCEEDED(thread->CreateDocumentMgr(document.put())));
    ComPtr<ITfContext> context; TfEditCookie cookie=0;
    CHECK(SUCCEEDED(document->CreateContext(client,0,static_cast<ITextStoreACP*>(&store),context.put(),&cookie)));
    CHECK(SUCCEEDED(document->Push(context.get()))); CHECK(SUCCEEDED(thread->SetFocus(document.get())));
    ComPtr<ITfDocumentMgr> previous_document;
    require_hr("Associate host window",thread->AssociateFocus(store.window,document.get(),previous_document.put()));
    ShowWindow(store.window,SW_SHOW); SetForegroundWindow(store.window); SetFocus(store.window); pump();
    Library library(argv[1]);
    RegisteredProfile profile;
    profile.begin(library.value,use_existing); pump();
    require_hr("Focus test document",thread->SetFocus(document.get()));
    ComPtr<ITfKeystrokeMgr> keys;
    CHECK(SUCCEEDED(thread->QueryInterface(IID_ITfKeystrokeMgr,reinterpret_cast<void**>(keys.put()))));
    CLSID foreground{};
    const auto deadline=GetTickCount64()+5000;
    do { pump(); keys->GetForeground(&foreground); if(foreground==service_id) break; Sleep(10); } while(GetTickCount64()<deadline);
    CHECK(foreground==service_id);
    ComPtr<ITfClientId> client_ids;
    CHECK(SUCCEEDED(thread->QueryInterface(IID_ITfClientId,reinterpret_cast<void**>(client_ids.put()))));
    TfClientId service_client=TF_CLIENTID_NULL;
    CHECK(SUCCEEDED(client_ids->GetClientId(service_id,&service_client))); CHECK(service_client!=TF_CLIENTID_NULL);
    CHECK(prose_scope(IS_DEFAULT) && prose_scope(IS_TEXT));
    for (const auto scope : {IS_PASSWORD,IS_URL,IS_EMAIL_SMTPEMAILADDRESS,IS_NUMBER,IS_TELEPHONE_FULLTELEPHONENUMBER,IS_PRIVATE}) CHECK(!prose_scope(scope));
    auto key=[&](UINT vk, bool control=false, bool shift=false, bool alt=false) {
        BYTE saved[256]{}, state[256]{}; GetKeyboardState(saved);
        state[VK_CONTROL] = control ? 0x80 : 0; state[VK_SHIFT] = shift ? 0x80 : 0; state[VK_MENU] = alt ? 0x80 : 0;
        SetKeyboardState(state);
        LPARAM flags=static_cast<LPARAM>(MapVirtualKeyW(vk,MAPVK_VK_TO_VSC))<<16;
        if (alt) flags |= 1LL << 29; // context code: Alt is down, as in WM_SYSKEYDOWN
        BOOL eaten=FALSE, tested=FALSE;
        auto before=store.text;
        CHECK(SUCCEEDED(keys->TestKeyDown(vk,flags,&tested)));
        CHECK(store.text==before); // test callbacks are read-only
        if(tested) CHECK(SUCCEEDED(keys->KeyDown(vk,flags,&eaten)));
        if (!eaten && tested) {
            std::cerr << "Synthetic key passed through: vk=" << vk << " text-length=" << store.text.size() << std::endl;
            Probe probe(context.get()); HRESULT result=E_FAIL;
            const auto request=context->RequestEditSession(service_client,&probe,TF_ES_SYNC|TF_ES_READ,&result);
            std::cerr << "Probe request=" << std::hex << static_cast<unsigned long>(request)
                << " result=" << static_cast<unsigned long>(result) << std::dec << std::endl;
        }
        BOOL up=FALSE,up_tested=FALSE; CHECK(SUCCEEDED(keys->TestKeyUp(vk,flags,&up_tested))); if(up_tested) CHECK(SUCCEEDED(keys->KeyUp(vk,flags,&up))); CHECK(up==eaten);
        SetKeyboardState(saved);
        return eaten != FALSE;
    };
    // Letters go in at once; their suggestions are worked out off this thread and the window
    // follows. Typed with no pause, so the lookups run behind the keys.
    auto choices_window=[] { return FindWindowW(L"NepTypeCandidateBox",L"NepType keyboard choices"); };
    auto wait_choices=[&](DWORD ms) -> HWND {
        const auto until=GetTickCount64()+ms;
        do { pump(); if(HWND found=choices_window()) return found; Sleep(5); } while(GetTickCount64()<until);
        return choices_window();
    };
    for (auto vk : {'G','H','A','R'}) CHECK(key(vk));
    CHECK(store.text==L"ghar");
    bool appeared=false;
    for(const auto until=GetTickCount64()+5000; !appeared && GetTickCount64()<until; Sleep(5)) { pump(); appeared=choices_window()!=nullptr; }
    CHECK(key(VK_DOWN)); // this key shows the window itself, where this desktop can show one
    const bool can_show=choices_window()!=nullptr;
    std::cerr<<"Choices window: after typing="<<appeared<<" after a key="<<can_show<<std::endl;
    CHECK(appeared==can_show);
    if (can_show) {
        // Narrator reads the ownerdraw candidate rows through UI Automation as a
        // list with list items and a single selected suggestion.
        ComPtr<IUIAutomation> uia;
        require_hr("Create UIA", CoCreateInstance(CLSID_CUIAutomation, nullptr, CLSCTX_INPROC_SERVER,
            IID_IUIAutomation, reinterpret_cast<void**>(uia.put())));
        const auto check_candidates = [&](int expected_row) {
            const auto state = wait_uia_selected(uia.get(), choices_window(), expected_row);
            CHECK(state.control_type == UIA_ListControlTypeId);
            CHECK(state.name == L"Suggested words");
            CHECK(state.automation_id == L"IME_Candidate_Window");
            CHECK(!state.rows.empty() && state.rows.size() == state.selected_rows.size());
            CHECK(state.selected == expected_row);
            CHECK(state.selected_count == 1);
            int selected_total = 0;
            for (std::size_t i = 0; i < state.selected_rows.size(); ++i) {
                if (state.selected_rows[i]) ++selected_total;
                const auto prefix = std::to_wstring(i + 1) + L" ";
                CHECK(state.rows[i].rfind(prefix, 0) == 0);
            }
            CHECK(selected_total == 1 && state.selected_rows[static_cast<std::size_t>(expected_row)]);
            return state.rows.size();
        };
        // The best converted choice is selected by default (choice 2); VK_DOWN
        // above already showed the box, moving from choice 2 to choice 3.
        const auto collapsed_rows = check_candidates(2);
        CHECK(collapsed_rows == 4);
        CHECK(key(VK_DOWN));
        check_candidates(3);
        CHECK(key(VK_UP));
        check_candidates(2);
        CHECK(key(VK_NEXT));
        const auto expanded_rows = check_candidates(2);
        CHECK(expanded_rows > collapsed_rows);
        CHECK(key(VK_DOWN));
        check_candidates(3);
        CHECK(key(VK_PRIOR));
        const auto fewer_rows = check_candidates(3);
        CHECK(fewer_rows == collapsed_rows);
        CHECK(key(VK_UP));
        check_candidates(2);
        // The shortcut panel exposes its key list to Narrator as live-region text.
        HWND info=FindWindowExW(choices_window(),nullptr,L"BUTTON",L"Shortcut hints");
        CHECK(info!=nullptr);
        SendMessageW(info,BM_CLICK,0,0);
        HWND panel=nullptr;
        for(const auto until=GetTickCount64()+2000; !panel && GetTickCount64()<until; Sleep(5)) { pump(); panel=FindWindowW(L"NepTypeShortcutPanel",nullptr); }
        CHECK(panel!=nullptr && IsWindowVisible(panel));
        wchar_t caption[2048]{};
        CHECK(GetWindowTextW(panel,caption,2048)>0);
        const std::wstring accessible(caption);
        CHECK(accessible.find(L"Shortcut keys")==0);
        CHECK(accessible.find(L"Space: Accept highlighted word")!=std::wstring::npos);
        CHECK(accessible.find(L"Ctrl+1–9: Pick suggestion directly")!=std::wstring::npos);
        SendMessageW(info,BM_CLICK,0,0);
        pump();
        CHECK(!IsWindowVisible(panel));
        // A transient Chromium TF_E_NOLAYOUT keeps the visible box exactly where it is.
        RECT before_box{}; CHECK(GetWindowRect(choices_window(),&before_box));
        store.fail_ext=true;
        CHECK(key(VK_DOWN));
        HWND kept=choices_window(); CHECK(kept!=nullptr);
        RECT after_box{}; CHECK(GetWindowRect(kept,&after_box));
        CHECK(after_box.left==before_box.left && after_box.top==before_box.top);
        store.fail_ext=false;
    }
    CHECK(key(VK_ESCAPE)); CHECK(store.text==L"ghar" && !choices_window());
    pump(); CHECK(!choices_window()); // a late answer does not bring it back
    // Space with no pause still writes the whole word, never an earlier part of it.
    store.replace(L"",0);
    for (auto vk : {'G','H','A','R'}) CHECK(key(vk));
    CHECK(key(VK_SPACE)); CHECK(store.text==L"घर ");
    Sleep(100); pump(); CHECK(store.text==L"घर " && !choices_window());
    if (can_show) {
        // Layout failure on the first key of the next word must not reuse the
        // previous word's caret: there is no box on screen to keep, so wait.
        store.fail_ext=true;
        CHECK(key('K'));
        Sleep(150); pump();
        CHECK(!choices_window());
        store.fail_ext=false;
        CHECK(key('A'));
        CHECK(wait_choices(5000)!=nullptr);
        CHECK(key(VK_ESCAPE));
        Sleep(50); pump(); CHECK(!choices_window());
        // The same after Esc keeps the Roman word and hides the box.
        store.replace(L"",0);
        for (auto vk : {'G','H','A','R'}) CHECK(key(vk));
        CHECK(wait_choices(5000)!=nullptr);
        CHECK(key(VK_ESCAPE)); CHECK(store.text==L"ghar" && !choices_window());
        store.fail_ext=true;
        CHECK(key('K'));
        Sleep(150); pump();
        CHECK(!choices_window());
        store.fail_ext=false;
        CHECK(key('A'));
        CHECK(wait_choices(5000)!=nullptr);
        CHECK(key(VK_ESCAPE)); CHECK(!choices_window());
    }
    store.replace(L"",0);
    for (auto vk : {'N','A','M','A','S','T','E'}) CHECK(key(vk));
    CHECK(store.text==L"namaste"); CHECK(key(VK_SPACE));
    CHECK(store.text==L"नमस्ते ");
    for (auto vk : {'M','A'}) CHECK(key(vk)); CHECK(key(VK_BACK)); CHECK(store.text==L"नमस्ते m");
    CHECK(key(VK_ESCAPE)); CHECK(store.text==L"नमस्ते m");
    // Selection replacement follows the real TSF range/composition semantics.
    store.select(0,6); CHECK(key('N')); CHECK(store.text==L"n m"); CHECK(key(VK_ESCAPE));
    // Mouse/caret relocation cannot redirect an old token's conversion.
    store.select(static_cast<LONG>(store.text.size()),static_cast<LONG>(store.text.size()));
    CHECK(key('M')); store.select(0,0); CHECK(key('A')); CHECK(key(VK_ESCAPE));
    CHECK(store.text==L"an mm");
    // A letter typed against a finished word corrects the whole word.
    store.replace(L"ma mail",7); CHECK(key('E')); CHECK(store.text==L"ma maile" && store.start==8);
    CHECK(key(VK_SPACE)); CHECK(store.text==L"ma मैले ");
    store.replace(L"male gare",2); CHECK(key('I')); CHECK(store.text==L"maile gare" && store.start==3);
    CHECK(key('X')); CHECK(key(VK_BACK)); CHECK(store.text==L"maile gare" && store.start==3);
    CHECK(key(VK_SPACE)); CHECK(store.text==L"मैले gare" && store.start==4); // no second space
    store.replace(L"मले गरे",1); CHECK(key('I')); CHECK(store.text==L"maile गरे" && store.start==3);
    CHECK(key(VK_SPACE)); CHECK(store.text==L"मैले गरे");
    store.replace(L"घर",2); CHECK(key('M')); CHECK(key('A')); CHECK(key(VK_SPACE)); CHECK(store.text==L"घरमा ");
    store.replace(L"me@gmil.com",5); CHECK(!key('A')); CHECK(store.text==L"me@gmil.com"); // the app types it
    // Right before a word a new word starts; the two read as one is the next choice.
    store.replace(L"aile gare",0); CHECK(key('M')); CHECK(store.text==L"maile gare" && store.start==1);
    CHECK(key(VK_DOWN)); CHECK(key(VK_SPACE)); CHECK(store.text==L"मैले gare" && store.start==4);
    // A full stop after a finished word is ।, with . as the other choice.
    store.replace(L"घर ",3); CHECK(key(VK_OEM_PERIOD)); CHECK(store.text==L"घर।" && store.start==3);
    CHECK(key('2',true)); CHECK(store.text==L"घर." && store.start==3);
    CHECK(key(VK_DOWN)); CHECK(store.text==L"घर।"); CHECK(key(VK_ESCAPE)); CHECK(!key(VK_DOWN)); CHECK(store.text==L"घर।");
    store.replace(L"घर",2); CHECK(key(VK_OEM_PERIOD)); CHECK(!key(VK_SPACE)); CHECK(store.text==L"घर।"); // the app types the space
    store.replace(L"डा",2); CHECK(key(VK_OEM_PERIOD)); CHECK(store.text==L"डा.");
    store.replace(L"घर ",3); for(int i=0;i<3;++i) CHECK(key(VK_OEM_PERIOD)); CHECK(store.text==L"घर ..."); CHECK(key(VK_ESCAPE));
    // A click away closes the choice.
    store.replace(L"घर",2); CHECK(key(VK_OEM_PERIOD)); store.select(0,0); CHECK(!key(VK_DOWN)); CHECK(store.text==L"घर।");
    // "Space before ।", turned on in the tray (another process) and off again: read at each full stop.
    const auto purnabiram_space=[](DWORD on){ return RegSetKeyValueW(HKEY_CURRENT_USER,L"Software\\NepType\\Keyboard",L"PurnabiramSpace",REG_DWORD,&on,sizeof(on))==ERROR_SUCCESS; };
    CHECK(purnabiram_space(1));
    store.replace(L"घर ",3); CHECK(key(VK_OEM_PERIOD)); CHECK(store.text==L"घर\u00a0।" && store.start==4);
    CHECK(key(VK_DOWN)); CHECK(store.text==L"घर." && store.start==3);
    CHECK(key(VK_DOWN)); CHECK(store.text==L"घर\u00a0।"); CHECK(key(VK_ESCAPE));
    store.replace(L"घर ",3); for(int i=0;i<3;++i) CHECK(key(VK_OEM_PERIOD)); CHECK(store.text==L"घर ..."); CHECK(key(VK_ESCAPE));
    CHECK(purnabiram_space(0));
    store.replace(L"घर ",3); CHECK(key(VK_OEM_PERIOD)); CHECK(store.text==L"घर।"); CHECK(key(VK_ESCAPE));
    store.replace(L"an mm",1);
    CHECK(key('M')); const auto unchanged=store.text;
    CHECK(!key(VK_LEFT)); CHECK(store.text==unchanged);
    store.set_readonly(true); CHECK(!key('X')); CHECK(store.text==unchanged); store.set_readonly(false);
    store.deny=true; CHECK(!key('X')); CHECK(store.text==unchanged); store.deny=false;
    for(const auto scope : {IS_PASSWORD,IS_URL,IS_EMAIL_SMTPEMAILADDRESS,IS_NUMBER,IS_PRIVATE}) {
        store.set_scope(scope); CHECK(!key('X')); CHECK(store.text==unchanged);
    }
    store.set_scope(IS_DEFAULT);
    // Ctrl+Shift+Space turns English on and off; Ctrl+Shift+Alt+Space swaps the Nepali modes.
    CHECK(key(VK_SPACE,true,true)); // Nepali + EN -> English
    CHECK(!key('X') && store.text==unchanged);
    CHECK(key(VK_SPACE,true,true)); // English -> back to the saved Nepali + EN
    CHECK(key(VK_SPACE,true,true,true)); // Nepali + EN -> All Nepali (saved)
    CHECK(key(VK_SPACE,true,true)); // All Nepali -> English
    CHECK(!key('X') && store.text==unchanged);
    CHECK(key(VK_SPACE,true,true,true)); // English -> the other Nepali mode: Nepali + EN (saved again)
    // Focus moving away and back re-reads the mode, as when another window of the app
    // (another UI thread) or another app changed it meanwhile.
    ComPtr<ITfDocumentMgr> other_document; CHECK(SUCCEEDED(thread->CreateDocumentMgr(other_document.put())));
    auto refocus=[&] {
        require_hr("Focus other document",thread->SetFocus(other_document.get())); pump();
        require_hr("Focus test document again",thread->SetFocus(document.get())); pump();
    };
    auto saved_nepali_mode=[] {
        DWORD value=99,size=sizeof(value);
        CHECK(RegGetValueW(HKEY_CURRENT_USER,L"Software\\NepType\\Keyboard",L"NepaliMode",RRF_RT_REG_DWORD,nullptr,&value,&size)==ERROR_SUCCESS);
        return value;
    };
    CHECK(saved_nepali_mode()==0);
    CHECK(key(VK_SPACE,true,true)); // English on in this app
    refocus();
    CHECK(!key('X') && store.text==unchanged); // still English after focus comes back
    CHECK(key(VK_SPACE,true,true)); // back to Nepali + EN
    // Another app saves All Nepali; this one picks it up at its next focus, so the swap goes to Nepali + EN.
    const DWORD all_nepali=2;
    CHECK(RegSetKeyValueW(HKEY_CURRENT_USER,L"Software\\NepType\\Keyboard",L"NepaliMode",REG_DWORD,&all_nepali,sizeof(all_nepali))==ERROR_SUCCESS);
    refocus();
    CHECK(key(VK_SPACE,true,true,true));
    CHECK(saved_nepali_mode()==0);
    other_document.reset();
    keys.reset(); client_ids.reset();
    require_hr("Deactivate/unregister test profile",profile.finish()); pump();
    ComPtr<ITfDocumentMgr> detached;
    require_hr("Restore host association",thread->AssociateFocus(store.window,previous_document.get(),detached.put()));
    detached.reset(); previous_document.reset();
    document->Pop(TF_POPF_ALL); context.reset(); document.reset(); thread->Deactivate(); thread.reset();
    pump(); DestroyWindow(store.window); store.window=nullptr; store.sink.reset();
    CoFreeUnusedLibraries(); runtime.close();
    auto unload=reinterpret_cast<HRESULT (__stdcall*)()>(GetProcAddress(library.value,"DllCanUnloadNow"));
    CHECK(unload && unload()==S_OK);
    // Candidate window classes must still work after the DLL is unloaded and loaded again in
    // the same process (the loader may reuse the same module handle and window class).
    CHECK(FreeLibrary(library.value));
    library.value=LoadLibraryW(argv[1]);
    CHECK(library.value!=nullptr);
    ComRuntime reloaded_runtime;
    Store reloaded_store;
    reloaded_store.window=CreateWindowExW(0,L"STATIC",L"NepType native TSF reload test",WS_OVERLAPPEDWINDOW,0,0,800,600,nullptr,nullptr,GetModuleHandleW(nullptr),nullptr);
    CHECK(reloaded_store.window);
    ComPtr<ITfThreadMgr> reloaded_thread;
    CHECK(SUCCEEDED(CoCreateInstance(CLSID_TF_ThreadMgr,nullptr,CLSCTX_INPROC_SERVER,IID_ITfThreadMgr,reinterpret_cast<void**>(reloaded_thread.put()))));
    TfClientId reloaded_client=TF_CLIENTID_NULL;
    CHECK(SUCCEEDED(reloaded_thread->Activate(&reloaded_client)));
    ComPtr<ITfDocumentMgr> reloaded_document;
    CHECK(SUCCEEDED(reloaded_thread->CreateDocumentMgr(reloaded_document.put())));
    ComPtr<ITfContext> reloaded_context; TfEditCookie reloaded_cookie=0;
    CHECK(SUCCEEDED(reloaded_document->CreateContext(reloaded_client,0,static_cast<ITextStoreACP*>(&reloaded_store),reloaded_context.put(),&reloaded_cookie)));
    CHECK(SUCCEEDED(reloaded_document->Push(reloaded_context.get())));
    CHECK(SUCCEEDED(reloaded_thread->SetFocus(reloaded_document.get())));
    ComPtr<ITfDocumentMgr> reloaded_previous_document;
    require_hr("Associate reloaded host window",reloaded_thread->AssociateFocus(reloaded_store.window,reloaded_document.get(),reloaded_previous_document.put()));
    ShowWindow(reloaded_store.window,SW_SHOW); SetForegroundWindow(reloaded_store.window); SetFocus(reloaded_store.window); pump();
    profile.begin(library.value,use_existing); pump();
    require_hr("Focus reloaded test document",reloaded_thread->SetFocus(reloaded_document.get()));
    ComPtr<ITfKeystrokeMgr> reloaded_keys;
    CHECK(SUCCEEDED(reloaded_thread->QueryInterface(IID_ITfKeystrokeMgr,reinterpret_cast<void**>(reloaded_keys.put()))));
    CLSID reloaded_foreground{};
    const auto reloaded_deadline=GetTickCount64()+5000;
    do { pump(); reloaded_keys->GetForeground(&reloaded_foreground); if(reloaded_foreground==service_id) break; Sleep(10); } while(GetTickCount64()<reloaded_deadline);
    CHECK(reloaded_foreground==service_id);
    ComPtr<ITfClientId> reloaded_client_ids;
    CHECK(SUCCEEDED(reloaded_thread->QueryInterface(IID_ITfClientId,reinterpret_cast<void**>(reloaded_client_ids.put()))));
    TfClientId reloaded_service_client=TF_CLIENTID_NULL;
    CHECK(SUCCEEDED(reloaded_client_ids->GetClientId(service_id,&reloaded_service_client))); CHECK(reloaded_service_client!=TF_CLIENTID_NULL);
    auto reloaded_key=[&](UINT vk) {
        BYTE saved[256]{}, state[256]{}; GetKeyboardState(saved); SetKeyboardState(state);
        LPARAM flags=static_cast<LPARAM>(MapVirtualKeyW(vk,MAPVK_VK_TO_VSC))<<16;
        BOOL eaten=FALSE,tested=FALSE;
        CHECK(SUCCEEDED(reloaded_keys->TestKeyDown(vk,flags,&tested)));
        if(tested) CHECK(SUCCEEDED(reloaded_keys->KeyDown(vk,flags,&eaten)));
        BOOL up=FALSE,up_tested=FALSE; CHECK(SUCCEEDED(reloaded_keys->TestKeyUp(vk,flags,&up_tested))); if(up_tested) CHECK(SUCCEEDED(reloaded_keys->KeyUp(vk,flags,&up))); CHECK(up==eaten);
        SetKeyboardState(saved);
        return eaten!=FALSE;
    };
    for (auto vk : {'G','H','A','R'}) CHECK(reloaded_key(vk));
    CHECK(reloaded_store.text==L"ghar");
    if (can_show) {
        HWND reloaded_choices=nullptr;
        for(const auto until=GetTickCount64()+5000; !reloaded_choices && GetTickCount64()<until; Sleep(5)) { pump(); reloaded_choices=choices_window(); }
        CHECK(reloaded_choices!=nullptr && IsWindowVisible(reloaded_choices));
        HWND reloaded_info=FindWindowExW(reloaded_choices,nullptr,L"BUTTON",L"Shortcut hints");
        CHECK(reloaded_info!=nullptr);
        SendMessageW(reloaded_info,BM_CLICK,0,0);
        HWND reloaded_panel=nullptr;
        for(const auto until=GetTickCount64()+2000; !reloaded_panel && GetTickCount64()<until; Sleep(5)) { pump(); reloaded_panel=FindWindowW(L"NepTypeShortcutPanel",nullptr); }
        CHECK(reloaded_panel!=nullptr && IsWindowVisible(reloaded_panel));
        SendMessageW(reloaded_info,BM_CLICK,0,0);
        pump();
        CHECK(!IsWindowVisible(reloaded_panel));
    }
    reloaded_client_ids.reset(); reloaded_keys.reset();
    require_hr("Deactivate/unregister reloaded test profile",profile.finish()); pump();
    ComPtr<ITfDocumentMgr> reloaded_detached;
    require_hr("Restore reloaded host association",reloaded_thread->AssociateFocus(reloaded_store.window,reloaded_previous_document.get(),reloaded_detached.put()));
    reloaded_detached.reset(); reloaded_previous_document.reset();
    reloaded_document->Pop(TF_POPF_ALL); reloaded_context.reset(); reloaded_document.reset(); reloaded_thread->Deactivate(); reloaded_thread.reset();
    pump(); DestroyWindow(reloaded_store.window); reloaded_store.window=nullptr; reloaded_store.sink.reset();
    CoFreeUnusedLibraries(); reloaded_runtime.close();
    std::cout << "PASS: registered production DLL/shared engine through native TSF key routing: typing, commit, escape, backspace, selected text, moved caret, read-only, denied locks, profile cleanup, DLL reload and teardown\n";
    return 0;
}
int wmain(int argc,wchar_t** argv) {
    try { return run(argc,argv); }
    catch(const std::exception& error) { std::cerr<<error.what()<<std::endl; return 1; }
}
