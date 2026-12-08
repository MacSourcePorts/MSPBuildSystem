# The AMC Squad (AMCDuke32)
# Built from the project's release tags (5.1.0 etc.); Buildbot passes the
# tag it built as $2. The engine's tags don't follow the game's version: the
# 5.1.0 engine is the one AMC Squad 5.2.2 ships with -- the game's own
# version lives in its CON scripts (CODE/AMC_MAIN.CON).

# game/app specific values
export APP_VERSION=$(git -C ../../amcduke32 describe --tags --abbrev=0 2>/dev/null || echo "5.1.0")
export PRODUCT_NAME="AMCSquad"
export PROJECT_NAME="amcduke32"
export PORT_NAME="AMCDuke32"
export ICONSFILENAME="amcduke32"
export EXECUTABLE_NAME="amcsquad"
export PKGINFO="APPLAMCS"

# constants
source ../common/constants.sh
source ../common/signing_values.local
# SDL2, libvpx and libFLAC from /usr/local are built for 11.0
export MINIMUM_SYSTEM_VERSION="11.0"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}

PATCH_DIR=$PWD

cd ../../${PROJECT_NAME}

# macOS changes -- see the patch: the game data (the Windows/Linux release's
# folder), settings, saves and logs all live in
# ~/Library/Application Support/AMCSquad, with an alert if the data is
# missing. Skip if it's already applied.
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

# The GNU makefile defaults to the AMC Squad profile (AMCSQUAD=1); build
# each architecture in turn and lipo them together. STRIP goes on the
# command line (Common.mak assigns it with :=) so a GNU binutils strip in
# /usr/local/bin -- which can't load the @rpath libz -- never gets picked up.
for arch in arm64 x86_64; do
	make veryclean > /dev/null
	make -j$NCPU ARCH=${arch} RELEASE=1 WITHOUT_GTK=1 STRIP=/usr/bin/strip amcsquad || exit 1
	mv amcsquad amcsquad.${arch}
done

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
lipo -create amcsquad.arm64 amcsquad.x86_64 -output "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" || exit 1
rm -f amcsquad.arm64 amcsquad.x86_64

# The startup window shows the "game" image from Resources; use AMC's banner
# (the Windows build's resource) in place of EDuke32's.
RESOURCES="${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"
sips -s format png source/duke3d/rsrc/amcsquad/game.bmp --out "${RESOURCES}/game.png" > /dev/null || exit 1
cp README.md "${RESOURCES}"

# SDL2, libvpx, libFLAC
"../MSPBuildSystem/common/copy_dependencies.sh" "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" "${BUILT_PRODUCTS_DIR}/${FRAMEWORKS_FOLDER_PATH}"

# No game data is bundled: the player copies the AMC Squad release folder's
# contents into ~/Library/Application Support/AMCSquad.

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
