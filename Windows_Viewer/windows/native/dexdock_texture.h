#pragma once

#include <cstdint>
#include <cstddef>
#include <memory>
#include <mutex>
#include <vector>

#if defined(__has_include)
    #if __has_include(<flutter/texture_registrar.h>)
        #include <flutter/texture_registrar.h>
        #define HAS_FLUTTER_TEXTURE_REGISTRAR 1
    #endif
#endif

#ifndef HAS_FLUTTER_TEXTURE_REGISTRAR
// Stub types for compilation when Flutter header paths are resolved by CMake
struct FlutterDesktopPixelBuffer
{
    const uint8_t* buffer;
    size_t width;
    size_t height;
};
#endif

class DexDockTexture
{
public:
    static DexDockTexture& getInstance();

    void updateFrame(const uint8_t* bgraData, size_t width, size_t height);
    const FlutterDesktopPixelBuffer* copyPixelBuffer(size_t width, size_t height);

    int64_t getTextureId() const;
    void setTextureId(int64_t id);

private:
    DexDockTexture();
    ~DexDockTexture();

    mutable std::mutex m_mutex;
    std::vector<uint8_t> m_pixelBuffer;
    FlutterDesktopPixelBuffer m_desktopBuffer;
    int64_t m_textureId;
};

