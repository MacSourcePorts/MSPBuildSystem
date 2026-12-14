# BOOM Remake (silverweed/lifish, boom branch) -- a remake of BOOM
# (Factor Software, 1993)
# Built from the project's release tags (1.9.0 etc.); Buildbot passes the
# tag it built as $2

# game/app specific values
export APP_VERSION="1.9.0"
export PRODUCT_NAME="BOOM Remake"
export PROJECT_NAME="lifish"
export PORT_NAME="BOOM Remake"
export ICONSFILENAME="boom"
export EXECUTABLE_NAME="lifish"
export PKGINFO="APPLBOOM"

# constants
source ../common/constants.sh
source ../common/signing_values.local
export BUNDLE_ID="com.macsourceports.BOOMRemake"
# the /usr/local SFML and audio libraries are 11.0+, as is upstream
export MINIMUM_SYSTEM_VERSION="11.0"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}

cd ../../${PROJECT_NAME}

# upstream code as-is: on macOS the game reads its assets from
# Contents/Resources and keeps saves and preferences in
# ~/Library/Application Support/BOOM Remake (same as upstream's own builds)

if [ -n "$2" ]; then
	export APP_VERSION="${2#v}"
	echo "Setting version to: $APP_VERSION"
else
	echo "Leaving version at : $APP_VERSION"
fi

rm -rf ${BUILT_PRODUCTS_DIR}
rm -rf build-msp

# SFML 2.x from /usr/local (libraries/sfml.sh). Upstream points SFML_ROOT
# at its own SFML/install, so SFML_DIR is given directly. No build rpath:
# /usr/local/lib would win over the bundled Frameworks.
cmake -G Ninja -S . -B build-msp \
	-DRELEASE=ON \
	-DCMAKE_BUILD_TYPE=Release \
	-DCMAKE_OSX_ARCHITECTURES="arm64;x86_64" \
	-DCMAKE_OSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION} \
	-DSFML_DIR=/usr/local/lib/cmake/SFML \
	-DCMAKE_SKIP_BUILD_RPATH=ON \
	-Wno-dev || exit 1

cmake --build build-msp --parallel $NCPU || exit 1

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
cp build-msp/lifish "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" || exit 1

# the remake ships with the game's assets (levels, art, music, sounds)
RESOURCES="${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"
ditto assets "${RESOURCES}" || exit 1
cp LICENSE README.md "${RESOURCES}"

# bundle the /usr/local libraries (SFML and its dependencies)
cd ${BUILT_PRODUCTS_DIR}
"../../MSPBuildSystem/common/copy_dependencies.sh" "${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" "${FRAMEWORKS_FOLDER_PATH}"
cd ..

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
