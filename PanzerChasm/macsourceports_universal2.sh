# PanzerChasm (Chasm: The Rift)
# Built from the latest code on master: the newest tag (0.3) is from 2017 and
# doesn't build on macOS. Builds of the latest code add the date (constants.sh).

# game/app specific values
export APP_VERSION="0.3"
export PRODUCT_NAME="PanzerChasm"
# the MSPBuildSystem folder; the source checkout is ../../Chasm-Reverse
export PROJECT_NAME="PanzerChasm"
export PORT_NAME="PanzerChasm"
export ICONSFILENAME="PanzerChasm"
export EXECUTABLE_NAME="PanzerChasm"
export PKGINFO="APPLPCSM"

# constants
source ../common/constants.sh
source ../common/signing_values.local
# the /usr/local SDL2 is 11.0+
export MINIMUM_SYSTEM_VERSION="11.0"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}

PATCH_DIR=$PWD

cd ../../Chasm-Reverse

# macOS changes -- see the patch: CSM.BIN (the original DOS one, not the
# remaster's) is looked for in ~/Library/Application Support/ChasmTheRift and
# the folders in it, with an alert if it's missing and a choice of the add-on
# levels if they're there; settings, saves and the log go there too; shaders
# come from the bundle; bigger default window; fixes for an overread in the
# archive code, "pixel size" scaling and holes in the OpenGL sky.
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

# no build rpath, so the bundle can't pick up /usr/local's SDL2; the policy
# version is for CMake 4, as the project asks for CMake 3.1
cmake -G Ninja -S . -B build-msp \
	-DCMAKE_BUILD_TYPE=Release \
	-DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
	-DCMAKE_OSX_ARCHITECTURES="arm64;x86_64" \
	-DCMAKE_OSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION} \
	-DCMAKE_PREFIX_PATH=/usr/local \
	-DCMAKE_SKIP_BUILD_RPATH=ON \
	-DBUILD_TOOLS=OFF || exit 1

cmake --build build-msp --target PanzerChasm --parallel $NCPU || exit 1

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
cp build-msp/PanzerChasm "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" || exit 1

# the shaders of the OpenGL renderer; no game data is bundled
RESOURCES="${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"
cp -R shaders "${RESOURCES}/" || exit 1
cp README.md "${RESOURCES}/"

# bundle the /usr/local libraries (SDL2)
cd ${BUILT_PRODUCTS_DIR}
"../../MSPBuildSystem/common/copy_dependencies.sh" ${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME} ${FRAMEWORKS_FOLDER_PATH}
cd ..

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
