# OpenUA (Urban Assault)
# kumikumi's fork of Marisa-Chan's UA_source, with SDL3 and a Metal renderer.
# Built from the latest code on master.

# game/app specific values
# The fork has no version number or releases: dated builds are just the date
# (20261223, see constants.sh); a build without one is called 1.0
if [ -n "${MSP_VERSION_DATE}" ]; then
	export APP_VERSION=""
else
	export APP_VERSION="1.0"
fi
export PRODUCT_NAME="OpenUA"
export PROJECT_NAME="OpenUA"
export PORT_NAME="OpenUA"
export ICONSFILENAME="OpenUA"
export EXECUTABLE_NAME="OpenUA"
export PKGINFO="APPLOPUA"

# constants
source ../common/constants.sh
source ../common/signing_values.local
# the arm64 and libc++ floor
export MINIMUM_SYSTEM_VERSION="11.0"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}

PATCH_DIR=$PWD

# without the Slang compiler (in the Vulkan SDK), CMake would only warn and
# leave the Metal renderer out
SLANGC=$(command -v slangc || true)
if [ -z "${SLANGC}" ] && [ -x "${HOME}/VulkanSDK/${VULKAN_SDK_VERSION}/macOS/bin/slangc" ]; then
	SLANGC="${HOME}/VulkanSDK/${VULKAN_SDK_VERSION}/macOS/bin/slangc"
fi
if [ -z "${SLANGC}" ]; then
	echo "error: slangc not found: install the Vulkan SDK ${VULKAN_SDK_VERSION}" >&2
	exit 1
fi

cd ../../UA_source

# macOS changes -- see the patch: the game runs in
# ~/Library/Application Support/UrbanAssault (or a Game folder in it), where
# the player copies the CD's Game folder, with an alert if the files are
# missing; res, fonts and the languages come from the app bundle, after the
# player's own; the interface is scaled up with the window's height, or with
# Command +, - and 0; release builds are optimized. Skip if it's already
# applied.
if ! git apply -R --check "${PATCH_DIR}/msp-macos.patch" 2>/dev/null; then
	git apply "${PATCH_DIR}/msp-macos.patch" || exit 1
fi

if [ -n "$2" ]; then
	export APP_VERSION="${2#v}"
	echo "Setting version to: $APP_VERSION"
else
	echo "Leaving version at : $APP_VERSION"
fi

rm -rf ${BUILT_PRODUCTS_DIR}
rm -rf build-msp

