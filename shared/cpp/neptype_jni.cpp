#include <jni.h>
#include "../include/neptype_engine.h"
#include <cstdint>
#include <cstring>
#include <vector>
static bool bytes(JNIEnv* env, jbyteArray value, std::vector<char>& out, size_t limit) {
    if (!value) return false;
    const jsize size = env->GetArrayLength(value);
    if (size < 0 || static_cast<size_t>(size) > limit) return false;
    out.resize(static_cast<size_t>(size) + 1, 0);
    env->GetByteArrayRegion(value, 0, size, reinterpret_cast<jbyte*>(out.data()));
    return !env->ExceptionCheck() && std::memchr(out.data(), 0, size) == nullptr;
}
extern "C" JNIEXPORT jlong JNICALL Java_app_neptype_keyboard_core_SharedEngine_create(JNIEnv* env, jclass, jbyteArray directory) {
    std::vector<char> path;
    if (neptype_engine_abi_version() < 6 || !bytes(env, directory, path, 32768)) return 0;
    return static_cast<jlong>(reinterpret_cast<intptr_t>(neptype_engine_create(path.data())));
}
extern "C" JNIEXPORT jobjectArray JNICALL Java_app_neptype_keyboard_core_SharedEngine_candidates(JNIEnv* env, jclass, jlong engine, jbyteArray roman, jint mode) {
    std::vector<char> text;
    if (!engine || !bytes(env, roman, text, 256)) return nullptr;
    void* result = neptype_engine_candidates(reinterpret_cast<void*>(static_cast<intptr_t>(engine)), text.data(), mode);
    if (!result) return nullptr;
    const int32_t count = neptype_result_candidate_count(result);
    jclass byteArray = env->FindClass("[B");
    jobjectArray values = byteArray ? env->NewObjectArray(count, byteArray, nullptr) : nullptr;
    for (int32_t i = 0; values && i < count && !env->ExceptionCheck(); ++i) {
        const char* value = neptype_result_candidate(result, i);
        const jsize length = static_cast<jsize>(std::strlen(value));
        jbyteArray item = env->NewByteArray(length);
        if (!item) break;
        env->SetByteArrayRegion(item, 0, length, reinterpret_cast<const jbyte*>(value));
        env->SetObjectArrayElement(values, i, item);
        env->DeleteLocalRef(item);
    }
    neptype_result_destroy(result);
    return env->ExceptionCheck() ? nullptr : values;
}
extern "C" JNIEXPORT void JNICALL Java_app_neptype_keyboard_core_SharedEngine_destroy(JNIEnv*, jclass, jlong engine) {
    neptype_engine_destroy(reinterpret_cast<void*>(static_cast<intptr_t>(engine)));
}

extern "C" JNIEXPORT jboolean JNICALL Java_app_neptype_keyboard_core_SharedEngine_loadPack(JNIEnv*, jclass, jint fd, jlong offset, jlong length) {
    return neptype_engine_load_pack(fd, offset, length) == 1 ? JNI_TRUE : JNI_FALSE;
}
extern "C" JNIEXPORT jstring JNICALL Java_app_neptype_keyboard_core_SharedEngine_dictionaryId(JNIEnv* env, jclass) {
    // The fingerprint is lowercase ASCII hex, safe for JNI modified UTF-8.
    return env->NewStringUTF(neptype_dictionary_id());
}

// Word updates. The folder is UTF-8; what was downloaded is passed on as it came.
static bool downloaded(JNIEnv* env, jbyteArray value, std::vector<jbyte>& out) {
    if (!value) return false;
    out.resize(static_cast<size_t>(env->GetArrayLength(value)) + 1);
    env->GetByteArrayRegion(value, 0, static_cast<jsize>(out.size() - 1), out.data());
    return !env->ExceptionCheck();
}
extern "C" JNIEXPORT jint JNICALL Java_app_neptype_keyboard_core_SharedEngine_wordsCompatibility(JNIEnv*, jclass) {
    return static_cast<jint>(neptype_words_compatibility());
}
extern "C" JNIEXPORT jlong JNICALL Java_app_neptype_keyboard_core_SharedEngine_wordsWanted(JNIEnv* env, jclass, jbyteArray folder, jbyteArray latest) {
    std::vector<char> path;
    std::vector<jbyte> data;
    if (!bytes(env, folder, path, 32768) || !downloaded(env, latest, data)) return -1;
    return neptype_words_wanted(path.data(), reinterpret_cast<const char*>(data.data()), data.size() - 1);
}
extern "C" JNIEXPORT jint JNICALL Java_app_neptype_keyboard_core_SharedEngine_wordsSave(JNIEnv* env, jclass, jbyteArray folder, jbyteArray file) {
    std::vector<char> path;
    std::vector<jbyte> data;
    if (!bytes(env, folder, path, 32768)) return 3;
    if (!downloaded(env, file, data)) return 1;
    return neptype_words_save(path.data(), reinterpret_cast<const uint8_t*>(data.data()), data.size() - 1);
}
extern "C" JNIEXPORT jlong JNICALL Java_app_neptype_keyboard_core_SharedEngine_wordsLoad(JNIEnv* env, jclass, jbyteArray folder) {
    std::vector<char> path;
    return neptype_words_load(bytes(env, folder, path, 32768) ? path.data() : nullptr);
}
extern "C" JNIEXPORT jlong JNICALL Java_app_neptype_keyboard_core_SharedEngine_wordsRevision(JNIEnv*, jclass) {
    return neptype_words_revision();
}

