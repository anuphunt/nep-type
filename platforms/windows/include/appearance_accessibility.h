#pragma once
// UI Automation tree for the segmented appearance control: a group named
// "Appearance" with Light, System and Dark radio items exposing their selected
// state. Kept separate from the GDI+ drawing so the control header stays focused.
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <oleauto.h>
#include <uiautomationcore.h>
#include <uiautomationcoreapi.h>
#include <uiautomationclient.h>
#include <atomic>
#include <initializer_list>
#include <new>
#include <mutex>
#include <string>
#include "appearance.h"

namespace neptype::appearance::ui {

inline HMODULE uia_module() {
    static const HMODULE library = LoadLibraryExW(L"uiautomationcore.dll", nullptr,
                                                   LOAD_LIBRARY_SEARCH_SYSTEM32);
    return library;
}
inline bool uia_listening() {
    using Fn = BOOL(WINAPI*)();
    static const Fn call = [] {
        HMODULE library = uia_module();
        return library ? reinterpret_cast<Fn>(GetProcAddress(library, "UiaClientsAreListening")) : nullptr;
    }();
    return call && call() != FALSE;
}
inline LRESULT uia_return_provider(HWND hwnd, WPARAM wParam, LPARAM lParam,
                                   IRawElementProviderSimple* provider) {
    using Fn = LRESULT(WINAPI*)(HWND, WPARAM, LPARAM, IRawElementProviderSimple*);
    static const Fn call = [] {
        HMODULE library = uia_module();
        return library ? reinterpret_cast<Fn>(GetProcAddress(library, "UiaReturnRawElementProvider")) : nullptr;
    }();
    return call && hwnd ? call(hwnd, wParam, lParam, provider) : 0;
}
// Tells UI Automation that the window is going away and drops its hold on the provider.
inline void uia_disconnect(HWND hwnd, IRawElementProviderSimple* provider) {
    using Fn = HRESULT(WINAPI*)(IRawElementProviderSimple*);
    static const Fn call = [] {
        HMODULE library = uia_module();
        return library ? reinterpret_cast<Fn>(GetProcAddress(library, "UiaDisconnectProvider")) : nullptr;
    }();
    uia_return_provider(hwnd, 0, 0, nullptr);
    if (call && provider) call(provider);
}
inline HRESULT uia_host_provider(HWND hwnd, IRawElementProviderSimple** value) {
    using Fn = HRESULT(WINAPI*)(HWND, IRawElementProviderSimple**);
    static const Fn call = [] {
        HMODULE library = uia_module();
        return library ? reinterpret_cast<Fn>(GetProcAddress(library, "UiaHostProviderFromHwnd")) : nullptr;
    }();
    if (call && hwnd) return call(hwnd, value);
    if (value) *value = nullptr;
    return S_OK;
}
inline void uia_event(IRawElementProviderSimple* provider, EVENTID eventId) {
    using Fn = HRESULT(WINAPI*)(IRawElementProviderSimple*, EVENTID);
    static const Fn call = [] {
        HMODULE library = uia_module();
        return library ? reinterpret_cast<Fn>(GetProcAddress(library, "UiaRaiseAutomationEvent")) : nullptr;
    }();
    if (call && provider && uia_listening()) call(provider, eventId);
}

// What the provider reads from the live control. All methods are called from
// the UI thread while the control exists; detach() clears the pointer before
// the control goes away, so providers kept by UI Automation stay safe.
class SegmentedAccessibleHost {
public:
    virtual ~SegmentedAccessibleHost() = default;
    virtual HWND accessible_window() const = 0;
    virtual Preference accessible_preference() const = 0;
    virtual bool accessible_dark() const = 0;
    virtual bool accessible_system_dark() const = 0;
    virtual bool accessible_focused() const = 0;
    virtual RECT accessible_window_rect() const = 0;
    virtual RECT accessible_option_rect(int index) const = 0;
    virtual void accessible_focus() = 0;
    virtual void accessible_select(int index) = 0;
};

inline int accessibility_index(Preference preference) {
    switch (preference) {
    case Preference::light: return 0;
    case Preference::system: return 1;
    default: return 2;
    }
}
inline Preference accessibility_preference(int index) {
    switch (index) {
    case 0: return Preference::light;
    case 2: return Preference::dark;
    default: return Preference::system;
    }
}
inline const wchar_t* accessibility_name(int index) {
    switch (index) {
    case 0: return L"Light";
    case 1: return L"System";
    default: return L"Dark";
    }
}
inline const wchar_t* accessibility_automation_id(int index) {
    switch (index) {
    case 0: return L"AppearanceLight";
    case 1: return L"AppearanceSystem";
    default: return L"AppearanceDark";
    }
}
inline std::wstring accessibility_status(Preference preference, bool dark) {
    const auto parts = state_text(preference, dark);
    return parts.first + L" - " + parts.second;
}

class SegmentedAccessibleRoot;

class SegmentedAccessibleItem final : public IRawElementProviderSimple,
                                      public IRawElementProviderFragment,
                                      public ISelectionItemProvider {
public:
    SegmentedAccessibleItem(SegmentedAccessibleRoot* root, int index);
    ~SegmentedAccessibleItem();

    HRESULT STDMETHODCALLTYPE QueryInterface(REFIID iid, void** out) override {
        if (!out) return E_POINTER;
        *out = nullptr;
        if (iid == IID_IUnknown || iid == IID_IRawElementProviderSimple)
            *out = static_cast<IRawElementProviderSimple*>(this);
        else if (iid == IID_IRawElementProviderFragment)
            *out = static_cast<IRawElementProviderFragment*>(this);
        else if (iid == IID_ISelectionItemProvider)
            *out = static_cast<ISelectionItemProvider*>(this);
        else return E_NOINTERFACE;
        AddRef();
        return S_OK;
    }
    ULONG STDMETHODCALLTYPE AddRef() override { return ++refs_; }
    ULONG STDMETHODCALLTYPE Release() override {
        const auto left = --refs_;
        if (!left) delete this;
        return left;
    }
    HRESULT STDMETHODCALLTYPE get_ProviderOptions(ProviderOptions* value) override {
        if (!value) return E_POINTER;
        *value = static_cast<ProviderOptions>(ProviderOptions_ServerSideProvider | ProviderOptions_ProviderOwnsSetFocus);
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE GetPatternProvider(PATTERNID pattern, IUnknown** value) override;
    HRESULT STDMETHODCALLTYPE GetPropertyValue(PROPERTYID property, VARIANT* value) override;
    HRESULT STDMETHODCALLTYPE get_HostRawElementProvider(IRawElementProviderSimple** value) override {
        if (!value) return E_POINTER;
        *value = nullptr;
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE Navigate(NavigateDirection direction, IRawElementProviderFragment** value) override;
    HRESULT STDMETHODCALLTYPE GetRuntimeId(SAFEARRAY** value) override;
    HRESULT STDMETHODCALLTYPE get_BoundingRectangle(UiaRect* value) override;
    HRESULT STDMETHODCALLTYPE GetEmbeddedFragmentRoots(SAFEARRAY** value) override {
        if (!value) return E_POINTER;
        *value = nullptr;
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE SetFocus() override;
    HRESULT STDMETHODCALLTYPE get_FragmentRoot(IRawElementProviderFragmentRoot** value) override;

    HRESULT STDMETHODCALLTYPE Select() override;
    HRESULT STDMETHODCALLTYPE AddToSelection() override { return UIA_E_NOTSUPPORTED; }
    HRESULT STDMETHODCALLTYPE RemoveFromSelection() override { return UIA_E_NOTSUPPORTED; }
    HRESULT STDMETHODCALLTYPE get_IsSelected(BOOL* value) override;
    HRESULT STDMETHODCALLTYPE get_SelectionContainer(IRawElementProviderSimple** value) override;

private:
    friend class SegmentedAccessibleRoot;
    SegmentedAccessibleRoot* root_;
    int index_;
    std::atomic<ULONG> refs_{1};
};

class SegmentedAccessibleRoot final : public IRawElementProviderSimple,
                                      public IRawElementProviderFragment,
                                      public IRawElementProviderFragmentRoot,
                                      public ISelectionProvider {
public:
    explicit SegmentedAccessibleRoot(SegmentedAccessibleHost* host)
        : host_(host), root_id_(next_id()) {}
    ~SegmentedAccessibleRoot() = default;

    void detach() { std::lock_guard<std::recursive_mutex> lock(mutex_); host_ = nullptr; }
    void announce_selection();
    void announce_focus();

    HRESULT STDMETHODCALLTYPE QueryInterface(REFIID iid, void** out) override {
        if (!out) return E_POINTER;
        *out = nullptr;
        if (iid == IID_IUnknown || iid == IID_IRawElementProviderSimple)
            *out = static_cast<IRawElementProviderSimple*>(this);
        else if (iid == IID_IRawElementProviderFragment)
            *out = static_cast<IRawElementProviderFragment*>(this);
        else if (iid == IID_IRawElementProviderFragmentRoot)
            *out = static_cast<IRawElementProviderFragmentRoot*>(this);
        else if (iid == IID_ISelectionProvider)
            *out = static_cast<ISelectionProvider*>(this);
        else return E_NOINTERFACE;
        AddRef();
        return S_OK;
    }
    ULONG STDMETHODCALLTYPE AddRef() override { return ++refs_; }
    ULONG STDMETHODCALLTYPE Release() override {
        const auto left = --refs_;
        if (!left) delete this;
        return left;
    }
    HRESULT STDMETHODCALLTYPE get_ProviderOptions(ProviderOptions* value) override {
        if (!value) return E_POINTER;
        *value = static_cast<ProviderOptions>(ProviderOptions_ServerSideProvider |
                                             ProviderOptions_ProviderOwnsSetFocus);
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE GetPatternProvider(PATTERNID pattern, IUnknown** value) override {
        if (!value) return E_POINTER;
        *value = nullptr;
        if (pattern == UIA_SelectionPatternId) {
            *value = static_cast<ISelectionProvider*>(this);
            AddRef();
        }
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE GetPropertyValue(PROPERTYID property, VARIANT* value) override;
    HRESULT STDMETHODCALLTYPE get_HostRawElementProvider(IRawElementProviderSimple** value) override;
    HRESULT STDMETHODCALLTYPE Navigate(NavigateDirection direction, IRawElementProviderFragment** value) override;
    HRESULT STDMETHODCALLTYPE GetRuntimeId(SAFEARRAY** value) override;
    HRESULT STDMETHODCALLTYPE get_BoundingRectangle(UiaRect* value) override;
    HRESULT STDMETHODCALLTYPE GetEmbeddedFragmentRoots(SAFEARRAY** value) override {
        if (!value) return E_POINTER;
        *value = nullptr;
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE SetFocus() override;
    HRESULT STDMETHODCALLTYPE get_FragmentRoot(IRawElementProviderFragmentRoot** value) override {
        if (!value) return E_POINTER;
        *value = static_cast<IRawElementProviderFragmentRoot*>(this);
        AddRef();
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE ElementProviderFromPoint(double x, double y,
                                                        IRawElementProviderFragment** value) override;
    HRESULT STDMETHODCALLTYPE GetFocus(IRawElementProviderFragment** value) override;

    HRESULT STDMETHODCALLTYPE GetSelection(SAFEARRAY** value) override;
    HRESULT STDMETHODCALLTYPE get_CanSelectMultiple(BOOL* value) override {
        if (!value) return E_POINTER;
        *value = FALSE;
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE get_IsSelectionRequired(BOOL* value) override {
        if (!value) return E_POINTER;
        *value = TRUE;
        return S_OK;
    }

private:
    friend class SegmentedAccessibleItem;
    static LONG next_id() {
        static std::atomic<LONG> next{1};
        return next.fetch_add(1);
    }
    static HRESULT make_runtime_id(std::initializer_list<LONG> values, SAFEARRAY** output) {
        if (!output) return E_POINTER;
        *output = nullptr;
        SAFEARRAY* array = SafeArrayCreateVector(VT_I4, 0, static_cast<ULONG>(values.size()));
        if (!array) return E_OUTOFMEMORY;
        LONG* data = nullptr;
        if (FAILED(SafeArrayAccessData(array, reinterpret_cast<void**>(&data)))) {
            SafeArrayDestroy(array);
            return E_FAIL;
        }
        LONG index = 0;
        for (const LONG value : values) data[index++] = value;
        SafeArrayUnaccessData(array);
        *output = array;
        return S_OK;
    }
    SegmentedAccessibleItem* make_item(int index) {
        if (!host_ || index < 0 || index > 2) return nullptr;
        return new (std::nothrow) SegmentedAccessibleItem(this, index);
    }
    std::recursive_mutex mutex_;
    SegmentedAccessibleHost* host_ = nullptr;
    LONG root_id_ = 0;
    std::atomic<ULONG> refs_{1};
};

inline SegmentedAccessibleItem::SegmentedAccessibleItem(SegmentedAccessibleRoot* root, int index)
    : root_(root), index_(index) {
    if (root_) root_->AddRef();
}
inline SegmentedAccessibleItem::~SegmentedAccessibleItem() {
    if (root_) root_->Release();
}

inline HRESULT STDMETHODCALLTYPE SegmentedAccessibleItem::GetPatternProvider(PATTERNID pattern, IUnknown** value) {
    if (!value) return E_POINTER;
    *value = nullptr;
    if (pattern == UIA_SelectionItemPatternId) {
        *value = static_cast<ISelectionItemProvider*>(this);
        AddRef();
    }
    return S_OK;
}

inline HRESULT STDMETHODCALLTYPE SegmentedAccessibleItem::GetPropertyValue(PROPERTYID property, VARIANT* value) {
    if (!value) return E_POINTER;
    VariantInit(value);
    if (!root_) return UIA_E_ELEMENTNOTAVAILABLE;
    std::lock_guard<std::recursive_mutex> lock(root_->mutex_);
    auto* host = root_->host_;
    if (!host) return UIA_E_ELEMENTNOTAVAILABLE;
    const bool selected = accessibility_index(host->accessible_preference()) == index_;
    const bool focused = host->accessible_focused() && selected;
    if (property == UIA_ControlTypePropertyId) {
        value->vt = VT_I4;
        value->lVal = UIA_RadioButtonControlTypeId;
    } else if (property == UIA_LocalizedControlTypePropertyId) {
        value->vt = VT_BSTR;
        value->bstrVal = SysAllocString(L"radio button");
    } else if (property == UIA_NamePropertyId) {
        value->vt = VT_BSTR;
        value->bstrVal = SysAllocString(accessibility_name(index_));
    } else if (property == UIA_AutomationIdPropertyId) {
        value->vt = VT_BSTR;
        value->bstrVal = SysAllocString(accessibility_automation_id(index_));
    } else if (property == UIA_ClassNamePropertyId) {
        value->vt = VT_BSTR;
        value->bstrVal = SysAllocString(L"NepTypeAppearanceOption");
    } else if (property == UIA_HelpTextPropertyId) {
        value->vt = VT_BSTR;
        const std::wstring systemHelp = std::wstring(L"Following this device (") + (host->accessible_system_dark() ? L"dark" : L"light") + L" now)";
        const wchar_t* help = index_ == 1 ? systemHelp.c_str() : index_ == 0 ? L"Always light on this device" : L"Always dark on this device";
        value->bstrVal = SysAllocString(help);
    } else if (property == UIA_IsControlElementPropertyId || property == UIA_IsContentElementPropertyId ||
               property == UIA_IsEnabledPropertyId || property == UIA_IsSelectionItemPatternAvailablePropertyId ||
               property == UIA_IsKeyboardFocusablePropertyId) {
        value->vt = VT_BOOL;
        value->boolVal = VARIANT_TRUE;
    } else if (property == UIA_HasKeyboardFocusPropertyId) {
        value->vt = VT_BOOL;
        value->boolVal = focused ? VARIANT_TRUE : VARIANT_FALSE;
    } else if (property == UIA_IsOffscreenPropertyId) {
        value->vt = VT_BOOL;
        value->boolVal = IsWindowVisible(host->accessible_window()) ? VARIANT_FALSE : VARIANT_TRUE;
    } else if (property == UIA_PositionInSetPropertyId) {
        value->vt = VT_I4;
        value->lVal = index_ + 1;
    } else if (property == UIA_SizeOfSetPropertyId) {
        value->vt = VT_I4;
        value->lVal = 3;
    } else if (property == UIA_SelectionItemIsSelectedPropertyId) {
        value->vt = VT_BOOL;
        value->boolVal = selected ? VARIANT_TRUE : VARIANT_FALSE;
    }
    return S_OK;
}

inline HRESULT STDMETHODCALLTYPE SegmentedAccessibleItem::Navigate(NavigateDirection direction,
                                                                    IRawElementProviderFragment** value) {
    if (!value) return E_POINTER;
    *value = nullptr;
    if (!root_) return UIA_E_ELEMENTNOTAVAILABLE;
    std::lock_guard<std::recursive_mutex> lock(root_->mutex_);
    if (!root_->host_) return UIA_E_ELEMENTNOTAVAILABLE;
    if (direction == NavigateDirection_Parent) {
        *value = static_cast<IRawElementProviderFragment*>(root_);
        root_->AddRef();
    } else if (direction == NavigateDirection_NextSibling && index_ < 2) {
        *value = root_->make_item(index_ + 1);
    } else if (direction == NavigateDirection_PreviousSibling && index_ > 0) {
        *value = root_->make_item(index_ - 1);
    }
    return S_OK;
}

inline HRESULT STDMETHODCALLTYPE SegmentedAccessibleItem::GetRuntimeId(SAFEARRAY** value) {
    if (!value) return E_POINTER;
    if (!root_) return UIA_E_ELEMENTNOTAVAILABLE;
    return SegmentedAccessibleRoot::make_runtime_id({UiaAppendRuntimeId, root_->root_id_, index_ + 1}, value);
}

inline HRESULT STDMETHODCALLTYPE SegmentedAccessibleItem::get_BoundingRectangle(UiaRect* value) {
    if (!value) return E_POINTER;
    if (!root_) return UIA_E_ELEMENTNOTAVAILABLE;
    std::lock_guard<std::recursive_mutex> lock(root_->mutex_);
    if (!root_->host_) return UIA_E_ELEMENTNOTAVAILABLE;
    const RECT rect = root_->host_->accessible_option_rect(index_);
    value->left = static_cast<double>(rect.left);
    value->top = static_cast<double>(rect.top);
    value->width = static_cast<double>(rect.right - rect.left);
    value->height = static_cast<double>(rect.bottom - rect.top);
    return S_OK;
}

inline HRESULT STDMETHODCALLTYPE SegmentedAccessibleItem::SetFocus() {
    if (!root_) return UIA_E_ELEMENTNOTAVAILABLE;
    std::lock_guard<std::recursive_mutex> lock(root_->mutex_);
    if (!root_->host_) return UIA_E_ELEMENTNOTAVAILABLE;
    root_->host_->accessible_focus();
    return S_OK;
}

inline HRESULT STDMETHODCALLTYPE SegmentedAccessibleItem::get_FragmentRoot(IRawElementProviderFragmentRoot** value) {
    if (!value) return E_POINTER;
    *value = nullptr;
    if (!root_) return UIA_E_ELEMENTNOTAVAILABLE;
    *value = root_;
    root_->AddRef();
    return S_OK;
}

inline HRESULT STDMETHODCALLTYPE SegmentedAccessibleItem::Select() {
    if (!root_) return UIA_E_ELEMENTNOTAVAILABLE;
    std::lock_guard<std::recursive_mutex> lock(root_->mutex_);
    if (!root_->host_) return UIA_E_ELEMENTNOTAVAILABLE;
    root_->host_->accessible_select(index_);
    return S_OK;
}

inline HRESULT STDMETHODCALLTYPE SegmentedAccessibleItem::get_IsSelected(BOOL* value) {
    if (!value) return E_POINTER;
    if (!root_) return UIA_E_ELEMENTNOTAVAILABLE;
    std::lock_guard<std::recursive_mutex> lock(root_->mutex_);
    if (!root_->host_) return UIA_E_ELEMENTNOTAVAILABLE;
    *value = accessibility_index(root_->host_->accessible_preference()) == index_ ? TRUE : FALSE;
    return S_OK;
}

inline HRESULT STDMETHODCALLTYPE SegmentedAccessibleItem::get_SelectionContainer(IRawElementProviderSimple** value) {
    if (!value) return E_POINTER;
    *value = nullptr;
    if (!root_) return UIA_E_ELEMENTNOTAVAILABLE;
    *value = static_cast<IRawElementProviderSimple*>(root_);
    root_->AddRef();
    return S_OK;
}

inline HRESULT STDMETHODCALLTYPE SegmentedAccessibleRoot::GetPropertyValue(PROPERTYID property, VARIANT* value) {
    if (!value) return E_POINTER;
    VariantInit(value);
    std::lock_guard<std::recursive_mutex> lock(mutex_);
    if (!host_) return UIA_E_ELEMENTNOTAVAILABLE;
    if (property == UIA_ControlTypePropertyId) {
        value->vt = VT_I4;
        value->lVal = UIA_GroupControlTypeId;
    } else if (property == UIA_LocalizedControlTypePropertyId) {
        value->vt = VT_BSTR;
        value->bstrVal = SysAllocString(L"group");
    } else if (property == UIA_NamePropertyId) {
        value->vt = VT_BSTR;
        value->bstrVal = SysAllocString(L"Appearance");
    } else if (property == UIA_AutomationIdPropertyId) {
        value->vt = VT_BSTR;
        value->bstrVal = SysAllocString(L"NepTypeAppearanceSegmented");
    } else if (property == UIA_ClassNamePropertyId) {
        value->vt = VT_BSTR;
        value->bstrVal = SysAllocString(L"NepTypeAppearanceSegmented");
    } else if (property == UIA_HelpTextPropertyId) {
        value->vt = VT_BSTR;
        value->bstrVal = SysAllocString(L"Choose Light, System or Dark appearance");
    } else if (property == UIA_ItemStatusPropertyId) {
        value->vt = VT_BSTR;
        const auto status = accessibility_status(host_->accessible_preference(), host_->accessible_dark());
        value->bstrVal = SysAllocString(status.c_str());
    } else if (property == UIA_IsControlElementPropertyId || property == UIA_IsContentElementPropertyId ||
               property == UIA_IsEnabledPropertyId || property == UIA_IsSelectionPatternAvailablePropertyId) {
        value->vt = VT_BOOL;
        value->boolVal = VARIANT_TRUE;
    } else if (property == UIA_IsKeyboardFocusablePropertyId || property == UIA_HasKeyboardFocusPropertyId) {
        value->vt = VT_BOOL;
        value->boolVal = VARIANT_FALSE;
    } else if (property == UIA_IsOffscreenPropertyId) {
        value->vt = VT_BOOL;
        value->boolVal = IsWindowVisible(host_->accessible_window()) ? VARIANT_FALSE : VARIANT_TRUE;
    }
    return S_OK;
}

inline HRESULT STDMETHODCALLTYPE SegmentedAccessibleRoot::get_HostRawElementProvider(IRawElementProviderSimple** value) {
    if (!value) return E_POINTER;
    *value = nullptr;
    std::lock_guard<std::recursive_mutex> lock(mutex_);
    if (!host_) return UIA_E_ELEMENTNOTAVAILABLE;
    return uia_host_provider(host_->accessible_window(), value);
}

inline HRESULT STDMETHODCALLTYPE SegmentedAccessibleRoot::Navigate(NavigateDirection direction,
                                                                    IRawElementProviderFragment** value) {
    if (!value) return E_POINTER;
    *value = nullptr;
    std::lock_guard<std::recursive_mutex> lock(mutex_);
    if (!host_) return UIA_E_ELEMENTNOTAVAILABLE;
    if (direction == NavigateDirection_FirstChild) *value = make_item(0);
    else if (direction == NavigateDirection_LastChild) *value = make_item(2);
    return S_OK;
}

inline HRESULT STDMETHODCALLTYPE SegmentedAccessibleRoot::GetRuntimeId(SAFEARRAY** value) {
    if (!value) return E_POINTER;
    return make_runtime_id({UiaAppendRuntimeId, root_id_}, value);
}

inline HRESULT STDMETHODCALLTYPE SegmentedAccessibleRoot::get_BoundingRectangle(UiaRect* value) {
    if (!value) return E_POINTER;
    std::lock_guard<std::recursive_mutex> lock(mutex_);
    if (!host_) return UIA_E_ELEMENTNOTAVAILABLE;
    const RECT rect = host_->accessible_window_rect();
    value->left = static_cast<double>(rect.left);
    value->top = static_cast<double>(rect.top);
    value->width = static_cast<double>(rect.right - rect.left);
    value->height = static_cast<double>(rect.bottom - rect.top);
    return S_OK;
}

inline HRESULT STDMETHODCALLTYPE SegmentedAccessibleRoot::SetFocus() {
    std::lock_guard<std::recursive_mutex> lock(mutex_);
    if (!host_) return UIA_E_ELEMENTNOTAVAILABLE;
    host_->accessible_focus();
    return S_OK;
}

inline HRESULT STDMETHODCALLTYPE SegmentedAccessibleRoot::ElementProviderFromPoint(
    double x, double y, IRawElementProviderFragment** value) {
    if (!value) return E_POINTER;
    *value = nullptr;
    std::lock_guard<std::recursive_mutex> lock(mutex_);
    if (!host_) return UIA_E_ELEMENTNOTAVAILABLE;
    for (int index = 0; index < 3; ++index) {
        const RECT rect = host_->accessible_option_rect(index);
        if (x >= rect.left && x < rect.right && y >= rect.top && y < rect.bottom) {
            *value = make_item(index);
            break;
        }
    }
    return S_OK;
}

inline HRESULT STDMETHODCALLTYPE SegmentedAccessibleRoot::GetFocus(IRawElementProviderFragment** value) {
    if (!value) return E_POINTER;
    *value = nullptr;
    std::lock_guard<std::recursive_mutex> lock(mutex_);
    if (!host_ || !host_->accessible_focused()) return S_OK;
    *value = make_item(accessibility_index(host_->accessible_preference()));
    return S_OK;
}

inline HRESULT STDMETHODCALLTYPE SegmentedAccessibleRoot::GetSelection(SAFEARRAY** value) {
    if (!value) return E_POINTER;
    *value = nullptr;
    std::lock_guard<std::recursive_mutex> lock(mutex_);
    if (!host_) return UIA_E_ELEMENTNOTAVAILABLE;
    SAFEARRAY* list = SafeArrayCreateVector(VT_UNKNOWN, 0, 1);
    if (!list) return E_OUTOFMEMORY;
    auto* item = make_item(accessibility_index(host_->accessible_preference()));
    if (!item) { SafeArrayDestroy(list); return E_OUTOFMEMORY; }
    LONG index = 0;
    IUnknown* unknown = static_cast<IRawElementProviderSimple*>(item);
    const HRESULT hr = SafeArrayPutElement(list, &index, unknown);
    item->Release();
    if (FAILED(hr)) { SafeArrayDestroy(list); return hr; }
    *value = list;
    return S_OK;
}

inline void SegmentedAccessibleRoot::announce_selection() {
    if (!uia_listening()) return;
    SegmentedAccessibleItem* item = nullptr;
    bool focused = false;
    {
        std::lock_guard<std::recursive_mutex> lock(mutex_);
        if (!host_) return;
        focused = host_->accessible_focused();
        item = make_item(accessibility_index(host_->accessible_preference()));
    }
    if (item) {
        uia_event(item, UIA_SelectionItem_ElementSelectedEventId);
        if (focused) uia_event(item, UIA_AutomationFocusChangedEventId);
        item->Release();
    }
    uia_event(this, UIA_Selection_InvalidatedEventId);
}

inline void SegmentedAccessibleRoot::announce_focus() {
    if (!uia_listening()) return;
    SegmentedAccessibleItem* item = nullptr;
    {
        std::lock_guard<std::recursive_mutex> lock(mutex_);
        if (!host_ || !host_->accessible_focused()) return;
        item = make_item(accessibility_index(host_->accessible_preference()));
    }
    if (item) {
        uia_event(item, UIA_AutomationFocusChangedEventId);
        item->Release();
    }
}

} // namespace neptype::appearance::ui
