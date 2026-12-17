# C-Dogs SDL
# Built from the project's release tags (2.5.0 etc.); Buildbot passes the tag
# it built as $2

# game/app specific values
export APP_VERSION="2.5.0"
export PRODUCT_NAME="C-Dogs SDL"
export PROJECT_NAME="cdogs-sdl"
export PORT_NAME="C-Dogs SDL"
export ICONSFILENAME="cdogs-sdl"
export EXECUTABLE_NAME="cdogs-sdl"
export PKGINFO="APPLCDOG"

# constants
source ../common/constants.sh
source ../common/signing_values.local
export BUNDLE_ID="com.macsourceports.CDogsSDL"
# the /usr/local SDL2 libraries are 11.0+
export MINIMUM_SYSTEM_VERSION="11.0"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}

# cmake and protoc come from /usr/local
export PATH="/usr/local/bin:$PATH"

PATCH_DIR=$PWD

cd ../../${PROJECT_NAME}

# macOS changes -- see the patch: the game data is read from the bundle's
# Resources (SDL_GetBasePath) instead of a path relative to the working
# directory, and the config, scores and autosaves go in
# ~/Library/Application Support/CDogs instead of ~/.config/cdogs-sdl.
# Skip if it's already applied.
if ! git apply -R --check "${PATCH_DIR}/msp-macos.patch" 2>/dev/null; then
	git apply "${PATCH_DIR}/msp-macos.patch" || exit 1
fi

# Upstream hard-sets CMAKE_OSX_DEPLOYMENT_TARGET (10.13 at 2.5.0, 12.0 on
# master), which beats -D on the command line; set it to ours instead. Done
# here rather than in the patch since the line changes between releases.
sed -i '' -E "s/^set\(CMAKE_OSX_DEPLOYMENT_TARGET [0-9.]+\)/set(CMAKE_OSX_DEPLOYMENT_TARGET ${MINIMUM_SYSTEM_VERSION})/" CMakeLists.txt

# release tags look like 2.5.0
if [ -n "$2" ]; then
	export APP_VERSION="${2#v}"
	echo "Setting version to: $APP_VERSION"
else
	echo "Leaving version at : $APP_VERSION"
fi

rm -rf ${BUILT_PRODUCTS_DIR}
rm -rf build-msp

# SDL2 and SDL2_mixer from /usr/local; enet and nanopb are vendored.
# No campaign editor (a separate OpenGL tool). No build rpath: /usr/local/lib
# would win over the bundled Frameworks.
cmake -B build-msp \
	-DCMAKE_BUILD_TYPE=Release \
	-DCMAKE_OSX_ARCHITECTURES="arm64;x86_64" \
	-DCMAKE_PREFIX_PATH=/usr/local \
	-DCMAKE_SKIP_BUILD_RPATH=ON \
	-DBUILD_EDITOR=OFF \
	-DBUILD_TESTING=OFF \
	. || exit 1

cmake --build build-msp --parallel $NCPU --target cdogs-sdl || exit 1

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
cp build-msp/src/cdogs-sdl "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}"

# the game data (all of it is in the repo) goes in Resources
RESOURCES="${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"
for item in data missions dogfights graphics music sounds; do
	rsync -a --exclude '*.blend' "${item}" "${RESOURCES}/"
done
ditto doc "${RESOURCES}/doc"
cp COPYING README.md "${RESOURCES}/"

# bundle the /usr/local libraries (SDL2, SDL2_mixer and theirs)
cd ${BUILT_PRODUCTS_DIR}
"../../MSPBuildSystem/common/copy_dependencies.sh" "${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" "${FRAMEWORKS_FOLDER_PATH}"
cd ..

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
