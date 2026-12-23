# GLtron
# Built from the latest code in the project's Git repository on SourceForge,
# which has no tags. It's from 2017, a year newer than the last released Mac
# app (0.72 beta 8). Buildbot's builds add the date (constants.sh).

# game/app specific values
export APP_VERSION="0.72"
export PRODUCT_NAME="GLtron"
export PROJECT_NAME="gltron"
export PORT_NAME="GLtron"
export ICONSFILENAME="gltron"
export EXECUTABLE_NAME="gltron"
export PKGINFO="APPLGLTR"

# constants
source ../common/constants.sh
source ../common/signing_values.local
# the /usr/local libraries are 11.0+
export MINIMUM_SYSTEM_VERSION="11.0"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}

PATCH_DIR=$PWD

cd ../../gltron

# macOS changes -- see the patch: a CMake build with the files of the Xcode
# project's GLtron target, and fixes to compile for Apple Silicon. Settings and
# screenshots go in ~/Library/Application Support/GLtron. Full resolution on
# Retina displays, fullscreen at the desktop's resolution, the mouse is left
# alone while another app is in front, and Command-Q saves the settings. Also
# fixes for the Resolution menu, trails with over 150 turns writing past the end
# of their buffers, a memory leak in the 2D map, and sounds changed while the
# audio thread is playing them.
# Skip if it's already applied.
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

# no build rpath, so the bundle can't pick up /usr/local's libraries
cmake -S . -B build-msp \
	-DCMAKE_BUILD_TYPE=Release \
	-DCMAKE_OSX_ARCHITECTURES="arm64;x86_64" \
	-DCMAKE_OSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION} \
	-DCMAKE_PREFIX_PATH=/usr/local \
	-DCMAKE_SKIP_RPATH=ON || exit 1

cmake --build build-msp --parallel $NCPU || exit 1

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
cp build-msp/gltron "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" || exit 1

# the game looks for its data in Contents/Resources/Resources
RESOURCES="${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"
cp -R Resources "${RESOURCES}/" || exit 1
# GPL v2; the Git repository doesn't have the text, the 0.70 release does
cp "${PATCH_DIR}/COPYING" "${RESOURCES}/" || exit 1

# bundle the /usr/local library (SDL2)
cd ${BUILT_PRODUCTS_DIR}
"../../MSPBuildSystem/common/copy_dependencies.sh" ${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME} ${FRAMEWORKS_FOLDER_PATH}
cd ..

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
