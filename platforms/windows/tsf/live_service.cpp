#include "windows_support.h"
#include "field_policy.h"
#include "candidate_window.h"
#include "owned_range.h"
#include "keyboard_session.h"
#include "keyboard_engine.h"
#include "candidate_lookups.h"
#include "input_mode.h"
#include "us_keyboard_layout.h"
#include "nepali_digits.h"
#include "learned_store.h"
#include "words_folder.h"
#include "voice_client_state.h"
#include "voice_settings.h"
#include "voice_strings.h"
#include "../voice/voice_link.h"
#include <array>
#include <atomic>
#include <cstring>
#include <functional>
#include <map>
#include <memory>
#include <mutex>
#include <thread>
#ifdef NEPTYPE_TSF_DIAGNOSTICS
#include <cstdio>
#endif

namespace neptype::tsf {
namespace {
std::atomic<long> server_locks{0};
std::atomic<std::uint64_t> next_session{1};
void activation_trace(const char* stage, HRESULT result, TfClientId client) {
#ifdef NEPTYPE_TSF_DIAGNOSTICS
    // CI-only API diagnostics. Never includes host text or engine input.
    std::fprintf(stderr,"NepType activation %s: hr=0x%08lx client=%lu\n",stage,
        static_cast<unsigned long>(result),static_cast<unsigned long>(client));
    std::fflush(stderr);
#else
    (void)stage; (void)result; (void)client;
#endif
}

// Only synchronous key edits can consume events. Cleanup is asynchronous and
// only ends an owned composition, never rewrites text or moves the caret.
class Edit final : public ITfEditSession, private Lifetime {
public:
    explicit Edit(std::function<HRESULT(TfEditCookie)> work) : work_(std::move(work)) {}
    HRESULT STDMETHODCALLTYPE QueryInterface(REFIID iid, void** out) override {
        if (!out) return E_POINTER; *out = nullptr;
        if (iid != IID_IUnknown && iid != IID_ITfEditSession) return E_NOINTERFACE;
        *out = static_cast<ITfEditSession*>(this); AddRef(); return S_OK;
    }
    ULONG STDMETHODCALLTYPE AddRef() override { return ++refs_; }
    ULONG STDMETHODCALLTYPE Release() override { auto n = --refs_; if (!n) delete this; return n; }
    HRESULT STDMETHODCALLTYPE DoEditSession(TfEditCookie cookie) override {
        if (owner_ != std::this_thread::get_id() || closed_.load() || called_) return E_UNEXPECTED;
        called_ = true;
        try { return work_(cookie); } catch (...) { return E_FAIL; }
    }
    void close() { closed_.store(true); work_ = {}; }
    bool called() const { return called_; }
private:
    std::atomic<ULONG> refs_{1};
    std::function<HRESULT(TfEditCookie)> work_;
    std::thread::id owner_ = std::this_thread::get_id();
    std::atomic<bool> closed_{false};
    bool called_ = false;
};

struct State;
class CompositionSink final : public ITfCompositionSink, private Lifetime {
public:
    explicit CompositionSink(std::weak_ptr<State> state) : state_(std::move(state)) {}
    HRESULT STDMETHODCALLTYPE QueryInterface(REFIID iid, void** out) override {
        if (!out) return E_POINTER; *out = nullptr;
        if (iid != IID_IUnknown && iid != IID_ITfCompositionSink) return E_NOINTERFACE;
        *out = static_cast<ITfCompositionSink*>(this); AddRef(); return S_OK;
    }
    ULONG STDMETHODCALLTYPE AddRef() override { return ++refs_; }
    ULONG STDMETHODCALLTYPE Release() override { auto n = --refs_; if (!n) delete this; return n; }
    HRESULT STDMETHODCALLTYPE OnCompositionTerminated(TfEditCookie, ITfComposition* composition) override;
private:
    std::atomic<ULONG> refs_{1};
    std::weak_ptr<State> state_;
};
struct State {
    State(ITfContext* c, KeyboardSession::Convert convert, KeyboardSession::Continue continued)
        : context(c), host(c), adapter(next_session.fetch_add(1)), policy(adapter, std::move(convert), std::move(continued)) {}
    ComPtr<ITfContext> context;
    OwnedRange host;
    CandidateAdapter adapter;
    KeyboardSession policy;
    ComPtr<ITfCompositionSink> sink;
    ComPtr<ITfSource> source;
    DWORD edit_sink_cookie = TF_INVALID_COOKIE;
    bool terminated = false, disabled = false, editing = false, retired = false, literal_tail = false;
    std::optional<AutomaticSpace> automatic_space; // the space a pick wrote, until the next key or a caret move
    // A dictated phrase the engine changed: what it wrote and what was heard. The first is in the text
    // unless `heard` is set.
    struct VoiceChoice {
        std::u16string written, transcript; bool heard = false;
        const std::u16string& current() const { return heard ? transcript : written; }
    };
    std::optional<VoiceChoice> voice_choice;
    std::optional<StopChoice> stop; // । and . are on screen for the full stop just written
    bool text_follows = false; // more text on the line after the word being typed or joined
    // The number being typed stays 0-9: it follows letters (covid|19) or sits inside `code`.
    bool literal_number = false;
    // The suggestions for the word as it is now are still being worked out off this thread.
    struct PendingLookup { std::uint64_t ticket = 0; KeyboardSession::Lookup asked; CandidateLookups::Work work; };
    std::optional<PendingLookup> lookup;
    // The lookup whose answer the window is about to show.
    std::uint64_t answered = 0;
    void reset() {
        lookup.reset(); answered = 0;
        adapter = CandidateAdapter(next_session.fetch_add(1));
        policy.reset(); text_follows = false; stop.reset(); voice_choice.reset(); automatic_space.reset(); literal_number = false;
        terminated = false;
    }
};
HRESULT CompositionSink::OnCompositionTerminated(TfEditCookie, ITfComposition* composition) {
    if (auto state = state_.lock()) { state->host.terminated(composition); state->terminated = true; }
    return S_OK;
}

struct Key {
    WPARAM virtual_key = 0;
    char16_t text = 0;
    bool control = false, shift = false, alt = false, windows = false, repeat = false;
    // Ctrl+Shift+Space: English on/off. Ctrl+Shift+Alt+Space: Nepali + EN / All Nepali.
    bool english_switch() const { return control && shift && !alt && !windows && virtual_key == VK_SPACE; }
    bool nepali_switch() const { return control && shift && alt && !windows && virtual_key == VK_SPACE; }
    // Ctrl+Shift+Alt+M: voice typing.
    bool voice() const { return control && shift && alt && !windows && virtual_key == 'M'; }
    bool mode() const { return english_switch() || nepali_switch(); }
    int choice() const { return control && !shift && !alt && !windows && virtual_key >= '1' && virtual_key <= '9' ? static_cast<int>(virtual_key - '1') : -1; }
    bool shortcut() const { return control || alt || windows; }
};
// In apps that leave keys to Windows (Rich Edit), a Ctrl+Alt key comes only when asked for (PreserveKey).
struct AltShortcut { GUID id; TF_PRESERVEDKEY key; };
constexpr AltShortcut alt_shortcuts[] = {
    {{0x3f0c6d52,0x8b1e,0x4a57,{0x9d,0x24,0x6e,0x71,0xc3,0x58,0xa0,0x01}}, {VK_SPACE, TF_MOD_CONTROL | TF_MOD_SHIFT | TF_MOD_ALT}},
    {{0x3f0c6d52,0x8b1e,0x4a57,{0x9d,0x24,0x6e,0x71,0xc3,0x58,0xa0,0x02}}, {'M', TF_MOD_CONTROL | TF_MOD_SHIFT | TF_MOD_ALT}},
};
bool modifier_key(WPARAM key) {
    return key == VK_SHIFT || key == VK_LSHIFT || key == VK_RSHIFT ||
        key == VK_CONTROL || key == VK_LCONTROL || key == VK_RCONTROL ||
        key == VK_MENU || key == VK_LMENU || key == VK_RMENU ||
        key == VK_LWIN || key == VK_RWIN || key == VK_CAPITAL;
}
// English stays on in this app (this process) until turned off here, also when the
// keyboard is switched away and back. Other apps keep their own choice. Windows keeps
// one text service per UI thread, so every window of the app reads this at focus.
std::atomic<bool> app_english{false};
std::wstring this_app_digest() {
    static const std::wstring digest = [] {
        std::wstring path(32768, L'\0');
        const DWORD n = GetModuleFileNameW(nullptr, path.data(), static_cast<DWORD>(path.size()));
        path.resize(n);
        return app_digest(app_name(path));
    }();
    return digest;
}

// Whether the active layout maps a plain Latin letter to Devanagari.
// Only such layouts (the built-in Nepali layout maps A -> ब) fall back to
// physical US input. Every other layout keeps its existing key map.
bool devanagari_layout(HKL layout) {
    thread_local HKL cached = nullptr;
    thread_local bool devanagari = false;
    if (layout == cached) return devanagari;
    BYTE empty[256]{};
    wchar_t mapped[8]{};
    const int n = ToUnicodeEx('A', 0x1e, empty, mapped, 8, 4, layout);
    devanagari = n == 1 && devanagari_character(static_cast<char16_t>(mapped[0]));
    cached = layout;
    return devanagari;
}

Key translate(WPARAM key, LPARAM flags) {
    Key value; value.virtual_key = key; value.repeat = (flags & (1LL << 30)) != 0;
    BYTE state[256]{};
    if (!GetKeyboardState(state)) return value;
    value.control = (state[VK_CONTROL] & 0x80) != 0;
    value.shift = (state[VK_SHIFT] & 0x80) != 0;
    value.alt = (state[VK_MENU] & 0x80) != 0;
    value.windows = (state[VK_LWIN] & 0x80) || (state[VK_RWIN] & 0x80);
    if (!value.shortcut()) {
        const auto layout = GetKeyboardLayout(0);
        if (devanagari_layout(layout)) {
            // The loaded Windows layout is a Devanagari layout (such as the
            // built-in Nepali layout), which would otherwise give Devanagari.
            // Read physical US keys, including punctuation and digits.
            const auto text = us_keyboard_character(
                static_cast<std::uint32_t>(key), static_cast<std::uint32_t>((flags >> 16) & 0xff),
                value.shift, (state[VK_CAPITAL] & 1) != 0, (state[VK_NUMLOCK] & 1) != 0);
            if (text >= 33 && text <= 126) value.text = text;
        } else {
            wchar_t out[8]{};
            // Flag 4 leaves the dead-key state untouched (Windows 10 1607+).
            const int n = ToUnicodeEx(static_cast<UINT>(key), static_cast<UINT>((flags >> 16) & 0xff), state, out, 8, 4, layout);
            if (n == 1 && out[0] >= 33 && out[0] <= 126) value.text = static_cast<char16_t>(out[0]);
        }
    }
    return value;
}

class TextService final : public ITfTextInputProcessorEx, public ITfKeyEventSink,
                          public ITfThreadMgrEventSink, public ITfTextEditSink, private Lifetime {
public:
    ~TextService() { close_lookups(); }
    HRESULT STDMETHODCALLTYPE QueryInterface(REFIID iid, void** out) override {
        if (!out) return E_POINTER; *out = nullptr;
        if (iid == IID_IUnknown || iid == IID_ITfTextInputProcessor || iid == IID_ITfTextInputProcessorEx)
            *out = static_cast<ITfTextInputProcessorEx*>(this);
        else if (iid == IID_ITfKeyEventSink) *out = static_cast<ITfKeyEventSink*>(this);
        else if (iid == IID_ITfThreadMgrEventSink) *out = static_cast<ITfThreadMgrEventSink*>(this);
        else if (iid == IID_ITfTextEditSink) *out = static_cast<ITfTextEditSink*>(this);
        else return E_NOINTERFACE;
        AddRef(); return S_OK;
    }
    ULONG STDMETHODCALLTYPE AddRef() override { return ++refs_; }
    ULONG STDMETHODCALLTYPE Release() override { auto n = --refs_; if (!n) delete this; return n; }
    HRESULT STDMETHODCALLTYPE Activate(ITfThreadMgr* thread, TfClientId client) override { return ActivateEx(thread, client, 0); }
    HRESULT STDMETHODCALLTYPE ActivateEx(ITfThreadMgr* thread, TfClientId client, DWORD flags) override {
        activation_trace("begin",S_OK,client);
        if (!thread || client == TF_CLIENTID_NULL) return E_INVALIDARG;
        if (thread_) return E_UNEXPECTED;
        // Never instantiate the engine or sink on the Windows secure desktop.
        if (flags & TF_TMAE_SECUREMODE) return E_ACCESSDENIED;
        try {
            // The 32-bit keyboard (for 32-bit apps such as 32-bit Word) has its own engine
            // beside it; both map the one neptype.pack in this folder.
            auto path = std::filesystem::path(module_path()).parent_path() / (sizeof(void*) == 4 ? L"NepTypeEngine32.dll" : L"NepTypeEngine.dll");
            // Word updates the pad saved; read only here, before the engine's first answer.
            const auto words = words_folder();
            engine_ = std::make_shared<Engine>(path.u8string(), "", words);
            learned_ = std::make_unique<LearnedStore<Engine>>(*engine_, load_learned_choices, save_learned_choices);
            // Without it, numbers stay 0-9 unless the person turned Nepali digits on.
            try { digit_defaults_ = std::make_unique<NepaliDigitsDefaults>(path.u8string(), words); } catch (...) {}
            activation_trace("engine",S_OK,client);
            auto hr = thread->QueryInterface(IID_ITfKeystrokeMgr, reinterpret_cast<void**>(keys_.put()));
            activation_trace("query-keys",hr,client);
            if (FAILED(hr)) return hr;
            hr = thread->QueryInterface(IID_ITfSource, reinterpret_cast<void**>(source_.put()));
            activation_trace("query-source",hr,client);
            if (FAILED(hr)) return hr;
            hr = source_->AdviseSink(IID_ITfThreadMgrEventSink, static_cast<ITfThreadMgrEventSink*>(this), &sink_cookie_);
            activation_trace("advise-thread-events",hr,client);
            if (FAILED(hr)) { source_.reset(); keys_.reset(); learned_.reset(); engine_.reset(); return hr; }
            hr = keys_->AdviseKeyEventSink(client, static_cast<ITfKeyEventSink*>(this), TRUE);
            activation_trace("advise-keys",hr,client);
            if (FAILED(hr)) { source_->UnadviseSink(sink_cookie_); sink_cookie_ = TF_INVALID_COOKIE; source_.reset(); keys_.reset(); learned_.reset(); engine_.reset(); return hr; }
            for (const auto& shortcut : alt_shortcuts) keys_->PreserveKey(client, shortcut.id, &shortcut.key, L"NepType", 7);
            thread_ = ComPtr<ITfThreadMgr>(thread); client_ = client; active_ = true;
            // English if it was left on in this app (while it runs, or saved when the person asked);
            // otherwise the Nepali mode chosen for every app.
            if (!app_english && remember_apps() && load_english_apps().english(this_app_digest())) app_english = true;
            mode_ = app_english ? kEnglish : load_mode();
            load_digits();
            load_learned();
            open_notify();
            folder_ = path.parent_path();
            voice_possible_ = engine_->has_voice_text() && voice::voice_possible(folder_);
            return S_OK;
        } catch (...) { activation_trace("exception",E_FAIL,client); learned_.reset(); engine_.reset(); return E_FAIL; }
    }
    HRESULT STDMETHODCALLTYPE Deactivate() override {
        active_ = false; window_.hide();
        end_voice();
        leave();
        // The worker thread ends here, before the engine it reads and before this DLL can unload.
        close_lookups();
        if (!states_.empty()) return E_FAIL;
        if (keys_) {
            for (const auto& shortcut : alt_shortcuts) keys_->UnpreserveKey(shortcut.id, &shortcut.key);
            const auto hr = keys_->UnadviseKeyEventSink(client_);
            if (FAILED(hr)) return hr;
            keys_.reset();
        }
        if (source_ && sink_cookie_ != TF_INVALID_COOKIE) {
            const auto hr = source_->UnadviseSink(sink_cookie_);
            if (FAILED(hr)) return hr;
            sink_cookie_ = TF_INVALID_COOKIE;
        }
        source_.reset(); thread_.reset(); learned_.reset(); engine_.reset(); digit_defaults_.reset(); client_ = TF_CLIENTID_NULL;
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE OnSetFocus(BOOL focused) override {
        if (!focused) { leave_voice(); leave(); }
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE OnInitDocumentMgr(ITfDocumentMgr*) override { return S_OK; }
    HRESULT STDMETHODCALLTYPE OnUninitDocumentMgr(ITfDocumentMgr*) override { follow_voice_focus(); leave(); return S_OK; }
    HRESULT STDMETHODCALLTYPE OnSetFocus(ITfDocumentMgr* focused, ITfDocumentMgr*) override {
        if (!voice_context_in(focused)) leave_voice();
        leave();
        // English may have been turned on or off in another window of this app, and
        // Nepali + EN or All Nepali changed in another app: pick both up here.
        // A word may have been learned in another app since: read the table again too.
        if (active_) { mode_ = app_english ? kEnglish : load_mode(); load_digits(); load_learned(); }
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE OnPushContext(ITfContext*) override { follow_voice_focus(); leave(); return S_OK; }
    HRESULT STDMETHODCALLTYPE OnPopContext(ITfContext*) override { follow_voice_focus(); leave(); return S_OK; }
    HRESULT STDMETHODCALLTYPE OnEndEdit(ITfContext* context, TfEditCookie cookie, ITfEditRecord*) override {
        auto found = states_.find(context);
        if (found == states_.end() || found->second->editing) return S_OK;
        auto state = found->second;
        // The caret or the text may have moved away from the full stop just written.
        if (state->stop && !at_stop(*state, cookie)) { state->stop.reset(); window_.hide(); }
        if (state->voice_choice && !state->host.follows(cookie, state->voice_choice->current())) { state->voice_choice.reset(); window_.hide(); }
        // The caret went elsewhere, perhaps to another field that shares this context: nothing
        // more may be inserted.
        if (voice_.active() && voice_here(context) && !at_voice_caret(cookie)) leave_voice();
        // A click or an edit elsewhere: a space before the caret is now the user's own.
        if (state->automatic_space && !at_automatic_space(*state, cookie)) state->automatic_space.reset();
        if (state->host.active() && (!state->host.can_edit(cookie) || !allows_conversion(context, cookie))) {
            // Mouse selection or an external edit invalidates candidate UI
            // immediately, before another key can select an obsolete choice.
            window_.hide(); state->retired = true; cleanup(state);
            if (unadvise(state)) states_.erase(context);
        }
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE OnTestKeyDown(ITfContext* context, WPARAM key, LPARAM flags, BOOL* eaten) override {
        if (!eaten) return E_POINTER; *eaten = FALSE;
        if (!active_ || !context || modifier_key(key)) return S_OK;
        const auto value = translate(key, flags);
        const auto found = states_.find(context);
        const bool composing = found != states_.end() && found->second->host.active();
        // Testing never edits, creates a context, calls the engine or changes
        // candidate/mode state. Field/ownership checks happen under a cookie.
        const bool tail = found != states_.end() && found->second->literal_tail;
        const bool stop = found != states_.end() && found->second->stop;
        // A space key after a pick is the space the pick already wrote.
        const bool automatic = found != states_.end() &&
            space_already_written(found->second->automatic_space.has_value(), key == VK_SPACE, value.shortcut());
        // A dictation takes every key; most go on to the app from OnKeyDown.
        const bool spoken = voice_keys(context, value) || (found != states_.end() && found->second->voice_choice) || (value.voice() && voice_offered());
        // A note of voice typing goes away with the next key, also one that is not taken.
        if (!value.repeat && window_.showing_mode() && !spoken && !value.mode()) window_.hide();
        // The first key after a word the app refused lets go of it, a Space too; the app still gets it.
        const bool resumes = found != states_.end() && found->second->disabled && resumes_after_failure(value.text);
        *eaten = spoken || value.mode() || (mode_ != 1 && value.text) || composing || tail || stop || automatic || resumes;
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE OnKeyDown(ITfContext* context, WPARAM key, LPARAM flags, BOOL* eaten) override {
        if (!eaten) return E_POINTER; *eaten = FALSE;
        if (!active_ || !context || modifier_key(key)) return S_OK;
        bool consumed = false;
        try {
            // An app that moved on without saying so.
            if (voice_.active() && !voice_here(context)) leave_voice();
            auto state = get(context);
            if (state->retired) return S_OK;
            auto value = translate(key, flags);
            const bool begin_asked = value.voice() && voice_offered();
            // held: characters typed during a dictation are to go in now. held_back: this key does
            // nothing more. choose: it acts on the two forms of a dictated phrase.
            bool begin = begin_asked, choose = false, held = false, held_back = false;
            if (begin_asked || state->voice_choice || voice_keys(context, value)) {
                voice::HeldKey typed;
                const auto press = voice_press(value, flags, begin_asked, typed);
                const auto did = voice_.key(press, value.repeat, state->voice_choice.has_value(), std::move(typed), voice_now());
                held = did.enter_held || (voice_.release_due() && voice_here(context));
                choose = did.choose; begin = did.start;
                held_back = did.consumed && !did.start && !did.choose;
                send_voice(); wake_voice();
                if (held_back) consumed = true;
                if (held_back && !held) {
                    // Esc closes the choice, and nothing else happens to the text.
                    if (press == voice::Press::escape && state->voice_choice) { state->voice_choice.reset(); window_.hide(); }
                    show_held();
                    *eaten = TRUE; if (key < eaten_.size()) eaten_[key] = true;
                    return S_OK;
                }
            }
            // After an edit the app did not accept, the rest of that word goes in as typed.
            if (state->disabled && !resumes_after_failure(value.text)) return S_OK;
            auto* edit = new Edit([&, state](TfEditCookie cookie) -> HRESULT {
                // What was typed during a dictation goes in before this key does anything.
                const auto refused = held ? release_held(state, cookie) : std::u16string();
                if (choose) choose_transcript(*state, cookie, value, consumed);
                const auto done = choose || held_back ? S_OK : type_key(state, cookie, value, begin, consumed);
                if (!refused.empty()) show_note(voice::text::not_entered + wide(refused));
                return done;
            });
            HRESULT result = E_FAIL;
            state->editing = true;
            const auto request = context->RequestEditSession(client_, edit, TF_ES_SYNC | TF_ES_READWRITE, &result);
            const bool called = edit->called(); edit->close(); edit->Release();
            state->editing = false;
            if (begin && !consumed) voice_.passed_on();
            // Denied/unrun synchronous requests pass through; no replay, no
            // deferred typing and no later callback can write using stack data.
            if (!called || FAILED(request)) {
                window_.hide(); state->retired = true; cleanup(state);
                if (unadvise(state)) states_.erase(context);
            }
            (void)result;
        } catch (...) { window_.hide(); }
        // Even allocation/cleanup failure after SetText must not replay a key
        // that the host already accepted. Keep this outside the exception path.
        *eaten = consumed ? TRUE : FALSE;
        if (consumed && key < eaten_.size()) eaten_[key] = true;
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE OnTestKeyUp(ITfContext*, WPARAM key, LPARAM, BOOL* eaten) override {
        if (!eaten) return E_POINTER; *eaten = key < eaten_.size() && eaten_[key]; return S_OK;
    }
    HRESULT STDMETHODCALLTYPE OnKeyUp(ITfContext*, WPARAM key, LPARAM, BOOL* eaten) override {
        if (!eaten) return E_POINTER; *eaten = key < eaten_.size() && eaten_[key];
        if (key < eaten_.size()) eaten_[key] = false; return S_OK;
    }
    HRESULT STDMETHODCALLTYPE OnPreservedKey(ITfContext* context, REFGUID id, BOOL* eaten) override {
        if (!eaten) return E_POINTER; *eaten = FALSE;
        for (const auto& shortcut : alt_shortcuts)
            if (shortcut.id == id) {
                const auto key = shortcut.key.uVKey;
                const auto result = OnKeyDown(context, key, alt_held_ == key ? 1LL << 30 : 0, eaten);
                // Windows repeats it while it is held, but does not tell when it goes up: look for that.
                alt_held_ = notify_ && SetTimer(notify_, kAltTimer, 10, nullptr) ? key : 0;
                eaten_[key] = false;
                return result;
            }
        return S_OK;
    }
private:
    // What a key does, inside an edit the app granted. `voice`: it is the shortcut that starts a
    // dictation. `consumed`: the app does not get the key.
    HRESULT type_key(const std::shared_ptr<State>& state, TfEditCookie cookie, const Key& value, bool voice, bool& consumed) {
        ITfContext* const context = state->context.get();
        const auto key = value.virtual_key;
        if (state->disabled) {
            // A new word: let go of the failed one, its text exactly as it is, then carry
            // on with this key. While the app keeps that word, keys pass through.
            if (!state->host.recover(cookie)) return S_OK;
            state->disabled = false; state->reset(); window_.hide();
        }
        if (state->voice_choice) { state->voice_choice.reset(); window_.hide(); }
        if (state->terminated) { state->reset(); window_.hide(); }
        if (!allows_conversion(context, cookie)) {
            state->host.finish(cookie); state->reset(); window_.hide(); return S_OK;
        }
        if (state->host.active() && !state->host.can_edit(cookie)) {
            // Selection/cursor/undo changed outside this composition.
            // Preserve the text in place; never follow a moved range.
            if (!state->host.finish(cookie)) { state->disabled = true; return E_FAIL; }
            state->reset(); window_.hide();
        }
        if (state->stop && !at_stop(*state, cookie)) { state->stop.reset(); window_.hide(); }
        if (state->stop) {
            // Any key but the ones that choose closes । and . and does what it always does.
            const auto stop = *state->stop;
            state->stop.reset(); window_.hide();
            const bool other = !value.shortcut() && (key == VK_UP || key == VK_DOWN);
            if (other || (value.choice() >= 0 && value.choice() < static_cast<int>(stop.marks.size()))) {
                auto next = stop;
                next.written = other ? 1 - stop.written : static_cast<std::size_t>(value.choice());
                consumed = true;
                if (next.written == stop.written || write_stop(*state, cookie, stop.mark(), next.mark())) show_stop(*state, cookie, next, other);
                return S_OK;
            }
            if (!value.shortcut() && key == VK_ESCAPE) { consumed = true; return S_OK; }
            // More than one full stop is an ellipsis. Put back what was typed.
            if (value.text == u'.' && stop.mark() != u".") write_stop(*state, cookie, stop.mark(), stop.typed());
            if (state->disabled) return E_FAIL;
        }
        auto& composition = state->adapter.composition();
        const bool composing = !composition.original().empty();
        if (voice) {
            // An open word stays as it was typed.
            if (!state->host.finish(cookie)) { state->disabled = true; return E_FAIL; }
            state->reset(); window_.hide();
            state->literal_tail = false;
            consumed = true;
            start_voice(state, cookie);
            return S_OK;
        }
        if (value.mode()) {
            if (!state->host.finish(cookie)) { state->disabled = true; return E_FAIL; }
            state->reset(); window_.hide();
            if (!value.repeat) {
                const int saved = load_mode();
                mode_ = value.nepali_switch() ? swap_nepali(mode_, static_cast<unsigned long>(saved))
                                              : toggle_english(mode_, static_cast<unsigned long>(saved));
                if (saves_mode(mode_) && value.nepali_switch()) save_mode(mode_);
                remember_english(mode_ == kEnglish);
                load_digits();
                window_.show_mode(context, cookie, mode_);
            }
            state->literal_tail = false;
            consumed = true; return S_OK;
        }
        // The mode note goes away with the next key.
        if (window_.showing_mode()) window_.hide();
        if (mode_ == 1) return S_OK;
        if (state->literal_tail) {
            if (key == VK_SPACE || key == VK_RETURN || key == VK_TAB || value.shortcut() || !value.text)
                state->literal_tail = false;
            return S_OK;
        }
        Intent intent;
        bool forward = false;
        const bool letter = (value.text >= u'a' && value.text <= u'z') || (value.text >= u'A' && value.text <= u'Z');
        const auto tail = composition.tail();
        const auto roman = composition.original();
        if (composing && state->lookup) {
            // A key that acts on the suggestions first gets them for every letter typed.
            // Letters and Backspace only change the word, and Esc keeps it as typed.
            const bool plain = !value.shortcut();
            if (plain && key == VK_ESCAPE) {
                const auto asked = state->lookup->asked;
                state->lookup.reset(); state->policy.accept_roman(asked);
            } else if (value.choice() >= 0 || (value.text && tail > 0 && !letter) ||
                       (plain && (key == VK_NEXT || key == VK_PRIOR || key == VK_UP || key == VK_DOWN ||
                                  key == VK_SPACE || key == VK_RETURN || key == VK_TAB))) {
                finish_lookup(*state);
            }
        }
        std::optional<std::u16string> joined;
        // Space is not added again when a corrected word already has text after it.
        bool spaced = false, picked = false;
        bool ends_pick = false; // a full stop follows the picked word
        // For learning: the choice written, the one Space writes by default, and
        // whether this is a word from the text taken up again, which teaches nothing.
        std::optional<std::size_t> written;
        const auto usual = state->policy.usual();
        const bool continued = tail > 0 || state->policy.correcting();
        const auto choose = [&](std::size_t index, bool space, bool passes) {
            written = index;
            joined = state->policy.joins(index);
            const bool add = space && !((tail > 0 || joined) && state->text_follows);
            spaced = add;
            return state->policy.choose(index, add, passes);
        };
        // The space a pick wrote is here until this key; a mark takes its place.
        const bool automatic = state->automatic_space && at_automatic_space(*state, cookie);
        state->automatic_space.reset();
        if (automatic && !value.shortcut() && value.text != u'.') {
            if (const auto mark = mark_after_space(automatic, value.text)) {
                if (write_stop(*state, cookie, u" ", *mark)) { consumed = true; return S_OK; }
                if (state->disabled) { consumed = true; return E_FAIL; }
            }
        }
        if (!composing && value.text == u'.') {
            if (const auto stop = full_stop(*state, cookie)) {
                if (write_stop(*state, cookie, stop->space, stop->mark())) {
                    consumed = true; show_stop(*state, cookie, *stop); return S_OK;
                }
                if (state->disabled) { consumed = true; return E_FAIL; }
            }
            // The space a pick wrote becomes the full stop typed after it.
            if (automatic && write_stop(*state, cookie, u" ", u".")) { consumed = true; return S_OK; }
            if (state->disabled) { consumed = true; return E_FAIL; }
        }
        if (composing && value.choice() >= 0) {
            const auto total = state->adapter.candidates().size();
            const auto index = window_.choice_for_row(total, static_cast<std::size_t>(value.choice()));
            if (index >= total) { consumed = true; return S_OK; }
            // Mid-line the space after the word is already there.
            intent = choose(index, pick_writes_space(state->text_follows), false); picked = true;
            if (intent.kind == Kind::Block) return S_OK;
        } else if (composing && !value.shortcut() && (key == VK_NEXT || key == VK_PRIOR)) {
            window_.expand(key == VK_NEXT);
            window_.show(context, cookie, state->adapter.candidates(), state->policy.selected(), mode_, false, true);
            consumed = true; return S_OK;
        } else if (composing && !value.shortcut() && (key == VK_UP || key == VK_DOWN)) {
            state->policy.cycle(key == VK_UP ? -1 : 1);
            window_.show(context, cookie, state->adapter.candidates(), state->policy.selected(), mode_, false, true);
            consumed = true; return S_OK;
        } else if (composing && !value.shortcut() && key == VK_ESCAPE) {
            intent = state->policy.commit(false, false, true); written = 0;
        } else if (composing && !value.shortcut() && key == VK_BACK && roman.size() > tail) {
            state->policy.before_key(0);
            intent = composition.backspace();
        } else if (composing && !value.shortcut() && key == VK_SPACE) {
            intent = choose(state->policy.selected(), true, false);
        } else if (composing && !value.shortcut() && (key == VK_RETURN || key == VK_TAB)) {
            intent = choose(state->policy.selected(), false, true); forward = true;
        } else if (!composing && space_already_written(automatic, key == VK_SPACE, value.shortcut())) {
            // The pick already wrote this space.
            consumed = true; return S_OK;
        } else if (value.text && tail > 0 && !letter) {
            // Punctuation inside a corrected word finishes it, then goes in after it.
            intent = choose(state->policy.selected(), false, true); forward = true;
        } else if (composing && !value.shortcut() && finishes_pick(value.text) && state->policy.picked()) {
            // Punctuation after a picked word finishes it, then goes in after it.
            ends_pick = value.text == u'.';
            forward = !ends_pick;
            intent = choose(state->policy.selected(), false, forward);
        } else if (letter && !composing) {
            const auto word = touched(*state, cookie);
            if (word && !word->editable) return S_OK; // the letter goes into an email, a link or code as typed
            if (word && !word->before.empty() && word->roman.size() < 128 && state->host.begin(cookie, word->before, word->after))
                intent = state->policy.correct(*word, value.text);
            else {
                if (word && word->before.empty()) state->policy.join(*word);
                intent = composition.character(value.text);
            }
        } else if (value.text && composition.original().size() < 128) {
            if (!composing && value.text >= u'0' && value.text <= u'9') state->literal_number = literal_number(*state, cookie);
            state->policy.before_key(value.text);
            intent = composition.character(value.text);
        } else if (composing) {
            // Navigation, shortcuts, dead keys and long tokens retain
            // exactly what was typed before letting Windows handle it.
            if (!state->host.finish(cookie)) state->disabled = true;
            if (value.text && composition.original().size() >= 128) state->literal_tail = true;
            state->reset(); window_.hide(); return S_OK;
        } else return S_OK;
        if (state->retired || !active_) return S_OK;
        bool applied = false;
        if (joined) {
            // Take the following word into the composition, then replace both.
            if (!state->host.finish(cookie)) { state->disabled = true; window_.hide(); consumed = true; return E_FAIL; }
            if (!state->host.begin(cookie, roman, *joined)) { state->reset(); window_.hide(); consumed = !forward; return S_OK; }
        }
        const auto chosen = intent.text;
        try { applied = state->host.apply(cookie, intent); }
        catch (...) {
            consumed = state->host.mutation_attempted(); state->disabled = true;
            window_.hide(); return E_FAIL;
        }
        state->adapter.composition().acknowledge(intent.generation, applied);
        if (!applied) {
            consumed = state->host.mutation_attempted();
            state->disabled = true; state->host.finish(cookie); window_.hide(); return E_FAIL;
        }
        consumed = !forward;
        if (intent.kind == Kind::Commit && !joined) {
            remember(roman, chosen);
            if (written && !continued) learn(roman, chosen, *written != usual);
        }
        if (intent.kind == Kind::Commit || state->adapter.composition().original().empty()) {
            state->host.finish(cookie); state->reset(); window_.hide();
            if (ends_pick) {
                const auto stop = stop_after_pick(*state, cookie, chosen);
                if (write_stop(*state, cookie, u"", stop ? stop->mark() : u".")) {
                    if (stop) show_stop(*state, cookie, *stop);
                } else if (state->disabled) return E_FAIL;
                else consumed = false; // the app types the full stop itself
                return S_OK;
            }
            // The next mark takes the place of the space this pick wrote.
            if (spaced && picked && !joined && !forward) {
                AutomaticSpace written;
                if (state->host.around(cookie, written.before, written.after) && written.at(written.before, written.after))
                    state->automatic_space = std::move(written);
            }
        } else {
            // A new word reads the setting again, so a change in the tray or pad applies at once.
            if (!composing) load_digits();
            // The letter is in the text. Its suggestions follow, off this thread.
            start_lookup(*state, cookie);
        }
        return S_OK;
    }
    // Nepali + EN or All Nepali, kept per Windows user. Only this one number is stored.
    static constexpr const wchar_t* kModeKey = L"Software\\NepType\\Keyboard";
    // How far back to look for the start of the line before a number (UTF-16 units).
    static constexpr LONG kNumberContextUnits = 1024;
    static int load_mode() {
        DWORD value = 0, size = sizeof(value);
        if (RegGetValueW(HKEY_CURRENT_USER, kModeKey, L"NepaliMode", RRF_RT_REG_DWORD, nullptr, &value, &size) != ERROR_SUCCESS) return kNepaliEn;
        return saved_mode(value);
    }
    // English on or off in this app; saved across restarts only when the person turned that on.
    static void remember_english(bool english) {
        app_english = english;
        if (!remember_apps()) return;
        auto apps = load_english_apps();
        apps.set(this_app_digest(), english);
        save_english_apps(apps);
    }
    static void save_mode(int mode) {
        const DWORD value = static_cast<DWORD>(mode);
        RegSetKeyValueW(HKEY_CURRENT_USER, kModeKey, L"NepaliMode", REG_DWORD, &value, sizeof(value));
    }
    // ---- Voice typing. The rules are in voice_client_state.h; this carries them out. ----
    static constexpr UINT kVoiceReady = WM_APP + 0x4f;
    static constexpr UINT_PTR kVoiceTimer = 0x56;
    static std::int64_t voice_now() { return static_cast<std::int64_t>(GetTickCount64()); }
    static std::wstring wide(const std::u16string& text) { return std::wstring(text.begin(), text.end()); }
    // Off, or not in this package: the shortcut is the app's.
    bool voice_offered() const { return voice_possible_ && !voice::switched_off(); }
    bool voice_here(ITfContext* context) const { return voice_state_ && voice_state_->context.get() == context; }
    bool voice_keys(ITfContext* context, const Key& value) const {
        return (voice_here(context) && (voice_.active() || voice_.holding())) || (value.repeat && voice_.swallowing());
    }
    void show_note(const std::wstring& text) { held_shown_ = false; window_.show_note(text, voice_rect_ ? &*voice_rect_ : nullptr); }
    // The characters typed meanwhile, until they go in. Typing them closed the two forms of a phrase.
    void show_held() {
        if (!voice_.holding()) { if (held_shown_) window_.hide(); held_shown_ = false; return; }
        if (voice_state_) voice_state_->voice_choice.reset();
        std::wstring text = voice::text::waiting;
        for (const auto& entry : voice_.held()) text += wide(entry.text);
        window_.show_note(text, voice_rect_ ? &*voice_rect_ : nullptr, true);
        held_shown_ = true;
    }
    // Closing can wait for Windows to start the helper, so a key never waits for it.
    void drop_link() {
        if (voice_link_) { voice_link_->close(); old_links_.push_back(std::move(voice_link_)); }
    }
    void sweep_links() { old_links_.erase(std::remove_if(old_links_.begin(), old_links_.end(), [](auto& link) { return link->over(); }), old_links_.end()); }
    void wake_voice() { if (notify_) PostMessageW(notify_, kVoiceReady, 0, 0); }
    void send_voice() { auto messages = voice_.take_messages(); if (voice_link_) voice_link_->send(std::move(messages)); }

    // The characters of a key as it is pressed, also with AltGr and after a dead key. `take`: this
    // is the key itself and not a question about it, so a dead key counts for the next one.
    static std::pair<bool, std::u16string> typed_text(const Key& value, LPARAM flags, bool take) {
        if (value.windows || value.control != value.alt) return {false, {}};
        BYTE state[256]{}; wchar_t out[8]{};
        if (!GetKeyboardState(state)) return {false, {}};
        const int n = ToUnicodeEx(static_cast<UINT>(value.virtual_key), static_cast<UINT>((flags >> 16) & 0xff), state, out, 8, take ? 0 : 4, GetKeyboardLayout(0));
        if (n < 0) return {true, {}};
        std::u16string text(out, out + n);
        for (const auto ch : text) if (ch < 0x20 || ch == 0x7f) return {false, {}};
        return {n > 0, std::move(text)};
    }
    voice::Press voice_press(const Key& value, LPARAM flags, bool shortcut, voice::HeldKey& held) const {
        using voice::Press;
        const auto key = value.virtual_key;
        if (shortcut) return Press::shortcut;
        if (value.mode()) return Press::other;
        if (value.choice() == 0 || value.choice() == 1) return Press::choice;
        if (!value.shortcut()) switch (key) {
            case VK_ESCAPE: return Press::escape;
            case VK_RETURN: return Press::enter;
            case VK_BACK: return Press::backspace;
            case VK_UP: case VK_DOWN: return Press::choice;
            default: break;
        }
        const auto stage = voice_.stage();
        const bool holds = stage == voice::ClientState::Stage::listening || stage == voice::ClientState::Stage::finishing;
        auto [character, text] = typed_text(value, flags, holds);
        if (!character) return Press::other;
        held.key = static_cast<unsigned>(key);
        held.direct = value.shortcut() || (key == VK_SPACE ? text != u" " : text.size() != 1 || text[0] < 33 || text[0] > 126);
        held.text = std::move(text);
        return Press::character;
    }

    ComPtr<ITfRange> selection_range(ITfContext* context, TfEditCookie cookie) const {
        ComPtr<ITfRange> range; TF_SELECTION selected{}; ULONG count = 0;
        if (SUCCEEDED(context->GetSelection(cookie, TF_DEFAULT_SELECTION, 1, &selected, &count)) && count == 1 && selected.range) {
            selected.range->Clone(range.put());
            selected.range->Release();
        }
        return range;
    }
    bool at_voice_caret(TfEditCookie cookie) const {
        if (!voice_state_ || !voice_caret_) return false;
        const auto now = selection_range(voice_state_->context.get(), cookie);
        LONG first = 1, last = 1;
        return now && SUCCEEDED(now->CompareStart(cookie, voice_caret_.get(), TF_ANCHOR_START, &first)) && !first &&
            SUCCEEDED(now->CompareEnd(cookie, voice_caret_.get(), TF_ANCHOR_END, &last)) && !last;
    }
    static bool voice_top(ITfDocumentMgr* document, ITfContext* wanted) {
        ComPtr<ITfContext> top;
        return document && SUCCEEDED(document->GetTop(top.put())) && top.get() == wanted;
    }
    bool voice_context_in(ITfDocumentMgr* document) const { return voice_state_ && voice_top(document, voice_state_->context.get()); }
    bool voice_focused() const {
        ComPtr<ITfDocumentMgr> focused;
        return thread_ && thread_->GetFocus(focused.put()) == S_OK && voice_context_in(focused.get());
    }
    void follow_voice_focus() { if (voice_.active() && !voice_focused()) leave_voice(); }
    // The microphone goes off, and what is still to come is shown by the helper.
    void leave_voice() { if (!voice_.active()) return; voice_.leave(true); send_voice(); wake_voice(); }

    // An app that is not aware of the screen's scale reports other pixels than the helper sees.
    voice::Rect physical(ITfContext* context, const std::optional<RECT>& area) const {
        if (!area) return {};
        HWND window = nullptr; ComPtr<ITfContextView> view;
        if (SUCCEEDED(context->GetActiveView(view.put())) && view) view->GetWnd(&window);
        if (!window) window = GetForegroundWindow();
        POINT a{area->left, area->top}, b{area->right, area->bottom};
        if (window) { LogicalToPhysicalPointForPerMonitorDPI(window, &a); LogicalToPhysicalPointForPerMonitorDPI(window, &b); }
        return {a.x, a.y, b.x, b.y};
    }

    void start_voice(const std::shared_ptr<State>& state, TfEditCookie cookie) {
        ITfContext* const context = state->context.get();
        voice_rect_ = CandidateWindow::caret_of(context, cookie);
        if (mode_ == kEnglish) { show_note(voice::text::english_mode); return; }
        const auto own = voice::own_identity();
        if (!own || !voice::may_use_voice(*own)) { show_note(voice::text::not_in_this_app); return; }
        GUID id{}; voice::Token token{};
        voice_caret_ = selection_range(context, cookie);
        if (!notify_ || !voice_caret_ || FAILED(CoCreateGuid(&id))) { show_note(voice::text::not_available); return; }
        static_assert(sizeof(id) == sizeof(token), "A token is a GUID");
        std::memcpy(token.data(), &id, sizeof(id));
        // Nothing of an earlier dictation may still be written into this one.
        if (voice_phrase_) end_insertion(false);
        drop_link();
        voice_state_ = state;
        voice_.begin(token, physical(context, voice_rect_), mode_, voice_now());
        voice_link_ = std::make_unique<voice::VoiceLink>(notify_, kVoiceReady, folder_);
        send_voice();
        SetTimer(notify_, kVoiceTimer, 250, nullptr);
    }

    // What the helper said, and everything that is due.
    void voice_ready() {
        if (!active_) return;
        if (voice_link_) for (const auto& report : voice_link_->take()) switch (report.event) {
            case voice::VoiceLink::Event::message: voice_.received(report.message, report.arrived); break;
            case voice::VoiceLink::Event::closed: voice_.disconnected(voice::Note::stopped); break;
            case voice::VoiceLink::Event::unavailable: voice_.disconnected(voice::Note::unavailable); break;
            case voice::VoiceLink::Event::restart: voice_.disconnected(voice::Note::restart); break;
        }
        const auto now = voice_now();
        voice_.tick(now);
        // The app let too much time pass: its edit does nothing any more.
        if (voice_phrase_ && (!voice_.active() || voice::ClientState::too_late(*voice_phrase_, now))) end_insertion(false);
        if (const auto phrase = voice_.next_phrase()) insert_phrase(*phrase);
        send_voice();
        switch (voice_.take_note()) {
        case voice::Note::none: break;
        case voice::Note::unavailable: show_note(voice::text::not_available); break;
        case voice::Note::restart: show_note(voice::text::restart); break;
        case voice::Note::stopped: show_note(voice::text::stopped); break;
        }
        sweep_links();
        if (voice_.take_closed()) drop_link();
        if (voice_.release_due()) request_release(now);
        if (!voice_.active() && !voice_.holding()) {
            if (notify_ && old_links_.empty()) KillTimer(notify_, kVoiceTimer);
            voice_state_.reset(); voice_caret_.reset(); release_since_ = 0;
        }
    }
    void end_insertion(bool ok, const voice::Rect& caret = {}, const voice::Rect& choice = {}) {
        if (!voice_phrase_) return;
        const auto number = voice_phrase_->number;
        voice_phrase_.reset();
        if (voice_edit_) { if (!voice_edit_->called()) voice_edit_->close(); voice_edit_.reset(); }
        voice_.inserted(number, ok, caret, choice);
        wake_voice();
    }
    // One edit for a phrase, so that it is one step of the app's undo.
    void insert_phrase(const voice::ClientState::Phrase& phrase) {
        const auto state = voice_state_;
        voice_phrase_ = phrase;
        if (!state) { end_insertion(false); return; }
        ComPtr<ITfTextInputProcessorEx> self(static_cast<ITfTextInputProcessorEx*>(this));
        auto* edit = new(std::nothrow) Edit([this, self, state, phrase](TfEditCookie cookie) -> HRESULT {
            if (!active_ || state != voice_state_ || !voice_.expects(phrase.number)) return S_OK;
            bool ok = false; voice::Rect caret{}, choice{};
            try {
                ok = write_phrase(state, cookie, phrase);
                if (ok) {
                    voice_caret_ = selection_range(state->context.get(), cookie);
                    if (const auto place = CandidateWindow::caret_of(state->context.get(), cookie)) voice_rect_ = place;
                    caret = physical(state->context.get(), voice_rect_);
                    if (state->voice_choice) choice = physical(state->context.get(), window_.bounds());
                }
            } catch (...) {}
            end_insertion(ok, caret, choice);
            if (voice_.holding()) show_held();
            return S_OK;
        });
        if (!edit) { end_insertion(false); return; }
        voice_edit_ = ComPtr<Edit>(edit);
        HRESULT result = E_FAIL;
        const auto request = state->context->RequestEditSession(client_, edit, TF_ES_ASYNCDONTCARE | TF_ES_READWRITE, &result);
        const bool refused = !edit->called() && (FAILED(request) || FAILED(result));
        edit->Release();
        if (refused) end_insertion(false);
    }
    // Every check comes before the text is touched.
    bool write_phrase(const std::shared_ptr<State>& state, TfEditCookie cookie, const voice::ClientState::Phrase& phrase) {
        if (voice::ClientState::too_late(phrase, voice_now()) || state->retired || state->disabled || state->host.active() ||
            !voice_focused() || !allows_conversion(state->context.get(), cookie) || !at_voice_caret(cookie)) return false;
        std::u16string before, after; std::size_t selected = 0;
        if (!state->host.beside(cookie, before, after, selected) || selected > OwnedRange::kLongest) return false;
        const int mode = voice_.mode();
        const bool digits = nepali_digits_for(mode, load_nepali_digits(mode), [this](int which) {
            if (!digit_defaults_) throw std::runtime_error("Nepali digits default unavailable");
            return (*digit_defaults_)(which);
        });
        VoiceText text;
        {
            std::lock_guard<std::mutex> lock(*engine_gate_);
            text = keyboard_voice(*engine_, phrase.text, before, after, mode, voice::voice_flags(voice::english_words(), voice::digits(), digits, load_purnabiram_space()));
        }
        if (text.output.empty() || text.output.size() > OwnedRange::kLongest) return false;
        state->stop.reset(); state->voice_choice.reset(); state->automatic_space.reset(); window_.hide();
        if (!write_stop(*state, cookie, u"", text.output)) return false;
        if (text.heard && text.heard->size() <= OwnedRange::kLongest) {
            State::VoiceChoice choice; choice.written = text.output; choice.transcript = *text.heard;
            state->voice_choice = std::move(choice);
            show_transcript(*state, cookie, false);
        }
        return true;
    }
    // One line of the choice. The whole text is written, whatever is shown.
    static std::u16string shortened(const std::u16string& text) {
        constexpr std::size_t limit = 48;
        if (text.size() <= limit) return text;
        const auto space = text.rfind(u' ', limit);
        auto end = space == std::u16string::npos || space < limit / 2 ? limit : space;
        if (text[end - 1] >= 0xd800 && text[end - 1] <= 0xdbff) --end;
        return text.substr(0, end) + u"…";
    }
    void show_transcript(State& state, TfEditCookie cookie, bool navigation) {
        window_.show(state.context.get(), cookie, {shortened(state.voice_choice->written), shortened(state.voice_choice->transcript)},
            state.voice_choice->heard ? 1 : 0, mode_, true, navigation);
    }
    // Up, Down, Ctrl+1 and Ctrl+2. The choice stays open, so the person can go back.
    void choose_transcript(State& state, TfEditCookie cookie, const Key& value, bool& consumed) {
        consumed = true;
        if (!state.voice_choice || state.disabled) return;
        auto next = *state.voice_choice;
        const bool arrow = value.choice() < 0;
        next.heard = arrow ? !next.heard : value.choice() == 1;
        if (!allows_conversion(state.context.get(), cookie) || !state.host.follows(cookie, state.voice_choice->current())) { state.voice_choice.reset(); window_.hide(); return; }
        if (next.heard != state.voice_choice->heard && !write_stop(state, cookie, state.voice_choice->current(), next.current())) {
            state.voice_choice.reset(); window_.hide(); return;
        }
        state.voice_choice = std::move(next);
        if (voice_here(state.context.get())) voice_caret_ = selection_range(state.context.get(), cookie);
        show_transcript(state, cookie, arrow);
    }

    // Enters what was typed during the dictation as if it were typed now. A key that leaves its
    // character to the app is written here: the app never had it. Gives what the app refused.
    std::u16string release_held(const std::shared_ptr<State>& state, TfEditCookie cookie) {
        const bool moved = voice_.moved();
        auto held = voice_.take_held();
        release_since_ = 0; show_held();
        std::u16string all;
        for (const auto& entry : held) all += entry.text;
        if (moved || state->retired) return write_at(voice_caret_.get(), cookie, all) ? std::u16string() : all;
        while (!held.empty()) {
            const auto& entry = held.front();
            Key value; value.virtual_key = entry.key;
            if (entry.direct) value.control = value.alt = true;
            else if (entry.key != VK_SPACE) value.text = entry.text[0];
            bool consumed = false;
            HRESULT done = E_FAIL;
            try { done = type_key(state, cookie, value, false, consumed); } catch (...) {}
            if (FAILED(done) || (!consumed && !write_stop(*state, cookie, u"", entry.text))) break;
            held.pop_front();
        }
        std::u16string rest;
        for (const auto& entry : held) rest += entry.text;
        return rest;
    }
    static bool write_at(ITfRange* range, TfEditCookie cookie, const std::u16string& text) {
        ComPtr<ITfRange> place;
        return range && SUCCEEDED(range->Clone(place.put())) && place && SUCCEEDED(place->Collapse(cookie, TF_ANCHOR_END)) &&
            SUCCEEDED(place->SetText(cookie, 0, reinterpret_cast<const WCHAR*>(text.data()), static_cast<LONG>(text.size())));
    }
    void request_release(std::int64_t now) {
        const auto refuse = [this] {
            std::u16string rest;
            for (const auto& entry : voice_.take_held()) rest += entry.text;
            if (!rest.empty()) show_note(voice::text::not_entered + wide(rest));
        };
        if (!voice_state_) { refuse(); return; }
        if (release_since_) { if (now - release_since_ > voice::ClientState::kInsertLimit) refuse(); return; }
        release_since_ = now;
        const auto state = voice_state_;
        ComPtr<ITfTextInputProcessorEx> self(static_cast<ITfTextInputProcessorEx*>(this));
        auto* edit = new(std::nothrow) Edit([this, self, state](TfEditCookie cookie) -> HRESULT {
            // A key may have taken them in already.
            if (!active_ || state != voice_state_ || !voice_.release_due()) return S_OK;
            const auto rest = release_held(state, cookie);
            if (!rest.empty()) show_note(voice::text::not_entered + wide(rest));
            wake_voice();
            return S_OK;
        });
        if (!edit) { refuse(); return; }
        HRESULT result = E_FAIL;
        const auto request = state->context->RequestEditSession(client_, edit, TF_ES_ASYNCDONTCARE | TF_ES_READWRITE, &result);
        const bool refused = !edit->called() && (FAILED(request) || FAILED(result));
        edit->Release();
        if (refused) refuse();
    }
    // The keyboard is being switched off. What was typed meanwhile still goes in, without this object.
    void end_voice() {
        if (voice_phrase_) end_insertion(false);
        voice_.leave(true); send_voice();
        if (voice_.holding() && voice_state_) {
            std::u16string text;
            for (const auto& entry : voice_.take_held()) text += entry.text;
            const auto place = voice_caret_;
            if (auto* edit = new(std::nothrow) Edit([place, text](TfEditCookie cookie) -> HRESULT { return write_at(place.get(), cookie, text) ? S_OK : E_FAIL; })) {
                HRESULT result = E_FAIL;
                voice_state_->context->RequestEditSession(client_, edit, TF_ES_ASYNCDONTCARE | TF_ES_READWRITE, &result);
                edit->Release();
            }
        }
        // Here nothing of this keyboard may go on running.
        drop_link(); old_links_.clear(); show_held();
        voice_state_.reset(); voice_caret_.reset(); release_since_ = 0;
        if (notify_) KillTimer(notify_, kVoiceTimer);
    }
    static constexpr UINT kLookupReady = WM_APP + 0x4e;
    static constexpr UINT_PTR kLayoutTimer = 0x4e;
    static constexpr UINT_PTR kAltTimer = 0x41;
    int layout_tries_ = 0;
    // Starts working out the suggestions for the word as it is now. A newer word's lookup
    // takes the place of one that has not started.
    void start_lookup(State& state, TfEditCookie cookie) {
        state.lookup.reset(); state.answered = 0;
        const auto asked = state.policy.lookup(mode_);
        if (!asked) return;
        const auto engine = engine_;
        const auto gate = engine_gate_;
        const auto job = *asked;
        const bool digits = nepali_digits_ && !state.literal_number;
        const bool space = load_purnabiram_space();
        // One lookup at a time uses the engine's document, on whichever thread runs it.
        CandidateLookups::Work work = [engine, gate, job, digits, space] {
            std::lock_guard<std::mutex> lock(*gate);
            try { engine->set_nepali_digits(digits); engine->set_purnabiram_space(space); } catch (...) {}
            return KeyboardSession::rank(job,
                [&engine](const std::u16string& token, int mode) { return keyboard_candidates(*engine, token, mode); },
                [&engine](const TouchedWord& word, const std::u16string& roman, int mode) { return keyboard_continued(*engine, word, roman, mode); });
        };
        try {
            if (!notify_) throw std::runtime_error("No window to hear from the worker");
            if (!lookups_) {
                const HWND window = notify_;
                lookups_ = std::make_unique<CandidateLookups>([window] { PostMessageW(window, kLookupReady, 0, 0); });
            }
            State::PendingLookup pending;
            pending.asked = job; pending.work = work;
            pending.ticket = lookups_->submit(work);
            state.lookup = std::move(pending);
        } catch (...) {
            // No worker thread: the key waits for its suggestions, as it always did.
            state.lookup.reset();
            try { state.policy.accept(job, work()); } catch (...) { state.policy.accept_roman(job); }
            window_.show(state.context.get(), cookie, state.adapter.candidates(), state.policy.selected(), mode_);
        }
    }
    // The suggestions for every letter typed, now: waits for a lookup that is running, or works
    // out one that has not started.
    void finish_lookup(State& state) {
        if (!state.lookup) return;
        const auto pending = std::move(*state.lookup);
        state.lookup.reset();
        try {
            std::optional<KeyboardSession::Ranked> ranked;
            if (lookups_) ranked = lookups_->finish(pending.ticket);
            if (!ranked) ranked = pending.work();
            state.policy.accept(pending.asked, *ranked);
        } catch (...) { state.policy.accept_roman(pending.asked); }
        window_.arrange(state.adapter.candidates(), state.policy.selected());
    }
    void show_answer(const std::shared_ptr<State>& state) {
        // The window is placed at the caret, which is read under a lock the app grants.
        ComPtr<ITfTextInputProcessorEx> self(static_cast<ITfTextInputProcessorEx*>(this));
        const auto ticket = state->answered;
        auto* edit = new(std::nothrow) Edit([this, self, state, ticket](TfEditCookie cookie) -> HRESULT {
            if (!active_ || state->retired || state->disabled || state->lookup || state->answered != ticket || !state->host.active()) return S_OK;
            window_.show(state->context.get(), cookie, state->adapter.candidates(), state->policy.selected(), mode_);
            // Google Docs places a letter only after its key: ask again, for half a second at most.
            if (window_.waiting() && notify_ && layout_tries_++ < 20) SetTimer(notify_, kLayoutTimer, 25, nullptr);
            return S_OK;
        });
        if (!edit) return;
        HRESULT result = E_FAIL;
        state->context->RequestEditSession(client_, edit, TF_ES_ASYNCDONTCARE | TF_ES_READ, &result);
        edit->Release();
    }
    // The app had no layout for the word a moment ago. A newer key made its own lookup.
    void layout_retry() {
        if (notify_) KillTimer(notify_, kLayoutTimer);
        if (!active_ || !window_.waiting()) return;
        for (const auto& item : states_) if (item.second->answered) { const auto state = item.second; show_answer(state); return; }
    }
    // On this thread, after the worker posted that an answer is ready.
    void lookup_ready() {
        if (!active_ || !lookups_) return;
        const auto answer = lookups_->take();
        if (!answer) return;
        for (const auto& item : states_) {
            const auto state = item.second;
            if (!state->lookup || state->lookup->ticket != answer->first) continue;
            const auto ticket = answer->first;
            const auto asked = state->lookup->asked;
            state->lookup.reset();
            if (state->retired || state->disabled || !state->policy.accept(asked, answer->second)) return;
            state->answered = ticket;
            layout_tries_ = 0;
            show_answer(state);
            return;
        }
    }
    // A hidden window of this thread, only to hear from the worker.
    void open_notify() {
        if (notify_) return;
        notify_ = CreateWindowExW(0, L"STATIC", L"", 0, 0, 0, 0, 0, HWND_MESSAGE, nullptr, module, nullptr);
        if (!notify_) return;
        SetWindowLongPtrW(notify_, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(this));
        notify_default_ = reinterpret_cast<WNDPROC>(SetWindowLongPtrW(notify_, GWLP_WNDPROC, reinterpret_cast<LONG_PTR>(&TextService::notify_proc)));
    }
    static LRESULT CALLBACK notify_proc(HWND window, UINT message, WPARAM first, LPARAM second) {
        auto* self = reinterpret_cast<TextService*>(GetWindowLongPtrW(window, GWLP_USERDATA));
        if (message == kLookupReady) {
            if (self) { try { self->lookup_ready(); } catch (...) {} }
            return 0;
        }
        if (message == WM_TIMER && first == kLayoutTimer) {
            if (self) { try { self->layout_retry(); } catch (...) {} }
            return 0;
        }
        if (message == WM_TIMER && first == kAltTimer) {
            if (self && self->alt_held_ && GetAsyncKeyState(static_cast<int>(self->alt_held_)) < 0) return 0;
            KillTimer(window, kAltTimer);
            if (self) self->alt_held_ = 0;
            return 0;
        }
        if (message == kVoiceReady || (message == WM_TIMER && first == kVoiceTimer)) {
            if (self) { try { self->voice_ready(); } catch (...) {} }
            return 0;
        }
        if (self && self->notify_default_) return CallWindowProcW(self->notify_default_, window, message, first, second);
        return DefWindowProcW(window, message, first, second);
    }
    // Waits for a lookup that is running, so no thread of this DLL outlives the service.
    void close_lookups() {
        voice_link_.reset();
        lookups_.reset();
        if (!notify_) return;
        const HWND window = notify_; const WNDPROC original = notify_default_;
        notify_ = nullptr; notify_default_ = nullptr;
        SetWindowLongPtrW(window, GWLP_USERDATA, 0);
        if (original) SetWindowLongPtrW(window, GWLP_WNDPROC, reinterpret_cast<LONG_PTR>(original));
        DestroyWindow(window);
    }
    void load_digits() {
        nepali_digits_ = nepali_digits_for(mode_, load_nepali_digits(mode_), [this](int mode) {
            if (!digit_defaults_) throw std::runtime_error("Nepali digits default unavailable");
            return (*digit_defaults_)(mode);
        });
    }
    std::shared_ptr<State> get(ITfContext* context) {
        auto found = states_.find(context);
        if (found != states_.end()) return found->second;
        // At most one focused composition is retained. Focus events also call
        // leave; this guard covers hosts that omit a notification.
        leave();
        if (states_.size() >= 16) throw std::runtime_error("Context cleanup failed");
        auto engine = engine_;
        auto state = std::make_shared<State>(context, [engine](const std::u16string& token, int mode) {
            return keyboard_candidates(*engine, token, mode);
        }, [engine](const TouchedWord& word, const std::u16string& roman, int mode) {
            return keyboard_continued(*engine, word, roman, mode);
        });
        auto* sink = new CompositionSink(state);
        *state->sink.put() = sink; state->host.set_sink(sink);
        if (FAILED(context->QueryInterface(IID_ITfSource, reinterpret_cast<void**>(state->source.put()))) ||
            FAILED(state->source->AdviseSink(IID_ITfTextEditSink, static_cast<ITfTextEditSink*>(this), &state->edit_sink_cookie)))
            throw std::runtime_error("Context edit notification unavailable");
        states_.emplace(context, state); return state;
    }
    // The word at the caret, when the host shares its text. Reads only; nothing
    // read here is stored or sent.
    std::optional<TouchedWord> touched(State& state, TfEditCookie cookie) {
        try {
            std::u16string before, after;
            state.text_follows = false;
            if (!state.host.around(cookie, before, after)) return std::nullopt;
            auto word = keyboard_touched(*engine_, before, after, typed_roman_);
            // A new word has nothing of its own after the caret.
            const auto end = word ? word->after.size() : 0;
            if (after.size() > end) {
                const auto next = after[end];
                state.text_follows = next != u'\n' && next != u'\r' && next != 0x2028 && next != 0x2029;
            }
            return word;
        } catch (...) { return std::nullopt; } // then the letter starts a new word
    }
    // Whether a number starting at the caret must stay 0-9 because of the text before it.
    // Reads only; nothing read here is stored or sent.
    bool literal_number(State& state, TfEditCookie cookie) {
        if (mode_ == kEnglish) return false;
        try {
            // Inline code is decided by the backticks on the caret's line, so read back to the
            // start of the line. When even this much text does not reach it, the line could be
            // inside a code span that started earlier: the number stays as typed.
            std::u16string before, after;
            bool clipped = false;
            if (!state.host.around(cookie, before, after, kNumberContextUnits, &clipped)) return false;
            if (clipped && before.find_first_of(u"\r\n") == std::u16string::npos) return true;
            return !engine_->nepali_digits_at(keyboard_utf8(before), mode_);
        } catch (...) { return false; }
    }
    // The setting may have changed in the tray, another process, since the last key: read it now.
    std::optional<StopChoice> stop_after(const std::u16string& before) {
        const bool space = load_purnabiram_space();
        std::lock_guard<std::mutex> lock(*engine_gate_);
        engine_->set_purnabiram_space(space);
        return keyboard_full_stop(*engine_, before, mode_);
    }
    // The mark for a full stop typed at the caret, when it follows a finished Nepali word.
    std::optional<StopChoice> full_stop(State& state, TfEditCookie cookie) {
        try {
            std::u16string before, after;
            if (!state.host.around(cookie, before, after)) return std::nullopt;
            return stop_after(before);
        } catch (...) { return std::nullopt; } // then it stays a full stop
    }
    // The mark for a full stop typed right after the picked word just written. The added space
    // stands for the one a finished word has. Without the app's text the word decides alone.
    std::optional<StopChoice> stop_after_pick(State& state, TfEditCookie cookie, const std::u16string& word) {
        try {
            std::u16string before, after;
            if (!state.host.around(cookie, before, after) || before.empty()) before = word;
            auto stop = stop_after(before + u" ");
            if (stop) stop->space.clear();
            return stop;
        } catch (...) { return std::nullopt; }
    }
    // False with the text as it was, or with the context disabled after a failed edit.
    bool write_stop(State& state, TfEditCookie cookie, const std::u16string& old, const std::u16string& value) {
        const bool written = state.host.replace(cookie, old, value);
        if (!written) {
            state.host.finish(cookie);
            if (state.host.mutation_attempted() || !state.host.usable()) state.disabled = true;
        }
        state.terminated = false; // this composition was ours to end
        return written;
    }
    // Whether the caret still sits right after the space the last pick wrote.
    static bool at_automatic_space(const State& state, TfEditCookie cookie) {
        std::u16string before, after;
        return state.automatic_space && state.host.around(cookie, before, after) && state.automatic_space->at(before, after);
    }
    static bool at_stop(const State& state, TfEditCookie cookie) {
        std::u16string before, after;
        return state.host.around(cookie, before, after) && state.stop->ends(before);
    }
    void show_stop(State& state, TfEditCookie cookie, const StopChoice& stop, bool navigation = false) {
        state.stop = stop;
        window_.show(state.context.get(), cookie, stop.labels(), stop.written, mode_, true, navigation);
    }
    void remember(const std::u16string& roman, std::u16string word) {
        if (!word.empty() && word.back() == u' ') word.pop_back();
        if (typed_roman_.size() < 400 && word != roman) typed_roman_[word] = roman;
    }
    // Counts the word written for `roman` in the engine's learning: `chosen` when the person
    // picked it, not when Space wrote the first suggestion. No word is composed in a password
    // or other protected field, so none is ever counted from one.
    void learn(const std::u16string& roman, std::u16string word, bool chosen) {
        if (!learned_ || !engine_ || mode_ == kEnglish) return;
        if (!word.empty() && word.back() == u' ') word.pop_back();
        try {
            const auto before = learned_->preferences();
            const auto typed = keyboard_utf8(roman), value = keyboard_utf8(word);
            if (chosen) learned_->pick(typed, value, mode_, true);
            else learned_->use(typed, value, mode_);
            if (learned_->preferences() != before) {
                // Not in the middle of a lookup's several calls.
                std::lock_guard<std::mutex> lock(*engine_gate_);
                engine_->set_preferences(learned_->preferences());
            }
        } catch (...) {}
    }
    // The table is one for every app: read it again and give the engine its first words.
    void load_learned() {
        if (!learned_ || !engine_) return;
        try {
            const auto& preferences = learned_->reload();
            std::lock_guard<std::mutex> lock(*engine_gate_);
            engine_->set_preferences(preferences);
        } catch (...) {}
    }
    void cleanup(const std::shared_ptr<State>& state) {
        if (!state->host.active()) return;
        auto* edit = new(std::nothrow) Edit([state](TfEditCookie cookie) {
            return state->host.finish(cookie) ? S_OK : E_FAIL;
        });
        if (!edit) return;
        HRESULT result = E_FAIL;
        state->context->RequestEditSession(client_, edit, TF_ES_ASYNCDONTCARE | TF_ES_READWRITE, &result);
        edit->Release();
    }
    void leave() {
        window_.hide();
        // An answer for a word that was left is not kept.
        if (lookups_) lookups_->drop();
        for (auto item = states_.begin(); item != states_.end();) {
            auto state = item->second;
            // Another document of the app went away; the dictation goes on in this one.
            if (state == voice_state_ && voice_.active()) { ++item; continue; }
            state->voice_choice.reset();
            state->retired = true; state->lookup.reset(); state->answered = 0; cleanup(state);
            if (unadvise(state)) item = states_.erase(item); else ++item;
        }
        eaten_.fill(false); alt_held_ = 0;
    }
    bool unadvise(const std::shared_ptr<State>& state) {
        if (state->source && state->edit_sink_cookie != TF_INVALID_COOKIE) {
            if (FAILED(state->source->UnadviseSink(state->edit_sink_cookie))) return false;
            state->edit_sink_cookie = TF_INVALID_COOKIE;
        }
        state->source.reset(); return true;
    }
    std::atomic<ULONG> refs_{1};
    ComPtr<ITfThreadMgr> thread_;
    ComPtr<ITfKeystrokeMgr> keys_;
    ComPtr<ITfSource> source_;
    DWORD sink_cookie_ = TF_INVALID_COOKIE;
    TfClientId client_ = TF_CLIENTID_NULL;
    bool active_ = false;
    int mode_ = 0;
    std::shared_ptr<Engine> engine_;
    // Learned word choices, stored for every app of this Windows user. Holds engine_.
    std::unique_ptr<LearnedStore<Engine>> learned_;
    std::shared_ptr<std::mutex> engine_gate_ = std::make_shared<std::mutex>();
    std::unique_ptr<CandidateLookups> lookups_;
    HWND notify_ = nullptr;
    WNDPROC notify_default_ = nullptr;
    std::unique_ptr<NepaliDigitsDefaults> digit_defaults_;
    bool nepali_digits_ = false;
    std::map<ITfContext*, std::shared_ptr<State>> states_;
    std::array<bool, 256> eaten_{};
    UINT alt_held_ = 0; // the key of alt_shortcuts that is down
    // Roman typed for words in this app. Memory only, never stored.
    std::map<std::u16string, std::u16string> typed_roman_;
    CandidateWindow window_;
    // Voice typing: one dictation at a time in this thread of the app.
    bool voice_possible_ = false; // this keyboard's folder has the voice files and the processor will do
    std::filesystem::path folder_;
    voice::ClientState voice_;
    std::unique_ptr<voice::VoiceLink> voice_link_;
    std::vector<std::unique_ptr<voice::VoiceLink>> old_links_; // closed, their threads about to end
    bool held_shown_ = false;
    std::shared_ptr<State> voice_state_;
    ComPtr<ITfRange> voice_caret_; // where the next phrase goes; it moves with the text around it
    std::optional<RECT> voice_rect_;
    ComPtr<Edit> voice_edit_;      // asked for, not run yet
    std::optional<voice::ClientState::Phrase> voice_phrase_;
    std::int64_t release_since_ = 0;
};

class Factory final : public IClassFactory, private Lifetime {
public:
    HRESULT STDMETHODCALLTYPE QueryInterface(REFIID iid, void** out) override {
        if (!out) return E_POINTER; *out = nullptr;
        if (iid != IID_IUnknown && iid != IID_IClassFactory) return E_NOINTERFACE;
        *out = static_cast<IClassFactory*>(this); AddRef(); return S_OK;
    }
    ULONG STDMETHODCALLTYPE AddRef() override { return ++refs_; }
    ULONG STDMETHODCALLTYPE Release() override { auto n = --refs_; if (!n) delete this; return n; }
    HRESULT STDMETHODCALLTYPE CreateInstance(IUnknown* outer, REFIID iid, void** out) override {
        if (!out) return E_POINTER; *out = nullptr;
        if (outer) return CLASS_E_NOAGGREGATION;
        try { auto* service = new TextService; auto hr = service->QueryInterface(iid, out); service->Release(); return hr; }
        catch (...) { return E_OUTOFMEMORY; }
    }
    HRESULT STDMETHODCALLTYPE LockServer(BOOL lock) override {
        if (lock) { ++server_locks; return S_OK; }
        auto n = server_locks.load();
        do { if (n <= 0) return E_UNEXPECTED; } while (!server_locks.compare_exchange_weak(n, n - 1));
        return S_OK;
    }
private:
    std::atomic<ULONG> refs_{1};
};
}
}

BOOL WINAPI DllMain(HINSTANCE instance, DWORD reason, LPVOID reserved) {
    if (reason == DLL_PROCESS_ATTACH) {
        neptype::tsf::module = instance; DisableThreadLibraryCalls(instance);
    } else if (reason == DLL_PROCESS_DETACH && !reserved) {
        neptype::tsf::unregister_candidate_windows();
    }
    return TRUE;
}
extern "C" HRESULT __stdcall DllGetClassObject(REFCLSID clsid, REFIID iid, void** out) {
    using namespace neptype::tsf;
    if (!out) return E_POINTER; *out = nullptr;
    if (clsid != service_id) return CLASS_E_CLASSNOTAVAILABLE;
    auto* factory = new(std::nothrow) Factory;
    if (!factory) return E_OUTOFMEMORY;
    const auto hr = factory->QueryInterface(iid, out); factory->Release(); return hr;
}
extern "C" HRESULT __stdcall DllCanUnloadNow() {
    return neptype::live_edit_sessions.load() == 0 && neptype::tsf::server_locks.load() == 0 ? S_OK : S_FALSE;
}