# a minimal static ffmpeg for the game's MPEG-1 movies, so the bundle doesn't
# pick up /usr/local's full ffmpeg and its dozens of dependencies. Kept
# between builds.
FFMPEG_VERSION=8.1
FFMPEG_DIR="${PWD}/build-ffmpeg/${FFMPEG_VERSION}"
FFMPEG_LIBS="avformat avcodec swscale swresample avutil"
if [ ! -f "${FFMPEG_DIR}/universal/.complete" ]; then
	rm -rf "${FFMPEG_DIR}"
	mkdir -p "${FFMPEG_DIR}"
	curl -fsSL -o "${FFMPEG_DIR}/ffmpeg.tar.xz" "https://ffmpeg.org/releases/ffmpeg-${FFMPEG_VERSION}.tar.xz" || exit 1
	tar -xJf "${FFMPEG_DIR}/ffmpeg.tar.xz" -C "${FFMPEG_DIR}" || exit 1

	build_ffmpeg() { # arch jobs
		mkdir -p "${FFMPEG_DIR}/build-$1"
		cd "${FFMPEG_DIR}/build-$1" && \
			"${FFMPEG_DIR}/ffmpeg-${FFMPEG_VERSION}/configure" \
				--prefix="${FFMPEG_DIR}/install-$1" \
				--enable-cross-compile --target-os=darwin --arch=$1 \
				--cc="clang -arch $1" \
				--ar=/usr/bin/ar --ranlib=/usr/bin/ranlib --nm="/usr/bin/nm -g" \
				--strip=/usr/bin/strip \
				--extra-cflags="-mmacosx-version-min=${MINIMUM_SYSTEM_VERSION}" \
				--extra-ldflags="-mmacosx-version-min=${MINIMUM_SYSTEM_VERSION}" \
				--enable-static --disable-shared --disable-programs --disable-doc \
				--disable-autodetect --disable-network --disable-asm \
				--disable-everything --disable-avdevice --disable-avfilter \
				--enable-swscale --enable-swresample \
				--enable-protocol=file \
				--enable-demuxer=mpegps,mpegvideo \
				--enable-parser=mpegvideo,mpegaudio \
				--enable-decoder=mpeg1video,mpeg2video,mp1,mp2,mp3 && \
			make -j$2 && make install
	}

	# both architectures at once, sharing the cores
	JOBS=$(( NCPU > 1 ? NCPU / 2 : 1 ))
	build_ffmpeg arm64 $JOBS > "${FFMPEG_DIR}/arm64.log" 2>&1 &
	ARM64_PID=$!
	build_ffmpeg x86_64 $JOBS > "${FFMPEG_DIR}/x86_64.log" 2>&1 &
	X86_64_PID=$!
	FFMPEG_FAILED=""
	wait $ARM64_PID || FFMPEG_FAILED="arm64"
	wait $X86_64_PID || FFMPEG_FAILED="${FFMPEG_FAILED} x86_64"
	for arch in ${FFMPEG_FAILED}; do
		echo "error: ffmpeg failed to build for ${arch}:" >&2
		tail -30 "${FFMPEG_DIR}/${arch}.log" >&2
	done
	[ -z "${FFMPEG_FAILED}" ] || exit 1

	mkdir -p "${FFMPEG_DIR}/universal/lib"
	ditto "${FFMPEG_DIR}/install-arm64/include" "${FFMPEG_DIR}/universal/include" || exit 1
	for lib in ${FFMPEG_LIBS}; do
		lipo -create -output "${FFMPEG_DIR}/universal/lib/lib${lib}.a" \
			"${FFMPEG_DIR}/install-arm64/lib/lib${lib}.a" \
			"${FFMPEG_DIR}/install-x86_64/lib/lib${lib}.a" || exit 1
	done
	touch "${FFMPEG_DIR}/universal/.complete"
fi
FFMPEG_ARGS=()
for lib in ${FFMPEG_LIBS}; do
	FFMPEG_ARGS+=("-DFFmpeg_${lib}_INCLUDE_DIR=${FFMPEG_DIR}/universal/include")
	FFMPEG_ARGS+=("-DFFmpeg_${lib}_LIBRARY=${FFMPEG_DIR}/universal/lib/lib${lib}.a")
done

# SDL3, SDL3_image, SDL3_ttf, OpenAL Soft and Vorbis from /usr/local; no build
# rpath, so the bundle can't pick up /usr/local's copies
cmake -G Ninja -S src -B build-msp \
	-DCMAKE_BUILD_TYPE=Release \
	-DCMAKE_OSX_ARCHITECTURES="arm64;x86_64" \
	-DCMAKE_OSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION} \
	-DCMAKE_PREFIX_PATH=/usr/local \
	-DCMAKE_SKIP_BUILD_RPATH=ON \
	-DSLANGC="${SLANGC}" \
	"${FFMPEG_ARGS[@]}" \
	-Wno-dev || exit 1

cmake --build build-msp --parallel $NCPU || exit 1

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
cp build-msp/UA_source "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" || exit 1

# the port's own files; no game data is bundled
RESOURCES="${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"
for folder in res fonts; do
	ditto "${folder}" "${RESOURCES}/${folder}" || exit 1
done
# only the English texts, as upstream's instructions have it: with more than
# one language the main menu gets a button for them, labelled "<OBSOLETE>"
mkdir -p "${RESOURCES}/locale"
cp locale/language.lng "${RESOURCES}/locale/" || exit 1
cp README.md License.txt "${RESOURCES}/" || exit 1

# bundle the /usr/local libraries
cd ${BUILT_PRODUCTS_DIR}
"../../MSPBuildSystem/common/copy_dependencies.sh" ${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME} ${FRAMEWORKS_FOLDER_PATH}
cd ..

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
