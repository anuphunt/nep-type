#pragma once
#include <windows.h>
#include "windows_support.h"
#include <uiautomationcore.h>
#include <uiautomationcoreapi.h>
#include <uiautomationclient.h>
#include <atomic>
#include <initializer_list>
#include <mutex>
#include <new>
#include <oleauto.h>
#include <string>
#include <utility>
#include <vector>

namespace neptype::tsf {
// UI Automation tree for the ownerdraw candidate box. The box itself is a
// non-activating list whose visible rows are list items. Selection is owned by
// the keyboard, so the item pattern reports which row is selected and the
// provider raises selection events when the visible choice changes.
struct CandidateAccessibleRow {
    std::wstring name;
    RECT rect{};
};

inline HMODULE uia_library() {
    static const HMODULE library = LoadLibraryExW(L"uiautomationcore.dll", nullptr,
                                                   LOAD_LIBRARY_SEARCH_SYSTEM32);
    return library;
}
inline bool uia_clients_are_listening() {
    using Fn = BOOL(WINAPI*)();
    static const Fn call = [] {
        HMODULE library = uia_library();
        return library ? reinterpret_cast<Fn>(GetProcAddress(library, "UiaClientsAreListening")) : nullptr;
    }();
    return call && call() != FALSE;
}
inline LRESULT uia_return_raw_element_provider(HWND hwnd, WPARAM wparam, LPARAM lparam,
                                               IRawElementProviderSimple* provider) {
    using Fn = LRESULT(WINAPI*)(HWND, WPARAM, LPARAM, IRawElementProviderSimple*);
    static const Fn call = [] {
        HMODULE library = uia_library();
        return library ? reinterpret_cast<Fn>(GetProcAddress(library, "UiaReturnRawElementProvider")) : nullptr;
    }();
    return call && hwnd ? call(hwnd, wparam, lparam, provider) : 0;
}
inline bool uia_raise_event(IRawElementProviderSimple* provider, EVENTID event_id) {
    using Fn = HRESULT(WINAPI*)(IRawElementProviderSimple*, EVENTID);
    static const Fn call = [] {
        HMODULE library = uia_library();
        return library ? reinterpret_cast<Fn>(GetProcAddress(library, "UiaRaiseAutomationEvent")) : nullptr;
    }();
    if (!call || !provider || !uia_clients_are_listening()) return false;
    call(provider, event_id);
    return true;
}
// Narrator announces UIA notifications without moving focus; the candidate list
// and selection events below also follow Microsoft's IME accessibility convention.
inline bool uia_raise_notification(IRawElementProviderSimple* provider, const std::wstring& text) {
    using Fn = HRESULT(WINAPI*)(IRawElementProviderSimple*, NotificationKind, NotificationProcessing, BSTR, BSTR);
    static const Fn call = [] {
        HMODULE library = uia_library();
        return library ? reinterpret_cast<Fn>(GetProcAddress(library, "UiaRaiseNotificationEvent")) : nullptr;
    }();
    if (!call || !provider || text.empty() || !uia_clients_are_listening()) return false;
    BSTR display = SysAllocString(text.c_str());
    BSTR activity = SysAllocString(L"NepTypeCandidateSelection");
    call(provider, NotificationKind_ActionCompleted,
        NotificationProcessing_ImportantMostRecent, display, activity);
    SysFreeString(display);
    SysFreeString(activity);
    return true;
}
inline bool uia_raise_structure_changed(IRawElementProviderSimple* provider, StructureChangeType type) {
    using Fn = HRESULT(WINAPI*)(IRawElementProviderSimple*, StructureChangeType, int*, int);
    static const Fn call = [] {
        HMODULE library = uia_library();
        return library ? reinterpret_cast<Fn>(GetProcAddress(library, "UiaRaiseStructureChangedEvent")) : nullptr;
    }();
    if (!call || !provider || !uia_clients_are_listening()) return false;
    call(provider, type, nullptr, 0);
    return true;
}
inline HRESULT uia_host_provider_from_hwnd(HWND hwnd, IRawElementProviderSimple** provider) {
    using Fn = HRESULT(WINAPI*)(HWND, IRawElementProviderSimple**);
    static const Fn call = [] {
        HMODULE library = uia_library();
        return library ? reinterpret_cast<Fn>(GetProcAddress(library, "UiaHostProviderFromHwnd")) : nullptr;
    }();
    if (call && hwnd) return call(hwnd, provider);
    if (provider) *provider = nullptr;
    return S_OK;
}

class CandidateAccessibleRoot;

class CandidateAccessibleItem final : public IRawElementProviderSimple,
                                      public IRawElementProviderFragment,
                                      public ISelectionItemProvider,
                                      private Lifetime {
public:
    CandidateAccessibleItem(CandidateAccessibleRoot* root, int index);
    ~CandidateAccessibleItem();

    HRESULT STDMETHODCALLTYPE QueryInterface(REFIID iid, void** out) override;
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
    HRESULT STDMETHODCALLTYPE SetFocus() override { return S_OK; }
    HRESULT STDMETHODCALLTYPE get_FragmentRoot(IRawElementProviderFragmentRoot** value) override;

    HRESULT STDMETHODCALLTYPE Select() override { return UIA_E_NOTSUPPORTED; }
    HRESULT STDMETHODCALLTYPE AddToSelection() override { return UIA_E_NOTSUPPORTED; }
    HRESULT STDMETHODCALLTYPE RemoveFromSelection() override { return UIA_E_NOTSUPPORTED; }
    HRESULT STDMETHODCALLTYPE get_IsSelected(BOOL* value) override;
    HRESULT STDMETHODCALLTYPE get_SelectionContainer(IRawElementProviderSimple** value) override;

private:
    std::atomic<ULONG> refs_{1};
    CandidateAccessibleRoot* root_ = nullptr;
    LONG root_id_ = 0;
    int index_ = -1;
};

class CandidateAccessibleRoot final : public IRawElementProviderSimple,
                                      public IRawElementProviderFragment,
                                      public IRawElementProviderFragmentRoot,
                                      public ISelectionProvider,
                                      public IWindowProvider,
                                      private Lifetime {
public:
    CandidateAccessibleRoot() : root_id_(next_id()) {}
    ~CandidateAccessibleRoot() = default;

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
        else if (iid == IID_IWindowProvider)
            *out = static_cast<IWindowProvider*>(this);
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
        } else if (pattern == UIA_WindowPatternId) {
            *value = static_cast<IWindowProvider*>(this);
            AddRef();
        }
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE GetPropertyValue(PROPERTYID property, VARIANT* value) override {
        if (!value) return E_POINTER;
        VariantInit(value);
        std::wstring name;
        {
            std::lock_guard<std::mutex> lock(mutex_);
            name = name_;
        }
        if (property == UIA_ControlTypePropertyId) {
            value->vt = VT_I4;
            value->lVal = UIA_ListControlTypeId;
        } else if (property == UIA_NamePropertyId) {
            value->vt = VT_BSTR;
            value->bstrVal = SysAllocString(name.c_str());
        } else if (property == UIA_AutomationIdPropertyId) {
            value->vt = VT_BSTR;
            value->bstrVal = SysAllocString(L"IME_Candidate_Window");
        } else if (property == UIA_IsControlElementPropertyId || property == UIA_IsContentElementPropertyId ||
                   property == UIA_IsSelectionPatternAvailablePropertyId ||
                   property == UIA_IsWindowPatternAvailablePropertyId || property == UIA_IsEnabledPropertyId) {
            value->vt = VT_BOOL;
            value->boolVal = VARIANT_TRUE;
        } else if (property == UIA_IsKeyboardFocusablePropertyId || property == UIA_HasKeyboardFocusPropertyId ||
                   property == UIA_IsOffscreenPropertyId) {
            value->vt = VT_BOOL;
            value->boolVal = VARIANT_FALSE;
        }
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE get_HostRawElementProvider(IRawElementProviderSimple** value) override {
        if (!value) return E_POINTER;
        *value = nullptr;
        HWND hwnd = nullptr;
        {
            std::lock_guard<std::mutex> lock(mutex_);
            hwnd = hwnd_;
        }
        return hwnd ? uia_host_provider_from_hwnd(hwnd, value) : S_OK;
    }

    HRESULT STDMETHODCALLTYPE Navigate(NavigateDirection direction, IRawElementProviderFragment** value) override {
        if (!value) return E_POINTER;
        *value = nullptr;
        int count = 0;
        {
            std::lock_guard<std::mutex> lock(mutex_);
            count = static_cast<int>(rows_.size());
        }
        if (!count) return S_OK;
        if (direction == NavigateDirection_FirstChild) *value = make_item(0);
        else if (direction == NavigateDirection_LastChild) *value = make_item(count - 1);
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE GetRuntimeId(SAFEARRAY** value) override {
        if (!value) return E_POINTER;
        return make_runtime_id({UiaAppendRuntimeId, root_id_}, value);
    }
    HRESULT STDMETHODCALLTYPE get_BoundingRectangle(UiaRect* value) override {
        if (!value) return E_POINTER;
        std::lock_guard<std::mutex> lock(mutex_);
        value->left = static_cast<double>(window_rect_.left);
        value->top = static_cast<double>(window_rect_.top);
        value->width = static_cast<double>(window_rect_.right - window_rect_.left);
        value->height = static_cast<double>(window_rect_.bottom - window_rect_.top);
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE GetEmbeddedFragmentRoots(SAFEARRAY** value) override {
        if (!value) return E_POINTER;
        *value = nullptr;
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE SetFocus() override { return S_OK; }
    HRESULT STDMETHODCALLTYPE get_FragmentRoot(IRawElementProviderFragmentRoot** value) override {
        if (!value) return E_POINTER;
        *value = static_cast<IRawElementProviderFragmentRoot*>(this);
        AddRef();
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE ElementProviderFromPoint(double x, double y,
                                                        IRawElementProviderFragment** value) override {
        if (!value) return E_POINTER;
        *value = nullptr;
        int found = -1;
        {
            std::lock_guard<std::mutex> lock(mutex_);
            for (std::size_t i = 0; i < rows_.size(); ++i) {
                const auto& rect = rows_[i].rect;
                if (x >= rect.left && x < rect.right && y >= rect.top && y < rect.bottom) {
                    found = static_cast<int>(i);
                    break;
                }
            }
        }
        if (found >= 0) *value = make_item(found);
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE GetFocus(IRawElementProviderFragment** value) override {
        if (!value) return E_POINTER;
        *value = nullptr;
        return S_OK;
    }

    HRESULT STDMETHODCALLTYPE GetSelection(SAFEARRAY** value) override {
        if (!value) return E_POINTER;
        *value = nullptr;
        int selected = -1;
        {
            std::lock_guard<std::mutex> lock(mutex_);
            selected = selected_;
            if (!visible_ || selected < 0 || selected >= static_cast<int>(rows_.size())) return S_OK;
        }
        SAFEARRAY* list = SafeArrayCreateVector(VT_UNKNOWN, 0, 1);
        if (!list) return E_OUTOFMEMORY;
        auto* item = make_item(selected);
        if (!item) { SafeArrayDestroy(list); return E_FAIL; }
        LONG index = 0;
        IUnknown* unknown = static_cast<IRawElementProviderSimple*>(item);
        const auto hr = SafeArrayPutElement(list, &index, unknown);
        item->Release();
        if (FAILED(hr)) { SafeArrayDestroy(list); return hr; }
        *value = list;
        return S_OK;
    }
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
    HRESULT STDMETHODCALLTYPE SetVisualState(WindowVisualState) override { return UIA_E_NOTSUPPORTED; }
    HRESULT STDMETHODCALLTYPE Close() override { return UIA_E_NOTSUPPORTED; }
    HRESULT STDMETHODCALLTYPE WaitForInputIdle(int, BOOL* value) override {
        if (!value) return E_POINTER;
        *value = TRUE;
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE get_CanMaximize(BOOL* value) override {
        if (!value) return E_POINTER;
        *value = FALSE;
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE get_CanMinimize(BOOL* value) override {
        if (!value) return E_POINTER;
        *value = FALSE;
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE get_IsModal(BOOL* value) override {
        if (!value) return E_POINTER;
        *value = FALSE;
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE get_WindowVisualState(WindowVisualState* value) override {
        if (!value) return E_POINTER;
        *value = WindowVisualState_Normal;
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE get_WindowInteractionState(WindowInteractionState* value) override {
        if (!value) return E_POINTER;
        *value = WindowInteractionState_Running;
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE get_IsTopmost(BOOL* value) override {
        if (!value) return E_POINTER;
        *value = TRUE;
        return S_OK;
    }

    void update(HWND hwnd, const std::wstring& name, std::vector<CandidateAccessibleRow> rows,
                int selected, const RECT& window_rect, bool navigation = false,
                CandidateAccessibleItem* selected_provider = nullptr) {
        bool announce = false;
        bool opened = false;
        bool rows_changed = false;
        std::vector<CandidateAccessibleRow> previous;
        int previous_selected = -1;
        bool was_visible = false;
        {
            std::lock_guard<std::mutex> lock(mutex_);
            was_visible = visible_;
            previous = rows_;
            previous_selected = selected_;
            std::vector<std::wstring> previous_names;
            if (was_visible) {
                previous_names.reserve(previous.size());
                for (const auto& row : previous) previous_names.push_back(row.name);
            } else {
                previous_names = last_row_names_;
            }
            hwnd_ = hwnd;
            name_ = name;
            rows_ = std::move(rows);
            selected_ = selected;
            window_rect_ = window_rect;
            visible_ = hwnd != nullptr && !rows_.empty();
            const bool same_shape = previous.size() == rows_.size() &&
                ((selected_ == previous_selected) ||
                 (selected_ >= 0 && selected_ < static_cast<int>(rows_.size()) &&
                  previous_selected >= 0 && previous_selected < static_cast<int>(previous.size()) &&
                  rows_[selected_].name == previous[previous_selected].name));
            bool same_names = previous_names.size() == rows_.size();
            if (same_names) {
                for (std::size_t i = 0; i < rows_.size(); ++i) {
                    if (previous_names[i] != rows_[i].name) { same_names = false; break; }
                }
            }
            if (visible_) {
                last_row_names_.clear();
                last_row_names_.reserve(rows_.size());
                for (const auto& row : rows_) last_row_names_.push_back(row.name);
            }
            opened = visible_ && !was_visible;
            rows_changed = visible_ && !previous_names.empty() && !same_names;
            announce = visible_ && selected_ >= 0 &&
                (navigation || !was_visible || !same_shape || !same_names);
        }
        bool raised = false;
        if (rows_changed) raised |= uia_raise_structure_changed(this, StructureChangeType_ChildrenInvalidated);
        if (opened) raised |= uia_raise_event(this, UIA_MenuOpenedEventId);
        if (announce) {
            std::wstring text;
            {
                std::lock_guard<std::mutex> lock(mutex_);
                if (selected >= 0 && selected < static_cast<int>(rows_.size()))
                    text = rows_[static_cast<std::size_t>(selected)].name;
            }
            if (selected_provider) {
                raised |= uia_raise_event(selected_provider, UIA_SelectionItem_ElementSelectedEventId);
                // Typing already makes Narrator echo the composed letters from the
                // host edit; notify only on explicit navigation (Up/Down, PgDn/PgUp)
                // so a typed key does not produce two overlapping announcements.
                if (navigation) raised |= uia_raise_notification(selected_provider, text);
            }
            raised |= uia_raise_event(this, UIA_Selection_InvalidatedEventId);
        }
        if (raised) {
            std::lock_guard<std::mutex> lock(mutex_);
            events_raised_ = true;
        }
    }
    void clear() {
        bool was_visible = false;
        {
            std::lock_guard<std::mutex> lock(mutex_);
            was_visible = visible_;
        }
        // Raise MenuClosed while the provider still knows the popup HWND.
        const bool closed = was_visible && uia_raise_event(this, UIA_MenuClosedEventId);
        std::lock_guard<std::mutex> lock(mutex_);
        if (closed) events_raised_ = true;
        hwnd_ = nullptr;
        rows_.clear();
        selected_ = -1;
        window_rect_ = {};
        visible_ = false;
    }
    // UIA keeps providers alive in its raised-event map for a window that raised
    // events; the window must be returned to UIA on close to release them.
    bool take_uia_registration() {
        std::lock_guard<std::mutex> lock(mutex_);
        const bool raised = events_raised_;
        events_raised_ = false;
        return raised;
    }

private:
    friend class CandidateAccessibleItem;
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
    CandidateAccessibleItem* make_item(int index) {
        return new (std::nothrow) CandidateAccessibleItem(this, index);
    }
    bool item(std::size_t index, CandidateAccessibleRow& row, int& selected, int& count) const {
        std::lock_guard<std::mutex> lock(mutex_);
        if (!visible_ || index >= rows_.size()) return false;
        row = rows_[index];
        selected = selected_;
        count = static_cast<int>(rows_.size());
        return true;
    }
    int item_count() const {
        std::lock_guard<std::mutex> lock(mutex_);
        return visible_ ? static_cast<int>(rows_.size()) : 0;
    }

    mutable std::mutex mutex_;
    std::atomic<ULONG> refs_{1};
    const LONG root_id_;
    HWND hwnd_ = nullptr;
    std::wstring name_;
    std::vector<CandidateAccessibleRow> rows_;
    std::vector<std::wstring> last_row_names_;
    bool events_raised_ = false;
    int selected_ = -1;
    RECT window_rect_{};
    bool visible_ = false;
};

inline CandidateAccessibleItem::~CandidateAccessibleItem() {
    if (root_) root_->Release();
}
inline CandidateAccessibleItem::CandidateAccessibleItem(CandidateAccessibleRoot* root, int index)
    : root_(root), root_id_(root ? root->root_id_ : 0), index_(index) {
    if (root_) root_->AddRef();
}
inline HRESULT STDMETHODCALLTYPE CandidateAccessibleItem::QueryInterface(REFIID iid, void** out) {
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
inline HRESULT STDMETHODCALLTYPE CandidateAccessibleItem::GetPatternProvider(PATTERNID pattern, IUnknown** value) {
    if (!value) return E_POINTER;
    *value = nullptr;
    if (pattern == UIA_SelectionItemPatternId) {
        *value = static_cast<ISelectionItemProvider*>(this);
        AddRef();
    }
    return S_OK;
}
inline HRESULT STDMETHODCALLTYPE CandidateAccessibleItem::GetPropertyValue(PROPERTYID property, VARIANT* value) {
    if (!value) return E_POINTER;
    VariantInit(value);
    if (!root_) return S_OK;
    CandidateAccessibleRow row;
    int selected = -1, count = 0;
    if (!root_->item(static_cast<std::size_t>(index_), row, selected, count)) return S_OK;
    if (property == UIA_ControlTypePropertyId) {
        value->vt = VT_I4;
        value->lVal = UIA_ListItemControlTypeId;
    } else if (property == UIA_NamePropertyId) {
        value->vt = VT_BSTR;
        value->bstrVal = SysAllocString(row.name.c_str());
    } else if (property == UIA_AutomationIdPropertyId) {
        const std::wstring id = L"NepTypeCandidateRow" + std::to_wstring(index_ + 1);
        value->vt = VT_BSTR;
        value->bstrVal = SysAllocString(id.c_str());
    } else if (property == UIA_PositionInSetPropertyId) {
        value->vt = VT_I4;
        value->lVal = index_ + 1;
    } else if (property == UIA_SizeOfSetPropertyId) {
        value->vt = VT_I4;
        value->lVal = count;
    } else if (property == UIA_SelectionItemIsSelectedPropertyId) {
        value->vt = VT_BOOL;
        value->boolVal = selected == index_ ? VARIANT_TRUE : VARIANT_FALSE;
    } else if (property == UIA_IsControlElementPropertyId || property == UIA_IsContentElementPropertyId ||
               property == UIA_IsSelectionItemPatternAvailablePropertyId || property == UIA_IsEnabledPropertyId) {
        value->vt = VT_BOOL;
        value->boolVal = VARIANT_TRUE;
    } else if (property == UIA_IsKeyboardFocusablePropertyId || property == UIA_HasKeyboardFocusPropertyId ||
               property == UIA_IsOffscreenPropertyId) {
        value->vt = VT_BOOL;
        value->boolVal = VARIANT_FALSE;
    }
    return S_OK;
}
inline HRESULT STDMETHODCALLTYPE CandidateAccessibleItem::Navigate(NavigateDirection direction,
                                                                    IRawElementProviderFragment** value) {
    if (!value) return E_POINTER;
    *value = nullptr;
    if (!root_) return S_OK;
    const int count = root_->item_count();
    if (index_ < 0 || index_ >= count) return S_OK;
    if (direction == NavigateDirection_Parent) {
        *value = static_cast<IRawElementProviderFragment*>(root_);
        root_->AddRef();
    } else if (direction == NavigateDirection_NextSibling && index_ + 1 < count) {
        *value = root_->make_item(index_ + 1);
    } else if (direction == NavigateDirection_PreviousSibling && index_ > 0) {
        *value = root_->make_item(index_ - 1);
    }
    return S_OK;
}
inline HRESULT STDMETHODCALLTYPE CandidateAccessibleItem::GetRuntimeId(SAFEARRAY** value) {
    if (!value) return E_POINTER;
    return CandidateAccessibleRoot::make_runtime_id({UiaAppendRuntimeId, root_id_, index_ + 1}, value);
}
inline HRESULT STDMETHODCALLTYPE CandidateAccessibleItem::get_BoundingRectangle(UiaRect* value) {
    if (!value) return E_POINTER;
    *value = {};
    if (!root_) return S_OK;
    CandidateAccessibleRow row;
    int selected = -1, count = 0;
    if (root_->item(static_cast<std::size_t>(index_), row, selected, count)) {
        value->left = static_cast<double>(row.rect.left);
        value->top = static_cast<double>(row.rect.top);
        value->width = static_cast<double>(row.rect.right - row.rect.left);
        value->height = static_cast<double>(row.rect.bottom - row.rect.top);
    }
    return S_OK;
}
inline HRESULT STDMETHODCALLTYPE CandidateAccessibleItem::get_FragmentRoot(
    IRawElementProviderFragmentRoot** value) {
    if (!value) return E_POINTER;
    *value = nullptr;
    if (!root_) return S_OK;
    *value = static_cast<IRawElementProviderFragmentRoot*>(root_);
    root_->AddRef();
    return S_OK;
}
inline HRESULT STDMETHODCALLTYPE CandidateAccessibleItem::get_IsSelected(BOOL* value) {
    if (!value) return E_POINTER;
    *value = FALSE;
    if (!root_) return S_OK;
    CandidateAccessibleRow row;
    int selected = -1, count = 0;
    if (root_->item(static_cast<std::size_t>(index_), row, selected, count))
        *value = selected == index_ ? TRUE : FALSE;
    return S_OK;
}
inline HRESULT STDMETHODCALLTYPE CandidateAccessibleItem::get_SelectionContainer(
    IRawElementProviderSimple** value) {
    if (!value) return E_POINTER;
    *value = nullptr;
    if (!root_) return S_OK;
    *value = static_cast<IRawElementProviderSimple*>(root_);
    root_->AddRef();
    return S_OK;
}
}
