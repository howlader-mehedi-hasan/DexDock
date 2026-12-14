#include "dexdock_texture.h"
#include <cstring>

DexDockTexture& DexDockTexture::getInstance()
{
    static DexDockTexture instance;
    return instance;
}

DexDockTexture::DexDockTexture()
    : m_textureId(-1)
{
    m_desktopBuffer.buffer = nullptr;
    m_desktopBuffer.width = 0;
    m_desktopBuffer.height = 0;
}

DexDockTexture::~DexDockTexture()
{
}

void DexDockTexture::updateFrame(const uint8_t* bgraData, size_t width, size_t height)
{
    std::lock_guard<std::mutex> lock(m_mutex);
    size_t byteCount = width * height * 4;

    if (m_pixelBuffer.size() != byteCount)
    {
        m_pixelBuffer.resize(byteCount);
    }

    if (bgraData != nullptr)
    {
        std::memcpy(m_pixelBuffer.data(), bgraData, byteCount);
    }

    m_desktopBuffer.buffer = m_pixelBuffer.data();
    m_desktopBuffer.width = width;
    m_desktopBuffer.height = height;
}

const FlutterDesktopPixelBuffer* DexDockTexture::copyPixelBuffer(size_t width, size_t height)
{
    std::lock_guard<std::mutex> lock(m_mutex);
    if (m_pixelBuffer.empty() || m_desktopBuffer.buffer == nullptr)
    {
        return nullptr;
    }
    return &m_desktopBuffer;
}

int64_t DexDockTexture::getTextureId() const
{
    return m_textureId;
}

void DexDockTexture::setTextureId(int64_t id)
{
    m_textureId = id;
}

