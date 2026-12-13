# MSP: upstream's arm64-macos-clang triplet plus a deployment target. Static
# libraries, except OpenAL Soft (LGPL, dynamic so it can be replaced).
set(VCPKG_TARGET_ARCHITECTURE arm64)
set(VCPKG_CRT_LINKAGE dynamic)
set(VCPKG_LIBRARY_LINKAGE static)
if(PORT STREQUAL "openal-soft")
    set(VCPKG_LIBRARY_LINKAGE dynamic)
endif()

set(VCPKG_CMAKE_SYSTEM_NAME Darwin)
set(VCPKG_OSX_ARCHITECTURES arm64)
set(VCPKG_OSX_DEPLOYMENT_TARGET 11.0)
set(VCPKG_BUILD_TYPE release)

# With SDKROOT set, Apple clang doesn't add -I/usr/local/include ahead of the
# vcpkg headers (it does when the SDK is implicit), so /usr/local's copies of
# fmt, SDL3 and the rest can't shadow vcpkg's. The build script exports it.
set(VCPKG_ENV_PASSTHROUGH SDKROOT)
