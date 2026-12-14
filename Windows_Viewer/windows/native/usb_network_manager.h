#pragma once

#include "dexdock_native.h"
#include <string>
#include <vector>
#include <atomic>
#include <thread>
#include <mutex>
#include <functional>

#ifdef _WIN32
    #include <winsock2.h>
    #include <ws2tcpip.h>
    #include <iphlpapi.h>
#else
    #include <netinet/in.h>
#endif

struct DiscoveredAdapter
{
    std::string name;
    std::string description;
    std::string ipAddress;
    std::string gatewayAddress;
    bool isUSB;
};

class USBNetworkManager
{
public:
    using FrameReadyCallback = std::function<void(uint32_t frameId, bool isKeyframe, const uint8_t* data, size_t size)>;

    USBNetworkManager();
    ~USBNetworkManager();

    bool start(
        const std::string& preferredSubnet,
        uint16_t udpVideoPort,
        uint16_t tcpControlPort
    );
    void stop();

    bool sendControlCommand(const std::string& command);
    void setFrameReadyCallback(FrameReadyCallback callback);

    DexDockConnectionState getConnectionState() const;
    std::string getLocalUSBIP() const;
    std::string getMacIP() const;
    void getTelemetry(DexDockTelemetry& telemetry);

    static std::vector<DiscoveredAdapter> scanNetworkAdapters();

private:
    void udpReceiveLoop();
    void tcpWorkerLoop();
    void discoveryWorkerLoop();
    void assembleChunk(const DexDockPacketHeader& header, const uint8_t* payload);
    bool connectTCPClient(const std::string& targetIp);
    void closeSockets();

    std::atomic<bool> m_isRunning;
    std::atomic<DexDockConnectionState> m_connectionState;

    uint16_t m_udpPort;
    uint16_t m_tcpPort;
    std::string m_preferredSubnet;

    std::string m_localUSBIP;
    std::string m_detectedMacIP;

#ifdef _WIN32
    SOCKET m_udpSocket;
    SOCKET m_tcpSocket;
#else
    int m_udpSocket;
    int m_tcpSocket;
#endif

    std::thread m_udpThread;
    std::thread m_tcpThread;
    std::thread m_discoveryThread;

    FrameReadyCallback m_frameCallback;
    mutable std::mutex m_stateMutex;
    std::mutex m_tcpSendMutex;

    // Frame Reassembly Buffer
    uint32_t m_currentFrameId;
    bool m_currentFrameIsKey;
    uint16_t m_receivedChunksCount;
    uint16_t m_expectedChunksCount;
    std::vector<uint8_t> m_framePayloadBuffer;
    std::vector<bool> m_chunkBitmask;

    // Telemetry stats
    std::atomic<uint32_t> m_totalFrames;
    std::atomic<uint32_t> m_droppedFrames;
    std::atomic<uint64_t> m_totalBytesReceived;
    std::atomic<double> m_currentFPS;
    std::atomic<double> m_bandwidthMbps;
    std::atomic<double> m_measuredLatencyMs;
    std::atomic<double> m_packetLossRate;
    std::chrono::steady_clock::time_point m_lastPingTime;
};

