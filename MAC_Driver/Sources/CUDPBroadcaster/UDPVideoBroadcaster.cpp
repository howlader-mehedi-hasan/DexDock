#include "UDPVideoBroadcaster.hpp"
#include "include/UDPBroadcasterBridge.h"

#include <sys/socket.h>
#include <arpa/inet.h>
#include <unistd.h>
#include <fcntl.h>
#include <cstring>
#include <algorithm>
#include <vector>

UDPVideoBroadcaster::UDPVideoBroadcaster()
    : m_socketFd(-1)
    , m_isRunning(false)
{
    std::memset(&m_destAddr, 0, sizeof(m_destAddr));
}

UDPVideoBroadcaster::~UDPVideoBroadcaster()
{
    stop();
}

bool UDPVideoBroadcaster::start(const std::string& destinationIp, uint16_t port)
{
    stop();

    m_socketFd = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP);
    if (m_socketFd < 0)
    {
        return false;
    }

    // Enable broadcast mode for subnet discovery/broadcast
    int broadcastEnable = 1;
    setsockopt(m_socketFd, SOL_SOCKET, SO_BROADCAST, &broadcastEnable, sizeof(broadcastEnable));

    // Increase socket send buffer to 2MB to prevent drops during M4 HEVC intra-frame bursts
    int sndBuf = 2 * 1024 * 1024;
    setsockopt(m_socketFd, SOL_SOCKET, SO_SNDBUF, &sndBuf, sizeof(sndBuf));

    // Configure destination address
    m_destAddr.sin_family = AF_INET;
    m_destAddr.sin_port = htons(port);
    if (inet_pton(AF_INET, destinationIp.c_str(), &m_destAddr.sin_addr) <= 0)
    {
        close(m_socketFd);
        m_socketFd = -1;
        return false;
    }

    m_isRunning = true;
    return true;
}

void UDPVideoBroadcaster::stop()
{
    if (m_socketFd >= 0)
    {
        close(m_socketFd);
        m_socketFd = -1;
    }
    m_isRunning = false;
}

bool UDPVideoBroadcaster::sendChunkedFrame(
    uint32_t frameId,
    bool isKeyframe,
    const uint8_t* frameData,
    size_t totalLength
)
{
    if (!m_isRunning || m_socketFd < 0 || frameData == nullptr || totalLength == 0)
    {
        return false;
    }

    const uint16_t totalChunks = static_cast<uint16_t>(
        (totalLength + MAX_PAYLOAD_PER_CHUNK - 1) / MAX_PAYLOAD_PER_CHUNK
    );

    uint8_t packetBuffer[MAX_UDP_DATAGRAM];
    size_t bytesSentTotal = 0;

    for (uint16_t chunk = 0; chunk < totalChunks; ++chunk)
    {
        const size_t offset = static_cast<size_t>(chunk) * MAX_PAYLOAD_PER_CHUNK;
        const size_t payloadSize = std::min(MAX_PAYLOAD_PER_CHUNK, totalLength - offset);

        DexDockPacketHeader* header = reinterpret_cast<DexDockPacketHeader*>(packetBuffer);
        header->magic = 0xDD;
        header->flags = 0;
        if (isKeyframe)
        {
            header->flags |= 0x01;
        }
        if (chunk == 0)
        {
            header->flags |= 0x02; // first chunk
        }
        if (chunk == totalChunks - 1)
        {
            header->flags |= 0x04; // last chunk
        }
        header->reserved = 0;
        header->frameId = frameId;
        header->chunkIndex = chunk;
        header->totalChunks = totalChunks;
        header->payloadSize = static_cast<uint16_t>(payloadSize);

        std::memcpy(packetBuffer + HEADER_SIZE, frameData + offset, payloadSize);

        const size_t datagramSize = HEADER_SIZE + payloadSize;
        ssize_t sent = sendto(
            m_socketFd,
            packetBuffer,
            datagramSize,
            0,
            reinterpret_cast<const struct sockaddr*>(&m_destAddr),
            sizeof(m_destAddr)
        );

        if (sent > 0)
        {
            bytesSentTotal += static_cast<size_t>(sent);
        }
    }

    return bytesSentTotal > 0;
}

// C Interface implementation
extern "C"
{

UDPBroadcasterHandle UDPBroadcaster_Create(void)
{
    return reinterpret_cast<UDPBroadcasterHandle>(new UDPVideoBroadcaster());
}

void UDPBroadcaster_Destroy(UDPBroadcasterHandle handle)
{
    if (handle != nullptr)
    {
        delete reinterpret_cast<UDPVideoBroadcaster*>(handle);
    }
}

bool UDPBroadcaster_Start(UDPBroadcasterHandle handle, const char* ip, uint16_t port)
{
    if (handle == nullptr || ip == nullptr)
    {
        return false;
    }
    return reinterpret_cast<UDPVideoBroadcaster*>(handle)->start(ip, port);
}

void UDPBroadcaster_Stop(UDPBroadcasterHandle handle)
{
    if (handle != nullptr)
    {
        reinterpret_cast<UDPVideoBroadcaster*>(handle)->stop();
    }
}

bool UDPBroadcaster_SendChunkedFrame(
    UDPBroadcasterHandle handle,
    uint32_t frameId,
    bool isKeyframe,
    const uint8_t* data,
    size_t length
)
{
    if (handle == nullptr || data == nullptr || length == 0)
    {
        return false;
    }
    return reinterpret_cast<UDPVideoBroadcaster*>(handle)->sendChunkedFrame(
        frameId,
        isKeyframe,
        data,
        length
    );
}

}

