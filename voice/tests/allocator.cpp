// A Linux program that uses the system's C++ library loads the voice library and a model. Its own
// operator new and delete must still be the system's: the runtime library has some too.
#include <cstdio>
#include <dlfcn.h>
#include <new>
#include <string>

static std::string owner(const char *name) {
    Dl_info info{};
    void *address = dlsym(RTLD_DEFAULT, name);
    return address && dladdr(address, &info) ? info.dli_fname : "nobody";
}

int main(int, char **values) {
    const std::string before = owner("_Znwm") + owner("_ZdlPv");
    void *library = dlopen(values[1], RTLD_NOW | RTLD_LOCAL);
    if (!library) return std::puts(dlerror()), 1;
    auto set = reinterpret_cast<int (*)(const char *)>(dlsym(library, "neptype_voice_set_runtime_library"));
    auto load = reinterpret_cast<int (*)(const char *)>(dlsym(library, "neptype_voice_load_path"));
    if (set(values[2]) || load(values[3])) return std::puts("the model was not loaded"), 1;
    const std::string after = owner("_Znwm") + owner("_ZdlPv");
    std::printf("%s\n", after.c_str());
    return before != after || after.find("libstdc++") == std::string::npos;
}
