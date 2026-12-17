#pragma once
#include "../include/neptype_engine.h"
#include <filesystem>
#include <stdexcept>
#include <string>
#ifdef _WIN32
#include <windows.h>
#endif

namespace neptype {
#ifdef _WIN32
/* Windows engines map the dictionary from neptype.pack beside the engine DLL: one copy
   serves the 32-bit and 64-bit keyboards. Call before the first lookup. An engine with
   the dictionary built in ignores the path. */
inline void load_engine_pack(HMODULE library, const std::string& engine_path) {
    const auto load = reinterpret_cast<decltype(&neptype_engine_load_data)>(GetProcAddress(library, "neptype_engine_load_data"));
    const auto destroy = reinterpret_cast<decltype(&neptype_string_destroy)>(GetProcAddress(library, "neptype_string_destroy"));
    if (!load || !destroy) throw std::runtime_error("Shared engine symbol unavailable");
    const auto pack = (std::filesystem::u8path(engine_path).parent_path() / L"neptype.pack").u8string();
    if (char* error = load(pack.c_str(), nullptr)) {
        const std::string message(error);
        destroy(error);
        throw std::runtime_error(message);
    }
}
#endif
}
