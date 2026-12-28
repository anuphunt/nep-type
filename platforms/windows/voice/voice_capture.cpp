#include "voice_capture.h"
#include <audioclient.h>
#include <mmdeviceapi.h>
#include <wrl/client.h>
#include <atomic>
#include <mutex>
#include <new>

namespace neptype::voice {
using Microsoft::WRL::ComPtr;
namespace {
constexpr std::size_t kChunk = kRate / 10;
constexpr DWORD kOpenLimit = 5000;

bool says_deny(HKEY root, const wchar_t* key) {
    wchar_t value[16]{}; DWORD size = sizeof(value);
    return RegGetValueW(root, key, L"Value", RRF_RT_REG_SZ, nullptr, value, &size) == ERROR_SUCCESS && !_wcsicmp(value, L"Deny");
}
Reason reason_for(HRESULT error) {
    switch (error) {
    case HRESULT_FROM_WIN32(ERROR_NOT_FOUND): return Reason::no_microphone;
    case E_ACCESSDENIED: return Reason::access_off;
    case AUDCLNT_E_DEVICE_IN_USE: return Reason::microphone_busy;
    case AUDCLNT_E_SERVICE_NOT_RUNNING: return Reason::no_sound;
    case E_OUTOFMEMORY: return Reason::low_memory;
    case AUDCLNT_E_DEVICE_INVALIDATED: return Reason::device_lost;
    default: return Reason::failed;
    }
}
// Another default microphone, or this one gone.
class Watch final : public IMMNotificationClient {
    std::atomic<ULONG> count_{1};
    const std::wstring device_; const HANDLE changed_;
    HRESULT gone(LPCWSTR id) { if (id && device_ == id) SetEvent(changed_); return S_OK; }
public:
    Watch(std::wstring device, HANDLE changed) : device_(std::move(device)), changed_(changed) {}
    ULONG STDMETHODCALLTYPE AddRef() override { return ++count_; }
    ULONG STDMETHODCALLTYPE Release() override { const auto left = --count_; if (!left) delete this; return left; }
    HRESULT STDMETHODCALLTYPE QueryInterface(REFIID id, void** out) override {
        if (!out) return E_POINTER;
        *out = nullptr;
        if (id != __uuidof(IUnknown) && id != __uuidof(IMMNotificationClient)) return E_NOINTERFACE;
        *out = static_cast<IMMNotificationClient*>(this); AddRef(); return S_OK;
    }
    HRESULT STDMETHODCALLTYPE OnDeviceStateChanged(LPCWSTR id, DWORD state) override { return state == DEVICE_STATE_ACTIVE ? S_OK : gone(id); }
    HRESULT STDMETHODCALLTYPE OnDeviceAdded(LPCWSTR) override { return S_OK; }
    HRESULT STDMETHODCALLTYPE OnDeviceRemoved(LPCWSTR id) override { return gone(id); }
    HRESULT STDMETHODCALLTYPE OnDefaultDeviceChanged(EDataFlow flow, ERole role, LPCWSTR id) override {
        if (flow == eCapture && role == eConsole && (!id || device_ != id)) SetEvent(changed_);
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE OnPropertyValueChanged(LPCWSTR, const PROPERTYKEY) override { return S_OK; }
};
}

bool microphone_denied() {
    constexpr wchar_t all[] = L"Software\\Microsoft\\Windows\\CurrentVersion\\CapabilityAccessManager\\ConsentStore\\microphone";
    constexpr wchar_t desktop[] = L"Software\\Microsoft\\Windows\\CurrentVersion\\CapabilityAccessManager\\ConsentStore\\microphone\\NonPackaged";
    return says_deny(HKEY_CURRENT_USER, all) || says_deny(HKEY_CURRENT_USER, desktop) || says_deny(HKEY_LOCAL_MACHINE, all);
}

struct Microphone::Run {
    Audio audio; std::function<void()> lost;
    Owned opened = make_event(), quit = make_event(), changed = make_event(), packet = make_event(false);
    HRESULT result = E_FAIL;
    std::mutex gate; bool abandoned = false; // nobody waits for it any more
    void give(const std::vector<std::int16_t>& chunk) { std::lock_guard<std::mutex> lock(gate); if (!abandoned) audio(chunk.data(), chunk.size()); }
    ComPtr<IMMDeviceEnumerator> devices; ComPtr<IMMNotificationClient> watch;
    ComPtr<IAudioClient> client; ComPtr<IAudioCaptureClient> capture;

