# OpenDW (Dragon Wars)
# Built from the latest code on master: the newest tag (v0.05) is from 2023
# and well behind. Builds of the latest code add the date (constants.sh).

# game/app specific values
export APP_VERSION="0.05"
export PRODUCT_NAME="OpenDW"
export PROJECT_NAME="opendw"
export PORT_NAME="OpenDW"
export ICONSFILENAME="opendw"
export EXECUTABLE_NAME="OpenDW"
export PKGINFO="APPLODWR"

# constants
source ../common/constants.sh
source ../common/signing_values.local
# the /usr/local SDL2 is 11.0+
export MINIMUM_SYSTEM_VERSION="11.0"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}

PATCH_DIR=$PWD

cd ../../${PROJECT_NAME}

# macOS changes -- see the patch: the game files (dragon.com, data1, data2)
# are read from ~/Library/Application Support/DragonWars, with an alert if
# they're missing; closing the window / Cmd-Q quits; the picture keeps its
# shape when the window is resized. Skip if it's already applied.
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

# no build rpath, so the bundle can't pick up /usr/local's SDL2
cmake -G Ninja -S . -B build-msp \
	-DCMAKE_BUILD_TYPE=Release \
	-DCMAKE_OSX_ARCHITECTURES="arm64;x86_64" \
	-DCMAKE_OSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION} \
	-DCMAKE_PREFIX_PATH=/usr/local \
	-DCMAKE_SKIP_BUILD_RPATH=ON || exit 1

cmake --build build-msp --target sdldragon --parallel $NCPU || exit 1

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
cp build-msp/src/fe/sdldragon "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}"

# No game data is bundled: the player copies DRAGON.COM, DATA1 and DATA2
# from the DOS version into ~/Library/Application Support/DragonWars (the
# game writes into data1 and dragon.com, so they can't live in the bundle).
RESOURCES="${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"
cp LICENSE README.md "${RESOURCES}"

# bundle the /usr/local libraries (SDL2)
cd ${BUILT_PRODUCTS_DIR}
"../../MSPBuildSystem/common/copy_dependencies.sh" ${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME} ${FRAMEWORKS_FOLDER_PATH}
cd ..

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
