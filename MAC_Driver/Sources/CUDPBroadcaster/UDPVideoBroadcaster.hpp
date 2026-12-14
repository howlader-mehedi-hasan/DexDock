#pragma once

#include <cstdint>
#include <cstddef>
#include <string>
#include <netinet/in.h>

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

class UDPVideoBroadcaster
{
public:
    UDPVideoBroadcaster();
    ~UDPVideoBroadcaster();

    bool start(const std::string& destinationIp, uint16_t port);
    void stop();

    bool sendChunkedFrame(
        uint32_t frameId,
        bool isKeyframe,
        const uint8_t* frameData,
        size_t totalLength
    );

private:
    int m_socketFd;
    struct sockaddr_in m_destAddr;
    bool m_isRunning;

    static constexpr size_t MAX_UDP_DATAGRAM = 1400;
    static constexpr size_t HEADER_SIZE = sizeof(DexDockPacketHeader);
    static constexpr size_t MAX_PAYLOAD_PER_CHUNK = MAX_UDP_DATAGRAM - HEADER_SIZE;
};

