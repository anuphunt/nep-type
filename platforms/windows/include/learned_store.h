#pragma once
#include <cstdint>
#include <ctime>
#include <functional>
#include <optional>
#include <string>
#include <utility>
#ifdef _WIN32
#include <windows.h>
#include <vector>
#endif

namespace neptype {
/* The learned word choices of the Windows keyboard or typing pad. The shared engine owns
   the rule. This class only keeps the engine's table text where its two callbacks put it
   (the registry for the keyboard, a file for the pad) and hands it to the engine with the
   time. Nothing is sent anywhere.

   Every app runs its own copy of the keyboard, so the text is read again before each
   change: a word picked in one app is not lost to a pick in another. A table saved by a
   newer NepType is left as it is and nothing is learned. No call here throws. */
template <class EngineT>
class LearnedStore {
public:
    using Read = std::function<std::string()>;
    using Write = std::function<bool(const std::string&)>;
    using Clock = std::function<int64_t()>;
    LearnedStore(EngineT& engine, Read read, Write write, Clock clock = [] { return static_cast<int64_t>(std::time(nullptr)); })
        : engine_(engine), read_(std::move(read)), write_(std::move(write)), clock_(std::move(clock)) {}

    /* The word that comes first for each spelling, as the engine's set_preferences takes it. */
    const std::string& preferences() const { return preferences_; }
    /* Reads the stored text again, as on focus, and returns the preferences. */
    const std::string& reload() {
        try { show(read_()); } catch (...) { preferences_ = "{}"; }
        return preferences_;
    }
    /* Hands over spellings an earlier version saved, as a JSON object of Roman spelling to
       word. True once they are in the stored table: only then may the caller remove them. */
    bool import(const std::string& saved) {
        try {
            const auto table = read_();
            const auto next = engine_.learned_import(table, saved, "{}", clock_());
            if (!next || (*next != table && !write_(*next))) return false;
            show(*next);
            return true;
        } catch (...) { return false; }
    }
    /* The person chose `value` from the suggestions for `roman`. The keyboard passes
       keyboard = true: there the word as typed counts only against a learned word, so
       keeping one word as typed teaches nothing. Never call this in English mode. */
    void pick(const std::string& roman, const std::string& value, int32_t mode, bool keyboard = false) {
        if (keyboard && value == roman) { reload(); if (!learned(roman)) return; }
        change(roman, value, mode, true);
    }
    /* `value`, the first suggestion for `roman`, was written without a pick. Only a spelling
       with a learned word reaches the engine, which counts the use if that word was written,
       so ordinary typing costs no engine call and no write. */
    void use(const std::string& roman, const std::string& value, int32_t mode) {
        if (!learned(roman)) return;
        change(roman, value, mode, false);
    }
    /* Forgets every learned word. */
    void reset() {
        try { if (write_("")) preferences_ = "{}"; } catch (...) {}
    }
    /* The learned word for what was typed, read from the preferences the engine gave. Marks
       typed around the word (pani,) are not part of its spelling. */
    std::optional<std::string> learned(const std::string& roman) const {
        const auto letter = [](char c) { return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z'); };
        std::size_t first = 0, last = roman.size();
        while (first < last && !letter(roman[first])) ++first;
        while (last > first && !letter(roman[last - 1])) --last;
        const auto key = spelling(roman.substr(first, last - first));
        if (key.empty()) return std::nullopt;
        for (char c : key) if (!letter(c)) return std::nullopt;
        // Keys are plain letters, and a quote inside a word is written \", so this text can
        // only be a key of the object.
        const auto needle = '"' + key + "\":\"";
        for (auto at = preferences_.find(needle); at != std::string::npos; at = preferences_.find(needle, at + 1)) {
            if (at == 0 || (preferences_[at - 1] != '{' && preferences_[at - 1] != ',')) continue;
            std::string word;
            for (auto i = at + needle.size(); i < preferences_.size(); ++i) {
                if (preferences_[i] == '"') return word;
                if (preferences_[i] == '\\' && ++i == preferences_.size()) break;
                word += preferences_[i];
            }
            break;
        }
        return std::nullopt;
    }
private:
    EngineT& engine_;
    Read read_;
    Write write_;
    Clock clock_;
    std::string preferences_ = "{}";
    /* The key the engine lists a learned word under: a word with a capital after its first
       letter and at least one small letter (guNa) keeps those capitals, any other is lower case. */
    static std::string spelling(std::string value) {
        const auto capital = [](char c) { return c >= 'A' && c <= 'Z'; };
        bool inner = false, small = false;
        for (std::size_t i = 0; i < value.size(); ++i) {
            inner = inner || (i > 0 && capital(value[i]));
            small = small || (value[i] >= 'a' && value[i] <= 'z');
        }
        const std::size_t end = inner && small ? 1 : value.size();
        for (std::size_t i = 0; i < end; ++i) if (capital(value[i])) value[i] = static_cast<char>(value[i] - 'A' + 'a');
        return value;
    }
    void show(const std::string& table) {
        preferences_ = "{}";
        if (table.empty()) return;
        if (auto value = engine_.learned_preferences(table)) preferences_ = std::move(*value);
    }
    void change(const std::string& roman, const std::string& value, int32_t mode, bool picked) {
        try {
            const auto table = read_();
            const auto next = engine_.learned_pick(table, roman, value, mode, picked, clock_());
            // Nothing back: a table from a newer version, or a word too long to count.
            if (!next) { reload(); return; }
            if (*next != table && !write_(*next)) return;
            show(*next);
        } catch (...) {}
    }
};

#ifdef _WIN32
/* The keyboard's table: the string LearnedChoices in HKCU\Software\NepType\Keyboard, one
   for every app of this Windows user. It stays on this computer. */
constexpr const wchar_t* kLearnedChoicesKey = L"Software\\NepType\\Keyboard";
constexpr const wchar_t* kLearnedChoicesValue = L"LearnedChoices";
inline std::string load_learned_choices() {
    DWORD bytes = 0;
    if (RegGetValueW(HKEY_CURRENT_USER, kLearnedChoicesKey, kLearnedChoicesValue, RRF_RT_REG_SZ, nullptr, nullptr, &bytes) != ERROR_SUCCESS
        || bytes < sizeof(wchar_t) || bytes > 2 * 1048576) return {};
    std::vector<wchar_t> wide(bytes / sizeof(wchar_t) + 1);
    if (RegGetValueW(HKEY_CURRENT_USER, kLearnedChoicesKey, kLearnedChoicesValue, RRF_RT_REG_SZ, nullptr, wide.data(), &bytes) != ERROR_SUCCESS) return {};
    const int length = WideCharToMultiByte(CP_UTF8, WC_ERR_INVALID_CHARS, wide.data(), -1, nullptr, 0, nullptr, nullptr);
    if (length <= 1) return {};
    std::string text(static_cast<std::size_t>(length), '\0');
    if (!WideCharToMultiByte(CP_UTF8, WC_ERR_INVALID_CHARS, wide.data(), -1, text.data(), length, nullptr, nullptr)) return {};
    text.resize(static_cast<std::size_t>(length) - 1);
    return text;
}
inline bool save_learned_choices(const std::string& text) {
    const int length = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, text.c_str(), -1, nullptr, 0);
    if (length <= 0) return false;
    std::vector<wchar_t> wide(static_cast<std::size_t>(length));
    if (!MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, text.c_str(), -1, wide.data(), length)) return false;
    return RegSetKeyValueW(HKEY_CURRENT_USER, kLearnedChoicesKey, kLearnedChoicesValue, REG_SZ, wide.data(),
                           static_cast<DWORD>(wide.size() * sizeof(wchar_t))) == ERROR_SUCCESS;
}
#endif
}
