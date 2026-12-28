#ifndef NEPTYPE_VOICE_H
#define NEPTYPE_VOICE_H
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
/* Voice typing: audio in, one raw transcript out, all on the device. ABI 1.
 * All strings are NUL-terminated UTF-8. Returned char * values belong to the caller and are
 * freed with neptype_voice_string_destroy; const char * values do not. No function calls
 * back into the host, uses the network, writes a file or logs.
 * What to insert is worked out by neptype_engine_voice_text from the transcript.
 * Session functions may be called from different threads, but feed from one at a time. */

/* What feed returns when it is not an error, and "state" in the partial JSON. */
enum {
    NEPTYPE_VOICE_WAITING = 0,        /* no speech yet */
    NEPTYPE_VOICE_SPEECH = 1,
    NEPTYPE_VOICE_END_OF_SPEECH = 2,  /* 2.0 s without speech; usually time to finish */
    NEPTYPE_VOICE_LIMIT_REACHED = 3   /* 120 s; no more audio is accepted, call finish */
};

/* Error codes. A function that returns NULL sets neptype_voice_last_error_code. */
enum {
    NEPTYPE_VOICE_INVALID_ARGUMENT = -1,
    NEPTYPE_VOICE_UNSUPPORTED = -2,     /* a stub build */
    NEPTYPE_VOICE_NOT_LOADED = -3,
    NEPTYPE_VOICE_MODEL_FILE = -4,      /* missing, unreadable or not the pinned model */
    NEPTYPE_VOICE_BUSY = -5,            /* a session already exists */
    NEPTYPE_VOICE_RUNTIME = -6,
    NEPTYPE_VOICE_ENDED = -7,           /* the session was finished or cancelled */
    NEPTYPE_VOICE_RUNTIME_LIBRARY = -8  /* missing, not the pinned file or not loadable */
};

uint32_t neptype_voice_abi_version(void);
/* Identifier of the model this build is pinned to, "<model-id>@<revision>".
 * Static string; do not free. For bug reports and content-free analytics. */
const char *neptype_voice_model_id(void);
int32_t neptype_voice_supported(void); /* 1 real build, 0 stub build */

/* Targets that use a shared runtime library (macOS x86_64, Windows, Linux): give its
 * absolute path inside the app package, before load. Only checks that the file exists and
 * is readable; nothing is loaded yet. Returns 0, -1 for NULL or a relative path, or -8 if
 * the file is missing or unreadable. A later call replaces the path until a load has
 * opened the library; after that it changes nothing.
 * On targets with the runtime linked in, and in a stub build, it does nothing and
 * returns 0. */
int32_t neptype_voice_set_runtime_library(const char *absolute_path);

/* Off the UI thread. Returns 0 or an error code. This is also where the shared runtime
 * library, if any, is opened.
 * When a model is loaded already the file is still checked: the pinned file returns 0
 * without loading again, any other file returns -4 and the loaded model stays. A load
 * that runs at the same time as another waits for it. */
int32_t neptype_voice_load_path(const char *model_path);
/* The same from an open descriptor. The caller keeps the descriptor and may close it as
 * soon as this returns; its file position is neither used nor changed. Returns -1 on
 * Windows: use neptype_voice_load_path there. */
int32_t neptype_voice_load_fd(int32_t fd, int64_t offset, int64_t length);
int32_t neptype_voice_loaded(void); /* 1 or 0 */
/* Cancels a live session, waits for a running transcription and marks the model
 * unloaded. Does not give the memory back. The cancelled session must still be destroyed. */
void neptype_voice_unload(void);

/* One session at a time per process. sample_rate: 16000, 44100 or 48000. NULL on error. */
void *neptype_voice_session_start(uint32_t sample_rate);
/* Mono PCM. Prepares the audio and returns within 1 ms for 1 s of audio; never waits for
 * transcription, so it is safe to call from the capture thread.
 * samples may be 0. Returns a state code >= 0 or an error code < 0. */
int32_t neptype_voice_session_feed_i16(void *session, const int16_t *pcm, int32_t samples);
int32_t neptype_voice_session_feed_f32(void *session, const float *pcm, int32_t samples);
/* Snapshot for display only, never for insertion. Does not block.
 * {"state":0-3,"committed":"","pending":"","audio_ms":1234}; both texts may stay empty. */
char *neptype_voice_session_partial(void *session);
/* Ends capture, transcribes on the calling thread and returns JSON. Call off the UI
 * thread. A second call returns the same result.
 * {"status":"ok"|"no_speech"|"limit"|"cancelled"|"error","code":0,"text":"",
 *  "audio_ms":1234,"speech_ms":900}
 * text is never empty for ok and limit, and always empty otherwise. code is the error code
 * when status is "error", else 0. */
char *neptype_voice_session_finish(void *session);
/* Ends capture and discards everything. Never waits. finish after cancel reports
 * "cancelled". May be called from another thread while finish is running; finish then
 * returns "cancelled". cancel after finish has returned changes nothing. */
void neptype_voice_session_cancel(void *session);
/* Frees the session. Never while another thread is inside a call on it: cancel, let finish
 * return, then destroy. NULL is ignored. */
void neptype_voice_session_destroy(void *session);

/* Code and text of the last failure on this thread; valid until its next call. The text
 * is a fixed sentence of this library, never what was said and never a third party's. */
int32_t neptype_voice_last_error_code(void);
const char *neptype_voice_last_error(void);
void neptype_voice_string_destroy(char *value);
#ifdef __cplusplus
}
#endif
#endif
