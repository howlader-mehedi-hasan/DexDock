#pragma once

#include <cstdint>
#include <cstddef>

#ifdef _WIN32
    #ifdef DEXDOCK_NATIVE_EXPORTS
        #define DEXDOCK_API __declspec(dllexport)
    #else
        #define DEXDOCK_API __declspec(dllimport)
    #endif
#else
    #define DEXDOCK_API
#endif

#ifdef __cplusplus
extern "C"
{
#endif

#pragma pack(push, 1)
struct DexDockPacketHeader
{
    uint8_t magic;         // 0xDD ('D'ex'D'ock)
    uint8_t flags;         // bit 0: isKeyframe, bit 1: firstChunk, bit 2: lastChunk
    uint16_t reserved;     // alignment / future extension
    uint32_t frameId;      // Monotonically increasing frame counter
    uint16_t chunkIndex;   // Current chunk (0-indexed)
    uint16_t totalChunks;  // Total chunks for this frame
    uint16_t payloadSize;  // Payload byte length in this packet
};
#pragma pack(pop)

enum DexDockConnectionState
{
    DEXDOCK_STATE_DISCONNECTED = 0,
    DEXDOCK_STATE_SCANNING_USB = 1,
    DEXDOCK_STATE_CONNECTED = 2,
    DEXDOCK_STATE_ERROR = 3
};

struct DexDockTelemetry
{
    double currentFPS;
    double latencyMs;
    double bandwidthMbps;
    double packetLossPercent;
    uint32_t frameWidth;
    uint32_t frameHeight;
    uint32_t totalFramesReceived;
    uint32_t droppedFramesCount;
};

struct DexDockCalibration
{
    float scaleX;
    float scaleY;
    float offsetX;
    float offsetY;
};

// Lifecycle API
DEXDOCK_API bool DexDock_Init();
DEXDOCK_API void DexDock_Shutdown();

// USB Network Operations
DEXDOCK_API bool DexDock_StartUSB(const char* preferredSubnet, uint16_t udpPort, uint16_t tcpPort);
DEXDOCK_API void DexDock_StopUSB();
DEXDOCK_API int32_t DexDock_GetConnectionState();
DEXDOCK_API void DexDock_GetDetectedUSBIP(char* outBuffer, uint32_t bufferLength);
DEXDOCK_API void DexDock_GetDetectedMacIP(char* outBuffer, uint32_t bufferLength);

// Telemetry & Stats
DEXDOCK_API void DexDock_GetTelemetry(DexDockTelemetry* outTelemetry);

// Input Injection Channel
DEXDOCK_API bool DexDock_SendInputCommand(const char* commandString);

// Touch Calibration Knobs (X390 hardware tuning)
DEXDOCK_API void DexDock_SetCalibration(float scaleX, float scaleY, float offsetX, float offsetY);
DEXDOCK_API void DexDock_GetCalibration(DexDockCalibration* outCalibration);

// Video Frame Retrieval for Flutter Texture
DEXDOCK_API bool DexDock_IsNewFrameAvailable();
DEXDOCK_API bool DexDock_CopyLatestFrame(uint8_t* destBuffer, uint32_t bufferSize, uint32_t* outWidth, uint32_t* outHeight);

#ifdef __cplusplus
}
#endif

