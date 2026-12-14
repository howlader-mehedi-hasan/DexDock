cmake_minimum_required(VERSION 3.14)
project(flutter LANGUAGES CXX)

set(FLUTTER_MANAGED_DIR "${CMAKE_CURRENT_SOURCE_DIR}")
set(FLUTTER_EPHEMERAL_DIR "${CMAKE_CURRENT_SOURCE_DIR}/ephemeral")
set(WRAPPER_ROOT "${FLUTTER_EPHEMERAL_DIR}/cpp_client_wrapper")

# Set the flutter library path.
set(FLUTTER_LIBRARY "${FLUTTER_EPHEMERAL_DIR}/flutter_windows.dll")
set(FLUTTER_LIBRARY ${FLUTTER_LIBRARY} PARENT_SCOPE)
set(FLUTTER_ICU_DATA_PATH "${FLUTTER_EPHEMERAL_DIR}/icudtl.dat")
set(FLUTTER_ICU_DATA_PATH ${FLUTTER_ICU_DATA_PATH} PARENT_SCOPE)

# Standard C++ Client Wrapper
include(${WRAPPER_ROOT}/core_implementations.cmake OPTIONAL)
include(${WRAPPER_ROOT}/standard_codec.cmake OPTIONAL)
include(${WRAPPER_ROOT}/plugin_registrar.cmake OPTIONAL)

set(FLUTTER_WRAPPER_SOURCES
  ${CORE_IMPLEMENTATIONS_SRCS}
  ${STANDARD_CODEC_SRCS}
  ${PLUGIN_REGISTRAR_SRCS}
)

add_library(flutter_wrapper_app STATIC
  ${FLUTTER_WRAPPER_SOURCES}
  "${FLUTTER_MANAGED_DIR}/generated_plugin_registrant.cc"
)
apply_standard_settings(flutter_wrapper_app)
set_target_properties(flutter_wrapper_app PROPERTIES
  CXX_STANDARD 17
  POSITION_INDEPENDENT_CODE ON
)
target_include_directories(flutter_wrapper_app PUBLIC
  "${WRAPPER_ROOT}/include"
  "${FLUTTER_EPHEMERAL_DIR}"
)
target_link_libraries(flutter_wrapper_app PUBLIC
  "${FLUTTER_LIBRARY}.lib"
)

add_library(flutter_wrapper_plugin STATIC
  ${FLUTTER_WRAPPER_SOURCES}
)
apply_standard_settings(flutter_wrapper_plugin)
set_target_properties(flutter_wrapper_plugin PROPERTIES
  CXX_STANDARD 17
  POSITION_INDEPENDENT_CODE ON
)
target_include_directories(flutter_wrapper_plugin PUBLIC
  "${WRAPPER_ROOT}/include"
  "${FLUTTER_EPHEMERAL_DIR}"
)
target_link_libraries(flutter_wrapper_plugin PUBLIC
  "${FLUTTER_LIBRARY}.lib"
)

