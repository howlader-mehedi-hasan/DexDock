#include "usb_network_manager.h"
#include <iostream>
#include <cstring>
#include <algorithm>
#include <chrono>

#pragma comment(lib, "ws2_32.lib")
#pragma comment(lib, "iphlpapi.lib")

static constexpr size_t MAX_UDP_DATAGRAM = 1400;
static constexpr size_t HEADER_SIZE = sizeof(DexDockPacketHeader);
static constexpr size_t MAX_PAYLOAD_PER_CHUNK = MAX_UDP_DATAGRAM - HEADER_SIZE;

USBNetworkManager::USBNetworkManager()
    : m_isRunning(false)
    , m_connectionState(DEXDOCK_STATE_DISCONNECTED)
    , m_udpPort(8554)
    , m_tcpPort(5901)
    , m_udpSocket(INVALID_SOCKET)
    , m_tcpSocket(INVALID_SOCKET)
    , m_currentFrameId(0)
    , m_currentFrameIsKey(false)
    , m_receivedChunksCount(0)
    , m_expectedChunksCount(0)
    , m_totalFrames(0)
    , m_droppedFrames(0)
    , m_totalBytesReceived(0)
    , m_currentFPS(0.0)
    , m_bandwidthMbps(0.0)
    , m_measuredLatencyMs(1.0)
    , m_packetLossRate(0.0)
{
#ifdef _WIN32
    WSADATA wsaData;
    WSAStartup(MAKEWORD(2, 2), &wsaData);
#endif
}

USBNetworkManager::~USBNetworkManager()
{
    stop();
#ifdef _WIN32
    WSACleanup();
#endif
}

std::vector<DiscoveredAdapter> USBNetworkManager::scanNetworkAdapters()
{
    std::vector<DiscoveredAdapter> results;

#ifdef _WIN32
    ULONG bufferSize = 15000;
    std::vector<uint8_t> buffer(bufferSize);
    PIP_ADAPTER_ADDRESSES pAddresses = reinterpret_cast<IP_ADAPTER_ADDRESSES*>(buffer.data());

    ULONG flags = GAA_FLAG_INCLUDE_PREFIX | GAA_FLAG_INCLUDE_GATEWAYS;
    ULONG status = GetAdaptersAddresses(AF_INET, flags, NULL, pAddresses, &bufferSize);

    if (status == ERROR_BUFFER_OVERFLOW)
    {
        buffer.resize(bufferSize);
        pAddresses = reinterpret_cast<IP_ADAPTER_ADDRESSES*>(buffer.data());
        status = GetAdaptersAddresses(AF_INET, flags, NULL, pAddresses, &bufferSize);
    }

    if (status == NO_ERROR)
    {
        for (PIP_ADAPTER_ADDRESSES curr = pAddresses; curr != NULL; curr = curr->Next)
        {
            if (curr->OperStatus != IfOperStatusUp)
            {
                continue;
            }

            if (curr->IfType == IF_TYPE_SOFTWARE_LOOPBACK)
            {
                continue;
            }

            // Convert wide strings
            char descBuf[256] =
            {
                0
            };
            char nameBuf[256] =
            {
                0
            };
            if (curr->Description)
            {
                WideCharToMultiByte(CP_UTF8, 0, curr->Description, -1, descBuf, sizeof(descBuf), NULL, NULL);
            }
            if (curr->FriendlyName)
            {
                WideCharToMultiByte(CP_UTF8, 0, curr->FriendlyName, -1, nameBuf, sizeof(nameBuf), NULL, NULL);
            }

            std::string descStr(descBuf);
            std::string nameStr(nameBuf);

            // Detect USB, RNDIS, Thunderbolt, Apple, or NCM networking
            std::string lowerDesc = descStr;
            std::transform(lowerDesc.begin(), lowerDesc.end(), lowerDesc.begin(), ::tolower);

            bool isUsbAdapter = (lowerDesc.find("usb") != std::string::npos) ||
                                (lowerDesc.find("rndis") != std::string::npos) ||
                                (lowerDesc.find("apple") != std::string::npos) ||
                                (lowerDesc.find("thunderbolt") != std::string::npos) ||
                                (lowerDesc.find("cdc") != std::string::npos) ||
                                (lowerDesc.find("gadget") != std::string::npos) ||
                                (lowerDesc.find("ncm") != std::string::npos);

            // Extract IPv4 Address
            std::string ipAddr;
            for (PIP_ADAPTER_UNICAST_ADDRESS uAddr = curr->FirstUnicastAddress; uAddr != NULL; uAddr = uAddr->Next)
            {
                if (uAddr->Address.lpSockaddr->sa_family == AF_INET)
                {
                    sockaddr_in* sa = reinterpret_cast<sockaddr_in*>(uAddr->Address.lpSockaddr);
                    char ipBuffer[INET_ADDRSTRLEN] =
                    {
                        0
                    };
                    inet_ntop(AF_INET, &(sa->sin_addr), ipBuffer, INET_ADDRSTRLEN);
                    ipAddr = ipBuffer;
                    break;
                }
            }

            // Extract Gateway Address
            std::string gatewayAddr;
            if (curr->FirstGatewayAddress && curr->FirstGatewayAddress->Address.lpSockaddr->sa_family == AF_INET)
            {
                sockaddr_in* gsa = reinterpret_cast<sockaddr_in*>(curr->FirstGatewayAddress->Address.lpSockaddr);
                char gwBuffer[INET_ADDRSTRLEN] =
                {
                    0
                };
                inet_ntop(AF_INET, &(gsa->sin_addr), gwBuffer, INET_ADDRSTRLEN);
                gatewayAddr = gwBuffer;
            }

            if (!ipAddr.empty())
            {
                DiscoveredAdapter adapter;
                adapter.name = nameStr;
                adapter.description = descStr;
                adapter.ipAddress = ipAddr;
                adapter.gatewayAddress = gatewayAddr;
                adapter.isUSB = isUsbAdapter;
                results.push_back(adapter);
            }
        }
    }
#endif

    return results;
}

