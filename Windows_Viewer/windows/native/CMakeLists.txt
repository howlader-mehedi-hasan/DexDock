cmake_minimum_required(VERSION 3.14)
project(dexdock_native LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

add_library(dexdock_native SHARED
  dexdock_native.h
  dexdock_native.cpp
  usb_network_manager.h
  usb_network_manager.cpp
  hevc_decoder.h
  hevc_decoder.cpp
  dexdock_texture.h
  dexdock_texture.cpp
)

target_compile_definitions(dexdock_native PRIVATE DEXDOCK_NATIVE_EXPORTS)

if(WIN32)
  target_link_libraries(dexdock_native PRIVATE
    ws2_32
    iphlpapi
    mfplat
    mfuuid
    d3d11
    dxgi
    strmiids
  )
endif()

