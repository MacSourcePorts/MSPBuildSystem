# Caesar II port (second-impressions/caesar2-port). Upstream already makes a
# universal macOS app, but only ad-hoc signed; this builds it the MSP way so
# the release is signed and notarized.

# game/app specific values
# the version is project(VERSION) in CMakeLists.txt unless a tag is passed
export APP_VERSION=$(sed -nE 's/^project\(caesar2-port VERSION ([0-9.]+).*/\1/p' ../../caesar2-port/CMakeLists.txt)
export PRODUCT_NAME="Caesar2"
export PROJECT_NAME="caesar2-port"
export PORT_NAME="Caesar II"
export ICONSFILENAME="caesar2"
export EXECUTABLE_NAME="caesar2"
export PKGINFO="APPLCSR2"

# constants
source ../common/constants.sh
source ../common/signing_values.local
# the engine is plain C and the /usr/local SDL3's x86_64 slice is 10.14+
# (arm64 is 11.0+ regardless)
export MINIMUM_SYSTEM_VERSION="10.14"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}

PATCH_DIR=$PWD

cd ../../${PROJECT_NAME}

# macOS changes -- see the patch. With no game data given on the command
# line or remembered by the launcher, the game data is looked for in
# ~/Library/Application Support/Caesar2: an installed game there (GOG's,
# with its game.gog CD image, or an old DOS/Windows install), or a disc
# image, ZIP, .c2assets pack or install folder inside it. The launcher's
# file chooser also opens there. Saves and settings stay where upstream
# keeps them, ~/Library/Application Support/second-impressions/caesar2.
# Skip if it's already applied.
if ! git apply -R --check "${PATCH_DIR}/msp-macos.patch" 2>/dev/null; then
	git apply "${PATCH_DIR}/msp-macos.patch"
fi

C2_RELEASE=OFF
if [ -n "$2" ]; then
	export APP_VERSION="${2/v/}"
	C2_RELEASE=ON
	echo "Setting version to: $APP_VERSION"
else
	echo "Leaving version at : $APP_VERSION"
fi
# a tag's pre-release suffix (1.1.0-rc1), which the game shows as its version
C2_VERSION_SUFFIX=""
if [[ "${APP_VERSION}" == *-* ]]; then
	C2_VERSION_SUFFIX="-${APP_VERSION#*-}"
fi

rm -rf ${BUILT_PRODUCTS_DIR}
rm -rf build-msp

# SDL3 comes from /usr/local, zlib from the SDK (macOS ships it).
# libbacktrace is optional and not used. No build rpath: /usr/local/lib
# would win over the bundled Frameworks.
SDK_PATH=$(xcrun --show-sdk-path)
cmake -G Ninja -S . -B build-msp \
	-DCMAKE_BUILD_TYPE=Release \
	-DCMAKE_OSX_ARCHITECTURES="arm64;x86_64" \
	-DCMAKE_OSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION} \
	-DCMAKE_PREFIX_PATH=/usr/local \
	-DZLIB_INCLUDE_DIR="${SDK_PATH}/usr/include" \
	-DZLIB_LIBRARY="${SDK_PATH}/usr/lib/libz.tbd" \
	-DPORT_WITH_LIBBACKTRACE=OFF \
	-DBUILD_TESTING=OFF \
	-DC2_RELEASE=${C2_RELEASE} \
	-DC2_VERSION_SUFFIX=${C2_VERSION_SUFFIX} \
	-DCMAKE_SKIP_BUILD_RPATH=ON

cmake --build build-msp --parallel $NCPU || exit 1

# create the app bundle (CMake makes "Caesar II.app"; the binary is taken
# from it)
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
cp "build-msp/Caesar II.app/Contents/MacOS/Caesar II" "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}"

# licenses, as upstream's own app carries them
RESOURCES="${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"
mkdir -p "${RESOURCES}/licenses"
cp LICENSE third_party/README.md third_party/libsmacker/COPYING third_party/nuked-opl3/LICENSE \
	"${RESOURCES}/licenses/"
cp README.md CHANGELOG.md "${RESOURCES}"

# bundle the /usr/local libraries
cd ${BUILT_PRODUCTS_DIR}
"../../MSPBuildSystem/common/copy_dependencies.sh" ${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME} ${FRAMEWORKS_FOLDER_PATH}
cd ..

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
