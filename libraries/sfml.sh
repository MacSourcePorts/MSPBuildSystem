source "./source_urls.sh"

# SFML 2.x (Tread Marks needs 2.x, not SFML 3). Uses the /usr/local
# freetype, vorbis, ogg, FLAC and openal-soft instead of SFML's bundled
# frameworks. OPENAL_FULL_PATH is set because CMake otherwise picks the
# empty /usr/local/include/OpenAL folder as the library.
export SOURCE_URL=${SFML2_URL}
export CMAKE_ARGS="-DCMAKE_BUILD_TYPE=Release -DBUILD_SHARED_LIBS=ON -DSFML_USE_SYSTEM_DEPS=ON -DSFML_BUILD_FRAMEWORKS=OFF -DSFML_BUILD_NETWORK=OFF -DOPENAL_INCLUDE_DIR=/usr/local/include/AL -DOPENAL_LIBRARY=/usr/local/lib/libopenal.dylib -DOPENAL_FULL_PATH=/usr/local/lib/libopenal.dylib -DCMAKE_OSX_DEPLOYMENT_TARGET=11.0"

source "../common/get_source.sh"
source "../common/cmake_build.sh"
