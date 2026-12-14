#define DEXDOCK_NATIVE_EXPORTS
#include "dexdock_native.h"
#include "usb_network_manager.h"
#include "hevc_decoder.h"
#include "dexdock_texture.h"

#include <memory>
#include <mutex>
#include <cstring>
#include <iostream>

static std::unique_ptr<USBNetworkManager> g_networkManager;
static std::unique_ptr<HEVCDecoder> g_decoder;
static DexDockCalibration g_calibration =
{
    1.0f, 1.0f, 0.0f, 0.0f
};
static std::mutex g_apiMutex;

bool DexDock_Init()
{
    std::lock_guard<std::mutex> lock(g_apiMutex);

    if (!g_decoder)
    {
        g_decoder = std::make_unique<HEVCDecoder>();
        if (!g_decoder->initialize(1920, 1080))
        {
            std::cerr << "[DexDockNative] Warning: Hardware HEVC decoder failed to initialize" << std::endl;
        }

        g_decoder->setFrameDecodedCallback([](uint32_t width, uint32_t height)
        {
            uint32_t outW = width;
            uint32_t outH = height;
            std::vector<uint8_t> tempBuffer(static_cast<size_t>(width) * height * 4);
            if (g_decoder->copyLatestFrame(tempBuffer.data(), static_cast<uint32_t>(tempBuffer.size()), &outW, &outH))
            {
                DexDockTexture::getInstance().updateFrame(tempBuffer.data(), outW, outH);
            }
        });
    }

    if (!g_networkManager)
    {
        g_networkManager = std::make_unique<USBNetworkManager>();
        g_networkManager->setFrameReadyCallback([](
            uint32_t frameId,
            bool isKeyframe,
            const uint8_t* data,
            size_t size
        )
        {
            if (g_decoder)
            {
                g_decoder->decodeNALUnit(data, size, isKeyframe);
            }
        });
    }

    return true;
}

void DexDock_Shutdown()
{
    std::lock_guard<std::mutex> lock(g_apiMutex);

    if (g_networkManager)
    {
        g_networkManager->stop();
        g_networkManager.reset();
    }

    if (g_decoder)
    {
        g_decoder->teardown();
        g_decoder.reset();
    }
}

bool DexDock_StartUSB(const char* preferredSubnet, uint16_t udpPort, uint16_t tcpPort)
{
    std::lock_guard<std::mutex> lock(g_apiMutex);
    if (!g_networkManager)
    {
        if (!DexDock_Init())
        {
            return false;
        }
    }

    std::string subnet = preferredSubnet ? preferredSubnet : "";
    return g_networkManager->start(subnet, udpPort, tcpPort);
}

void DexDock_StopUSB()
{
    std::lock_guard<std::mutex> lock(g_apiMutex);
    if (g_networkManager)
    {
        g_networkManager->stop();
    }
}

int32_t DexDock_GetConnectionState()
{
    std::lock_guard<std::mutex> lock(g_apiMutex);
    if (!g_networkManager)
    {
        return DEXDOCK_STATE_DISCONNECTED;
    }
    return static_cast<int32_t>(g_networkManager->getConnectionState());
}

void DexDock_GetDetectedUSBIP(char* outBuffer, uint32_t bufferLength)
{
    std::lock_guard<std::mutex> lock(g_apiMutex);
    if (!outBuffer || bufferLength == 0)
    {
        return;
    }

    std::string ip = g_networkManager ? g_networkManager->getLocalUSBIP() : "";
    strncpy(outBuffer, ip.c_str(), bufferLength - 1);
    outBuffer[bufferLength - 1] = '\0';
}

void DexDock_GetDetectedMacIP(char* outBuffer, uint32_t bufferLength)
{
    std::lock_guard<std::mutex> lock(g_apiMutex);
    if (!outBuffer || bufferLength == 0)
    {
        return;
    }

    std::string ip = g_networkManager ? g_networkManager->getMacIP() : "";
    strncpy(outBuffer, ip.c_str(), bufferLength - 1);
    outBuffer[bufferLength - 1] = '\0';
}

void DexDock_GetTelemetry(DexDockTelemetry* outTelemetry)
{
    if (!outTelemetry)
    {
        return;
    }

    std::lock_guard<std::mutex> lock(g_apiMutex);
    if (g_networkManager)
    {
        g_networkManager->getTelemetry(*outTelemetry);
    }
    else
    {
        std::memset(outTelemetry, 0, sizeof(DexDockTelemetry));
    }
}

bool DexDock_SendInputCommand(const char* commandString)
{
    if (!commandString)
    {
        return false;
    }

    std::lock_guard<std::mutex> lock(g_apiMutex);
    if (g_networkManager)
    {
        return g_networkManager->sendControlCommand(commandString);
    }
    return false;
}

void DexDock_SetCalibration(float scaleX, float scaleY, float offsetX, float offsetY)
{
    std::lock_guard<std::mutex> lock(g_apiMutex);
    g_calibration.scaleX = scaleX;
    g_calibration.scaleY = scaleY;
    g_calibration.offsetX = offsetX;
    g_calibration.offsetY = offsetY;
}

void DexDock_GetCalibration(DexDockCalibration* outCalibration)
{
    if (!outCalibration)
    {
        return;
    }
    std::lock_guard<std::mutex> lock(g_apiMutex);
    *outCalibration = g_calibration;
}

bool DexDock_IsNewFrameAvailable()
{
    std::lock_guard<std::mutex> lock(g_apiMutex);
    if (g_decoder)
    {
        return g_decoder->isNewFrameAvailable();
    }
    return false;
}

bool DexDock_CopyLatestFrame(
    uint8_t* destBuffer,
    uint32_t bufferSize,
    uint32_t* outWidth,
    uint32_t* outHeight
)
{
    std::lock_guard<std::mutex> lock(g_apiMutex);
    if (g_decoder)
    {
        return g_decoder->copyLatestFrame(destBuffer, bufferSize, outWidth, outHeight);
    }
    return false;
}