bool USBNetworkManager::start(
    const std::string& preferredSubnet,
    uint16_t udpVideoPort,
    uint16_t tcpControlPort
)
{
    stop();

    m_preferredSubnet = preferredSubnet;
    m_udpPort = udpVideoPort;
    m_tcpPort = tcpControlPort;
    m_isRunning = true;
    m_connectionState = DEXDOCK_STATE_SCANNING_USB;

    m_discoveryThread = std::thread(&USBNetworkManager::discoveryWorkerLoop, this);
    return true;
}

void USBNetworkManager::stop()
{
    if (!m_isRunning.exchange(false))
    {
        return;
    }

    closeSockets();

    if (m_discoveryThread.joinable())
    {
        m_discoveryThread.join();
    }
    if (m_udpThread.joinable())
    {
        m_udpThread.join();
    }
    if (m_tcpThread.joinable())
    {
        m_tcpThread.join();
    }

    m_connectionState = DEXDOCK_STATE_DISCONNECTED;
}

void USBNetworkManager::closeSockets()
{
#ifdef _WIN32
    if (m_udpSocket != INVALID_SOCKET)
    {
        closesocket(m_udpSocket);
        m_udpSocket = INVALID_SOCKET;
    }
    if (m_tcpSocket != INVALID_SOCKET)
    {
        closesocket(m_tcpSocket);
        m_tcpSocket = INVALID_SOCKET;
    }
#else
    if (m_udpSocket >= 0)
    {
        close(m_udpSocket);
        m_udpSocket = -1;
    }
    if (m_tcpSocket >= 0)
    {
        close(m_tcpSocket);
        m_tcpSocket = -1;
    }
#endif
}

