# FTEQW -- a QuakeWorld and Quake engine that also runs other idTech games
# Built from the latest code on GitHub. Upstream has no version numbers: it
# goes by a revision number (6733 and so on), counted from the git history, and
# so does this. Buildbot's builds add the date (constants.sh).

# upstream's own count, from its CMakeLists.txt: commits plus 29 that never
# made it from SVN into git
FTE_REVISION=$(($(git -C ../../fteqw rev-list HEAD --count) + 29)) || exit 1

# game/app specific values
export APP_VERSION="${FTE_REVISION}"
export PRODUCT_NAME="FTEQW"
export PROJECT_NAME="fteqw"
export PORT_NAME="FTEQW"
export ICONSFILENAME="fteqw"
export EXECUTABLE_NAME="fteqw"
export PKGINFO="APPLFTEQ"

# constants
source ../common/constants.sh
source ../common/signing_values.local
# the /usr/local libraries are 11.0+
export MINIMUM_SYSTEM_VERSION="11.0"

PATCH_DIR=$PWD

cd ../../${PROJECT_NAME}

# macOS changes -- see the patch: game data in Application Support/Quake (or
# beside the app), Steam's Mac folder, plugins in Contents/PlugIns, OpenAL from
# the bundle, the system's certificates for HTTPS, a CMake build without
# epoll-shim, the mouse position on Retina displays, a HUD twice its intended size
# on them, trackpad fingers taken for screen touches, and fixes for upstream bugs: "Bad opcode" errors in mods
# with several progs, a crash remapping to a shader that isn't loaded, a
# crash when quitting, and a crash starting any Quake III map. Skip if it's already applied.
if ! git apply -R --check "${PATCH_DIR}/msp-macos.patch" 2>/dev/null; then
	git apply "${PATCH_DIR}/msp-macos.patch" || exit 1
fi

rm -rf ${BUILT_PRODUCTS_DIR}
rm -rf build-msp

# SDKROOT keeps clang and ld from searching /usr/local on their own.
export SDKROOT="$(xcrun --sdk macosx --show-sdk-path)"

# Opus, Speex, Vorbis and FreeType are linked here; otherwise the engine looks
# for them at run time under their Linux names. Left out: Bullet and ODE
# (physics for mods), FFmpeg, OpenXR and the web browser plugin (they need
# libraries we don't have), GnuTLS (the OpenSSL plugin does its job) and XMPP.
LIB=/usr/local/lib
cmake -S . -B build-msp \
	-DCMAKE_BUILD_TYPE=Release \
	"-DCMAKE_OSX_ARCHITECTURES=arm64;x86_64" \
	-DCMAKE_OSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION} \
	-DCMAKE_PREFIX_PATH=/usr/local \
	-DCMAKE_AR=/usr/bin/ar -DCMAKE_RANLIB=/usr/bin/ranlib \
	-DCMAKE_SKIP_RPATH=ON \
	"-DCMAKE_C_FLAGS=-isystem /usr/local/include -isystem /usr/local/include/opus -include limits.h" \
	-DVULKAN_INCLUDE_DIR=/usr/local/include \
	-DFTE_USE_SDL=ON \
	-DFTE_LITTLE_ENDIAN=ON \
	-DFTE_ENGINE_SERVER_ONLY=OFF \
	-DFTE_DEP_GNUTLS=OFF \
	-DCMAKE_DISABLE_FIND_PACKAGE_Fontconfig=ON \
	-DCMAKE_DISABLE_FIND_PACKAGE_DBus1=ON \
	-DFTE_PLUG_OPENSSL=ON -DOPENSSL_ROOT_DIR=/usr/local -DOPENSSL_USE_STATIC_LIBS=OFF \
	-DFTE_PLUG_BULLET=OFF -DFTE_PLUG_ODE=OFF -DFTE_PLUG_FFMPEG=OFF \
	-DFTE_PLUG_OPENXR=OFF -DFTE_PLUG_CEF=OFF -DFTE_PLUG_XMPP=OFF \
	"-DFTE_LIB_DEFINES=OPUS_STATIC;SPEEX_STATIC;LIBVORBISFILE_STATIC;FREETYPE_STATIC;ENABLEPLUGINSBYDEFAULT" \
	"-DFTE_LIBS=${LIB}/libopus.dylib;${LIB}/libspeex.dylib;${LIB}/libspeexdsp.dylib;${LIB}/libvorbisfile.dylib;${LIB}/libvorbis.dylib;${LIB}/libogg.dylib" || exit 1

# ezhud: ezQuake HUDs. qi: Quaddicted's map database. openssl: HTTPS.
# quake3, hl2, cod, models: other games' code and file formats. irc: chat.
PLUGINS="ezhud qi openssl quake3 hl2 cod models irc"
cmake --build build-msp --parallel $NCPU --target fteqw $(printf 'plug_%s ' ${PLUGINS}) || exit 1

