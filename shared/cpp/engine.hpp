#pragma once
#include "../include/neptype_engine.h"
#include "engine_pack.hpp"
#include <cstdio>
#include <filesystem>
#include <optional>
#include <stdexcept>
#include <string>
#include <vector>
#ifdef _WIN32
#include <windows.h>
#else
#include <dlfcn.h>
#endif

namespace neptype {
struct Document {
    std::string output, token;
    int32_t start = -1, length = 0;
    std::vector<std::string> candidates;
};
/* Owns the library and a single shared-engine handle. UTF-8 in, UTF-8 out.
   The adapter owns host editing and stale-request rejection, never ranking. */
class Engine {
#ifdef _WIN32
    HMODULE library_ = nullptr;
#else
    void* library_ = nullptr;
#endif
    void* handle_ = nullptr;
    static void validate(const std::string& value) {
        if (value.find('\0') != std::string::npos)
            throw std::runtime_error("Embedded NUL is not supported by the engine ABI");
    }
#define NEPTYPE_FUNCTION(name) decltype(&neptype_##name) name##_ = nullptr;
    NEPTYPE_FUNCTION(dictionary_id)
    NEPTYPE_FUNCTION(engine_abi_version)
    NEPTYPE_FUNCTION(words_load)
    NEPTYPE_FUNCTION(words_revision)
    NEPTYPE_FUNCTION(engine_create)
    NEPTYPE_FUNCTION(engine_destroy)
    NEPTYPE_FUNCTION(engine_candidates)
    NEPTYPE_FUNCTION(engine_document)
    NEPTYPE_FUNCTION(engine_touched_word)
    NEPTYPE_FUNCTION(engine_continued_candidates_for)
    NEPTYPE_FUNCTION(engine_full_stop_for)
    NEPTYPE_FUNCTION(engine_voice_text)
    NEPTYPE_FUNCTION(engine_set_preferences)
    NEPTYPE_FUNCTION(engine_set_nepali_digits)
    NEPTYPE_FUNCTION(engine_set_purnabiram_space)
    NEPTYPE_FUNCTION(engine_query)
    NEPTYPE_FUNCTION(string_destroy)
    NEPTYPE_FUNCTION(learned_pick)
    NEPTYPE_FUNCTION(learned_import)
    NEPTYPE_FUNCTION(learned_preferences)
    NEPTYPE_FUNCTION(result_output)
    NEPTYPE_FUNCTION(result_token)
    NEPTYPE_FUNCTION(result_token_start)
    NEPTYPE_FUNCTION(result_token_length)
    NEPTYPE_FUNCTION(result_candidate_count)
    NEPTYPE_FUNCTION(result_candidate)
    NEPTYPE_FUNCTION(result_destroy)
#undef NEPTYPE_FUNCTION
    template<class T> T symbol(const char* name) {
#ifdef _WIN32
        auto value = GetProcAddress(library_, name);
#else
        auto value = dlsym(library_, name);
#endif
        if (!value) throw std::runtime_error("Shared engine symbol unavailable");
        return reinterpret_cast<T>(value);
    }
    void unload() noexcept {
        if (handle_ && engine_destroy_) engine_destroy_(handle_);
        handle_ = nullptr;
#ifdef _WIN32
        if (library_) FreeLibrary(library_);
#else
        if (library_) dlclose(library_);
#endif
        library_ = nullptr;
    }
    std::optional<std::string> taken(char* text) {
        if (!text) return std::nullopt;
        std::string value(text);
        string_destroy_(text);
        return value;
    }
    Document read(void* result) {
        if (!result) throw std::runtime_error("Shared engine rejected request");
        try {
            Document value;
            value.output = result_output_(result);
            value.token = result_token_(result);
            value.start = result_token_start_(result);
            value.length = result_token_length_(result);
            for (int32_t i = 0; i < result_candidate_count_(result); ++i)
                value.candidates.emplace_back(result_candidate_(result, i));
            result_destroy_(result);
            return value;
        } catch (...) { result_destroy_(result); throw; }
    }
public:
    /* words: the folder with a saved word update (UTF-8), or empty for the built-in words. It
       counts only for the first use of the library in the process. */
    Engine(const std::string& library, const std::string& dictionaries, const std::string& words = "") {
        validate(library); validate(dictionaries); validate(words);
        if (!std::filesystem::u8path(library).is_absolute())
            throw std::runtime_error("Shared engine path must be absolute");
#ifdef _WIN32
        library_ = LoadLibraryExW(std::filesystem::u8path(library).c_str(), nullptr,
                                  LOAD_LIBRARY_SEARCH_DLL_LOAD_DIR | LOAD_LIBRARY_SEARCH_DEFAULT_DIRS);
#else
        library_ = dlopen(library.c_str(), RTLD_NOW | RTLD_LOCAL);
#endif
        if (!library_) throw std::runtime_error("Shared engine could not be loaded");
        try {
#define NEPTYPE_BIND(name) name##_ = symbol<decltype(name##_)>("neptype_" #name);
            NEPTYPE_BIND(dictionary_id)
            NEPTYPE_BIND(engine_abi_version)
            if (engine_abi_version_() < 6) throw std::runtime_error("Unsupported shared engine ABI");
            NEPTYPE_BIND(words_load)
            NEPTYPE_BIND(words_revision)
            NEPTYPE_BIND(engine_create)
            NEPTYPE_BIND(engine_destroy)
            NEPTYPE_BIND(engine_candidates)
            NEPTYPE_BIND(engine_document)
            NEPTYPE_BIND(engine_touched_word)
            NEPTYPE_BIND(engine_continued_candidates_for)
            NEPTYPE_BIND(engine_full_stop_for)
            NEPTYPE_BIND(engine_voice_text)
            NEPTYPE_BIND(engine_set_preferences)
            NEPTYPE_BIND(engine_set_nepali_digits)
            NEPTYPE_BIND(engine_set_purnabiram_space)
            NEPTYPE_BIND(engine_query)
            NEPTYPE_BIND(string_destroy)
            NEPTYPE_BIND(learned_pick)
            NEPTYPE_BIND(learned_import)
            NEPTYPE_BIND(learned_preferences)
            NEPTYPE_BIND(result_output)
            NEPTYPE_BIND(result_token)
            NEPTYPE_BIND(result_token_start)
            NEPTYPE_BIND(result_token_length)
            NEPTYPE_BIND(result_candidate_count)
            NEPTYPE_BIND(result_candidate)
            NEPTYPE_BIND(result_destroy)
#undef NEPTYPE_BIND
#ifdef _WIN32
            load_engine_pack(library_, library);
#endif
            if (!words.empty()) words_load_(words.c_str());
            handle_ = engine_create_(dictionaries.c_str());
            if (!handle_) throw std::runtime_error("Shared dictionaries unavailable");
        } catch (...) { unload(); throw; }
    }
    /* The revision of the word lists in use. */
    int64_t words_revision() const { return words_revision_(); }
    std::string dictionary_id() const { return dictionary_id_(); }
    /* Later documents write numbers with ०-९ (true) or 0-9 (false). */
    void set_nepali_digits(bool on) {
        if (!engine_set_nepali_digits_(handle_, on ? 1 : 0)) throw std::runtime_error("Nepali digits setting is unavailable");
    }
    /* Later purnabirams come with a no-break space before them (true) or without (false). */
    void set_purnabiram_space(bool on) {
        if (!engine_set_purnabiram_space_(handle_, on ? 1 : 0)) throw std::runtime_error("Purnabiram setting is unavailable");
    }
    /* Whether a number starting at the caret, after `before`, may use ०-९ in `mode` with the
       setting on. False after letters (covid|19), inside `code` or outside All Nepali. */
    bool nepali_digits_at(const std::string& before, int32_t mode) {
        validate(before);
        std::string request = "{\"op\":\"digitKeys\",\"mode\":" + std::to_string(mode) + ",\"enabled\":true,\"before\":\"";
        for (unsigned char ch : before) {
            if (ch == '"' || ch == '\\') { request += '\\'; request += static_cast<char>(ch); }
            else if (ch < 0x20) { char escaped[8]; std::snprintf(escaped, sizeof escaped, "\\u%04x", ch); request += escaped; }
            else request += static_cast<char>(ch);
        }
        request += "\"}";
        char* reply = engine_query_(request.c_str());
        if (!reply) throw std::runtime_error("Shared engine rejected request");
        const std::string value(reply);
        string_destroy_(reply);
        return value.find("\xe0\xa5\xa6") != std::string::npos; // the reply lists ०-९ (U+0966 first)
    }
    void set_preferences(const std::string& json) {
        validate(json);
        if (!engine_set_preferences_(handle_, json.c_str()) && !engine_set_preferences_(handle_, "{}"))
            throw std::runtime_error("Spelling preferences are unavailable");
    }
    /* Learned word choices: the engine's rule on the table text a frontend stores. Each
       returns the text to store, or nothing for a table saved by a newer NepType, which
       must then be left as it is. mode is the typing mode the word was offered in; now is
       Unix seconds. */
    std::optional<std::string> learned_pick(const std::string& table, const std::string& roman,
                                            const std::string& value, int32_t mode, bool picked, int64_t now) {
        validate(table); validate(roman); validate(value);
        return taken(learned_pick_(table.c_str(), roman.c_str(), value.c_str(), mode, picked ? 1 : 0, now));
    }
    /* saved and pending are JSON objects of Roman spelling to word from an earlier version. */
    std::optional<std::string> learned_import(const std::string& table, const std::string& saved,
                                              const std::string& pending, int64_t now) {
        validate(table); validate(saved); validate(pending);
        return taken(learned_import_(table.c_str(), saved.c_str(), pending.c_str(), now));
    }
    /* The word that comes first for each spelling, as set_preferences takes it. */
    std::optional<std::string> learned_preferences(const std::string& table) {
        validate(table);
        return taken(learned_preferences_(table.c_str()));
    }
    ~Engine() { unload(); }
    Engine(const Engine&) = delete;
    Engine& operator=(const Engine&) = delete;
    std::vector<std::string> candidates(const std::string& roman, int32_t mode=0) {
        validate(roman);
        return read(engine_candidates_(handle_, roman.c_str(), mode)).candidates;
    }
    /* No token when the caret touches no word. length is -1 when letters go in as typed. */
    Document touched_word(const std::string& before, const std::string& after, const std::string& typed) {
        validate(before); validate(after); validate(typed);
        auto* found = engine_touched_word_(before.c_str(), after.c_str(), typed.c_str());
        return found ? read(found) : Document{};
    }
    std::vector<std::string> continued_candidates(const std::string& word, const std::string& spelled,
                                                  const std::string& roman, int32_t mode) {
        validate(word); validate(spelled); validate(roman);
        return read(engine_continued_candidates_for_(handle_, word.c_str(), spelled.c_str(), roman.c_str(), mode)).candidates;
    }
    /* No candidates where a full stop after before stays an ordinary one. */
    Document full_stop(const std::string& before, int32_t mode) {
        validate(before);
        auto* found = engine_full_stop_for_(handle_, before.c_str(), mode);
        return found ? read(found) : Document{};
    }
    bool has_voice_text() const { return engine_voice_text_ != nullptr; }
    /* What a transcript is written as between before and after. The transcript itself when the
       engine gives nothing for it, so that nothing said is lost. */
    Document voice_text(const std::string& raw, const std::string& before, const std::string& after, int32_t mode, uint32_t flags) {
        validate(raw); validate(before); validate(after);
        if (!engine_voice_text_) throw std::runtime_error("This shared engine has no voice typing");
        if (auto* found = engine_voice_text_(handle_, raw.c_str(), before.c_str(), after.c_str(), mode, flags)) return read(found);
        Document same; same.output = raw; return same;
    }
    Document document(const std::string& source, int32_t mode, int32_t caret, const char* choice=nullptr) {
        validate(source);
        return read(engine_document_(handle_, source.c_str(), mode, caret, choice));
    }
};
}