void USBNetworkManager::discoveryWorkerLoop()
{
    std::cout << "[USBNetworkManager] Scanning for USB/Thunderbolt network interface..." << std::endl;

    std::string detectedUsbIp;
    std::string candidateMacIp;

    while (m_isRunning)
    {
        auto adapters = scanNetworkAdapters();

        // 1. Look for explicit USB/Thunderbolt/RNDIS adapter
        for (const auto& adapter : adapters)
        {
            if (adapter.isUSB)
            {
                detectedUsbIp = adapter.ipAddress;
                if (!adapter.gatewayAddress.empty())
                {
                    candidateMacIp = adapter.gatewayAddress;
                }
                break;
            }
        }

        // 2. Fallback to link-local subnet 169.254.x.x
        if (detectedUsbIp.empty())
        {
            for (const auto& adapter : adapters)
            {
                if (adapter.ipAddress.rfind("169.254.", 0) == 0)
                {
                    detectedUsbIp = adapter.ipAddress;
                    if (!adapter.gatewayAddress.empty())
                    {
                        candidateMacIp = adapter.gatewayAddress;
                    }
                    break;
                }
            }
        }

        if (!detectedUsbIp.empty())
        {
            {
                std::lock_guard<std::mutex> lock(m_stateMutex);
                m_localUSBIP = detectedUsbIp;
            }
            std::cout << "[USBNetworkManager] USB Interface bound to " << detectedUsbIp << std::endl;
            break;
        }

        std::this_thread::sleep_for(std::chrono::milliseconds(500));
    }

    if (!m_isRunning)
    {
        return;
    }

    // Bind UDP video receiving socket
    m_udpSocket = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP);
    if (m_udpSocket == INVALID_SOCKET)
    {
        m_connectionState = DEXDOCK_STATE_ERROR;
        return;
    }

    // Set high-throughput socket receive buffer (4 MB)
    int rcvBufSize = 4 * 1024 * 1024;
    setsockopt(m_udpSocket, SOL_SOCKET, SO_RCVBUF, reinterpret_cast<const char*>(&rcvBufSize), sizeof(rcvBufSize));

    // Allow address reuse
    int reuse = 1;
    setsockopt(m_udpSocket, SOL_SOCKET, SO_REUSEADDR, reinterpret_cast<const char*>(&reuse), sizeof(reuse));

    // Bind UDP socket
    sockaddr_in bindAddr;
    std::memset(&bindAddr, 0, sizeof(bindAddr));
    bindAddr.sin_family = AF_INET;
    bindAddr.sin_port = htons(m_udpPort);
    bindAddr.sin_addr.s_addr = htonl(INADDR_ANY);

    if (bind(m_udpSocket, reinterpret_cast<sockaddr*>(&bindAddr), sizeof(bindAddr)) != 0)
    {
        std::cerr << "[USBNetworkManager] Failed to bind UDP socket to port " << m_udpPort << std::endl;
        m_connectionState = DEXDOCK_STATE_ERROR;
        return;
    }

    // Launch UDP Receive worker
    m_udpThread = std::thread(&USBNetworkManager::udpReceiveLoop, this);

    // If gateway provided candidate Mac IP, attempt direct TCP connection
    if (!candidateMacIp.empty())
    {
        connectTCPClient(candidateMacIp);
    }
}