# libspeexdsp gives its full path in /usr/local as its name. (The static
# libraries won't do: the mini's were made with GNU ar, which Apple's linker
# can't read.)
install_name_tool -change ${LIB}/libspeexdsp.1.dylib @rpath/libspeexdsp.1.dylib build-msp/fteqw || exit 1

# Quake II's game code is a native library, which FTEQW doesn't come with. Use
# Yamagi Quake II's, for the game and its two mission packs. The engine finds
# them by name (libgame_<folder>.so) beside its plugins. The architecture
# strings go in saved games.
mkdir build-msp/q2game
build_q2game() {	# folder, repository, tag, SHA-256
	local SRC="build-msp/q2game/$2"
	curl -fsSL -o "${SRC}.tar.gz" "https://github.com/yquake2/$2/archive/refs/tags/$3.tar.gz" || return 1
	echo "$4  ${SRC}.tar.gz" | shasum -a 256 -c - || return 1
	mkdir "${SRC}" && tar -xzf "${SRC}.tar.gz" -C "${SRC}" --strip-components 1 || return 1
	local CODE="${SRC}/src"
	[ -d "${SRC}/src/game" ] && CODE="${SRC}/src/game ${SRC}/src/common/shared"
	clang -arch arm64 -arch x86_64 -mmacosx-version-min=${MINIMUM_SYSTEM_VERSION} \
		-O2 -fno-strict-aliasing -fwrapv -w -bundle -DYQ2OSTYPE='"MacOS"' \
		-Xarch_arm64 -DYQ2ARCH='"arm64"' -Xarch_x86_64 -DYQ2ARCH='"x86_64"' \
		-o "build-msp/libgame_$1.so" $(find ${CODE} -name '*.c')
}
build_q2game baseq2 yquake2 QUAKE2_8_81 0582568d9ee67963d7e5ec755ce34aee54571bbf38c09e56be7aefe444e7d9c9 || exit 1
build_q2game xatrix xatrix XATRIX_2_18 c4cf7fc85b1ac5083fdefe0a8f865eeef120a83a405a4a295cb060c1e4ec0800 || exit 1
build_q2game rogue rogue ROGUE_2_17 61aa3e6cfe5addfaa4b2d60dde9ac5786d8393e15873d99c0ee7285008d0f47e || exit 1

# create the app bundle: MacOS/fteqw is a launcher that lists the games it
# finds, and starts MacOS/fteqw-engine
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
clang -fobjc-arc -arch arm64 -arch x86_64 -mmacosx-version-min=${MINIMUM_SYSTEM_VERSION} \
	-O2 -Wall -framework Cocoa \
	-o "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" "${PATCH_DIR}/launcher.m" || exit 1
cp build-msp/fteqw "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/fteqw-engine" || exit 1
cp LICENSE "${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}/LICENSE.txt" || exit 1

PLUGINS_FOLDER_PATH="${CONTENTS_FOLDER_PATH}/PlugIns"
mkdir -p "${BUILT_PRODUCTS_DIR}/${PLUGINS_FOLDER_PATH}" "${BUILT_PRODUCTS_DIR}/${FRAMEWORKS_FOLDER_PATH}"
for PLUGIN in ${PLUGINS}; do
	cp build-msp/fteplug_${PLUGIN}.so "${BUILT_PRODUCTS_DIR}/${PLUGINS_FOLDER_PATH}/" || exit 1
done

cp build-msp/libgame_*.so "${BUILT_PRODUCTS_DIR}/${PLUGINS_FOLDER_PATH}/" || exit 1

# bundle the /usr/local libraries. OpenAL and MoltenVK (for the Vulkan
# renderer) are loaded at run time, so nothing links to them.
cd ${BUILT_PRODUCTS_DIR}
"../../MSPBuildSystem/common/copy_dependencies.sh" ${EXECUTABLE_FOLDER_PATH}/fteqw-engine ${FRAMEWORKS_FOLDER_PATH}
"../../MSPBuildSystem/common/copy_dependencies.sh" ${PLUGINS_FOLDER_PATH}/fteplug_openssl.so ${FRAMEWORKS_FOLDER_PATH}
cp -L /usr/local/lib/libopenal.1.dylib /usr/local/lib/libMoltenVK.dylib ${FRAMEWORKS_FOLDER_PATH}/ || exit 1
install_name_tool -id @rpath/libspeexdsp.1.dylib "${FRAMEWORKS_FOLDER_PATH}/libspeexdsp.1.dylib" || exit 1
cd ..

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
rm -rf build-msp
