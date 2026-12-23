# Lilium Salvation (Dark Salvation)
# Clover.moe's ioquake3-based engine for Mangled Eye Studios' Dark Salvation.
# Built from the latest code on master; the project has no tags or releases.

# game/app specific values
export PRODUCT_NAME="Lilium Salvation"
export PROJECT_NAME="lilium-salvation"
export PORT_NAME="Lilium Salvation"
export ICONSFILENAME="lilium-salvation"
export EXECUTABLE_NAME="lilium-salvation"
export PKGINFO="APPLLILS"

# Set before constants.sh so a dated build (MSP_VERSION_DATE) dates it.
export APP_VERSION=$(sed -n 's/^VERSION=\(.*\)$/\1/p' ../../lilium-salvation/Makefile)

# constants
source ../common/constants.sh
source ../common/signing_values.local
export BUNDLE_ID="com.macsourceports.LiliumSalvation"
# the engine is all C, and the SDL2 in its repo goes back to 10.9 on Intel
export MINIMUM_SYSTEM_VERSION="10.9"
# same as upstream's own bundle: the engine doesn't handle Retina resolutions
export HIGH_RESOLUTION_CAPABLE="false"
# Dark Salvation's game code is only available as QVMs. On Intel the engine
# compiles them to machine code, and the hardened runtime kills it for running
# that without allow-unsigned-executable-memory. (arm64 interprets them.)
export ENTITLEMENTS_FILE="../MSPBuildSystem/lilium-salvation/lilium-salvation.entitlements"

PATCH_DIR=$PWD

cd ../../${PROJECT_NAME}

# Our changes -- see the patch: if the game files are missing, the folder for
# them is created and the error says where to copy them. The default renderer starts at the desktop resolution, as the
# OpenGL 2 one does, not at 640x480.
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
rm -rf build

# Voice chat is left out: the engine would open the microphone at launch, and
# macOS would ask for permission, for a single-player game.
build_arch() { # arch minimum
	make -j$NCPU PLATFORM=darwin ARCH=$1 MACOSX_VERSION_MIN=$2 \
		BUILD_SERVER=0 BUILD_GAME_SO=0 BUILD_GAME_QVM=0 \
		BUILD_BASEGAME=0 BUILD_MISSIONPACK=0 \
		USE_VOIP=0 USE_MUMBLE=0 || exit 1
}
build_arch x86_64 ${MINIMUM_SYSTEM_VERSION}
build_arch arm64 11.0

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
MACOS="${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}"
FRAMEWORKS="${BUILT_PRODUCTS_DIR}/${FRAMEWORKS_FOLDER_PATH}"
RESOURCES="${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"

lipo -create -output "${MACOS}/${EXECUTABLE_NAME}" \
	build/release-darwin-x86_64/lilium-salvation_x86_64 \
	build/release-darwin-arm64/lilium-salvation_arm64 || exit 1

# each architecture looks for renderers with its own name
for arch in x86_64 arm64; do
	cp build/release-darwin-${arch}/lilium-salvation-renderer-opengl[12]_${arch}.dylib "${MACOS}/" || exit 1
done

# the universal SDL2 from the engine's repo, not /usr/local's: that one is 11.0+
mkdir -p "${FRAMEWORKS}"
cp code/libs/macosx-ub2/libSDL2-2.0.0.dylib "${FRAMEWORKS}/" || exit 1
SDL_ID=$(otool -arch arm64 -D "${FRAMEWORKS}/libSDL2-2.0.0.dylib" | tail -1)
install_name_tool -id "@rpath/libSDL2-2.0.0.dylib" "${FRAMEWORKS}/libSDL2-2.0.0.dylib" || exit 1
for file in "${MACOS}"/*; do
	install_name_tool -change "${SDL_ID}" "@rpath/libSDL2-2.0.0.dylib" "${file}" || exit 1
done
install_name_tool -add_rpath @executable_path/../Frameworks "${MACOS}/${EXECUTABLE_NAME}" || exit 1

cp README.md COPYING.txt "${RESOURCES}/" || exit 1

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1" "entitlements"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
