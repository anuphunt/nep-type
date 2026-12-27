#pragma once
#include "edit_bridge.h"

namespace neptype {
// Owns exactly one TSF context. Every mutation must run on the owning thread
// within a granted write edit. Native-host acceptance remains a release gate.
class OwnedRange final : public HostEdit {
public:
    explicit OwnedRange(ITfContext* context);
    ~OwnedRange() override;
    OwnedRange(const OwnedRange&) = delete;
    OwnedRange& operator=(const OwnedRange&) = delete;
    bool owns_context(ITfContext* context) const override { return context && context == context_; }
    bool apply(TfEditCookie cookie, const Intent& intent) override;
    bool usable() const { return usable_; }
    bool active() const { return composition_ != nullptr; }
    bool mutation_attempted() const { return mutation_attempted_; }
    bool can_edit(TfEditCookie cookie) const;
    bool finish(TfEditCookie cookie);
    // The text on both sides of the caret, or false with a selection or where
    // the host does not share its text. Up to `reach` UTF-16 units before the caret;
    // `clipped`, when given, says whether text before that was left out.
    bool around(TfEditCookie cookie, std::u16string& before, std::u16string& after, LONG reach = 64, bool* clipped = nullptr) const;
    // As around, from the two ends of the selection, which dictated text replaces. Empty text
    // where the host does not share it. `selected`: how many units are selected, at most kLongest + 1.
    // False without a selection that can be read.
    static constexpr std::size_t kLongest = 4096;
    bool beside(TfEditCookie cookie, std::u16string& before, std::u16string& after, std::size_t& selected) const;
    // Whether the caret sits right after this text.
    bool follows(TfEditCookie cookie, const std::u16string& text) const;
    // Starts a composition over a word already in the text, caret inside it.
    // False leaves the text and this object as they were.
    bool begin(TfEditCookie cookie, const std::u16string& before, const std::u16string& after);
#ifndef NEPTYPE_TSF_TEST
    void set_sink(ITfCompositionSink* sink) { sink_ = sink; }
#endif
    // Writes value over old, the text right before the caret (nothing when old is
    // empty). Where mutation_attempted() is false the text is as it was.
    bool replace(TfEditCookie cookie, const std::u16string& old, const std::u16string& value);
    void terminated(ITfComposition* composition);
    // After a failed edit: ends the word it was writing, leaving its text exactly as
    // it is on screen, and makes this ready for the next word. False, and still not
    // usable, while the app keeps that word.
    bool recover(TfEditCookie cookie);
private:
    bool start(TfEditCookie cookie, ITfRange* range);
    ITfContext* context_ = nullptr;
    ITfComposition* composition_ = nullptr;
    std::u16string last_text_;
    std::size_t tail_ = 0; // UTF-16 units of last_text_ after the caret
    bool usable_ = true;
    bool mutation_attempted_ = false;
#ifndef NEPTYPE_TSF_TEST
    ITfCompositionSink* sink_ = nullptr; // weak; TSF retains it during composition
#endif
};
}
