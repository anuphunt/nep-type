// JNI transport for the voice library. Only Android's voice process loads this.
#include <jni.h>
#include "../include/neptype_voice.h"
#include <cstdint>
#include <cstring>

#define VOICE(name) Java_app_neptype_keyboard_voice_VoiceBinding_##name

static void* session(jlong value) { return reinterpret_cast<void*>(static_cast<intptr_t>(value)); }

// UTF-8 bytes, never modified UTF-8. Null when the library gave nothing.
static jbyteArray reply(JNIEnv* env, char* value) {
    if (!value) return nullptr;
    const jsize length = static_cast<jsize>(std::strlen(value));
    jbyteArray out = env->NewByteArray(length);
    if (out) env->SetByteArrayRegion(out, 0, length, reinterpret_cast<const jbyte*>(value));
    neptype_voice_string_destroy(value);
    return env->ExceptionCheck() ? nullptr : out;
}

extern "C" JNIEXPORT jboolean JNICALL VOICE(supported)(JNIEnv*, jobject) {
    return neptype_voice_abi_version() == 1 && neptype_voice_supported() == 1;
}
extern "C" JNIEXPORT jstring JNICALL VOICE(modelId)(JNIEnv* env, jobject) {
    return env->NewStringUTF(neptype_voice_model_id()); // ASCII
}
extern "C" JNIEXPORT jint JNICALL VOICE(load)(JNIEnv*, jobject, jint fd, jlong offset, jlong length) {
    return neptype_voice_load_fd(fd, offset, length);
}
extern "C" JNIEXPORT jlong JNICALL VOICE(start)(JNIEnv*, jobject, jint rate) {
    return static_cast<jlong>(reinterpret_cast<intptr_t>(neptype_voice_session_start(static_cast<uint32_t>(rate))));
}
extern "C" JNIEXPORT jint JNICALL VOICE(lastError)(JNIEnv*, jobject) { return neptype_voice_last_error_code(); }

// 16-bit little-endian samples, as the recorder gives them and Android's processors read them.
extern "C" JNIEXPORT jint JNICALL VOICE(feed)(JNIEnv* env, jobject, jlong value, jbyteArray audio, jint samples) {
    if (!value || !audio || samples < 0 || samples > env->GetArrayLength(audio) / 2) return NEPTYPE_VOICE_INVALID_ARGUMENT;
    int16_t pcm[1600];
    int32_t state = neptype_voice_session_feed_i16(session(value), pcm, 0);
    for (jint done = 0; done < samples && state >= 0;) {
        const jint count = samples - done < 1600 ? samples - done : 1600;
        env->GetByteArrayRegion(audio, done * 2, count * 2, reinterpret_cast<jbyte*>(pcm));
        state = neptype_voice_session_feed_i16(session(value), pcm, count);
        done += count;
    }
    std::memset(pcm, 0, sizeof pcm);
    return state;
}
extern "C" JNIEXPORT jbyteArray JNICALL VOICE(partial)(JNIEnv* env, jobject, jlong value) {
    return value ? reply(env, neptype_voice_session_partial(session(value))) : nullptr;
}
extern "C" JNIEXPORT jbyteArray JNICALL VOICE(finish)(JNIEnv* env, jobject, jlong value) {
    return value ? reply(env, neptype_voice_session_finish(session(value))) : nullptr;
}
extern "C" JNIEXPORT void JNICALL VOICE(cancel)(JNIEnv*, jobject, jlong value) {
    if (value) neptype_voice_session_cancel(session(value));
}
extern "C" JNIEXPORT void JNICALL VOICE(destroy)(JNIEnv*, jobject, jlong value) {
    neptype_voice_session_destroy(session(value));
}
