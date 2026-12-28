# Vectoroids (billkendrick/vectoroids)
# Built from the project's release tags (vectoroids-v1.2.0 etc.); Buildbot
# passes the tag it built as $2

# game/app specific values
export APP_VERSION="1.2.0"
export PRODUCT_NAME="vectoroids"
export PROJECT_NAME="vectoroids"
export PORT_NAME="vectoroids"
export ICONSFILENAME="vectoroids"
export EXECUTABLE_NAME="vectoroids"
export PKGINFO="APPLNBS4"

# constants
source ../common/constants.sh
# as low as the /usr/local SDL3 goes (10.14 on Intel; arm64 is always 11.0+)
export MINIMUM_SYSTEM_VERSION="10.14"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}

cd ../../${PROJECT_NAME}

# release tags look like vectoroids-v1.2.0
if [ -n "$2" ]; then
	export APP_VERSION="${2#vectoroids-v}"
	echo "Setting version to: $APP_VERSION"
else
	echo "Leaving version at : $APP_VERSION"
fi

rm -rf ${BUILT_PRODUCTS_DIR}
mkdir ${BUILT_PRODUCTS_DIR}

# SDKROOT keeps clang and ld from searching /usr/local on their own
export SDKROOT="$(xcrun --sdk macosx --show-sdk-path)"

# Our own SDL3_mixer: the music is a .s3m module, and the /usr/local copy is
# built without module support (the game quits at startup with it). Same
# version and built-in decoders as libraries/sdl3_mixer.sh, plus libxmp, which
# is linked in statically. Kept between builds.
SDL3_MIXER_VERSION="3.2.4"
SDL3_MIXER_DIR="build-sdl3_mixer/${SDL3_MIXER_VERSION}"
if [ ! -f "${SDL3_MIXER_DIR}/install/lib/libSDL3_mixer.0.dylib" ]; then
	rm -rf "${SDL3_MIXER_DIR}"
	git clone --depth 1 -b release-${SDL3_MIXER_VERSION} https://github.com/libsdl-org/SDL_mixer.git "${SDL3_MIXER_DIR}/src" || exit 1
	git -C "${SDL3_MIXER_DIR}/src" submodule update --init --depth 1 external/libxmp || exit 1
	cmake -S "${SDL3_MIXER_DIR}/src" -B "${SDL3_MIXER_DIR}/build" \
		-DCMAKE_BUILD_TYPE=Release \
		-DCMAKE_OSX_ARCHITECTURES="arm64;x86_64" \
		-DCMAKE_OSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION} \
		-DCMAKE_PREFIX_PATH=/usr/local \
		-DCMAKE_INSTALL_PREFIX="${PWD}/${SDL3_MIXER_DIR}/install" \
		-DSDLMIXER_VENDORED=ON \
		-DSDLMIXER_DEPS_SHARED=OFF \
		-DSDLMIXER_MOD_XMP=ON \
		-DSDLMIXER_MOD_XMP_SHARED=OFF \
		-DSDLMIXER_TESTS=OFF \
		-DSDLMIXER_EXAMPLES=OFF \
		-DSDLMIXER_GME=OFF \
		-DSDLMIXER_OPUS=OFF \
		-DSDLMIXER_VORBIS_VORBISFILE=OFF \
		-DSDLMIXER_WAVPACK=OFF \
		-DSDLMIXER_FLAC_LIBFLAC=OFF \
		-DSDLMIXER_MP3_MPG123=OFF \
		-DSDLMIXER_MIDI_FLUIDSYNTH=OFF || exit 1
	cmake --build "${SDL3_MIXER_DIR}/build" --parallel $NCPU || exit 1
	cmake --install "${SDL3_MIXER_DIR}/build" || exit 1
fi

# Upstream's own Makefile and source, unchanged: the arch flags ride on CC,
# the data is looked for in data/, and msp_bundle_chdir.c starts the game in
# the bundle's Resources folder, where data/ is. The high score and saved game
# stay in ~/.vectoroids-state.
MSP_CC="clang -arch arm64 -arch x86_64 -mmacosx-version-min=${MINIMUM_SYSTEM_VERSION}"
make clean || true
${MSP_CC} -c ../MSPBuildSystem/common/msp_bundle_chdir.c -o msp_bundle_chdir.o || exit 1
make -j$NCPU \
	CC="${MSP_CC} -I${SDL3_MIXER_DIR}/install/include -I/usr/local/include" \
	VER_VERSION="${APP_VERSION}" \
	DATA_PREFIX=data/ \
	SDL_LIB="msp_bundle_chdir.o -framework CoreFoundation ${SDL3_MIXER_DIR}/install/lib/libSDL3_mixer.0.dylib /usr/local/lib/libSDL3_image.0.dylib /usr/local/lib/libSDL3.0.dylib" \
	vectoroids || exit 1

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
cp "${EXECUTABLE_NAME}" "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/"
cp -R data "${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}/data"

# bundle SDL3 and SDL3_image from /usr/local, and our SDL3_mixer
"../MSPBuildSystem/common/copy_dependencies.sh" ${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME} ${BUILT_PRODUCTS_DIR}/${FRAMEWORKS_FOLDER_PATH} "${SDL3_MIXER_DIR}/install/"

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
