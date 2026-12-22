#include "windows_support.h"
#include "profile_icon.h"
#include <oleauto.h>
#include <iterator>
#include <vector>

namespace {
using namespace neptype::tsf;
constexpr wchar_t clsid_path[]=L"SOFTWARE\\Classes\\CLSID\\{B6A68F96-5819-4B7F-8569-A11590D12001}";
// The 64-bit keyboard registers for 64-bit apps, the 32-bit one (NepTypeTsf32.dll) for 32-bit apps.
constexpr REGSAM registry_view=sizeof(void*)==8?KEY_WOW64_64KEY:KEY_WOW64_32KEY;
struct Failure { HRESULT value; };
void check(HRESULT value) { if(FAILED(value)) throw Failure{value}; }
bool contains(IEnumGUID* values,REFGUID wanted) {
    GUID value{}; ULONG count=0;
    while(values->Next(1,&value,&count)==S_OK && count==1) if(value==wanted) return true;
    return false;
}
bool service_exists(ITfInputProcessorProfiles* profiles) {
    ComPtr<IEnumGUID> values; check(profiles->EnumInputProcessorInfo(values.put()));
    return contains(values.get(),service_id);
}
bool category_exists(ITfCategoryMgr* manager) {
    ComPtr<IEnumGUID> values; check(manager->EnumItemsInCategory(GUID_TFCAT_TIP_KEYBOARD,values.put()));
    return contains(values.get(),service_id);
}
struct Value { bool exists=false; DWORD type=0; std::vector<BYTE> bytes; };
Value read_value(const wchar_t* path,const wchar_t* name) {
    HKEY key=nullptr;
    auto error=RegOpenKeyExW(HKEY_LOCAL_MACHINE,path,0,KEY_READ|registry_view,&key);
    if(error==ERROR_FILE_NOT_FOUND) return {};
    check(HRESULT_FROM_WIN32(error));
    Value value; DWORD size=0;
    error=RegQueryValueExW(key,name,nullptr,&value.type,nullptr,&size);
    if(error==ERROR_FILE_NOT_FOUND) { RegCloseKey(key); return value; }
    if(error!=ERROR_SUCCESS || size>131072) { RegCloseKey(key); throw Failure{E_FAIL}; }
    value.bytes.resize(size); value.exists=true;
    error=RegQueryValueExW(key,name,nullptr,&value.type,value.bytes.data(),&size);
    RegCloseKey(key); check(HRESULT_FROM_WIN32(error)); return value;
}
void restore_value(const std::wstring& path,const wchar_t* name,const Value& value) {
    HKEY key=nullptr;
    if(RegCreateKeyExW(HKEY_LOCAL_MACHINE,path.c_str(),0,nullptr,0,KEY_WRITE|registry_view,nullptr,&key,nullptr)!=ERROR_SUCCESS) return;
    if(value.exists) RegSetValueExW(key,name,0,value.type,value.bytes.data(),static_cast<DWORD>(value.bytes.size()));
    else RegDeleteValueW(key,name);
    RegCloseKey(key);
}
struct RegistryChange {
    std::wstring server=std::wstring(clsid_path)+L"\\InprocServer32";
    Value title=read_value(clsid_path,nullptr), path=read_value(server.c_str(),nullptr), threading=read_value(server.c_str(),L"ThreadingModel");
    bool existed=false,changed=false,committed=false;
    RegistryChange() {
        HKEY key=nullptr;
        const auto error=RegOpenKeyExW(HKEY_LOCAL_MACHINE,clsid_path,0,KEY_READ|registry_view,&key);
        if(error==ERROR_SUCCESS) { existed=true; RegCloseKey(key); }
        else if(error!=ERROR_FILE_NOT_FOUND) check(HRESULT_FROM_WIN32(error));
    }
    void set(const std::wstring& target,const wchar_t* name,const std::wstring& value) {
        changed=true; HKEY key=nullptr;
        check(HRESULT_FROM_WIN32(RegCreateKeyExW(HKEY_LOCAL_MACHINE,target.c_str(),0,nullptr,0,KEY_WRITE|registry_view,nullptr,&key,nullptr)));
        const auto error=RegSetValueExW(key,name,0,REG_SZ,reinterpret_cast<const BYTE*>(value.c_str()),static_cast<DWORD>((value.size()+1)*sizeof(wchar_t)));
        RegCloseKey(key); check(HRESULT_FROM_WIN32(error));
    }
    ~RegistryChange() {
        if(!changed || committed) return;
        if(!existed) RegDeleteTreeW(HKEY_LOCAL_MACHINE,clsid_path);
        else { restore_value(clsid_path,nullptr,title); restore_value(server,nullptr,path); restore_value(server,L"ThreadingModel",threading); }
    }
};
HRESULT remove_registration() {
    try {
        ComPtr<ITfInputProcessorProfiles> profiles; ComPtr<ITfCategoryMgr> categories;
        check(CoCreateInstance(CLSID_TF_InputProcessorProfiles,nullptr,CLSCTX_INPROC_SERVER,IID_ITfInputProcessorProfiles,reinterpret_cast<void**>(profiles.put())));
        check(CoCreateInstance(CLSID_TF_CategoryMgr,nullptr,CLSCTX_INPROC_SERVER,IID_ITfCategoryMgr,reinterpret_cast<void**>(categories.put())));
        if(category_exists(categories.get())) check(categories->UnregisterCategory(service_id,GUID_TFCAT_TIP_KEYBOARD,service_id));
        if(service_exists(profiles.get())) check(profiles->Unregister(service_id));
        const auto error=RegDeleteTreeW(HKEY_LOCAL_MACHINE,clsid_path);
        if(error!=ERROR_SUCCESS && error!=ERROR_FILE_NOT_FOUND) check(HRESULT_FROM_WIN32(error));
        return S_OK;
    } catch(const Failure& error) { return error.value; } catch(...) { return E_FAIL; }
}
}

