# Stratagus builds its vendored libraries (SDL2, SDL2_mixer, SDL2_image, Lua,
# libogg, libvorbis, libpng, ...) as ExternalProjects, which only inherit the
# parent's settings through a toolchain file (STRATAGUS_EXTERNAL_CMAKE_ARGS in
# third-party/CMakeLists.txt). This one sets the architecture (MSP_ARCH; one
# build per architecture, as libpng picks its SIMD code for the whole build)
# and the minimum macOS (MSP_MINIMUM_MACOS) for all of them.
set(CMAKE_SYSTEM_NAME Darwin)
set(CMAKE_SYSTEM_PROCESSOR "$ENV{MSP_ARCH}")
set(CMAKE_OSX_ARCHITECTURES "$ENV{MSP_ARCH}" CACHE STRING "" FORCE)
set(CMAKE_OSX_DEPLOYMENT_TARGET "$ENV{MSP_MINIMUM_MACOS}" CACHE STRING "" FORCE)
