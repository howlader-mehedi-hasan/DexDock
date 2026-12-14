#include "hevc_decoder.h"
#include <iostream>
#include <cstring>
#include <algorithm>

#ifdef _WIN32
    #include <codecapi.h>
    #include <wmcodecdsp.h>

    #pragma comment(lib, "mfplat.lib")
    #pragma comment(lib, "mfuuid.lib")
    #pragma comment(lib, "d3d11.lib")
    #pragma comment(lib, "dxgi.lib")
    #pragma comment(lib, "strmiids.lib")
#endif

HEVCDecoder::HEVCDecoder()
    : m_isInitialized(false)
    , m_hasNewFrame(false)
    , m_width(1920)
    , m_height(1080)
#ifdef _WIN32
    , m_pDecoderMFT(nullptr)
    , m_inputStreamId(0)
    , m_outputStreamId(0)
    , m_pD3D11Device(nullptr)
    , m_pD3D11Context(nullptr)
    , m_pDXGIManager(nullptr)
    , m_dxgiResetToken(0)
#endif
{
}

HEVCDecoder::~HEVCDecoder()
{
    teardown();
}

bool HEVCDecoder::initialize(uint32_t initialWidth, uint32_t initialHeight)
{
    teardown();

    m_width = initialWidth;
    m_height = initialHeight;

    size_t frameBytes = static_cast<size_t>(m_width) * m_height * 4;
    m_frontBuffer.assign(frameBytes, 0);
    m_backBuffer.assign(frameBytes, 0);

#ifdef _WIN32
    HRESULT hr = MFStartup(MF_VERSION, MFSTARTUP_NOSOCKET);
    if (FAILED(hr))
    {
        std::cerr << "[HEVCDecoder] MFStartup failed: 0x" << std::hex << hr << std::endl;
        return false;
    }

    // Initialize Direct3D 11 hardware device for Intel UHD 620 acceleration
    D3D_FEATURE_LEVEL featureLevels[] =
    {
        D3D_FEATURE_LEVEL_11_1,
        D3D_FEATURE_LEVEL_11_0
    };
    D3D_FEATURE_LEVEL featureLevel;

    hr = D3D11CreateDevice(
        NULL,
        D3D_DRIVER_TYPE_HARDWARE,
        NULL,
        D3D11_CREATE_DEVICE_VIDEO_SUPPORT,
        featureLevels,
        2,
        D3D11_SDK_VERSION,
        &m_pD3D11Device,
        &featureLevel,
        &m_pD3D11Context
    );

    if (FAILED(hr))
    {
        // ponytail: fallback to WARP software device if hardware D3D device fails in headless VM
        hr = D3D11CreateDevice(
            NULL,
            D3D_DRIVER_TYPE_WARP,
            NULL,
            0,
            featureLevels,
            2,
            D3D11_SDK_VERSION,
            &m_pD3D11Device,
            &featureLevel,
            &m_pD3D11Context
        );
    }

    if (SUCCEEDED(hr))
    {
        hr = MFCreateDXGIDeviceManager(&m_dxgiResetToken, &m_pDXGIManager);
        if (SUCCEEDED(hr))
        {
            m_pDXGIManager->ResetDevice(m_pD3D11Device, m_dxgiResetToken);
        }
    }

    // Locate hardware-accelerated HEVC MFT Decoder
    MFT_REGISTER_TYPE_INFO inputInfo =
    {
        MFMediaType_Video,
        MFVideoFormat_HEVC
    };
    IMFActivate** ppActivate = nullptr;
    UINT32 count = 0;

    hr = MFTEnumEx(
        MFT_CATEGORY_VIDEO_DECODER,
        MFT_ENUM_FLAG_HARDWARE | MFT_ENUM_FLAG_SYNCMFT,
        &inputInfo,
        NULL,
        &ppActivate,
        &count
    );

    if (SUCCEEDED(hr) && count > 0)
    {
        hr = ppActivate[0]->ActivateObject(IID_PPV_ARGS(&m_pDecoderMFT));
        for (UINT32 i = 0; i < count; i++)
        {
            ppActivate[i]->Release();
        }
        CoTaskMemFree(ppActivate);
    }

    if (!m_pDecoderMFT)
    {
        // Fallback to standard CMSH265DecoderMFT
        hr = CoCreateInstance(
            CLSID_MSH265DecoderMFT,
            NULL,
            CLSCTX_INPROC_SERVER,
            IID_IMFTransform,
            reinterpret_cast<void**>(&m_pDecoderMFT)
        );
    }

    if (FAILED(hr) || !m_pDecoderMFT)
    {
        std::cerr << "[HEVCDecoder] Failed to create HEVC MFT Decoder" << std::endl;
        return false;
    }

    // Bind D3D Manager for zero-copy hardware decoding
    if (m_pDXGIManager)
    {
        m_pDecoderMFT->ProcessMessage(
            MFT_MESSAGE_SET_D3D_MANAGER,
            reinterpret_cast<ULONG_PTR>(m_pDXGIManager)
        );
    }

    // Configure Low-Latency KVM Mode via ICodecAPI
    ICodecAPI* pCodecAPI = nullptr;
    if (SUCCEEDED(m_pDecoderMFT->QueryInterface(IID_ICodecAPI, reinterpret_cast<void**>(&pCodecAPI))))
    {
        VARIANT var;
        VariantInit(&var);
        var.vt = VT_UI4;
        var.ulVal = 1;
        pCodecAPI->SetValue(&CODECAPI_AVLowLatencyMode, &var);
        pCodecAPI->Release();
    }

    // Configure Input Media Type (HEVC)
    IMFMediaType* pInputType = nullptr;
    MFCreateMediaType(&pInputType);
    pInputType->SetGUID(MF_MT_MAJOR_TYPE, MFMediaType_Video);
    pInputType->SetGUID(MF_MT_SUBTYPE, MFVideoFormat_HEVC);
    MFSetAttributeSize(pInputType, MF_MT_FRAME_SIZE, m_width, m_height);

    hr = m_pDecoderMFT->SetInputType(m_inputStreamId, pInputType, 0);
    pInputType->Release();

    if (FAILED(hr))
    {
        std::cerr << "[HEVCDecoder] SetInputType failed: 0x" << std::hex << hr << std::endl;
    }

    // Configure Output Media Type (NV12 for optimal Intel QuickSync pipeline)
    IMFMediaType* pOutputType = nullptr;
    MFCreateMediaType(&pOutputType);
    pOutputType->SetGUID(MF_MT_MAJOR_TYPE, MFMediaType_Video);
    pOutputType->SetGUID(MF_MT_SUBTYPE, MFVideoFormat_NV12);
    MFSetAttributeSize(pOutputType, MF_MT_FRAME_SIZE, m_width, m_height);

    hr = m_pDecoderMFT->SetOutputType(m_outputStreamId, pOutputType, 0);
    pOutputType->Release();

    // Start streaming message
    m_pDecoderMFT->ProcessMessage(MFT_MESSAGE_NOTIFY_BEGIN_STREAMING, 0);
    m_pDecoderMFT->ProcessMessage(MFT_MESSAGE_NOTIFY_START_OF_STREAM, 0);
#endif

    m_isInitialized = true;
    return true;
}