namespace neptype::tsf {
namespace {
std::wstring language_profile_key() {
    wchar_t lang[16]{};
    swprintf_s(lang, L"0x%08x", static_cast<unsigned>(language));
    wchar_t service[64]{}, profile[64]{};
    if (!StringFromGUID2(service_id, service, 64) || !StringFromGUID2(profile_id, profile, 64)) return {};
    return std::wstring(L"SOFTWARE\\Microsoft\\CTF\\TIP\\") + service +
        L"\\LanguageProfile\\" + lang + L"\\" + profile;
}
}
ULONG language_profile_icon_index_for(const std::wstring& icon_file) {
    const auto module = LoadLibraryExW(icon_file.c_str(), nullptr,
        LOAD_LIBRARY_AS_DATAFILE | LOAD_LIBRARY_AS_IMAGE_RESOURCE);
    if (!module) return 0;
    const bool glyph = FindResourceW(module, MAKEINTRESOURCEW(language_profile_icon_resource), RT_GROUP_ICON) != nullptr;
    FreeLibrary(module);
    return glyph ? language_profile_icon_index : 0;
}
HRESULT update_language_profile_icon(const std::wstring& icon_file) {
    const auto key = language_profile_key();
    if (key.empty()) return E_FAIL;
    const ULONG icon_index = language_profile_icon_index_for(icon_file);
    HKEY handle = nullptr;
    auto error = RegOpenKeyExW(HKEY_LOCAL_MACHINE, key.c_str(), 0, KEY_SET_VALUE | KEY_WOW64_64KEY, &handle);
    if (error != ERROR_SUCCESS) return HRESULT_FROM_WIN32(error);
    error = RegSetValueExW(handle, L"IconFile", 0, REG_SZ,
        reinterpret_cast<const BYTE*>(icon_file.c_str()),
        static_cast<DWORD>((icon_file.size() + 1) * sizeof(wchar_t)));
    if (error == ERROR_SUCCESS) {
        error = RegSetValueExW(handle, L"IconIndex", 0, REG_DWORD,
            reinterpret_cast<const BYTE*>(&icon_index), sizeof(icon_index));
    }
    RegCloseKey(handle);
    return error == ERROR_SUCCESS ? S_OK : HRESULT_FROM_WIN32(error);
}
}