    HRESULT open() {
        if (!quit || !changed || !packet) return E_OUTOFMEMORY;
        HRESULT hr = CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr, CLSCTX_ALL, IID_PPV_ARGS(&devices));
        if (FAILED(hr)) return hr;
        ComPtr<IMMDevice> device;
        if (FAILED(hr = devices->GetDefaultAudioEndpoint(eCapture, eConsole, &device))) return hr;
        LPWSTR id = nullptr;
        if (FAILED(hr = device->GetId(&id))) return hr;
        watch.Attach(new (std::nothrow) Watch(id, changed.get()));
        CoTaskMemFree(id);
        if (!watch) return E_OUTOFMEMORY;
        if (FAILED(hr = devices->RegisterEndpointNotificationCallback(watch.Get()))) { watch.Reset(); return hr; }
        if (FAILED(hr = device->Activate(__uuidof(IAudioClient), CLSCTX_ALL, nullptr, reinterpret_cast<void**>(client.GetAddressOf())))) return hr;
        WAVEFORMATEX format{};
        format.wFormatTag = WAVE_FORMAT_PCM; format.nChannels = 1; format.nSamplesPerSec = kRate;
        format.wBitsPerSample = 16; format.nBlockAlign = 2; format.nAvgBytesPerSec = kRate * 2;
        // Windows converts from whatever the device records. Half a second of room.
        if (FAILED(hr = client->Initialize(AUDCLNT_SHAREMODE_SHARED, AUDCLNT_STREAMFLAGS_EVENTCALLBACK | AUDCLNT_STREAMFLAGS_AUTOCONVERTPCM | AUDCLNT_STREAMFLAGS_SRC_DEFAULT_QUALITY,
                5000000, 0, &format, nullptr))) return hr;
        if (FAILED(hr = client->SetEventHandle(packet.get()))) return hr;
        if (FAILED(hr = client->GetService(IID_PPV_ARGS(&capture)))) return hr;
        return client->Start();
    }
    // False: the microphone is gone.
    bool drain(std::vector<std::int16_t>& chunk) {
        for (;;) {
            BYTE* data = nullptr; UINT32 frames = 0; DWORD flags = 0;
            const auto hr = capture->GetBuffer(&data, &frames, &flags, nullptr, nullptr);
            if (hr == AUDCLNT_S_BUFFER_EMPTY) return true;
            if (FAILED(hr)) return false;
            const auto* samples = reinterpret_cast<const std::int16_t*>(data);
            if (flags & AUDCLNT_BUFFERFLAGS_SILENT) chunk.insert(chunk.end(), frames, 0);
            else chunk.insert(chunk.end(), samples, samples + frames);
            if (FAILED(capture->ReleaseBuffer(frames))) return false;
            if (chunk.size() >= kChunk) { give(chunk); SecureZeroMemory(chunk.data(), chunk.size() * sizeof(chunk[0])); chunk.clear(); }
        }
    }
    void work() {
        const auto com = CoInitializeEx(nullptr, COINIT_MULTITHREADED);
        try { result = open(); } catch (const std::bad_alloc&) { result = E_OUTOFMEMORY; }
        const bool recording = SUCCEEDED(result);
        SetEvent(opened.get());
        if (recording) {
            std::vector<std::int16_t> chunk; chunk.reserve(kChunk * 2);
            bool there = true;
            const HANDLE waits[] = {quit.get(), changed.get(), packet.get()};
            for (;;) {
                const auto wait = WaitForMultipleObjects(3, waits, FALSE, INFINITE);
                if (wait == WAIT_OBJECT_0 + 2) { if ((there = drain(chunk))) continue; }
                else { if (wait != WAIT_OBJECT_0) there = false; drain(chunk); }
                break;
            }
            client->Stop();
            if (!chunk.empty()) { give(chunk); SecureZeroMemory(chunk.data(), chunk.size() * sizeof(chunk[0])); }
            if (!there) { std::lock_guard<std::mutex> lock(gate); if (!abandoned) lost(); }
        }
        if (watch) devices->UnregisterEndpointNotificationCallback(watch.Get());
        capture.Reset(); client.Reset(); watch.Reset(); devices.Reset();
        if (SUCCEEDED(com)) CoUninitialize();
    }
};

Reason Microphone::start(Audio audio, std::function<void()> lost, std::int32_t& code) {
    stop();
    if (microphone_denied()) return Reason::access_off;
    auto run = std::make_shared<Run>();
    if (!run->opened) return Reason::low_memory;
    run->audio = std::move(audio); run->lost = std::move(lost);
    std::thread thread([run] { run->work(); });
    if (WaitForSingleObject(run->opened.get(), kOpenLimit) != WAIT_OBJECT_0) {
        // A driver that does not answer. If it opens after all, it closes again at once.
        { std::lock_guard<std::mutex> lock(run->gate); run->abandoned = true; }
        SetEvent(run->quit.get()); thread.detach();
        return Reason::no_sound;
    }
    if (FAILED(run->result)) {
        const auto reason = reason_for(run->result);
        if (reason == Reason::failed) code = run->result;
        thread.join();
        return reason;
    }
    run_ = std::move(run); thread_ = std::move(thread);
    return Reason::none;
}
void Microphone::stop() {
    if (!run_) return;
    SetEvent(run_->quit.get()); thread_.join(); run_.reset();
}
}
