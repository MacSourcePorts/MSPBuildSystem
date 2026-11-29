# game/app specific values
# ptitSeb/TreadMarks has no tags, so this builds the latest code, versioned
# from the game's own version (1.7.0) plus the date (e.g. 1.7.0-20261126,
# see constants.sh)
export APP_VERSION="1.7.0"
export PRODUCT_NAME="TreadMarks"
export PROJECT_NAME="TreadMarks"
export PORT_NAME="TreadMarks"
export ICONSFILENAME="treadmarks"
export EXECUTABLE_NAME="TreadMarks"
export PKGINFO="APPLTDMK"

# constants
source ../common/constants.sh
source ../common/signing_values.local
# the /usr/local SFML, GLEW and audio libraries are 11.0+
export MINIMUM_SYSTEM_VERSION="11.0"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}

# SFML 2.x comes from /usr/local (libraries/sfml.sh); SFML_PREFIX can point
# somewhere else for testing
SFML_PREFIX="${SFML_PREFIX:-/usr/local}"

PATCH_DIR=$PWD

cd ../../${PROJECT_NAME}

# macOS changes -- see the patch. The game data is loaded from
# Contents/Resources; settings, scores and logs live in
# ~/Library/Application Support/TreadMarks. Also: the case-insensitive file
# lookup (which also turns the data's backslash paths into slashes) is used
# on macOS too, not just Linux -- without it the menu text doesn't load;
# the Apple Silicon game clock no longer ticks in 42ms steps; glewInit()
# runs again once there's a GL context; the in-game mouse recentering warps
# the cursor instead of posting events (which needs Accessibility access);
# sound effects are positioned relative to the camera (upstream left them
# all at the world origin and passed Euler angles as the listener direction);
# Find.cpp uses std::filesystem; and a 64-bit float write in IFF.cpp is fixed.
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

# C++17 for std::filesystem, which also makes the old 'register' keywords
# an error unless -Wno-register. No build rpath: /usr/local/lib would win
# over the bundled Frameworks.
cmake -G Ninja -S . -B build-msp \
	-DCMAKE_BUILD_TYPE=Release \
	-DCMAKE_OSX_ARCHITECTURES="arm64;x86_64" \
	-DCMAKE_OSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION} \
	-DCMAKE_CXX_STANDARD=17 \
	-DCMAKE_CXX_FLAGS="-Wno-register" \
	-DCMAKE_PREFIX_PATH="${SFML_PREFIX};/usr/local" \
	-DSFML_ROOT="${SFML_PREFIX}" \
	-DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
	-DCMAKE_SKIP_BUILD_RPATH=ON \
	-Wno-dev

cmake --build build-msp --parallel $NCPU || exit 1

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
cp build-msp/src/game/TM "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}"

# the game is freeware and its data is in the repo, so all of it
# (maps, art, sounds, configs, license) goes in Resources
ditto Resources "${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"
cp README.md "${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"

# bundle the /usr/local libraries
cd ${BUILT_PRODUCTS_DIR}
if [ "${SFML_PREFIX}" != "/usr/local" ]; then
	"../../MSPBuildSystem/common/copy_dependencies.sh" ${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME} ${FRAMEWORKS_FOLDER_PATH} "${SFML_PREFIX}/"
else
	"../../MSPBuildSystem/common/copy_dependencies.sh" ${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME} ${FRAMEWORKS_FOLDER_PATH}
fi
cd ..

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
