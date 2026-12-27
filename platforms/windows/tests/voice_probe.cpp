// Temporary: what GitHub's Windows machine is. Removed with .github/workflows/windows-voice-probe.yml.
#include "medium_process.h"
#include "../include/voice_cpu.h"
#include <mmdeviceapi.h>
#include <iostream>
int wmain(int argc, wchar_t** argv) {
    DWORD session = 0; ProcessIdToSessionId(GetCurrentProcessId(), &session);
    std::cout << "integrity " << std::hex << neptype::test::own_integrity() << std::dec << ", session " << session
              << ", voice processor " << neptype::voice::processor_supported() << ", AVX2 " << IsProcessorFeaturePresent(40)
              << ", AVX-512F " << IsProcessorFeaturePresent(41) << std::endl;
    if (argc > 1) return 0;
    CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
    IMMDeviceEnumerator* devices = nullptr;
    auto hr = CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr, CLSCTX_ALL, IID_PPV_ARGS(&devices));
    std::cout << "device list " << std::hex << hr;
    if (SUCCEEDED(hr)) {
        IMMDeviceCollection* all = nullptr; UINT count = 0;
        if (SUCCEEDED(devices->EnumAudioEndpoints(eCapture, DEVICE_STATEMASK_ALL, &all))) all->GetCount(&count);
        IMMDevice* device = nullptr; hr = devices->GetDefaultAudioEndpoint(eCapture, eConsole, &device);
        std::cout << ", microphones " << std::dec << count << ", default " << std::hex << hr;
    }
    std::cout << std::dec << std::endl;
    try {
        for (const auto level : {L"S-1-16-8192", L"S-1-16-4096"})
            std::cout << "child ended " << neptype::test::start_as(level, L"\"" + std::wstring(argv[0]) + L"\" child").wait(10000) << std::endl;
    } catch (const std::exception& error) { std::cout << error.what() << std::endl; }
    return 0;
}
