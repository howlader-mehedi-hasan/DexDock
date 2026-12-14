#pragma once

#include <stdint.h>
#include <stdbool.h>
#include <stddef.h>

#ifdef __cplusplus
extern "C"
{
#endif

typedef void* UDPBroadcasterHandle;

UDPBroadcasterHandle UDPBroadcaster_Create(void);
void UDPBroadcaster_Destroy(UDPBroadcasterHandle handle);

bool UDPBroadcaster_Start(UDPBroadcasterHandle handle, const char* ip, uint16_t port);
void UDPBroadcaster_Stop(UDPBroadcasterHandle handle);

bool UDPBroadcaster_SendChunkedFrame(
    UDPBroadcasterHandle handle,
    uint32_t frameId,
    bool isKeyframe,
    const uint8_t* data,
    size_t length
);

#ifdef __cplusplus
}
#endif
