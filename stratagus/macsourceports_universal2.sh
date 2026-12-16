# Stratagus engine games: two apps, Wargus (Warcraft II) and War1gus
# (Warcraft: Orcs and Humans), from one build of the engine.
# Built from the latest code of Wargus/stratagus, Wargus/wargus and
# Wargus/war1gus (master); their last release tags (v3.3.2) are from 2022.
# Builds of the latest code add the date (constants.sh).
#
# Clones: ../../stratagus (the engine, with its third-party submodule),
# ../../wargus and ../../war1gus, side by side.
#
# Neither game ships data: on first launch each app converts the player's
# original files (from ~/Library/Application Support/Warcraft2 and .../Warcraft)
# into ~/Library/Application Support/Stratagus/data.Wargus and data.War1gus,
# upstream's own folders, with the bundled extractor and ffmpeg.

# game/app specific values
# the engine's version (3.3.3), which both games report
export APP_VERSION=$(sed -n -E 's/^set\(STRATAGUS_(MAJOR_VERSION|MINOR_VERSION|PATCH_LEVEL) ([0-9]+)\)$/\2/p' ../../stratagus/CMakeLists.txt 2>/dev/null | paste -sd. -)
export APP_VERSION=${APP_VERSION:-3.3.3}
export PRODUCT_NAME="Wargus"
export PROJECT_NAME="stratagus"
export PORT_NAME="Wargus"
export ICONSFILENAME="wargus"
export EXECUTABLE_NAME="wargus"
export PKGINFO="APPLWG2"

# constants
source ../common/constants.sh
source ../common/signing_values.local
# Xcode 27's libc++ floor
export MINIMUM_SYSTEM_VERSION="11.0"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}

PATCH_DIR=$PWD
# "notarize" (or not), for sign_and_notarize.sh in make_app
SIGN_ARG="$1"

cd ../../${PROJECT_NAME}
ENGINE_DIR=$PWD

# macOS changes -- see the patches. msp-macos.patch (the launcher every game
# shares, in gameheaders): the extractor is run directly instead of through
# a scripted Terminal window, with the app's Contents/MacOS (our ffmpeg) on
# PATH and its output in a log; the original game files are found in
# Application Support (msp-wargus.patch and msp-war1gus.patch name the
# folder and the files to look for); the engine and the game's scripts come
# from the app bundle. msp-third-party.patch: SDL2_image is built without
# AVIF, TIFF, WebP and JPEG XL, whose libraries aren't vendored. Skip each if
# it's already applied.
apply_patch() {
	if ! git -C "$1" apply -R --check "$2" 2>/dev/null; then
		git -C "$1" apply "$2" || exit 1
	fi
}
apply_patch . "${PATCH_DIR}/msp-macos.patch"
apply_patch third-party "${PATCH_DIR}/msp-third-party.patch"
apply_patch ../wargus "${PATCH_DIR}/msp-wargus.patch"
apply_patch ../war1gus "${PATCH_DIR}/msp-war1gus.patch"

# keep clang away from /usr/local/include, whose zlib/png/SDL headers would
# beat the vendored ones
export SDKROOT=$(xcrun --show-sdk-path)
export MSP_MINIMUM_MACOS=${MINIMUM_SYSTEM_VERSION}

# a minimal static ffmpeg for the extractors' video and music conversion,
# kept between builds
bash "${PATCH_DIR}/build_ffmpeg.sh" "${ENGINE_DIR}/build-ffmpeg" "${MINIMUM_SYSTEM_VERSION}" || exit 1
FFMPEG="${ENGINE_DIR}/build-ffmpeg/universal/ffmpeg"

rm -rf ${BUILT_PRODUCTS_DIR}

# The engine and the games build their libraries from the third-party
# submodules (SDL2, SDL2_mixer with native MIDI, SDL2_image, Lua, Xiph,
# libpng, StormLib, ...) as static ExternalProjects, which get the
# architecture and minimum macOS from macos-toolchain.cmake. One build per
# architecture (libpng picks its SIMD code for the whole build), arm64 first:
# its toluapp generates the engine's Lua bindings for both, as an x86_64 one
# can't run without Rosetta. Makefiles, not Ninja: the ExternalProjects
# don't declare their byproducts. Static SDL2 needs the system frameworks.
FRAMEWORKS="-framework CoreFoundation -framework CoreAudio -framework AudioToolbox \
-framework AudioUnit -framework CoreGraphics -framework CoreVideo -framework IOKit \
-framework ForceFeedback -framework Carbon -framework Cocoa -framework Metal \
-framework QuartzCore -framework GameController -framework CoreHaptics \
-weak_framework UniformTypeIdentifiers -liconv"
CMAKE_COMMON=(
	-DCMAKE_TOOLCHAIN_FILE="${PATCH_DIR}/macos-toolchain.cmake"
	-DCMAKE_BUILD_TYPE=Release
	-DCMAKE_FIND_FRAMEWORK=LAST
	-DCMAKE_POLICY_VERSION_MINIMUM=3.5
	-Wno-dev
)

