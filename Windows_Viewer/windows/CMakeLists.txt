cmake_minimum_required(VERSION 3.14)
project(dexdock_viewer LANGUAGES CXX)

# Set the name of the executable.
set(BINARY_NAME "dexdock_viewer")

cmake_policy(SET CMP0079 NEW)
cmake_policy(SET CMP0091 NEW)

get_property(is_multiconfig GLOBAL PROPERTY GENERATOR_IS_MULTI_CONFIG)
if(is_multiconfig)
  set(CMAKE_CONFIGURATION_TYPES "Debug;Profile;Release"
    CACHE STRING "" FORCE)
else()
  if(NOT CMAKE_BUILD_TYPE AND NOT CMAKE_CONFIGURATION_TYPES)
    set(CMAKE_BUILD_TYPE "Debug" CACHE
      STRING "Flutter build mode" FORCE)
    set_property(CACHE CMAKE_BUILD_TYPE PROPERTY STRINGS
      "Debug" "Profile" "Release")
  endif()
endif()

set(CMAKE_EXE_LINKER_FLAGS_PROFILE "${CMAKE_EXE_LINKER_FLAGS_RELEASE}")
set(CMAKE_SHARED_LINKER_FLAGS_PROFILE "${CMAKE_SHARED_LINKER_FLAGS_RELEASE}")
set(CMAKE_C_FLAGS_PROFILE "${CMAKE_C_FLAGS_RELEASE}")
set(CMAKE_CXX_FLAGS_PROFILE "${CMAKE_CXX_FLAGS_RELEASE}")

# Use Unicode for all targets.
add_definitions(-DUNICODE -D_UNICODE)

# Set compilation options.
function(APPLY_STANDARD_SETTINGS TARGET)
  target_compile_features(${TARGET} PUBLIC cxx_std_17)
  target_compile_options(${TARGET} PRIVATE /W4 /WX /wd"4100")
  target_compile_options(${TARGET} PRIVATE /EHsc)
  target_compile_definitions(${TARGET} PRIVATE "_HAS_EXCEPTIONS=0")
  target_compile_definitions(${TARGET} PRIVATE "$<$<CONFIG:Debug>:_DEBUG>")
endfunction()

# Flutter-specific options, paths, etc.
include("flutter/ephemeral/generated_config.cmake" OPTIONAL)

# Add subdirectories.
add_subdirectory("flutter")
add_subdirectory("native")
add_subdirectory("runner")

# Generated plugin build rules, which manage building the plugins and adding
# them to the application.
include(flutter/generated_plugins.cmake)

# === Installation ===
set(BUILD_BUNDLE_DIR "${PROJECT_BINARY_DIR}/bundle")

install(TARGETS ${BINARY_NAME} RUNTIME DESTINATION "${BUILD_BUNDLE_DIR}")

install(
  FILES "${FLUTTER_ICU_DATA_PATH}"
  DESTINATION "${BUILD_BUNDLE_DIR}/data"
  COMPONENT Runtime
)

install(
  FILES "${FLUTTER_LIBRARY}"
  DESTINATION "${BUILD_BUNDLE_DIR}"
  COMPONENT Runtime
)

if(PLUGIN_BUNDLED_LIBRARIES)
  install(
    FILES "${PLUGIN_BUNDLED_LIBRARIES}"
    DESTINATION "${BUILD_BUNDLE_DIR}"
    COMPONENT Runtime
  )
endif()

install(
  TARGETS dexdock_native
  RUNTIME DESTINATION "${BUILD_BUNDLE_DIR}"
  COMPONENT Runtime
)

# Fully-formed bundle directory for testing.
set(INSTALL_BUNDLE_DATA_DIR "${PROJECT_BINARY_DIR}/bundle/data")
set(INSTALL_BUNDLE_LIB_DIR "${PROJECT_BINARY_DIR}/bundle")
