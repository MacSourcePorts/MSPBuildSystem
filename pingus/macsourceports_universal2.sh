# Pingus -- a free Lemmings clone with penguins
# Built from the latest code on GitHub (0.8.0 in development). The last release
# is 0.7.6, from 2011. Buildbot's builds add the date (constants.sh).

# game/app specific values
export APP_VERSION="0.8.0"
export PRODUCT_NAME="Pingus"
export PROJECT_NAME="pingus"
export PORT_NAME="Pingus"
export ICONSFILENAME="pingus"
export EXECUTABLE_NAME="pingus"
export PKGINFO="APPLPNGS"

# constants
source ../common/constants.sh
source ../common/signing_values.local
# the /usr/local libraries are 11.0+
export MINIMUM_SYSTEM_VERSION="11.0"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}

PATCH_DIR=$PWD

# The stb headers Pingus draws its TrueType fonts with. They're downloaded once
# into download-cache and checked against known hashes.
CACHE="${PATCH_DIR}/download-cache"
STB_URL="https://raw.githubusercontent.com/nothings/stb/21866938dc8288aec83f31bb02e655a0d3847cd7"
mkdir -p "${CACHE}"

# fetch $1 (URL) to $2 (file name in the cache) unless it's there with the
# right sha256 ($3)
fetch() {
	if [ ! -f "${CACHE}/$2" ] || ! echo "$3  ${CACHE}/$2" | shasum -a 256 -c - >/dev/null 2>&1; then
		curl -fL -o "${CACHE}/$2.part" "$1" || exit 1
		mv "${CACHE}/$2.part" "${CACHE}/$2"
		echo "$3  ${CACHE}/$2" | shasum -a 256 -c - || exit 1
	fi
}
fetch "${STB_URL}/stb_truetype.h" stb_truetype.h \
	"428cfe93520f2aed5e413a220b0db5bba5b17e2ebe5a64e4a8efa9eeeb67ec5f"
fetch "${STB_URL}/stb_rect_pack.h" stb_rect_pack.h \
	"cc13ffb3eee8b07b82274a16481007ee1f8c852203a89ab41a3ab8a4a9e32db9"

cd ../../${PROJECT_NAME}

# std::format needs macOS 13.3, so use {fmt} (the library it came from)
# instead. It's used header-only, from /usr/local/include.
grep -rlE 'std::(v?format|make_format_args)|#include <format>' --include='*.cpp' --include='*.hpp' src external | while read -r FILE; do
	sed -i '' -E \
		-e 's/std::(v?format|format_to|formatter|format_string|make_format_args|format_context|format_parse_context)([^A-Za-z_])/fmt::\1\2/g' \
		-e 's/#include <format>/#include <fmt\/format.h>/' "${FILE}"
done
# the same goes for std::to_chars with a float, in the simulation's debug trace
sed -i '' -E \
	-e 's/std::to_chars\(buffer, buffer \+ len, value\)/fmt::format_to_n(buffer, len, "{}", value)/' \
	-e 's/result\.ptr - buffer/result.out - buffer/' \
	-e 's/#include <charconv>/#include <fmt\/format.h>/' src/pingus/state_hash.cpp

if [ -n "$2" ]; then
	export APP_VERSION="${2#v}"
	echo "Setting version to: $APP_VERSION"
else
	echo "Leaving version at : $APP_VERSION"
fi

rm -rf ${BUILT_PRODUCTS_DIR}
rm -rf build-msp

# SDKROOT keeps clang and ld from searching /usr/local on their own.
# No build rpath, so the bundle can't pick up /usr/local's libraries.
# The game's sounds are WAV files, its music is modules and some levels name Ogg
# Vorbis tracks, so the Opus and MP3 decoders are left out. The Community menu (levels shared over Nostr) is off,
# as it is by default upstream: it needs a Python with extra packages.
export SDKROOT="$(xcrun --sdk macosx --show-sdk-path)"
cmake -S . -B build-msp \
	-DCMAKE_BUILD_TYPE=Release \
	"-DCMAKE_OSX_ARCHITECTURES=arm64;x86_64" \
	-DCMAKE_OSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION} \
	-DCMAKE_PREFIX_PATH=/usr/local \
	-DCMAKE_AR=/usr/bin/ar -DCMAKE_RANLIB=/usr/bin/ranlib \
	-DCMAKE_SKIP_RPATH=ON \
	"-DCMAKE_CXX_FLAGS=-DFMT_HEADER_ONLY -isystem /usr/local/include" \
	"-DCMAKE_EXE_LINKER_FLAGS=-framework CoreFoundation" \
	-DPINGUS_GLM_INCLUDE_DIR=/usr/local/include \
	-DSTB_INCLUDE_DIR="${CACHE}" \
	-DPROJECT_VERSION_FULL="${APP_VERSION}" \
	-DPINGUS_NO_XDGCPP=ON \
	-DWSTSOUND_WITH_OPUS=OFF \
	-DWSTSOUND_WITH_MPG123=OFF || exit 1

cmake --build build-msp --parallel $NCPU --target pingus || exit 1

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
cp build-msp/pingus "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" || exit 1

# the game looks for its data in the bundle's Resources
RESOURCES="${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"
cp -R data/ "${RESOURCES}/" || exit 1
cp LICENSE.txt AUTHORS "${RESOURCES}/" || exit 1

# bundle the /usr/local libraries (SDL3, SDL3_image, OpenAL, modplug, vorbis)
cd ${BUILT_PRODUCTS_DIR}
"../../MSPBuildSystem/common/copy_dependencies.sh" ${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME} ${FRAMEWORKS_FOLDER_PATH}
cd ..

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