for arch in arm64 x86_64; do
	export MSP_ARCH=${arch}
	BUILD=build-msp-${arch}
	rm -rf ${ENGINE_DIR}/${BUILD} ../wargus/${BUILD} ../war1gus/${BUILD}

	cmake -S . -B ${BUILD} "${CMAKE_COMMON[@]}" \
		-DBUILD_VENDORED_LUA=ON \
		-DBUILD_VENDORED_SDL=ON \
		-DBUILD_VENDORED_MEDIA_LIBS=ON \
		-DWITH_OPENMP=OFF \
		-DBUILD_TESTING=OFF \
		-DCMAKE_EXE_LINKER_FLAGS="${FRAMEWORKS}" || exit 1
	if [ "${arch}" = "x86_64" ]; then
		cmake --build ${BUILD} --target lua --parallel $NCPU || exit 1
		cp build-msp-arm64/lua/src/lua-build/toluapp ${BUILD}/lua/src/lua-build/toluapp || exit 1
	fi
	cmake --build ${BUILD} --target stratagus --parallel $NCPU || exit 1

	for game in wargus war1gus; do
		cmake -S ../${game} -B ../${game}/${BUILD} "${CMAKE_COMMON[@]}" \
			-DSTRATAGUS_INCLUDE_DIR="${ENGINE_DIR}/gameheaders" \
			-DSTRATAGUS="${ENGINE_DIR}/${BUILD}/stratagus" || exit 1
		cmake --build ../${game}/${BUILD} --parallel $NCPU || exit 1
	done
done

# builds one app; arguments: product name, game folder (and launcher),
# extractor, PkgInfo
make_app() {
	export PRODUCT_NAME="$1"
	export PORT_NAME="$1"
	export EXECUTABLE_NAME="$2"
	export ICONSFILENAME="$2"
	export PKGINFO="$4"
	local GAME_DIR="../$2"
	local EXTRACTOR="$3"

	# have to re-do all the variables cascading down from PRODUCT_NAME
	export WRAPPER_NAME="${PRODUCT_NAME}.app"
	export CONTENTS_FOLDER_PATH="${WRAPPER_NAME}/Contents"
	export EXECUTABLE_FOLDER_PATH="${CONTENTS_FOLDER_PATH}/MacOS"
	export UNLOCALIZED_RESOURCES_FOLDER_PATH="${CONTENTS_FOLDER_PATH}/Resources"
	export FRAMEWORKS_FOLDER_PATH="${CONTENTS_FOLDER_PATH}/Frameworks"
	export BUNDLE_ID="com.macsourceports.${PRODUCT_NAME}"
	export ICONS="${ICONSFILENAME}.icns"

	"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
	local MACOS="${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}"
	local RESOURCES="${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"

	# the launcher (the app's executable), the data extractor, the engine and
	# ffmpeg, which the extractor finds on PATH
	lipo -create -output "${MACOS}/${EXECUTABLE_NAME}" \
		"${GAME_DIR}/build-msp-arm64/${EXECUTABLE_NAME}" "${GAME_DIR}/build-msp-x86_64/${EXECUTABLE_NAME}" || exit 1
	lipo -create -output "${MACOS}/${EXTRACTOR}" \
		"${GAME_DIR}/build-msp-arm64/${EXTRACTOR}" "${GAME_DIR}/build-msp-x86_64/${EXTRACTOR}" || exit 1
	lipo -create -output "${MACOS}/stratagus" \
		build-msp-arm64/stratagus build-msp-x86_64/stratagus || exit 1
	cp "${FFMPEG}" "${MACOS}/ffmpeg" || exit 1

	# the game's scripts, maps, campaigns, UI graphics and shaders, which the
	# launcher copies into the data folder on extraction
	for dir in campaigns contrib maps scripts shaders; do
		ditto "${GAME_DIR}/${dir}" "${RESOURCES}/${dir}" || exit 1
	done
	cp "${GAME_DIR}/COPYING" "${RESOURCES}/COPYING" || exit 1
	cp "${GAME_DIR}/README.md" "${RESOURCES}/README.md" || exit 1
	cp COPYING "${RESOURCES}/COPYING-stratagus" || exit 1

	# lipo -archs, not -verify_arch: older lipo rejects "-verify_arch arm64 x86_64"
	for exe in "${EXECUTABLE_NAME}" "${EXTRACTOR}" stratagus ffmpeg; do
		local ARCHS=" $(lipo -archs "${MACOS}/${exe}") "
		for a in arm64 x86_64; do
			case "$ARCHS" in
				*" $a "*) ;;
				*) echo "${MACOS}/${exe} isn't universal (${ARCHS})"; exit 1 ;;
			esac
		done
		# everything is static: nothing may come from /usr/local
		if otool -L "${MACOS}/${exe}" | grep -q -E "/usr/local|/opt/|@rpath"; then
			echo "${MACOS}/${exe} links a non-system library:"
			otool -L "${MACOS}/${exe}"
			exit 1
		fi
	done

	# the helpers get their own signature with the hardened runtime before
	# the --deep signing of the app
	for exe in "${EXTRACTOR}" stratagus ffmpeg; do
		codesign --force --timestamp --options runtime --sign "${SIGNING_IDENTITY}" "${MACOS}/${exe}"
	done

	# sign and notarize
	"../MSPBuildSystem/common/sign_and_notarize.sh" "${SIGN_ARG}"
}

make_app "Wargus" "wargus" "wartool" "APPLWG2"
"../MSPBuildSystem/common/package_dmg.sh" "skipcleanup"

make_app "War1gus" "war1gus" "war1tool" "APPLWG1"
"../MSPBuildSystem/common/package_dmg.sh" "skipdelete"
