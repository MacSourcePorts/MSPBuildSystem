# Midnight Guns -- the engine of Tastyspleen Studios' multiplayer shooter, a
# fork of FTEQW (see ../fteqw). The game's files aren't included.
# Built from the latest code on GitHub. Like FTEQW it has no version numbers,
# only a revision counted from the git history (6745 and so on). Buildbot's
# builds add the date (constants.sh).

# upstream's own count, from its CMakeLists.txt: commits plus 29 that never
# made it from SVN into git
FTE_REVISION=$(($(git -C ../../midnight-guns rev-list HEAD --count) + 29)) || exit 1

# game/app specific values
export APP_VERSION="${FTE_REVISION}"
export PRODUCT_NAME="Midnight Guns"
export PROJECT_NAME="midnight-guns"
export PORT_NAME="Midnight Guns"
export ICONSFILENAME="midnightguns"
export EXECUTABLE_NAME="midnightguns"
export PKGINFO="APPLMGUN"

# constants
source ../common/constants.sh
source ../common/signing_values.local
# the /usr/local libraries are 11.0+
export MINIMUM_SYSTEM_VERSION="11.0"

PATCH_DIR=$PWD

cd ../../${PROJECT_NAME}

# macOS changes, most of them FTEQW's -- see the patch: game data beside the
# app, in Application Support/MidnightGuns or in a Steam library, plugins in
# Contents/PlugIns, OpenAL from the bundle, the system's certificates for
# HTTPS, and a CMake build without epoll-shim. For this game: an OpenGL 4.1
# context, shaders that Apple's compiler is too strict for, the mouse position on
# Retina displays, a HUD twice its intended size on them, trackpad fingers taken for screen touches, joining the public
# servers (they run an older engine that wants the other map checksum), and fixes
# for upstream bugs: calls between its game code modules, a crash remapping to a
# shader that isn't loaded, a crash when quitting, and spray uploads overflowing. Skip if it's already applied.
if ! git apply -R --check "${PATCH_DIR}/msp-macos.patch" 2>/dev/null; then
	git apply "${PATCH_DIR}/msp-macos.patch" || exit 1
fi

rm -rf ${BUILT_PRODUCTS_DIR}
rm -rf build-msp

# SDKROOT keeps clang and ld from searching /usr/local on their own.
export SDKROOT="$(xcrun --sdk macosx --show-sdk-path)"

# A minimal static FFmpeg for the game's H.264 menu videos, so the bundle
# doesn't pick up /usr/local's full one and its dozens of dependencies. 6.1 is
# the last series with the API that FTE's plugin uses. The result is kept here
# between builds, since Buildbot clears the source folder.
FFMPEG_VERSION=6.1.7
FFMPEG_DIR="${PATCH_DIR}/download-cache/ffmpeg-${FFMPEG_VERSION}"
FFMPEG_LIBS="libavformat libavcodec libswscale libavutil"
if [ ! -f "${FFMPEG_DIR}/lib/libavutil.a" ]; then
	FFMPEG_TMP="${PATCH_DIR}/download-cache/build"
	rm -rf "${FFMPEG_DIR}" "${FFMPEG_TMP}"
	mkdir -p "${FFMPEG_DIR}/lib" "${FFMPEG_TMP}"
	curl -fsSL -o "${FFMPEG_TMP}/ffmpeg.tar.xz" "https://ffmpeg.org/releases/ffmpeg-${FFMPEG_VERSION}.tar.xz" || exit 1
	tar -xJf "${FFMPEG_TMP}/ffmpeg.tar.xz" -C "${FFMPEG_TMP}" || exit 1
	for ARCH in arm64 x86_64; do
		mkdir -p "${FFMPEG_TMP}/${ARCH}"
		(cd "${FFMPEG_TMP}/${ARCH}" && \
			"../ffmpeg-${FFMPEG_VERSION}/configure" \
				--prefix="${FFMPEG_TMP}/install-${ARCH}" \
				--enable-cross-compile --target-os=darwin --arch=${ARCH} \
				--cc="clang -arch ${ARCH}" --host-cc=/usr/bin/clang \
				--ar=/usr/bin/ar --ranlib=/usr/bin/ranlib --nm="/usr/bin/nm -g" \
				--strip=/usr/bin/strip --x86asmexe=/usr/local/bin/nasm \
				--extra-cflags="-mmacosx-version-min=${MINIMUM_SYSTEM_VERSION}" \
				--extra-ldflags="-mmacosx-version-min=${MINIMUM_SYSTEM_VERSION}" \
				--enable-static --disable-shared --enable-pic \
				--disable-programs --disable-doc --disable-autodetect --disable-network \
				--disable-everything --disable-avdevice --disable-avfilter --disable-swresample \
				--enable-demuxer=mov,mp3,ogg --enable-parser=h264,aac,mpegaudio,vorbis \
				--enable-decoder=h264,aac,mp3,vorbis && \
			make -j$NCPU && make install) || exit 1
	done
	ditto "${FFMPEG_TMP}/install-arm64/include" "${FFMPEG_DIR}/include" || exit 1
	for LIBNAME in ${FFMPEG_LIBS}; do
		lipo -create -output "${FFMPEG_DIR}/lib/${LIBNAME}.a" \
			"${FFMPEG_TMP}/install-arm64/lib/${LIBNAME}.a" \
			"${FFMPEG_TMP}/install-x86_64/lib/${LIBNAME}.a" || exit 1
	done
	rm -rf "${FFMPEG_TMP}"
