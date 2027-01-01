# OpenDE (jarmitage99/OpenDE) -- a new engine for Deus Ex (2000)
# Built from the project's release tags (1.0.7 etc., no "v"); Buildbot passes
# the tag it built as $2

# game/app specific values
export APP_VERSION=$(git -C ../../OpenDE describe --tags --abbrev=0 2>/dev/null || echo "1.0.7")
export PRODUCT_NAME="OpenDE"
export PROJECT_NAME="OpenDE"
export PORT_NAME="OpenDE"
export ICONSFILENAME="OpenDE"
export EXECUTABLE_NAME="OpenDE"
export PKGINFO="APPLOPDE"

# constants
source ../common/constants.sh
source ../common/signing_values.local
export MINIMUM_SYSTEM_VERSION="11.0"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}

PATCH_DIR=$PWD

cd ../../${PROJECT_NAME}

# macOS changes -- see the patch: the game's files are found in
# ~/Library/Application Support/DeusEx (or a folder inside it), with an alert
# if they're missing; settings and saves are in OpenDE inside that folder.
# First launch is full screen at the desktop's size, Retina resolution,
# Command-Return switches full screen. Resizing no longer garbles the picture
# or crashes. Drops linker flags clang rejects.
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
mkdir -p build-msp

# SDL2, protobuf and GameNetworkingSockets are the project's own copies, linked
# statically. Only OpenSSL comes from /usr/local, through a folder that holds
# just its headers: /usr/local/include has a different protobuf, which would
# be found before the project's. SDKROOT keeps clang from searching /usr/local
# on its own.
export SDKROOT="$(xcrun --sdk macosx --show-sdk-path)"
OPENSSL_INCLUDE="$PWD/build-msp/openssl-include"
mkdir -p "${OPENSSL_INCLUDE}"
ln -s /usr/local/include/openssl "${OPENSSL_INCLUDE}/openssl"

# No game data path is compiled in
cmake -G Ninja -S . -B build-msp \
	-DCMAKE_BUILD_TYPE=Release \
	-DCMAKE_OSX_ARCHITECTURES="arm64;x86_64" \
	-DCMAKE_OSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION} \
	-DCMAKE_OSX_SYSROOT="${SDKROOT}" \
	-DCMAKE_SKIP_BUILD_RPATH=ON \
	-DOPENSSL_INCLUDE_DIR="${OPENSSL_INCLUDE}" \
	-DOPENSSL_SSL_LIBRARY=/usr/local/lib/libssl.3.dylib \
	-DOPENSSL_CRYPTO_LIBRARY=/usr/local/lib/libcrypto.3.dylib \
	-DDEUSEX_GAME_DATA="" \
	-DSKIP_QA=ON \
	-DSKIP_UT=ON \
	-Wno-dev || exit 1

cmake --build build-msp --target deusex --parallel $NCPU || exit 1

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
cp build-msp/bin/deusex "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" || exit 1

# No game data is bundled
cp LICENSE README.md "${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}/" || exit 1

# bundle the /usr/local libraries (OpenSSL, for multiplayer)
cd ${BUILT_PRODUCTS_DIR}
"../../MSPBuildSystem/common/copy_dependencies.sh" "${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" "${FRAMEWORKS_FOLDER_PATH}"
cd ..

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
