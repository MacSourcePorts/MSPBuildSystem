# OpenETQW (jarmitage99/OpenETQW) -- an open source engine for Enemy Territory:
# Quake Wars (2007), based on dhewm3.
# Upstream has no releases or tags, so it's built from the latest code on
# master. The version is the engine's own (ENGINE_VERSION "openetqw 1.5.5") and
# a dated build (MSP_VERSION_DATE) makes it e.g. 1.5.5-20261231. Set before
# constants.sh so it gets dated.

# game/app specific values
export APP_VERSION=`sed -n 's/^#define ENGINE_VERSION[^"]*"openetqw \([0-9.]*\)".*/\1/p' ../../OpenETQW/neo/framework/Licensee.h`
export PRODUCT_NAME="OpenETQW"
export PROJECT_NAME="OpenETQW"
export PORT_NAME="OpenETQW"
export ICONSFILENAME="OpenETQW"
export EXECUTABLE_NAME="OpenETQW"
export PKGINFO="APPLETQW"

# constants
source ../common/constants.sh
export MINIMUM_SYSTEM_VERSION="11.0"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}

PATCH_DIR=$PWD

cd ../../${PROJECT_NAME}

# macOS changes -- see the patch: the game's files are found in
# ~/Library/Application Support/EnemyTerritoryQuakeWars (or a folder inside
# it), with an alert if they're missing; settings are in OpenETQW inside that
# folder. First launch is full screen at the desktop's size. Build fixes for
# clang, a big enough stack for the render thread, and the GUIs of the 1.0 disc
# version load (upstream expects those of the last patch).
# Skip if it's already applied.
if ! git apply -R --check "${PATCH_DIR}/msp-macos.patch" 2>/dev/null; then
	git apply "${PATCH_DIR}/msp-macos.patch" || exit 1
fi

rm -rf ${BUILT_PRODUCTS_DIR}
mkdir ${BUILT_PRODUCTS_DIR}
cd ${BUILT_PRODUCTS_DIR}

# DHEWM3BINARY names the executable and the .app bundle CMake creates.
# OpenAL Soft rather than Apple's OpenAL.framework: the game wants EFX.
# curl is the system's own.
export SDKROOT="$(xcrun --sdk macosx --show-sdk-path)"
cmake -G Ninja ../neo \
	"-DCMAKE_OSX_ARCHITECTURES=arm64;x86_64" \
	-DCMAKE_BUILD_TYPE=Release \
	-DCMAKE_OSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION} \
	-DSDL2=ON \
	-DDHEWM3BINARY=${EXECUTABLE_NAME} \
	-DOPENAL_LIBRARY=/usr/local/lib/libopenal.dylib \
	-DOPENAL_INCLUDE_DIR=/usr/local/include \
	-DCURL_NO_CURL_CMAKE=ON \
	-DCURL_USE_PKGCONFIG=OFF \
	-DCURL_LIBRARY="${SDKROOT}/usr/lib/libcurl.tbd" \
	-DCURL_INCLUDE_DIR="${SDKROOT}/usr/include" \
	-Wno-dev || exit 1
cmake --build . --parallel $NCPU || exit 1

"../../MSPBuildSystem/common/copy_dependencies.sh" ${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME} ${FRAMEWORKS_FOLDER_PATH}

cd ..

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"

# CMake copies dhewm3's Doom 3 icon and resource fork into the bundle
rm -f "${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}/Doom3.icns" "${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}/Doom 3.rsrc"

# the game library is loaded from next to the executable
cp ${BUILT_PRODUCTS_DIR}/base.dylib "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/" || exit 1

# the port's own base folder (shaders, key bindings); no game data is bundled
git archive HEAD base | tar -x -C "${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}" || exit 1
cp COPYING.txt README.md Configuration.md "${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}/" || exit 1

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