extern "C" HRESULT __stdcall DllRegisterServer() {
    using namespace neptype::tsf;
    const auto initialized=CoInitializeEx(nullptr,COINIT_APARTMENTTHREADED);
    if(FAILED(initialized) && initialized!=RPC_E_CHANGED_MODE) return initialized;
    HRESULT result=E_FAIL;
    ComPtr<ITfInputProcessorProfiles> profiles; ComPtr<ITfCategoryMgr> categories;
    bool added_service=false,added_profile=false,added_category=false,icon_changed=false;
    std::wstring icon_key; Value icon_file,icon_index;
    try {
        RegistryChange registry; const auto path=module_path();
        registry.set(clsid_path,nullptr,L"NepType Nepali Keyboard");
        registry.set(registry.server,L"ThreadingModel",L"Apartment");
        if(!registry.path.exists) registry.set(registry.server,nullptr,path);
        check(CoCreateInstance(CLSID_TF_InputProcessorProfiles,nullptr,CLSCTX_INPROC_SERVER,IID_ITfInputProcessorProfiles,reinterpret_cast<void**>(profiles.put())));
        check(CoCreateInstance(CLSID_TF_CategoryMgr,nullptr,CLSCTX_INPROC_SERVER,IID_ITfCategoryMgr,reinterpret_cast<void**>(categories.put())));
        if(!service_exists(profiles.get())) { check(profiles->Register(service_id)); added_service=true; }
        BSTR description=nullptr;
        const auto found=profiles->GetLanguageProfileDescription(service_id,language,profile_id,&description);
        const bool present=found==S_OK && description; SysFreeString(description);
        if(!present) {
            if(FAILED(found) && found!=E_FAIL && found!=E_INVALIDARG) check(found);
            constexpr wchar_t name[]=L"NepType Nepali Keyboard";
            check(profiles->AddLanguageProfile(service_id,language,profile_id,name,static_cast<ULONG>(std::size(name)-1),path.c_str(),static_cast<ULONG>(path.size()),language_profile_icon_index));
            added_profile=true;
        } else if (sizeof(void*) == 8) {
            // Keep an existing profile's icon current across upgrades; the 32-bit
            // registration must not replace the 64-bit DLL's icon path. The old
            // values come back if a later step fails.
            icon_key=language_profile_key();
            if(icon_key.empty()) check(E_FAIL);
            icon_file=read_value(icon_key.c_str(),L"IconFile"); icon_index=read_value(icon_key.c_str(),L"IconIndex");
            const auto updated=update_language_profile_icon(path);
            icon_changed=updated!=HRESULT_FROM_WIN32(ERROR_FILE_NOT_FOUND);
            check(updated);
        }
        if(!category_exists(categories.get())) { check(categories->RegisterCategory(service_id,GUID_TFCAT_TIP_KEYBOARD,service_id)); added_category=true; }
        // Keep existing profiles and every user's enabled state. During an
        // upgrade the old COM path remains until all metadata is ready. Old
        // version folders are retained for modules that apps still have loaded.
        registry.set(registry.server,nullptr,path);
        registry.committed=true; result=S_OK;
    } catch(const Failure& error) { result=error.value; } catch(...) { result=E_FAIL; }
    if(FAILED(result)) {
        if(icon_changed) { restore_value(icon_key,L"IconFile",icon_file); restore_value(icon_key,L"IconIndex",icon_index); }
        if(added_category && categories) categories->UnregisterCategory(service_id,GUID_TFCAT_TIP_KEYBOARD,service_id);
        if(added_profile && profiles) profiles->RemoveLanguageProfile(service_id,language,profile_id);
        if(added_service && profiles) profiles->Unregister(service_id);
    }
    categories.reset(); profiles.reset();
    if(SUCCEEDED(initialized)) CoUninitialize();
    return result;
}
extern "C" HRESULT __stdcall DllUnregisterServer() {
    const auto initialized=CoInitializeEx(nullptr,COINIT_APARTMENTTHREADED);
    if(FAILED(initialized) && initialized!=RPC_E_CHANGED_MODE) return initialized;
    const auto result=remove_registration();
    if(SUCCEEDED(initialized)) CoUninitialize();
    return result;
}
