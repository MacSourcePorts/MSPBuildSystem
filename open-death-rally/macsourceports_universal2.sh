# Open Death Rally (sergiou87/open-death-rally) -- a port of Death Rally
# (Remedy, 1996) based on a decompilation of the DOS version
# Built from the project's release tags (v1.0.0 etc.); Buildbot passes the tag
# it built as $2

# game/app specific values
export APP_VERSION="1.0.0"
export PRODUCT_NAME="Open Death Rally"
export PROJECT_NAME="open-death-rally"
export PORT_NAME="Open Death Rally"
export ICONSFILENAME="open-death-rally"
export EXECUTABLE_NAME="Open Death Rally"
export PKGINFO="APPLODRL"

# constants
source ../common/constants.sh
source ../common/signing_values.local
export BUNDLE_ID="com.macsourceports.OpenDeathRally"
# the /usr/local libraries are 11.0+
export MINIMUM_SYSTEM_VERSION="11.0"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}
# macOS asks before the multiplayer menu can look for games on the network
export EXTRA_INFO_PLIST_ENTRIES="
    <key>NSLocalNetworkUsageDescription</key>
    <string>Open Death Rally uses the local network to host and find multiplayer games.</string>"

PATCH_DIR=$PWD

cd ../../open-death-rally

# macOS changes -- see the patch: the game data can be in
# ~/Library/Application Support/DeathRally or any folder in it, and the
# settings file with the chosen data folder is there too. Without data the
# project's own setup screen asks for the folder.
# Skip if it's already applied.
if ! git apply -R --check "${PATCH_DIR}/msp-macos.patch" 2>/dev/null; then
	git apply "${PATCH_DIR}/msp-macos.patch" || exit 1
fi

# release tags look like v1.0.0
if [ -n "$2" ]; then
	export APP_VERSION="${2#v}"
	echo "Setting version to: $APP_VERSION"
else
	echo "Leaving version at : $APP_VERSION"
fi

rm -rf ${BUILT_PRODUCTS_DIR}
rm -rf build-msp

# plain C, so both architectures build at once
export SDKROOT="$(xcrun --sdk macosx --show-sdk-path)"
export PKG_CONFIG_PATH=/usr/local/lib/pkgconfig
cmake -S . -B build-msp \
	-DCMAKE_BUILD_TYPE=Release \
	"-DCMAKE_OSX_ARCHITECTURES=arm64;x86_64" \
	-DCMAKE_OSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION} \
	-DCMAKE_PREFIX_PATH=/usr/local \
	-DCMAKE_SKIP_BUILD_RPATH=ON \
	-DCMAKE_EXE_LINKER_FLAGS="-Wl,-headerpad_max_install_names" || exit 1
cmake --build build-msp --parallel ${NCPU} || exit 1

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
cp "build-msp/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" || exit 1

# no game data is bundled
cp README.md "${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}/" || exit 1

# bundle the /usr/local libraries (SDL2, SDL2_mixer)
cd ${BUILT_PRODUCTS_DIR}
"../../MSPBuildSystem/common/copy_dependencies.sh" "${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" "${FRAMEWORKS_FOLDER_PATH}"
cd ..

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