fi

# Opus, Speex, Vorbis and FreeType are linked here; otherwise the engine looks
# for them at run time under their Linux names. The game's Steam plugin isn't
# built: it talks to a closed program that only exists for Windows and Linux.
LIB=/usr/local/lib
cmake -S . -B build-msp \
	-DCMAKE_BUILD_TYPE=Release -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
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
	-DFTE_PLUG_BULLET=OFF -DFTE_PLUG_ODE=OFF \
	-DFTE_PLUG_FFMPEG=ON "-DAVCODEC_INCLUDE_DIR=${FFMPEG_DIR}/include" \
	"-DAVFORMAT_INCLUDE_DIR=${FFMPEG_DIR}/include" "-DAVUTIL_INCLUDE_DIR=${FFMPEG_DIR}/include" \
	"-DAVSWSCALE_INCLUDE_DIR=${FFMPEG_DIR}/include" "-DAVCODEC_LIBRARY=${FFMPEG_DIR}/lib/libavcodec.a" \
	"-DAVFORMAT_LIBRARY=${FFMPEG_DIR}/lib/libavformat.a" "-DAVUTIL_LIBRARY=${FFMPEG_DIR}/lib/libavutil.a" \
	"-DAVSWSCALE_LIBRARY=${FFMPEG_DIR}/lib/libswscale.a" \
	-DFTE_PLUG_OPENXR=OFF -DFTE_PLUG_CEF=OFF -DFTE_PLUG_XMPP=OFF \
	"-DFTE_LIB_DEFINES=OPUS_STATIC;SPEEX_STATIC;LIBVORBISFILE_STATIC;FREETYPE_STATIC;ENABLEPLUGINSBYDEFAULT" \
	"-DFTE_LIBS=${LIB}/libopus.dylib;${LIB}/libspeex.dylib;${LIB}/libspeexdsp.dylib;${LIB}/libvorbisfile.dylib;${LIB}/libvorbis.dylib;${LIB}/libogg.dylib" || exit 1

# ffmpeg: the menu videos. openssl: HTTPS.
PLUGINS="ffmpeg openssl"
cmake --build build-msp --parallel $NCPU --target fteqw $(printf 'plug_%s ' ${PLUGINS}) || exit 1

# libspeexdsp gives its full path in /usr/local as its name. (The static
# libraries won't do: the mini's were made with GNU ar, which Apple's linker
# can't read.)
install_name_tool -change ${LIB}/libspeexdsp.1.dylib @rpath/libspeexdsp.1.dylib build-msp/fteqw || exit 1

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
cp build-msp/fteqw "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" || exit 1
cp engine/LICENSE "${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}/LICENSE.txt" || exit 1

PLUGINS_FOLDER_PATH="${CONTENTS_FOLDER_PATH}/PlugIns"
mkdir -p "${BUILT_PRODUCTS_DIR}/${PLUGINS_FOLDER_PATH}" "${BUILT_PRODUCTS_DIR}/${FRAMEWORKS_FOLDER_PATH}"
for PLUGIN in ${PLUGINS}; do
	cp build-msp/fteplug_${PLUGIN}.so "${BUILT_PRODUCTS_DIR}/${PLUGINS_FOLDER_PATH}/" || exit 1
done

# bundle the /usr/local libraries. OpenAL is loaded at run time, so nothing
# links to it. No MoltenVK: FTE's Vulkan renderer lacks the render targets that
# the game draws everything through, so it only works in OpenGL.
cd ${BUILT_PRODUCTS_DIR}
"../../MSPBuildSystem/common/copy_dependencies.sh" "${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" "${FRAMEWORKS_FOLDER_PATH}"
"../../MSPBuildSystem/common/copy_dependencies.sh" "${PLUGINS_FOLDER_PATH}/fteplug_openssl.so" "${FRAMEWORKS_FOLDER_PATH}"
cp -L /usr/local/lib/libopenal.1.dylib "${FRAMEWORKS_FOLDER_PATH}/" || exit 1
install_name_tool -id @rpath/libspeexdsp.1.dylib "${FRAMEWORKS_FOLDER_PATH}/libspeexdsp.1.dylib" || exit 1
cd ..

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
rm -rf build-msp
