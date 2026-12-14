#pragma once

#include <cstdint>
#include <cstddef>
#include <vector>
#include <mutex>
#include <atomic>
#include <functional>

#ifdef _WIN32
    #include <windows.h>
    #include <mfapi.h>
    #include <mfidl.h>
    #include <mftransform.h>
    #include <mferror.h>
    #include <d3d11.h>
    #include <dxgi.h>
#endif

class HEVCDecoder
{
public:
    using FrameDecodedCallback = std::function<void(uint32_t width, uint32_t height)>;

    HEVCDecoder();
    ~HEVCDecoder();

    bool initialize(uint32_t initialWidth = 1920, uint32_t initialHeight = 1080);
    void teardown();

    bool decodeNALUnit(const uint8_t* data, size_t size, bool isKeyframe);

    bool copyLatestFrame(
        uint8_t* destBuffer,
        uint32_t bufferSize,
        uint32_t* outWidth,
        uint32_t* outHeight
    );
    bool isNewFrameAvailable() const;

    void setFrameDecodedCallback(FrameDecodedCallback callback);

private:
    void convertNV12ToBGRA(
        const uint8_t* yPlane,
        const uint8_t* uvPlane,
        uint8_t* bgraDest,
        uint32_t width,
        uint32_t height,
        uint32_t yPitch,
        uint32_t uvPitch
    );

    std::atomic<bool> m_isInitialized;
    std::atomic<bool> m_hasNewFrame;
    uint32_t m_width;
    uint32_t m_height;

    FrameDecodedCallback m_frameCallback;
    mutable std::mutex m_frameMutex;

    std::vector<uint8_t> m_frontBuffer;
    std::vector<uint8_t> m_backBuffer;

#ifdef _WIN32
    IMFTransform* m_pDecoderMFT;
    DWORD m_inputStreamId;
    DWORD m_outputStreamId;
    ID3D11Device* m_pD3D11Device;
    ID3D11DeviceContext* m_pD3D11Context;
    IMFDXGIDeviceManager* m_pDXGIManager;
    UINT m_dxgiResetToken;
#endif
};

