#pragma once
// A text store of the tests' own under Microsoft's text services: what an app's text field is to
// the keyboard.
#include "windows_support.h"
#include <textstor.h>
#include <inputscope.h>
#include <algorithm>
#include <cwchar>
#include <iostream>
#include <sstream>
#include <stdexcept>
#include <string>
#include <utility>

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
struct Store final : ITextStoreACP, ITfInputScope {
    ULONG refs = 1;
    ComPtr<ITextStoreACPSink> sink;
    std::wstring text;
    LONG start = 0, end = 0;
    bool locked = false, deny = false, readonly = false;
    // late: a lock that need not come at once is given only by grant(). edits: locks that changed text.
    bool late = false, changed = false; DWORD waiting = 0; int edits = 0;
    // deny_next: how many locks for writing, asked for without a hurry, are refused. refuse: a letter
    // the field takes in no text.
    int deny_next = 0; wchar_t refuse = 0;
    RECT area{10,10,20,30}; // where any text is, on the screen as this app sees it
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
        if (deny_next && !(flags & TS_LF_SYNC) && (flags & TS_LF_READWRITE) == TS_LF_READWRITE) { --deny_next; *result = E_FAIL; return S_OK; }
        if (late && !(flags & TS_LF_SYNC)) { waiting |= flags; *result = TS_S_ASYNC; return S_OK; }
        locked = true; changed = false; *result = sink->OnLockGranted(flags); locked = false; edits += changed; return S_OK;
    }
    void grant() { HRESULT result = S_OK; late = false; if (const auto flags = std::exchange(waiting, 0)) RequestLock(flags, &result); }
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
        if (refuse && std::find(value,value+size,refuse) != value+size) return E_FAIL;
        if (a < 0 || b < a || b > static_cast<LONG>(text.size())) return TS_E_INVALIDPOS;
        *change = {a,b,a+static_cast<LONG>(size)};
        text.replace(static_cast<std::size_t>(a),static_cast<std::size_t>(b-a),value,size);
        start = end = a+static_cast<LONG>(size); changed = true; return S_OK;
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
        *rect=area; *clipped=FALSE; return S_OK;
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
// Windows gives a keyboard only the keys of the window in front, and may refuse to bring one there.
static void bring_to_front(HWND window) {
    ShowWindow(window, SW_SHOW);
    for (const auto end = GetTickCount64() + 5000;; Sleep(50)) {
        SetForegroundWindow(window); SetFocus(window); pump();
        const HWND front = GetForegroundWindow();
        if (front == window) return;
        if (GetTickCount64() < end) continue;
        wchar_t type[128]{}; GetClassNameW(front, type, 128); std::string name;
        for (const wchar_t* c = type; *c; ++c) name.push_back(static_cast<char>(*c));
        throw std::runtime_error("The test's window is not in front, so it gets no keys. In front is: " + name);
    }
}