// JSON transport used by the Android adapters, the same requests the Swift
// adapters send. Requests and replies are UTF-8 bytes, never modified UTF-8.
static jbyteArray reply(JNIEnv* env, char* value) {
    if (!value) return nullptr;
    const jsize length = static_cast<jsize>(std::strlen(value));
    jbyteArray out = env->NewByteArray(length);
    if (out) env->SetByteArrayRegion(out, 0, length, reinterpret_cast<const jbyte*>(value));
    neptype_string_destroy(value);
    return env->ExceptionCheck() ? nullptr : out;
}
extern "C" JNIEXPORT jbyteArray JNICALL Java_app_neptype_keyboard_core_SharedEngine_query(JNIEnv* env, jclass, jbyteArray request) {
    std::vector<char> text;
    if (!bytes(env, request, text, 16u << 20)) return nullptr;
    return reply(env, neptype_engine_query(text.data()));
}
extern "C" JNIEXPORT jlong JNICALL Java_app_neptype_keyboard_core_SharedEngine_composerCreate(JNIEnv*, jclass) {
    return static_cast<jlong>(reinterpret_cast<intptr_t>(neptype_composer_create()));
}
extern "C" JNIEXPORT jlong JNICALL Java_app_neptype_keyboard_core_SharedEngine_composerClone(JNIEnv*, jclass, jlong composer) {
    if (!composer) return 0;
    return static_cast<jlong>(reinterpret_cast<intptr_t>(neptype_composer_clone(reinterpret_cast<void*>(static_cast<intptr_t>(composer)))));
}
extern "C" JNIEXPORT jbyteArray JNICALL Java_app_neptype_keyboard_core_SharedEngine_composerQuery(JNIEnv* env, jclass, jlong composer, jbyteArray request) {
    std::vector<char> text;
    if (!composer || !bytes(env, request, text, 16u << 20)) return nullptr;
    return reply(env, neptype_composer_query(reinterpret_cast<void*>(static_cast<intptr_t>(composer)), text.data()));
}
extern "C" JNIEXPORT void JNICALL Java_app_neptype_keyboard_core_SharedEngine_composerDestroy(JNIEnv*, jclass, jlong composer) {
    if (composer) neptype_engine_destroy(reinterpret_cast<void*>(static_cast<intptr_t>(composer)));
}

// Voice typing: the exact text to insert for one phrase, then the transcript to offer back if
// there is one. Null when the engine gives nothing; the caller then inserts the transcript.
static jbyteArray utf8(JNIEnv* env, const char* value) {
    const jsize length = value ? static_cast<jsize>(std::strlen(value)) : 0;
    jbyteArray out = env->NewByteArray(length);
    if (out && length) env->SetByteArrayRegion(out, 0, length, reinterpret_cast<const jbyte*>(value));
    return out;
}
extern "C" JNIEXPORT jobjectArray JNICALL Java_app_neptype_keyboard_core_SharedEngine_voiceText(
    JNIEnv* env, jclass, jlong engine, jbyteArray raw, jbyteArray before, jbyteArray after, jint mode, jint flags) {
    std::vector<char> text, left, right;
    if (neptype_engine_abi_version() < 4 || !engine || !bytes(env, raw, text, 65536) ||
        !bytes(env, before, left, 65536) || !bytes(env, after, right, 65536)) return nullptr;
    void* result = neptype_engine_voice_text(reinterpret_cast<void*>(static_cast<intptr_t>(engine)), text.data(),
                                             left.data(), right.data(), mode, static_cast<uint32_t>(flags));
    if (!result) return nullptr;
    const bool restores = neptype_result_candidate_count(result) > 0;
    jclass byteArray = env->FindClass("[B");
    jobjectArray values = byteArray ? env->NewObjectArray(restores ? 2 : 1, byteArray, nullptr) : nullptr;
    if (values) env->SetObjectArrayElement(values, 0, utf8(env, neptype_result_output(result)));
    if (values && restores && !env->ExceptionCheck()) env->SetObjectArrayElement(values, 1, utf8(env, neptype_result_candidate(result, 0)));
    neptype_result_destroy(result);
    return env->ExceptionCheck() ? nullptr : values;
}
