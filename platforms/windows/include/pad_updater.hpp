#pragma once
// In-app updates for the NepType pad (NepType.exe) through WinSparkle.
//
// Only release builds configured with -DNEPTYPE_ENABLE_UPDATES=ON define the
// feed, public key and version below; every other build (developer builds,
// tests) compiles these functions as no-ops. WinSparkle.dll is loaded from the
// pad's own protected install folder at run time, so a missing or incompatible
// DLL only turns updates off. The TSF keyboard DLL never includes this file and
// never uses the network.
//
// An update downloads the signed installer (EdDSA, verified by WinSparkle
// against the embedded public key) and runs it. The installer upgrades the
// keyboard DLL in place with rollback, then reopens the pad.
#include <windows.h>
#include <atomic>
#include <ctime>
#include <string>

namespace neptype::updater {
// Asks the pad to exit, even when it is running in the notification area
// (where closing the window only hides it). The installer posts the same value.
constexpr UINT quitMessage = WM_APP + 21;
#if defined(NEPTYPE_UPDATE_FEED_URL) && defined(NEPTYPE_UPDATE_PUBLIC_KEY) \
    && defined(NEPTYPE_DISPLAY_VERSION) && defined(NEPTYPE_BUILD_VERSION)
#define NEPTYPE_UPDATER_WIDEN2(value) L##value
#define NEPTYPE_UPDATER_WIDEN(value) NEPTYPE_UPDATER_WIDEN2(value)
namespace detail {
constexpr const char* registryPath = "Software\\NepType\\Updates";
constexpr const wchar_t* registryPathW = L"Software\\NepType\\Updates";
inline HMODULE library{};
inline std::atomic<HWND> window{};
inline void(__cdecl* checkWithUI)(){};
inline void(__cdecl* cleanup)(){};
inline int(__cdecl* getAutomatic)(){};
inline void(__cdecl* setAutomatic)(int){};
template<class Function> bool resolve(HMODULE module, const char* name, Function& function) {
    function=reinterpret_cast<Function>(reinterpret_cast<void*>(GetProcAddress(module,name)));
    return function!=nullptr;
}
inline int __cdecl canShutdown() { return TRUE; } // The draft is saved when the window closes.
inline void __cdecl requestShutdown() {
    // Called from a WinSparkle thread after the installer has started.
    if(HWND target=window.load()) PostMessageW(target,quitMessage,0,0);
}
inline bool configured() {
    return RegGetValueW(HKEY_CURRENT_USER,registryPathW,L"CheckForUpdates",RRF_RT_REG_SZ,nullptr,nullptr,nullptr)==ERROR_SUCCESS;
}
inline void deferFirstCheck() {
    // WinSparkle keeps LastCheckTime as decimal text. Starting the clock now
    // means a fresh install checks after a day, not while it is first opened.
    const auto now=std::to_wstring(static_cast<long long>(std::time(nullptr)));
    RegSetKeyValueW(HKEY_CURRENT_USER,registryPathW,L"LastCheckTime",REG_SZ,now.c_str(),
                    static_cast<DWORD>((now.size()+1)*sizeof(wchar_t)));
}
}

// Starts daily background checks. Returns false when this copy cannot update itself.
inline bool start(HWND owner) {
    using namespace detail;
    if(library) return true;
    wchar_t executable[32768]{};
    const DWORD length=GetModuleFileNameW(nullptr,executable,32768);
    if(length==0 || length>=32768) return false;
    std::wstring path(executable,length);
    const auto slash=path.find_last_of(L'\\');
    if(slash==std::wstring::npos) return false;
    path.resize(slash+1); path+=L"WinSparkle.dll";
    HMODULE module=LoadLibraryExW(path.c_str(),nullptr,LOAD_WITH_ALTERED_SEARCH_PATH);
    if(!module) return false;
    void(__cdecl* init)(){}; void(__cdecl* setAppcast)(const char*){};
    int(__cdecl* setKey)(const char*){}; void(__cdecl* setDetails)(const wchar_t*,const wchar_t*,const wchar_t*){};
    void(__cdecl* setBuild)(const wchar_t*){}; void(__cdecl* setRegistry)(const char*){};
    void(__cdecl* setInterval)(int){}; void(__cdecl* setCanShutdown)(int(__cdecl*)()){};
    void(__cdecl* setShutdown)(void(__cdecl*)()){};
    const bool complete=resolve(module,"win_sparkle_init",init) && resolve(module,"win_sparkle_cleanup",cleanup)
        && resolve(module,"win_sparkle_set_appcast_url",setAppcast) && resolve(module,"win_sparkle_set_eddsa_public_key",setKey)
        && resolve(module,"win_sparkle_set_app_details",setDetails) && resolve(module,"win_sparkle_set_app_build_version",setBuild)
        && resolve(module,"win_sparkle_set_registry_path",setRegistry) && resolve(module,"win_sparkle_set_update_check_interval",setInterval)
        && resolve(module,"win_sparkle_set_automatic_check_for_updates",setAutomatic)
        && resolve(module,"win_sparkle_get_automatic_check_for_updates",getAutomatic)
        && resolve(module,"win_sparkle_set_can_shutdown_callback",setCanShutdown)
        && resolve(module,"win_sparkle_set_shutdown_request_callback",setShutdown)
        && resolve(module,"win_sparkle_check_update_with_ui",checkWithUI);
    if(!complete) { FreeLibrary(module); return false; }
    setRegistry(registryPath);
    // Display version for people; the four-part build version is what the
    // appcast's sparkle:version is compared with.
    setDetails(L"NepType",L"NepType",NEPTYPE_UPDATER_WIDEN(NEPTYPE_DISPLAY_VERSION));
    setBuild(NEPTYPE_UPDATER_WIDEN(NEPTYPE_BUILD_VERSION));
    setAppcast(NEPTYPE_UPDATE_FEED_URL);
    // Without the key WinSparkle would refuse every update; stay off instead.
    if(!setKey(NEPTYPE_UPDATE_PUBLIC_KEY)) { FreeLibrary(module); return false; }
    setInterval(24*60*60);
    // Checks are on unless this Windows account turned them off from the menu.
    // Setting a value also skips WinSparkle's second-launch permission prompt.
    if(!configured()) { setAutomatic(1); deferFirstCheck(); }
    setCanShutdown(canShutdown); setShutdown(requestShutdown);
    window=owner;
    init();
    library=module;
    return true;
}
inline bool available() { return detail::library!=nullptr; }
inline void checkNow() { if(detail::library) detail::checkWithUI(); }
inline bool automaticChecks() { return detail::library && detail::getAutomatic()==1; }
// Stored for this Windows account. Turning checks back on takes effect the
// next time the pad opens; turning them off stops the background checker.
inline void setAutomaticChecks(bool enabled) { if(detail::library) detail::setAutomatic(enabled?1:0); }
inline void stop() {
    // Leave the DLL loaded: the process is about to exit and WinSparkle
    // helper threads may still be finishing.
    if(detail::library) detail::cleanup();
    detail::window=nullptr;
}
#undef NEPTYPE_UPDATER_WIDEN
#undef NEPTYPE_UPDATER_WIDEN2
#else
inline bool start(HWND) { return false; }
inline bool available() { return false; }
inline void checkNow() {}
inline bool automaticChecks() { return false; }
inline void setAutomaticChecks(bool) {}
inline void stop() {}
#endif
}
