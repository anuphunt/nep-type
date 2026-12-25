# voice-library Specification

## Purpose

Defines the shared voice library that every NepType frontend calls: its C ABI, its
session lifecycle, and the audio preparation shared by all platforms.

## Requirements
### Requirement: Separate voice library and ABI

Voice typing SHALL be provided by a library separate from the typing engine library, with
its own header `shared/include/neptype_voice.h`, the symbol prefix `neptype_voice_` and
its own ABI version, starting at 1. The typing engine library SHALL NOT link Cactus, and
no frontend SHALL include `cactus.h` or link `libcactus.a` directly.

#### Scenario: ABI version is reported

- **WHEN** `neptype_voice_abi_version()` is called
- **THEN** it returns 1

#### Scenario: Engine library has no speech runtime

- **WHEN** the symbols of the built typing engine library are listed
- **THEN** none of them is a `cactus_` symbol

#### Scenario: Typing works without the voice library's model

- **WHEN** the model file is missing or the voice library is a stub
- **THEN** every typing engine function behaves exactly as before

### Requirement: The model is identified, not named, in the ABI

The library SHALL report the pinned model's identifier through
`neptype_voice_model_id()`. No function name, parameter, constant or error code in
`shared/include/neptype_voice.h` SHALL name a model or a speech runtime.

#### Scenario: Model id is reported

- **WHEN** `neptype_voice_model_id()` is called on a supported build
- **THEN** it returns the `id` and revision from the manifest's model block

#### Scenario: Header is model-neutral

- **WHEN** `shared/include/neptype_voice.h` is searched
- **THEN** it contains neither the model's name nor the runtime's name

### Requirement: Model loading

The library SHALL load the model from a file path or from an open file descriptor with an
offset and a length, map it read-only, and refuse a file whose size or SHA-256 differs
from the pinned model. Loading SHALL be explicit: no other function loads the model as a
side effect.

#### Scenario: Load from a path

- **WHEN** `neptype_voice_load_path` is given the path of the pinned model on a supported build
- **THEN** it returns 0 and `neptype_voice_loaded()` returns 1

#### Scenario: Load from a descriptor range

- **WHEN** `neptype_voice_load_fd` is given a descriptor, offset and length that cover the pinned model inside a larger file
- **THEN** it returns 0 and transcription gives the same text as loading the same model from a path

#### Scenario: Wrong file is refused

- **WHEN** load is given a file that is missing, truncated or not the pinned model
- **THEN** it returns the model-file error code, `neptype_voice_loaded()` is unchanged (0 when nothing was loaded before) and `neptype_voice_last_error()` names the problem without any file contents

#### Scenario: Load when a model is loaded

- **WHEN** load is called again while the model is loaded, with or without a live session
- **THEN** the pinned file returns 0 without being loaded again, any other file returns the model-file error code, and in both cases the loaded model and the session keep working

#### Scenario: Two loads at the same time

- **WHEN** two threads call load with the pinned model at the same time
- **THEN** both return 0 and the model is loaded once

#### Scenario: Descriptor stays the caller's

- **WHEN** `neptype_voice_load_fd` returns
- **THEN** the descriptor is still open, its file position is unchanged, and the caller may close it without affecting the loaded model

#### Scenario: Descriptor on Windows

- **WHEN** `neptype_voice_load_fd` is called on Windows
- **THEN** it returns the invalid-argument error code and loads nothing

#### Scenario: Session needs a loaded model

- **WHEN** `neptype_voice_session_start` is called before a successful load
- **THEN** it returns NULL and `neptype_voice_last_error_code()` returns the not-loaded code

### Requirement: One session at a time

The library SHALL allow one loaded model and at most one live session per process.

#### Scenario: Second session is refused

- **WHEN** `neptype_voice_session_start` is called while another session has not been destroyed
- **THEN** it returns NULL and `neptype_voice_last_error_code()` returns the busy code

#### Scenario: New session after destroy

- **WHEN** a session is finished or cancelled and then destroyed
- **THEN** a new session can be started without reloading the model

### Requirement: Accepted audio formats

A session SHALL accept mono PCM as 16-bit integers or 32-bit floats at a sample rate of
16000, 44100 or 48000 Hz and SHALL refuse any other rate at start. Float samples outside
[-1, 1] SHALL be clamped and non-finite samples treated as 0.

#### Scenario: Unsupported rate is refused

- **WHEN** `neptype_voice_session_start` is called with a rate other than 16000, 44100 or 48000
- **THEN** it returns NULL and `neptype_voice_last_error_code()` returns the invalid-argument code

#### Scenario: Integer and float input agree

- **WHEN** the same recording is fed once as 16-bit integers and once as the equivalent floats
- **THEN** the final text is identical

#### Scenario: Bad float samples do not break a session