void USBNetworkManager::udpReceiveLoop()
{
    std::vector<uint8_t> rxBuffer(65536);
    sockaddr_in senderAddr;
    int senderLen = sizeof(senderAddr);

    auto lastFpsTime = std::chrono::steady_clock::now();
    uint32_t framesThisSecond = 0;
    uint64_t bytesThisSecond = 0;

    while (m_isRunning)
    {
        int bytesRead = recvfrom(
            m_udpSocket,
            reinterpret_cast<char*>(rxBuffer.data()),
            static_cast<int>(rxBuffer.size()),
            0,
            reinterpret_cast<sockaddr*>(&senderAddr),
            &senderLen
        );

        if (bytesRead <= 0)
        {
            if (!m_isRunning)
            {
                break;
            }
            continue;
        }

        if (static_cast<size_t>(bytesRead) < HEADER_SIZE)
        {
            continue;
        }

        DexDockPacketHeader header;
        std::memcpy(&header, rxBuffer.data(), HEADER_SIZE);

        // Verify DexDock protocol signature
        if (header.magic != 0xDD)
        {
            continue;
        }

        // Automatic Discovery: capture Mac's USB IP address
        if (m_detectedMacIP.empty())
        {
            char senderIpStr[INET_ADDRSTRLEN] =
            {
                0
            };
            inet_ntop(AF_INET, &(senderAddr.sin_addr), senderIpStr, INET_ADDRSTRLEN);
            {
                std::lock_guard<std::mutex> lock(m_stateMutex);
                m_detectedMacIP = senderIpStr;
                m_connectionState = DEXDOCK_STATE_CONNECTED;
            }
            std::cout << "[USBNetworkManager] Discovered Mac Mini on USB cable at " << senderIpStr << std::endl;

            // Connect TCP control channel
            connectTCPClient(m_detectedMacIP);
        }

        bytesThisSecond += static_cast<uint64_t>(bytesRead);
        m_totalBytesReceived += static_cast<uint64_t>(bytesRead);

        const uint8_t* payload = rxBuffer.data() + HEADER_SIZE;
        assembleChunk(header, payload);

        // Calculate 1-second telemetry metrics
        auto now = std::chrono::steady_clock::now();
        auto elapsed = std::chrono::duration_cast<std::chrono::milliseconds>(now - lastFpsTime).count();
        if (elapsed >= 1000)
        {
            m_currentFPS = (static_cast<double>(framesThisSecond) * 1000.0) / elapsed;
            m_bandwidthMbps = (static_cast<double>(bytesThisSecond) * 8.0) / (elapsed * 1000.0);
            framesThisSecond = 0;
            bytesThisSecond = 0;
            lastFpsTime = now;
        }
    }
}

void USBNetworkManager::assembleChunk(const DexDockPacketHeader& header, const uint8_t* payload)
{
    // New frame encountered
    if (header.frameId != m_currentFrameId)
    {
        if (m_expectedChunksCount > 0 && m_receivedChunksCount < m_expectedChunksCount)
        {
            m_droppedFrames++;
        }

        m_currentFrameId = header.frameId;
        m_currentFrameIsKey = (header.flags & 0x01) != 0;
        m_expectedChunksCount = header.totalChunks;
        m_receivedChunksCount = 0;

        size_t estimatedTotal = static_cast<size_t>(m_expectedChunksCount) * MAX_PAYLOAD_PER_CHUNK;
        if (m_framePayloadBuffer.size() < estimatedTotal)
        {
            m_framePayloadBuffer.resize(estimatedTotal);
        }
        m_chunkBitmask.assign(m_expectedChunksCount, false);
    }

    if (header.chunkIndex < m_expectedChunksCount && !m_chunkBitmask[header.chunkIndex])
    {
        size_t writeOffset = static_cast<size_t>(header.chunkIndex) * MAX_PAYLOAD_PER_CHUNK;
        if (writeOffset + header.payloadSize <= m_framePayloadBuffer.size())
        {
            std::memcpy(m_framePayloadBuffer.data() + writeOffset, payload, header.payloadSize);
            m_chunkBitmask[header.chunkIndex] = true;
            m_receivedChunksCount++;
        }
    }

    // Complete frame assembled
    if (m_receivedChunksCount == m_expectedChunksCount && m_expectedChunksCount > 0)
    {
        m_totalFrames++;
        size_t totalBytes = static_cast<size_t>(m_expectedChunksCount - 1) * MAX_PAYLOAD_PER_CHUNK + header.payloadSize;

        if (m_frameCallback)
        {
            m_frameCallback(m_currentFrameId, m_currentFrameIsKey, m_framePayloadBuffer.data(), totalBytes);
        }

        m_expectedChunksCount = 0;
        m_receivedChunksCount = 0;
    }
}

