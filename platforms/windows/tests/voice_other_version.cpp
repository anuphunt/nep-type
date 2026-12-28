// A neptype_voice.dll with an interface NepType was not built for. It counts what else is called.
#include <cstdint>
#define SHARED extern "C" __declspec(dllexport)
namespace { int called = 0; }
SHARED int calls() { return called; }
SHARED std::uint32_t neptype_voice_abi_version() { return 2; }
SHARED const char* neptype_voice_model_id() { ++called; return "other"; }
SHARED std::int32_t neptype_voice_supported() { ++called; return 1; }
SHARED std::int32_t neptype_voice_set_runtime_library(const char*) { ++called; return 0; }
SHARED std::int32_t neptype_voice_load_path(const char*) { ++called; return 0; }