- **WHEN** fed audio contains NaN, infinite or out-of-range float samples
- **THEN** the session continues and finishes without an error

### Requirement: Shared resampling

The library SHALL convert 44100 Hz and 48000 Hz input to 16000 Hz itself with one fixed
band-limited resampler, so that the text does not depend on which platform captured the
audio.

#### Scenario: Same recording at different rates

- **WHEN** a fixture recording is fed at 16000 Hz and the same recording is fed at 48000 Hz
- **THEN** the word error rate of the two final texts against the reference differs by no more than 2.0 points across the accuracy set

#### Scenario: Same input gives the same text on every platform

- **WHEN** the same PCM fixture is fed in the same chunk sizes on two supported platforms
- **THEN** the 16 kHz samples passed to the speech runtime differ by no more than one 16-bit step (1/32768) at any sample

### Requirement: Feeding audio never blocks

`neptype_voice_session_feed_i16` and `neptype_voice_session_feed_f32` SHALL prepare the
samples (resampling and voice gate) and return without waiting for transcription, SHALL give
the same state codes for the same samples in the same chunks, SHALL NOT drop audio before the
length limit, and SHALL return a state code: 0
waiting for speech, 1 speech in progress, 2 end of speech, 3 length limit reached, or a
negative error code.

#### Scenario: Feed returns promptly

- **WHEN** a 1 s chunk is fed at 48000 Hz
- **THEN** the call returns within 1 ms on the reference device, without calling the speech runtime

#### Scenario: Same chunks give the same states

- **WHEN** the same recording is fed twice in the same chunk sizes, at different speeds
- **THEN** every feed call returns the same state code both times

#### Scenario: Feed after finish is an error

- **WHEN** audio is fed to a session that has been finished or cancelled
- **THEN** the call returns the session-ended error code and the audio is discarded

### Requirement: Near-silent audio is never transcribed

The library SHALL pass audio to the speech runtime only after its voice gate has detected
the start of speech, and SHALL finish a session that contains less than 300 ms of speech
with status `no_speech` and empty text, without calling the speech runtime for it. A session
for which the speech runtime gives no text SHALL also finish as `no_speech`.

#### Scenario: Silence gives no text

- **WHEN** a session is fed only digital silence and then finished
- **THEN** the result has status `no_speech` and empty text

#### Scenario: Near-silent short clip gives no text

- **WHEN** a session is fed a 0.8 s clip of low-level room noise and then finished
- **THEN** the result has status `no_speech` and empty text

#### Scenario: A click gives no text

- **WHEN** a session is fed silence containing one short loud click and then finished
- **THEN** the result has status `no_speech` and empty text

#### Scenario: Speech after a quiet start is kept

- **WHEN** a session is fed 3 s of silence followed by a spoken sentence
- **THEN** the final text contains the sentence's first word

#### Scenario: Speech runtime gives no text

- **WHEN** the voice gate let audio through and the speech runtime returns empty text
- **THEN** the result has status `no_speech`, code 0 and empty text

### Requirement: Silence is trimmed and end of speech is reported

The library SHALL drop audio before the start of speech except for 300 ms of pre-roll,
SHALL drop trailing silence beyond 300 ms, and SHALL report state 2 from feed once 2.0 s
have passed without speech after speech was detected. It SHALL NOT end the session by
itself on state 2.

#### Scenario: End of speech is reported

- **WHEN** speech is followed by 2.0 s of silence
- **THEN** feed returns state 2

#### Scenario: Speaking again continues the session

- **WHEN** state 2 was reported and more speech is fed before finish
- **THEN** feed returns state 1 and the final text includes both parts

### Requirement: Maximum utterance length

A session SHALL accept at most 120 s of audio. At the limit feed SHALL return state 3,
later audio SHALL be ignored, and finish SHALL return status `limit` with the text of the
accepted audio, or `no_speech` when there is no text.

#### Scenario: Limit is reached

- **WHEN** more than 120 s of audio is fed to one session
- **THEN** feed returns state 3 from the limit onward and finish returns status `limit` with non-empty text for the first 120 s if it contained speech

#### Scenario: Limit without speech

- **WHEN** 120 s of audio without speech is fed and the session is finished
- **THEN** the result has status `no_speech`

### Requirement: Language is fixed to Nepali

Every call to the speech runtime SHALL request the language `ne`. The ABI SHALL NOT have
a language parameter, and automatic language detection SHALL NOT be used.

#### Scenario: Nepali is not written in Latin letters

- **WHEN** a Nepali-only fixture clip is transcribed
- **THEN** every word of the final text that corresponds to a Nepali reference word is in Devanagari

#### Scenario: No language parameter exists

- **WHEN** `shared/include/neptype_voice.h` is read
- **THEN** no function takes a language argument