bool USBNetworkManager::connectTCPClient(const std::string& targetIp)
{
    std::lock_guard<std::mutex> lock(m_tcpSendMutex);

    if (m_tcpSocket != INVALID_SOCKET)
    {
#ifdef _WIN32
        closesocket(m_tcpSocket);
#else
        close(m_tcpSocket);
#endif
        m_tcpSocket = INVALID_SOCKET;
    }

    m_tcpSocket = socket(AF_INET, SOCK_STREAM, IPPROTO_TCP);
    if (m_tcpSocket == INVALID_SOCKET)
    {
        return false;
    }

    // Disable Nagle's algorithm for sub-millisecond KVM input response
    int flag = 1;
    setsockopt(m_tcpSocket, IPPROTO_TCP, TCP_NODELAY, reinterpret_cast<const char*>(&flag), sizeof(flag));

    sockaddr_in serverAddr;
    std::memset(&serverAddr, 0, sizeof(serverAddr));
    serverAddr.sin_family = AF_INET;
    serverAddr.sin_port = htons(m_tcpPort);
    inet_pton(AF_INET, targetIp.c_str(), &serverAddr.sin_addr);

    if (connect(m_tcpSocket, reinterpret_cast<sockaddr*>(&serverAddr), sizeof(serverAddr)) != 0)
    {
        std::cerr << "[USBNetworkManager] TCP connection to " << targetIp << ":" << m_tcpPort << " pending..." << std::endl;
        return false;
    }

    std::cout << "[USBNetworkManager] TCP control channel connected to " << targetIp << ":" << m_tcpPort << std::endl;

    if (!m_tcpThread.joinable())
    {
        m_tcpThread = std::thread(&USBNetworkManager::tcpWorkerLoop, this);
    }
    return true;
}

void USBNetworkManager::tcpWorkerLoop()
{
    char rxBuf[256];
    auto lastPingSent = std::chrono::steady_clock::now();

    while (m_isRunning)
    {
        // Send periodic heartbeat ping for latency measurement
        auto now = std::chrono::steady_clock::now();
        if (std::chrono::duration_cast<std::chrono::milliseconds>(now - lastPingSent).count() >= 1000)
        {
            m_lastPingTime = now;
            sendControlCommand("PING");
            lastPingSent = now;
        }

        // Read TCP responses (e.g. PONG)
        int received = recv(m_tcpSocket, rxBuf, sizeof(rxBuf) - 1, 0);
        if (received > 0)
        {
            rxBuf[received] = '\0';
            if (std::strstr(rxBuf, "PONG") != nullptr)
            {
                auto rtt = std::chrono::steady_clock::now();
                double latency = std::chrono::duration<double, std::milli>(rtt - m_lastPingTime).count();
                m_measuredLatencyMs = latency;
            }
        }
        else if (received == 0)
        {
            // Peer closed
            break;
        }

        std::this_thread::sleep_for(std::chrono::milliseconds(50));
    }
}

bool USBNetworkManager::sendControlCommand(const std::string& command)
{
    std::lock_guard<std::mutex> lock(m_tcpSendMutex);
    if (m_tcpSocket == INVALID_SOCKET)
    {
        return false;
    }

    std::string packet = command;
    if (packet.empty() || packet.back() != '\n')
    {
        packet += "\n";
    }

    int sent = send(m_tcpSocket, packet.c_str(), static_cast<int>(packet.size()), 0);
    return sent == static_cast<int>(packet.size());
}

void USBNetworkManager::setFrameReadyCallback(FrameReadyCallback callback)
{
    m_frameCallback = callback;
}

DexDockConnectionState USBNetworkManager::getConnectionState() const
{
    return m_connectionState;
}

std::string USBNetworkManager::getLocalUSBIP() const
{
    std::lock_guard<std::mutex> lock(m_stateMutex);
    return m_localUSBIP;
}

std::string USBNetworkManager::getMacIP() const
{
    std::lock_guard<std::mutex> lock(m_stateMutex);
    return m_detectedMacIP;
}

void USBNetworkManager::getTelemetry(DexDockTelemetry& telemetry)
{
    telemetry.currentFPS = m_currentFPS.load();
    telemetry.bandwidthMbps = m_bandwidthMbps.load();
    telemetry.latencyMs = m_measuredLatencyMs.load();

    uint32_t total = m_totalFrames.load();
    uint32_t dropped = m_droppedFrames.load();
    telemetry.totalFramesReceived = total;
    telemetry.droppedFramesCount = dropped;
    telemetry.packetLossPercent = (total + dropped > 0) ? (static_cast<double>(dropped) / (total + dropped)) * 100.0 : 0.0;
}

