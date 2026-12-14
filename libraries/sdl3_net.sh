source "./source_urls.sh"

# SDL3_net (Dune II - The Maker, for multiplayer) -- needs only SDL3 itself,
# so it pulls nothing else into the games' bundles. No sample programs.
export SOURCE_URL=${SDL3_NET_URL}
export MACOSX_DEPLOYMENT_TARGET="10.14"
# CMAKE_PREFIX_PATH: SDL3_net 3.2.0 fills its sdl3-net.pc prefix from it
# rather than from the install prefix, so without it the .pc says "prefix="
# and pkg-config users (D2TM) get no include or library paths
export CMAKE_ARGS="-DSDLNET_SAMPLES=OFF -DCMAKE_PREFIX_PATH=/usr/local"

source "../common/get_source.sh"
source "../common/cmake_build.sh"