### Requirement: Partial text is a snapshot for display

`neptype_voice_session_partial` SHALL return, without blocking, a JSON object with the
session state, the text committed so far, the unconfirmed pending text and the
milliseconds of audio received. Both text fields MAY be empty for the whole session.

#### Scenario: Partial does not block

- **WHEN** partial is called while transcription is running
- **THEN** it returns the latest snapshot within 5 ms on the reference device

#### Scenario: Partial reports state without text

- **WHEN** the library is using whole-clip transcription
- **THEN** partial still returns the state and `audio_ms`, with empty `committed` and `pending`

### Requirement: Final result

`neptype_voice_session_finish` SHALL stop accepting audio, wait for transcription to
complete and return a JSON object with a status (`ok`, `no_speech`, `limit`, `cancelled`
or `error`), the raw transcript, and the milliseconds of audio and of speech. The
transcript SHALL have no leading or trailing space, SHALL be valid UTF-8, and SHALL be
empty for every status other than `ok` and `limit`, and non-empty for those two.

#### Scenario: Spoken sentence is returned

- **WHEN** a fixture clip of one Nepali sentence is fed and finished
- **THEN** the result has status `ok` and non-empty text

#### Scenario: Finish twice

- **WHEN** finish is called a second time on the same session
- **THEN** it returns the same result and does not transcribe again

### Requirement: Cancel discards everything

`neptype_voice_session_cancel` SHALL stop the session without waiting and discard all its
audio and all text. After cancel, partial SHALL return empty text and finish SHALL return status
`cancelled` with empty text.

#### Scenario: Cancel while finish is waiting

- **WHEN** cancel is called from another thread while finish is waiting for transcription
- **THEN** finish returns status `cancelled` with empty text

#### Scenario: Cancel during speech

- **WHEN** a session is cancelled while speech is in progress
- **THEN** finish returns status `cancelled` with empty text and no transcript of that audio can be obtained from the library afterwards

#### Scenario: Cancel after finish

- **WHEN** cancel is called after finish has returned
- **THEN** a second finish still returns the first result

#### Scenario: Destroy without finish

- **WHEN** a session with fed audio is destroyed without finish or cancel
- **THEN** the call returns without transcribing and a new session can be started

### Requirement: Errors are codes and safe messages

Failures SHALL be reported as negative codes or NULL, with a message available from
`neptype_voice_last_error`. A message SHALL be a fixed sentence of the library, SHALL NOT
contain transcript text or audio data and SHALL NOT pass on the speech runtime's own message.
No function SHALL abort the process on invalid input, including NULL pointers and
negative sample counts.

#### Scenario: Invalid arguments are refused

- **WHEN** a function is called with a NULL session, a NULL sample pointer or a negative sample count
- **THEN** it returns the invalid-argument error, or NULL, and the process continues

#### Scenario: Runtime failure is reported

- **WHEN** the speech runtime reports a failure during a session
- **THEN** finish returns status `error` with the error code in its `code` field and empty text, and the last error text describes the failure without transcript text

### Requirement: The runtime library path is configured, not searched

On a target that uses a Cactus shared library, the frontend SHALL give its absolute path
through `neptype_voice_set_runtime_library` before loading the model. That call SHALL
only check that the file exists and is readable, SHALL refuse a relative path, and SHALL
return the runtime-library error code when the file is missing. On a target with the
runtime linked in it SHALL do nothing and return 0. Load SHALL return the
runtime-library error code when no path was configured on a target that needs one.

#### Scenario: Path set and file present

- **WHEN** `neptype_voice_set_runtime_library` is called with the absolute path of the packaged library
- **THEN** it returns 0 and no code has been loaded yet

#### Scenario: File missing

- **WHEN** it is called with a path where no file exists
- **THEN** it returns the runtime-library error code

#### Scenario: Relative path

- **WHEN** it is called with a relative path or a bare file name
- **THEN** it returns the invalid-argument error code

#### Scenario: Target with the runtime linked in

- **WHEN** it is called on iOS, Android or macOS arm64
- **THEN** it returns 0 and has no effect

### Requirement: Unload

`neptype_voice_unload` SHALL end any live session as cancelled, wait for a running
transcription, mark the model unloaded and leave the library ready to load again. It SHALL
NOT be documented as returning memory. A session it cancelled SHALL keep a valid handle that
the caller still destroys.

#### Scenario: Unload during a session

- **WHEN** the model is unloaded while a session is live
- **THEN** finish on that session returns `cancelled`, a new start returns NULL with the not-loaded code, and after another load a start returns NULL with the busy code until the old session is destroyed

#### Scenario: Load after unload

- **WHEN** the model is unloaded and loaded again
- **THEN** a new session transcribes a fixture clip to the same text as before
