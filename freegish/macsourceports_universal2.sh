# FreeGish (Gish)
# Built from the latest code on master: the newest tag (v2.0.0) has bugs that
# are fixed since (a crash at startup, joysticks). Builds of the latest code
# add the date (constants.sh).

# game/app specific values
export APP_VERSION="2.0.0"
export PRODUCT_NAME="FreeGish"
export PROJECT_NAME="freegish"
export PORT_NAME="FreeGish"
export ICONSFILENAME="freegish"
export EXECUTABLE_NAME="freegish"
export PKGINFO="APPLGISH"

# constants
source ../common/constants.sh
source ../common/signing_values.local
# the /usr/local libraries are 11.0+
export MINIMUM_SYSTEM_VERSION="11.0"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}

PATCH_DIR=$PWD

cd ../../freegish

# macOS changes -- see the patch: the original game's files (version 1.70) are
# used from ~/Library/Application Support/Gish or from Steam, with an alert for
# Steam's default version, 1.81, which can't be used; otherwise the free levels
# in the app are. Fullscreen leaves the display's mode alone, with the 4:3
# picture centered and drawn at the full resolution of Retina displays. Also
# fixes for the lighting colors on little-endian Macs, window events that
# slowed the game down, and saving custom levels. Gish's body collides with
# itself in the campaign, as in the original 1.70 game (missing from the
# released source). The Turbo setting (T on the main menu) is remembered.
# Placeholders for pictures the free levels lack are not shown.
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

# no build rpath, so the bundle can't pick up /usr/local's libraries; OpenAL is
# the system's. No fused multiply-add, so the physics and recorded replays come
# out the same on Apple Silicon and Intel
cmake -G Ninja -S . -B build-msp \
	-DCMAKE_BUILD_TYPE=Release \
	-DCMAKE_C_FLAGS=-ffp-contract=off \
	-DCMAKE_OSX_ARCHITECTURES="arm64;x86_64" \
	-DCMAKE_OSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION} \
	-DCMAKE_PREFIX_PATH=/usr/local \
	-DCMAKE_SKIP_BUILD_RPATH=ON || exit 1

cmake --build build-msp --parallel $NCPU || exit 1

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
# the project puts it in the source folder
mv freegish "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" || exit 1

# FreeGish's own free levels, pictures and sounds; nothing of the original game
RESOURCES="${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"
mkdir -p "${RESOURCES}/datapacks"
cp -R datapacks/freegish "${RESOURCES}/datapacks/" || exit 1
for f in COPYING.txt License.txt README.markdown; do
	cp "$f" "${RESOURCES}/" || exit 1
done

# bundle the /usr/local libraries (SDL2, Vorbis, Ogg, libpng)
cd ${BUILT_PRODUCTS_DIR}
"../../MSPBuildSystem/common/copy_dependencies.sh" ${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME} ${FRAMEWORKS_FOLDER_PATH}
cd ..

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
