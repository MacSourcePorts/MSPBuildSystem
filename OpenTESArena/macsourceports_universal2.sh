# OpenTESArena (The Elder Scrolls: Arena)
# Built from the project's release tags (opentesarena-0.18.0 etc.); Buildbot
# passes the tag it built as $2

# game/app specific values
export APP_VERSION=$(git -C ../../OpenTESArena describe --tags --abbrev=0 2>/dev/null | sed 's/^opentesarena-//' || echo "0.18.0")
export PRODUCT_NAME="OpenTESArena"
export PROJECT_NAME="OpenTESArena"
export PORT_NAME="OpenTESArena"
export ICONSFILENAME="opentesarena"
export EXECUTABLE_NAME="OpenTESArena"
export PKGINFO="APPLOTES"

# constants
source ../common/constants.sh
source ../common/signing_values.local
# the /usr/local libraries (SDL2, OpenAL Soft, WildMIDI, the Vulkan loader)
# are 11.0+. The Vulkan SDK's MoltenVK is 12.0+; on 11 the game can't load
# it and falls back to its software renderer (see the patch).
export MINIMUM_SYSTEM_VERSION="11.0"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}

PATCH_DIR=$PWD

source ~/VulkanSDK/${VULKAN_SDK_VERSION}/setup-env.sh

# eawpats, the GUS patch set WildMIDI plays Arena's music with (the default
# MidiConfig is data/eawpats/gravis.cfg). Upstream hosts it on its 0.1.0
# release and has users add it themselves; we bundle it. Downloaded once,
# next to the other checkouts.
EAWPATS_URL="https://github.com/afritz1/OpenTESArena/releases/download/opentesarena-0.1.0/eawpats.tar.gz"
EAWPATS_SHA256="eed34347fa78eea0cacc4e0a7acae8f2aea4f46370b9908ba93e4c4fabbc2ce4"
EAWPATS_DIR="$(cd ../.. && pwd)/eawpats"
if [ ! -f "${EAWPATS_DIR}/eawpats/gravis.cfg" ]; then
	rm -rf "${EAWPATS_DIR}"
	mkdir -p "${EAWPATS_DIR}"
	curl -fsSL -o "${EAWPATS_DIR}/eawpats.tar.gz" "${EAWPATS_URL}" || exit 1
	echo "${EAWPATS_SHA256}  ${EAWPATS_DIR}/eawpats.tar.gz" | shasum -a 256 -c - || exit 1
	tar -xzf "${EAWPATS_DIR}/eawpats.tar.gz" -C "${EAWPATS_DIR}" || exit 1
fi

cd ../../${PROJECT_NAME}

# macOS changes -- see the patch. The Arena data (a copy of the GOG or
# Steam install, the folder with ACD.EXE) goes in
# ~/Library/Application Support/TESArena (or its ARENA subfolder); if
# Vulkan can't start, the software renderer is used; a MIDI config in
# Application Support/TESArena (e.g. TESArena/eawpats/gravis.cfg) is used
# ahead of the bundled eawpats; upstream's Homebrew
# bundling step is skipped; and vulkan.h is included ahead of SDL2's
# Vulkan typedefs, which break vulkan.hpp.
# Skip if it's already applied.
if ! git apply -R --check "${PATCH_DIR}/msp-macos.patch" 2>/dev/null; then
	git apply "${PATCH_DIR}/msp-macos.patch"
fi

if [ -n "$2" ]; then
	export APP_VERSION="${2/opentesarena-/}"
	export APP_VERSION="${APP_VERSION/v/}"
	echo "Setting version to: $APP_VERSION"
else
	echo "Leaving version at : $APP_VERSION"
fi

rm -rf ${BUILT_PRODUCTS_DIR}
rm -rf build-msp

# Jolt Physics is fetched at a pinned revision and linked statically.
# OpenAL Soft from /usr/local rather than Apple's deprecated OpenAL.
cmake -G Ninja -S . -B build-msp \
	-DCMAKE_BUILD_TYPE=ReleaseGeneric \
	-DCMAKE_OSX_ARCHITECTURES="arm64;x86_64" \
	-DCMAKE_OSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION} \
	-DCMAKE_PREFIX_PATH=/usr/local \
	-DOPENAL_LIBRARY=/usr/local/lib/libopenal.dylib \
	-DOPENAL_INCLUDE_DIR=/usr/local/include/AL \
	-DMSP_BUILD=ON

cmake --build build-msp --parallel $NCPU --target otesa || exit 1

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
cp build-msp/otesa "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}"

# the engine's data and default options (read from Resources, which is
# SDL_GetBasePath() in a bundle), plus the license and readme
RESOURCES="${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"
cp -R data "${RESOURCES}/data"
cp -R options "${RESOURCES}/options"
cp -R "${EAWPATS_DIR}/eawpats" "${RESOURCES}/data/eawpats"
cp LICENSE.txt README.md AUTHORS.md "${RESOURCES}"

# MoltenVK, found by the Vulkan loader through the ICD in Resources
mkdir -p "${BUILT_PRODUCTS_DIR}/${FRAMEWORKS_FOLDER_PATH}"
cp "${VULKAN_SDK}/lib/libMoltenVK.dylib" "${BUILT_PRODUCTS_DIR}/${FRAMEWORKS_FOLDER_PATH}"
mkdir -p "${RESOURCES}/vulkan/icd.d"
cp "${PATCH_DIR}/MoltenVK_icd.json" "${RESOURCES}/vulkan/icd.d"

# bundle the /usr/local libraries (SDL2, OpenAL Soft, WildMIDI, Vulkan loader)
cd ${BUILT_PRODUCTS_DIR}
"../../MSPBuildSystem/common/copy_dependencies.sh" ${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME} ${FRAMEWORKS_FOLDER_PATH}
cd ..

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
