#pragma once
// What NepType for Windows says about voice typing. The texts in NEPTYPE_VOICE_TEXTS are the shared
// ones of shared/voice/strings.json, by its keys; tests/voice_strings_test.cpp compares them.
#define NEPTYPE_VOICE_TEXTS(use) \
    use(title, L"Try voice typing") \
    use(beta, L"Beta") \
    use(instruction, L"Click the microphone and speak.") \
    use(say_this, L"Say this") \
    use(sentence, L"म आज office जान्छु") \
    use(start, L"Click to speak") \
    use(start_label, L"Start voice typing") \
    use(stop_label, L"Stop voice typing") \
    use(text_box, L"Your words appear here") \
    use(getting_ready, L"Getting ready…") \
    use(listening, L"Listening. Click to stop.") \
    use(writing, L"Writing your words…") \
    use(privacy, L"Your voice never leaves your PC") \
    use(not_now, L"Not now") \
    use(next, L"Next") \
    use(done, L"Done") \
    use(success_title, L"It works") \
    use(success_text, L"You just typed with your voice.") \
    use(try_again, L"Try again") \
    use(use_title, L"Use it in any app") \
    use(use_text, L"Press Ctrl+Shift+Alt+M while the NepType keyboard is selected.") \
    use(quiet_title, L"We didn’t hear anything") \
    use(quiet_tip_computer, L"Move a little closer to the microphone and speak normally.") \
    use(quiet_again, L"Click to try again") \
    use(mic_off_title, L"Microphone is off") \
    use(mic_off_text_windows, L"To use voice typing, turn on “Let desktop apps access your microphone” in Windows Settings.") \
    use(open_settings, L"Open Windows Settings") \
    use(unavailable_title, L"Voice typing isn’t available right now") \
    use(unavailable_text, L"You can go on. Typing works as usual.") \
    use(failed_title, L"That didn’t work") \
    use(no_mic_title, L"No microphone found") \
    use(no_mic_tip, L"Connect a microphone, then try again.") \
    use(mic_lost_title, L"The microphone was disconnected") \
    use(mic_lost_tip, L"Connect it again, then try again.") \
    use(mic_busy_title, L"Another app is using the microphone") \
    use(mic_busy_tip, L"Close that app, then try again.") \
    use(no_sound_title, L"The sound system can’t be reached") \
    use(no_sound_tip, L"Check your PC’s sound settings, then try again.") \
    use(low_memory_title, L"Not enough free memory") \
    use(low_memory_tip, L"Close some apps, then try again.") \
    use(settings_title, L"Voice typing") \
    use(settings_text, L"Press Ctrl+Shift+Alt+M while the NepType keyboard is selected.") \
    use(settings_practice, L"Practice voice typing") \
    use(settings_loanwords, L"English words in English") \
    use(settings_digits, L"Numbers as digits")

namespace neptype::voice::text {
#define NEPTYPE_VOICE_TEXT(key, value) inline constexpr wchar_t key[] = value;
NEPTYPE_VOICE_TEXTS(NEPTYPE_VOICE_TEXT)
#undef NEPTYPE_VOICE_TEXT

// Windows only.
inline constexpr wchar_t menu_switch[] = L"Voice typing (Beta)";
inline constexpr wchar_t ask_title[] = L"Turn on voice typing (Beta)?";
inline constexpr wchar_t ask_text[] = L"NepType listens only while a box here says Listening. Your voice never leaves your PC.";
inline constexpr wchar_t turn_on[] = L"Turn on (Enter)";
inline constexpr wchar_t decline[] = L"Not now (Esc)";
inline constexpr wchar_t now_listening[] = L"Listening";
inline constexpr wchar_t now_writing[] = L"Writing…";
inline constexpr wchar_t stop[] = L"Stop";
inline constexpr wchar_t cancel[] = L"Cancel (Esc)";
inline constexpr wchar_t how_to_finish[] = L"Type, or press Ctrl+Shift+Alt+M, to finish";
inline constexpr wchar_t how_to_cancel[] = L"Press Escape to cancel";
inline constexpr wchar_t copy[] = L"Copy";
inline constexpr wchar_t close[] = L"Close";
inline constexpr wchar_t stopped[] = L"Voice typing stopped";
inline constexpr wchar_t nothing_heard[] = L"Nothing heard";
inline constexpr wchar_t length_limit[] = L"Voice typing off after 2 minutes without a pause";
inline constexpr wchar_t time_limit[] = L"Voice typing off after 5 minutes";
inline constexpr wchar_t missed_title[] = L"These words were not typed";
inline constexpr wchar_t microphone_settings[] = L"Open microphone settings";
inline constexpr wchar_t not_available[] = L"Voice typing is not available";
inline constexpr wchar_t not_supported[] = L"Voice typing is not supported on this PC";
inline constexpr wchar_t still_stopping[] = L"Voice typing is still stopping. Try again in a moment.";
inline constexpr wchar_t not_in_this_app[] = L"Voice typing is not available in this app";
inline constexpr wchar_t restart[] = L"Restart voice typing: sign out and in, or wait a few minutes";
inline constexpr wchar_t english_mode[] = L"NepType voice typing (Beta) works in Nepali modes. For English, Windows has its own voice typing: Win+H. It is a Windows feature and may use the internet.";
inline constexpr wchar_t waiting[] = L"Typed after your words: ";
inline constexpr wchar_t not_entered[] = L"These letters were not typed: ";
}