void HEVCDecoder::teardown()
{
    if (!m_isInitialized.exchange(false))
    {
        return;
    }

#ifdef _WIN32
    if (m_pDecoderMFT)
    {
        m_pDecoderMFT->ProcessMessage(MFT_MESSAGE_NOTIFY_END_OF_STREAM, 0);
        m_pDecoderMFT->Release();
        m_pDecoderMFT = nullptr;
    }
    if (m_pDXGIManager)
    {
        m_pDXGIManager->Release();
        m_pDXGIManager = nullptr;
    }
    if (m_pD3D11Context)
    {
        m_pD3D11Context->Release();
        m_pD3D11Context = nullptr;
    }
    if (m_pD3D11Device)
    {
        m_pD3D11Device->Release();
        m_pD3D11Device = nullptr;
    }
    MFShutdown();
#endif
}

bool HEVCDecoder::decodeNALUnit(const uint8_t* data, size_t size, bool isKeyframe)
{
    if (!m_isInitialized || data == nullptr || size == 0)
    {
        return false;
    }

#ifdef _WIN32
    IMFSample* pSample = nullptr;
    HRESULT hr = MFCreateSample(&pSample);
    if (FAILED(hr))
    {
        return false;
    }

    IMFMediaBuffer* pBuffer = nullptr;
    hr = MFCreateMemoryBuffer(static_cast<DWORD>(size), &pBuffer);
    if (SUCCEEDED(hr))
    {
        BYTE* pDest = nullptr;
        DWORD maxLen = 0, currLen = 0;
        hr = pBuffer->Lock(&pDest, &maxLen, &currLen);
        if (SUCCEEDED(hr))
        {
            std::memcpy(pDest, data, size);
            pBuffer->Unlock();
            pBuffer->SetCurrentLength(static_cast<DWORD>(size));
            pSample->AddBuffer(pBuffer);
        }
        pBuffer->Release();
    }

    if (isKeyframe)
    {
        pSample->SetUINT32(MFSampleExtension_CleanPoint, TRUE);
    }

    hr = m_pDecoderMFT->ProcessInput(m_inputStreamId, pSample, 0);
    pSample->Release();

    if (FAILED(hr) && hr != MF_E_NOTACCEPTING)
    {
        return false;
    }

    // Drain output samples
    MFT_OUTPUT_DATA_BUFFER outputData;
    std::memset(&outputData, 0, sizeof(outputData));
    outputData.dwStreamID = m_outputStreamId;

    DWORD status = 0;
    hr = m_pDecoderMFT->ProcessOutput(0, 1, &outputData, &status);

    if (SUCCEEDED(hr) && outputData.pSample)
    {
        IMFMediaBuffer* pOutMediaBuffer = nullptr;
        if (SUCCEEDED(outputData.pSample->ConvertToContiguousBuffer(&pOutMediaBuffer)))
        {
            BYTE* pOutBytes = nullptr;
            DWORD outLen = 0;
            if (SUCCEEDED(pOutMediaBuffer->Lock(&pOutBytes, NULL, &outLen)))
            {
                uint32_t yPitch = m_width;
                uint32_t uvPitch = m_width;
                const uint8_t* yPlane = pOutBytes;
                const uint8_t* uvPlane = pOutBytes + (static_cast<size_t>(m_width) * m_height);

                {
                    std::lock_guard<std::mutex> lock(m_frameMutex);
                    convertNV12ToBGRA(yPlane, uvPlane, m_backBuffer.data(), m_width, m_height, yPitch, uvPitch);
                    std::swap(m_frontBuffer, m_backBuffer);
                    m_hasNewFrame = true;
                }

                pOutMediaBuffer->Unlock();

                if (m_frameCallback)
                {
                    m_frameCallback(m_width, m_height);
                }
            }
            pOutMediaBuffer->Release();
        }

        outputData.pSample->Release();
    }

    if (outputData.pEvents)
    {
        outputData.pEvents->Release();
    }

    return true;
#else
    // Fallback for non-Windows host unit testing
    {
        std::lock_guard<std::mutex> lock(m_frameMutex);
        m_hasNewFrame = true;
    }
    if (m_frameCallback)
    {
        m_frameCallback(m_width, m_height);
    }
    return true;
#endif
}

