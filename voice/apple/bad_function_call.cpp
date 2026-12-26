// The pinned Apple archives take std::bad_function_call's destructor and vtable from the
// system's C++ library, which has them only since macOS 15.4 and iOS 18.4. A program that
// needs them does not start on an older system. Compiled for the oldest system NepType
// supports, this file holds them itself; build-apple-voice.sh joins it into the library.
#include <functional>

extern "C" __attribute__((visibility("hidden"))) void neptype_bad_function_call() {
    throw std::bad_function_call();
}
