#ifndef NEPTYPE_ENGINE_H
#define NEPTYPE_ENGINE_H
#include <stddef.h>
#include <stdint.h>
#include <stdbool.h>
#ifdef __cplusplus
extern "C" {
#endif
/* ABI 6: ABI 5 and word updates (the functions starting neptype_words_). ABI 5: ABI 4
 * (neptype_engine_voice_text) and the "Space before the purnabiram" setting:
 * neptype_engine_set_purnabiram_space, the two functions ending in _for and
 * NEPTYPE_VOICE_PURNABIRAM_SPACE. All strings are NUL-terminated UTF-8. Inputs must stay valid for
 * the duration of the call. Results own their strings until result_destroy.
 * A handle serializes calls; never destroy a handle/result during another call.
 * Dictionaries are embedded in the Rust library, or mapped from files given to
 * neptype_engine_load_data or neptype_engine_load_pack. directory may be NULL or empty;
 * a supplied legacy path must exist. No adapter may substitute its own data.
 * NULL results indicate invalid input or unsupported mode.
 * Modes: 0 mixed Nepali/English, 1 literal English, 2 All Nepali.
 * No function reads/writes the host editor, clipboard, network, clock, or preferences;
 * only the neptype_words_ functions use files, in the folder they are given.
 */
uint32_t neptype_engine_abi_version(void);
bool neptype_engine_set_preferences(void *engine, const char *json);
/* on: 1 writes 0-9 as Nepali digits in later documents where they form a number
 * (3.5, 10:30, 2083/08/29), never inside words, emails or code; 0 keeps 0-9. */
bool neptype_engine_set_nepali_digits(void *engine, int32_t on);
/* on: 1 writes a no-break space (U+00A0) before each purnabiram a full stop becomes; 0, the
 * default, writes none. Followed by neptype_engine_candidates, neptype_engine_document and
 * the functions ending in _for. ABI 5. */
bool neptype_engine_set_purnabiram_space(void *engine, int32_t on);
void *neptype_engine_create(const char *dictionary_directory);
void neptype_engine_destroy(void *engine);
void *neptype_engine_candidates(void *engine, const char *roman, int32_t mode);
/* The word the caret touches, from the text on its two sides. typed is the Roman the
 * person typed for that word, or empty. output: the word; token: its Roman spelling;
 * token_start: UTF-16 units of the word before the caret; token_length: Roman letters
 * after the caret, or -1 where letters must go in as typed (emails, links, code).
 * NULL between words. */
void *neptype_engine_touched_word(const char *before, const char *after, const char *typed);
/* Candidates, best first, for roman typed into word, whose spelling was spelled. */
void *neptype_engine_continued_candidates(const char *word, const char *spelled,
                                          const char *roman, int32_t mode);
/* The same by the engine's own settings (ABI 5). */
void *neptype_engine_continued_candidates_for(void *engine, const char *word, const char *spelled,
                                              const char *roman, int32_t mode);
/* What a full stop typed right after before is written as. output: the mark; candidates:
 * both marks, that one first; token_length: 1 when the mark replaces the space at the end
 * of before, else 0. NULL where it stays an ordinary full stop. */
void *neptype_engine_full_stop(const char *before, int32_t mode);
/* The same by the engine's own settings (ABI 5): the purnabiram may come with the no-break
 * space before it, so a mark can be longer than one character. */
void *neptype_engine_full_stop_for(void *engine, const char *before, int32_t mode);
/* What a voice transcript is inserted as between before and after (ABI 4). raw: the text
 * neptype_voice_session_finish gave. flags, one for each setting of the person:
 * NEPTYPE_VOICE_LOANWORDS writes common English words that came out in Devanagari in English
 * in mode 0; NEPTYPE_VOICE_DIGITS writes spoken numbers as digits in modes 0 and 2;
 * NEPTYPE_VOICE_NEPALI_DIGITS writes digits as Nepali digits in modes 0 and 2;
 * NEPTYPE_VOICE_PURNABIRAM_SPACE writes a no-break space before the purnabiram in modes 0 and
 * 2 (ABI 5). The first two are on unless the person turned them off. Unknown bits are ignored.
 * output: the exact text to insert, spaces included; candidate 0: the same with the
 * transcript's own words, only when a word was changed (0-9 as Nepali digits do
 * not count).
 * before and after may have any length and be NULL; bytes that are not UTF-8 are tolerated.
 * NULL when raw is NULL, blank, not UTF-8 or longer than 65536 bytes. If raw is not blank and
 * the result is NULL, insert raw itself so that nothing said is lost. */
#define NEPTYPE_VOICE_LOANWORDS 1u
#define NEPTYPE_VOICE_DIGITS 2u
#define NEPTYPE_VOICE_NEPALI_DIGITS 4u
#define NEPTYPE_VOICE_PURNABIRAM_SPACE 8u
void *neptype_engine_voice_text(void *engine, const char *raw, const char *before,
                                const char *after, int32_t mode, uint32_t flags);
/* caret and token ranges use UTF-16, matching UIKit/Win32/Java string offsets.
 * choice may be NULL. UI adapters must reject stale source/generation actions.
 */
void *neptype_engine_document(void *engine, const char *source, int32_t mode,
                              int32_t caret, const char *choice);
const char *neptype_result_output(void *result);
const char *neptype_result_token(void *result);
int32_t neptype_result_token_start(void *result);
int32_t neptype_result_token_length(void *result);
int32_t neptype_result_candidate_count(void *result);
const char *neptype_result_candidate(void *result, int32_t index);
void neptype_result_destroy(void *result);
/* Stateless JSON transport for Swift value adapters and tooling. The caller
 * owns the returned UTF-8 string and must free it with neptype_string_destroy. */
char *neptype_engine_query(const char *request);
void neptype_string_destroy(char *value);
const char *neptype_dictionary_id(void);
/* Android only: map the dictionary pack, `length` bytes at `offset` in the open
 * file `fd`, before any other call. Returns 1 when ready. Builds that embed the
 * pack ignore the arguments and return 1. */
int32_t neptype_engine_load_pack(int32_t fd, int64_t offset, int64_t length);
/* Apple: map the dictionary pack and the transliteration model from the one copy
 * of each in the app bundle, before any other call. Returns NULL when both are
 * ready, otherwise a message naming the missing or damaged file, which the caller
 * frees with neptype_string_destroy. Builds that embed the data ignore the paths
 * and return NULL. */
char *neptype_engine_load_data(const char *pack_path, const char *model_path);
/* Word updates (ABI 6, not in the WebAssembly build): signed word lists that replace the
 * built-in ones between releases. The frontend downloads them, chooses folder (UTF-8) and never
 * looks inside a file; the engine checks it when it is saved and again when it is loaded.
 * compatibility: the word rules this engine understands; 1 reads the files under v1.
 * wanted: the revision to download, given the length bytes of the published latest.json; 0 when
 * there is nothing newer than the device has, -1 when latest cannot be read.
 * save: keeps a downloaded file for the next time the library is loaded. 0 saved, 1 refused,
 * 2 not newer, 3 could not be written. Any earlier file stays unless the result is 0.
 * These three never change or settle the words in use, so they can be called at any time.
 * load: settles the words in use: the saved ones if they are newer than the built-in ones. Only
 * reads. Call it once, after the pack is loaded and before every other function here; they all
 * settle on the built-in words when nothing was loaded, and a later load changes nothing.
 * load and revision return the revision in use, 0 for built-in words from before the first
 * word update. It stays the same until the library is loaded again. */
uint32_t neptype_words_compatibility(void);
int64_t neptype_words_wanted(const char *folder, const char *latest, size_t length);
int32_t neptype_words_save(const char *folder, const uint8_t *data, size_t length);
int64_t neptype_words_load(const char *folder);
int64_t neptype_words_revision(void);
/* A composer owns private undo history. Clone before mutating a shared value;
 * destroy with neptype_engine_destroy. Responses contain only the current view. */
/* Learned word choices (ABI 3). The frontend stores table, UTF-8 text it never reads, on
 * the device and passes it back; NULL or "" is an empty table. now is Unix seconds from
 * the caller. Each call returns new text the caller frees with neptype_string_destroy, or
 * NULL for invalid input or a table saved by a newer version, which must be left as stored.
 * pick: counts value for the Roman spelling roman and returns the table to store. mode is
 * the typing mode the word was offered in (0 or 2). picked is 1 when the person chose the
 * word from the suggestions, 0 when it was the first suggestion and was written without a
 * pick. Never call it from a secure or literal field.
 * import: adds spellings saved by earlier versions. saved came first and pending waited
 * for a second pick; each is a JSON object of Roman spelling to word, or NULL.
 * preferences: the word that comes first for each spelling, as the JSON object
 * neptype_engine_set_preferences takes. */
char *neptype_learned_pick(const char *table, const char *roman, const char *value,
                           int32_t mode, int32_t picked, int64_t now);
char *neptype_learned_import(const char *table, const char *saved, const char *pending,
                             int64_t now);
char *neptype_learned_preferences(const char *table);
void *neptype_composer_create(void);
void *neptype_composer_clone(void *composer);
char *neptype_composer_query(void *composer, const char *request);
#ifdef __cplusplus
}
#endif
#endif