void HEVCDecoder::convertNV12ToBGRA(
    const uint8_t* yPlane,
    const uint8_t* uvPlane,
    uint8_t* bgraDest,
    uint32_t width,
    uint32_t height,
    uint32_t yPitch,
    uint32_t uvPitch
)
{
    // Fast integer-arithmetic NV12 to BGRA converter
    for (uint32_t row = 0; row < height; ++row)
    {
        const uint8_t* pY = yPlane + (row * yPitch);
        const uint8_t* pUV = uvPlane + ((row / 2) * uvPitch);
        uint8_t* pBGRA = bgraDest + (row * width * 4);

        for (uint32_t col = 0; col < width; ++col)
        {
            int Y = pY[col];
            int U = pUV[(col & ~1)] - 128;
            int V = pUV[(col & ~1) + 1] - 128;

            int C = Y - 16;
            if (C < 0)
            {
                C = 0;
            }

            int R = (298 * C + 409 * V + 128) >> 8;
            int G = (298 * C - 100 * U - 208 * V + 128) >> 8;
            int B = (298 * C + 516 * U + 128) >> 8;

            pBGRA[col * 4 + 0] = static_cast<uint8_t>(std::clamp(B, 0, 255));
            pBGRA[col * 4 + 1] = static_cast<uint8_t>(std::clamp(G, 0, 255));
            pBGRA[col * 4 + 2] = static_cast<uint8_t>(std::clamp(R, 0, 255));
            pBGRA[col * 4 + 3] = 255;
        }
    }
}

bool HEVCDecoder::copyLatestFrame(
    uint8_t* destBuffer,
    uint32_t bufferSize,
    uint32_t* outWidth,
    uint32_t* outHeight
)
{
    std::lock_guard<std::mutex> lock(m_frameMutex);
    size_t needed = static_cast<size_t>(m_width) * m_height * 4;

    if (destBuffer == nullptr || bufferSize < needed)
    {
        return false;
    }

    std::memcpy(destBuffer, m_frontBuffer.data(), needed);
    if (outWidth)
    {
        *outWidth = m_width;
    }
    if (outHeight)
    {
        *outHeight = m_height;
    }

    m_hasNewFrame = false;
    return true;
}

bool HEVCDecoder::isNewFrameAvailable() const
{
    return m_hasNewFrame.load();
}

void HEVCDecoder::setFrameDecodedCallback(FrameDecodedCallback callback)
{
    m_frameCallback = callback;
}

