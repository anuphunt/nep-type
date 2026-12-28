#include "owned_range.h"
#include <algorithm>
#include <limits>
#include <vector>

namespace neptype {
namespace {
template<class T> struct ComPtr {
    T* value = nullptr;
    ~ComPtr() { if (value) value->Release(); }
    T** out() { return &value; }
};
bool selection(ITfContext* context, TfEditCookie cookie, TF_SELECTION& selected, bool empty_only = true) {
    ULONG fetched = 0;
    if (FAILED(context->GetSelection(cookie, TF_DEFAULT_SELECTION, 1, &selected, &fetched)) || fetched != 1 || !selected.range) return false;
    BOOL empty = FALSE;
    return !FAILED(selected.range->IsEmpty(cookie, &empty)) && (!empty_only || empty);
}
// Collapses a range to the point `tail` units before its end.
bool caret_point(ITfRange* range, TfEditCookie cookie, std::size_t tail) {
    if (FAILED(range->Collapse(cookie, TF_ANCHOR_END))) return false;
    if (!tail) return true;
    LONG moved = 0;
    const auto wanted = -static_cast<LONG>(tail);
    return !FAILED(range->ShiftStart(cookie, wanted, &moved, nullptr)) && moved == wanted && !FAILED(range->Collapse(cookie, TF_ANCHOR_START));
}
bool read_text(ITfRange* range, TfEditCookie cookie, std::u16string& text, std::size_t limit = 128) {
    std::vector<WCHAR> buffer(limit + 1); ULONG length = 0;
    if (FAILED(range->GetText(cookie, 0, buffer.data(), static_cast<ULONG>(buffer.size()), &length)) || length >= buffer.size()) return false;
    text.assign(buffer.begin(), buffer.begin() + length);
    return true;
}
bool valid_utf16(const std::u16string& text) {
    for (std::size_t i=0; i<text.size(); ++i) {
        auto value = text[i];
        if (value >= 0xd800 && value <= 0xdbff) {
            if (++i >= text.size() || text[i] < 0xdc00 || text[i] > 0xdfff) return false;
        } else if (value >= 0xdc00 && value <= 0xdfff) return false;
    }
    return true;
}
}
OwnedRange::OwnedRange(ITfContext* context) : context_(context) { if (context_) context_->AddRef(); else usable_ = false; }
OwnedRange::~OwnedRange() { if (composition_) composition_->Release(); if (context_) context_->Release(); }

bool OwnedRange::can_edit(TfEditCookie cookie) const {
    if (!usable_ || !context_) return false;
    TF_SELECTION selected{};
    const bool ok = selection(context_, cookie, selected, composition_ != nullptr);
    ComPtr<ITfRange> caret; caret.value = selected.range;
    if (!ok) return false;
    if (!composition_) return true; // ordinary typing may replace a selection
    ComPtr<ITfRange> range;
    if (FAILED(composition_->GetRange(range.out())) || !range.value) return false;
    ComPtr<ITfRange> expected;
    if (FAILED(range.value->Clone(expected.out())) || !expected.value || !caret_point(expected.value, cookie, tail_)) return false;
    LONG relation = 1;
    if (FAILED(caret.value->CompareStart(cookie, expected.value, TF_ANCHOR_END, &relation)) || relation != 0) return false;
    std::vector<WCHAR> text(last_text_.size() + 1);
    ULONG read = 0;
    return !FAILED(range.value->GetText(cookie, 0, text.data(), static_cast<ULONG>(text.size()), &read)) &&
        read == last_text_.size() && std::equal(last_text_.begin(), last_text_.end(), text.begin());
}
bool OwnedRange::finish(TfEditCookie cookie) {
    if (!composition_) return true;
    auto* old = composition_;
    old->AddRef(); // termination can synchronously call the composition sink
    const auto hr = old->EndComposition(cookie);
    if (!FAILED(hr) && composition_ == old) {
        composition_->Release(); composition_ = nullptr; last_text_.clear(); tail_ = 0;
    }
    old->Release();
    if (FAILED(hr)) usable_ = false;
    return !FAILED(hr);
}
bool OwnedRange::recover(TfEditCookie cookie) {
    if (!context_ || (composition_ && !finish(cookie))) return false;
    usable_ = true; mutation_attempted_ = false; last_text_.clear(); tail_ = 0;
    return true;
}
void OwnedRange::terminated(ITfComposition* composition) {
    if (composition_ == composition) {
        composition_->Release(); composition_ = nullptr; last_text_.clear(); tail_ = 0;
    }
}

bool OwnedRange::around(TfEditCookie cookie, std::u16string& before, std::u16string& after, LONG reach, bool* clipped) const {
    if (!usable_ || !context_ || composition_ || reach <= 0) return false;
    TF_SELECTION selected{};
    const bool ok = selection(context_, cookie, selected);
    ComPtr<ITfRange> caret; caret.value = selected.range;
    ComPtr<ITfRange> left, right;
    LONG moved_left = 0, moved = 0;
    if (!ok || FAILED(caret.value->Clone(left.out())) || !left.value || FAILED(caret.value->Clone(right.out())) || !right.value ||
        FAILED(left.value->ShiftStart(cookie, -reach, &moved_left, nullptr)) || FAILED(right.value->ShiftEnd(cookie, 64, &moved, nullptr)) ||
        !read_text(left.value, cookie, before) || !read_text(right.value, cookie, after)) return false;
    // A full shift means there may be more text before; at the start of the document it moves less.
    if (clipped) *clipped = moved_left <= -reach;
    // The unit limit can cut an emoji in half.
    if (!before.empty() && before.front() >= 0xdc00 && before.front() <= 0xdfff) before.erase(0, 1);
    if (!after.empty() && after.back() >= 0xd800 && after.back() <= 0xdbff) after.pop_back();
    return valid_utf16(before) && valid_utf16(after);
}
bool OwnedRange::beside(TfEditCookie cookie, std::u16string& before, std::u16string& after, std::size_t& selected_units) const {
    before.clear(); after.clear(); selected_units = 0;
    if (!usable_ || !context_ || composition_) return false;
    TF_SELECTION selected{};
    const bool ok = selection(context_, cookie, selected, false);
    ComPtr<ITfRange> chosen; chosen.value = selected.range;
    BOOL empty = FALSE;
    if (!ok || FAILED(chosen.value->IsEmpty(cookie, &empty))) return false;
    if (!empty) {
        std::vector<WCHAR> buffer(kLongest + 1); ULONG length = 0;
        ComPtr<ITfRange> copy;
        if (FAILED(chosen.value->Clone(copy.out())) || !copy.value ||
            FAILED(copy.value->GetText(cookie, 0, buffer.data(), static_cast<ULONG>(buffer.size()), &length))) return false;
        selected_units = std::max<std::size_t>(1, length);
    }
    ComPtr<ITfRange> left, right; LONG moved = 0;
    if (FAILED(chosen.value->Clone(left.out())) || !left.value || FAILED(left.value->Collapse(cookie, TF_ANCHOR_START)) ||
        FAILED(left.value->ShiftStart(cookie, -128, &moved, nullptr)) || !read_text(left.value, cookie, before)) before.clear();
    if (FAILED(chosen.value->Clone(right.out())) || !right.value || FAILED(right.value->Collapse(cookie, TF_ANCHOR_END)) ||
        FAILED(right.value->ShiftEnd(cookie, 64, &moved, nullptr)) || !read_text(right.value, cookie, after)) after.clear();
    return true;
}
bool OwnedRange::follows(TfEditCookie cookie, const std::u16string& text) const {
    if (!usable_ || !context_ || composition_ || text.empty() || text.size() > kLongest) return false;
    TF_SELECTION selected{};
    const bool ok = selection(context_, cookie, selected);
    ComPtr<ITfRange> range; range.value = selected.range;
    const auto units = -static_cast<LONG>(text.size());
    LONG moved = 0; std::u16string found;
    return ok && !FAILED(range.value->ShiftStart(cookie, units, &moved, nullptr)) && moved == units &&
        read_text(range.value, cookie, found, text.size()) && found == text;
}
bool OwnedRange::begin(TfEditCookie cookie, const std::u16string& before, const std::u16string& after) {
    if (!usable_ || !context_ || composition_ || (before.empty() && after.empty())) return false;
    TF_SELECTION selected{};
    const bool ok = selection(context_, cookie, selected);
    ComPtr<ITfRange> word; word.value = selected.range;
    const auto left = -static_cast<LONG>(before.size()), right = static_cast<LONG>(after.size());
    LONG moved = 0;
    std::u16string text;
    if (!ok || FAILED(word.value->ShiftStart(cookie, left, &moved, nullptr)) || moved != left ||
        FAILED(word.value->ShiftEnd(cookie, right, &moved, nullptr)) || moved != right ||
        !read_text(word.value, cookie, text, std::max<std::size_t>(128, before.size() + after.size())) || text != before + after) return false;
    if (!start(cookie, word.value)) return false;
    last_text_ = std::move(text); tail_ = after.size();
    // The host may have started it somewhere else. Then the word stays as it is.
    if (can_edit(cookie)) return true;
    finish(cookie);
    return false;
}
bool OwnedRange::replace(TfEditCookie cookie, const std::u16string& old, const std::u16string& value) {
    mutation_attempted_ = false;
    if (old.empty() ? !apply(cookie, {Kind::Mark, 0, value}) : !begin(cookie, old, u"")) return false;
    return apply(cookie, {Kind::Commit, 0, value});
}
bool OwnedRange::start(TfEditCookie cookie, ITfRange* range) {
    ComPtr<ITfContextComposition> manager;
    if (FAILED(context_->QueryInterface(IID_ITfContextComposition, reinterpret_cast<void**>(manager.out()))) || !manager.value) return false;
#ifdef NEPTYPE_TSF_TEST
    return !FAILED(manager.value->StartComposition(cookie, range, nullptr, &composition_)) && composition_;
#else
    return !FAILED(manager.value->StartComposition(cookie, range, sink_, &composition_)) && composition_;
#endif
}

bool OwnedRange::apply(TfEditCookie cookie, const Intent& intent) {
    mutation_attempted_ = false;
    static_assert(sizeof(WCHAR) == sizeof(char16_t), "TSF requires UTF-16");
    if (!usable_ || !context_ || (intent.kind != Kind::Mark && intent.kind != Kind::Commit) ||
        intent.text.size() > kLongest || intent.tail > intent.text.size() || intent.text.size() > static_cast<std::size_t>(std::numeric_limits<LONG>::max()) || !valid_utf16(intent.text)) return false;
    // Once any operation fails, its side effects may be unknown. Never retry.
    if (!can_edit(cookie)) return false;
    usable_ = false;
    TF_SELECTION selected{};
    bool has_selection = selection(context_, cookie, selected, composition_ != nullptr);
    ComPtr<ITfRange> selected_range; selected_range.value = selected.range;
    if (!has_selection) return false;
    if (!composition_) {
        // A new token replaces the user's selection as normal text input does.
        if (intent.kind != Kind::Mark) return false;
        if (!start(cookie, selected_range.value)) return false;
        // The first range may cover selected text; subsequent ranges must match
        // exactly what we wrote. Snapshot it before the first replacement.
        ComPtr<ITfRange> initial;
        if (FAILED(composition_->GetRange(initial.out())) || !initial.value) return false;
        std::vector<WCHAR> text(4097); ULONG length = 0;
        if (FAILED(initial.value->GetText(cookie, 0, text.data(), static_cast<ULONG>(text.size()), &length)) || length > 4096) return false;
        last_text_.assign(text.begin(), text.begin() + length);
    }
    ComPtr<ITfRange> range;
    if (FAILED(composition_->GetRange(range.out())) || !range.value) return false;
    // can_edit already checked the existing caret. An initial selection may
    // span the complete new composition rather than sit at its end.
    // Ensure the owned span has not been externally altered before replacing it.
    ComPtr<ITfRange> read_range;
    if (FAILED(range.value->Clone(read_range.out())) || !read_range.value) return false;
    std::vector<WCHAR> actual(last_text_.size() + 1);
    ULONG read = 0;
    if (FAILED(read_range.value->GetText(cookie, 0, actual.data(), static_cast<ULONG>(actual.size()), &read)) ||
        read != last_text_.size() || !std::equal(last_text_.begin(), last_text_.end(), actual.begin())) return false;
    // Allocate all owned strings before the host mutation. A later allocation
    // exception must not make a successfully inserted key look unconsumed.
    std::u16string next_text = intent.text;
    mutation_attempted_ = true;
    if (FAILED(range.value->SetText(cookie, 0, reinterpret_cast<const WCHAR*>(intent.text.data()), static_cast<LONG>(intent.text.size())))) return false;
    // Re-fetch the live composition range before moving the caret in it.
    ComPtr<ITfRange> caret;
    if (FAILED(composition_->GetRange(caret.out())) || !caret.value || !caret_point(caret.value, cookie, intent.tail)) return false;
    selected.range = caret.value;
    selected.style.ase = TF_AE_NONE;
    selected.style.fInterimChar = FALSE;
    if (FAILED(context_->SetSelection(cookie, 1, &selected))) return false;
    if (intent.kind == Kind::Commit) {
        if (!finish(cookie)) return false;
    } else { last_text_.swap(next_text); tail_ = intent.tail; }
    usable_ = true;
    return true;
}
}
