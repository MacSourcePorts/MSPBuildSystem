# The Castles of Dr. Creep (segrax/DrCreep)
# master is ahead of the last tag (1.3), so this builds the latest code,
# versioned from the game's own version plus the date (e.g. 1.3-20261128,
# see constants.sh)

# game/app specific values
export APP_VERSION="1.3"
export PRODUCT_NAME="DrCreep"
export PROJECT_NAME="DrCreep"
export PORT_NAME="The Castles of Dr. Creep"
export ICONSFILENAME="drcreep"
export EXECUTABLE_NAME="DrCreep"
export PKGINFO="APPLCREP"

# constants
source ../common/constants.sh
source ../common/signing_values.local
# the /usr/local SDL2 is 11.0+
export MINIMUM_SYSTEM_VERSION="11.0"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}

PATCH_DIR=$PWD

cd ../../${PROJECT_NAME}

# macOS changes -- see the patch. A CMake build (upstream has a Makefile
# and Visual Studio / Xcode 4 projects). The game data is looked for in
# ~/Library/Application Support/DrCreep: a C64 disk image (.d64) of the
# game, as upstream wants in its data folder. If the Steam release is
# installed (its Mac build has been broken since 2016), its loose game
# files are used too, so no D64 is needed. Saved games, high scores and
# the builder's castle disks go in the Application Support folder. Also:
# CHAR.ROM and the controls screens come from Contents/Resources, errors
# show a dialog instead of waiting on a console, the own-castles folder is
# read from the right place, and Control works as the action button as
# well as Space (the controls screen shows Control).
# Skip if it's already applied.
if ! git apply -R --check "${PATCH_DIR}/msp-macos.patch" 2>/dev/null; then
	git apply "${PATCH_DIR}/msp-macos.patch"
fi

if [ -n "$2" ]; then
	export APP_VERSION="${2/v/}"
	echo "Setting version to: $APP_VERSION"
else
	echo "Leaving version at : $APP_VERSION"
fi

rm -rf ${BUILT_PRODUCTS_DIR}
rm -rf build-msp

# SDL2 comes from /usr/local. No build rpath: /usr/local/lib would win
# over the bundled Frameworks.
cmake -G Ninja -S . -B build-msp \
	-DCMAKE_BUILD_TYPE=Release \
	-DCMAKE_OSX_ARCHITECTURES="arm64;x86_64" \
	-DCMAKE_OSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION} \
	-DCMAKE_PREFIX_PATH=/usr/local \
	-DCMAKE_SKIP_BUILD_RPATH=ON

cmake --build build-msp --parallel $NCPU || exit 1

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
cp build-msp/DrCreep "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}"

# the C64 character ROM and the controls screens upstream ships, plus the
# docs and license
RESOURCES="${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"
cp run/data/char.rom "${RESOURCES}/CHAR.ROM"
cp run/keyboard.bmp run/joystick.bmp "${RESOURCES}"
cp ReadMe.md ReadMe.txt License.txt manual.pdf "${RESOURCES}"

# bundle the /usr/local libraries
cd ${BUILT_PRODUCTS_DIR}
"../../MSPBuildSystem/common/copy_dependencies.sh" ${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME} ${FRAMEWORKS_FOLDER_PATH}
cd ..

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
