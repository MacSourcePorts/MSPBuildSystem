# OpenSupaplex
# Built from the project's release tags (v7.2.2 etc.); Buildbot passes the
# tag it built as $2

# game/app specific values
export APP_VERSION="7.2.2"
export PRODUCT_NAME="OpenSupaplex"
export PROJECT_NAME="open-supaplex"
export PORT_NAME="OpenSupaplex"
export ICONSFILENAME="open-supaplex"
export EXECUTABLE_NAME="opensupaplex"
export PKGINFO="APPLOSPX"

# constants
source ../common/constants.sh
source ../common/signing_values.local
# the /usr/local SDL2 libraries are 11.0+
export MINIMUM_SYSTEM_VERSION="11.0"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}

PATCH_DIR=$PWD

cd ../../${PROJECT_NAME}

# macOS changes -- see the patch. Upstream's macOS code (src/apple/file.m)
# already reads the game files from the bundle and writes config, saves and
# Hall of Fame to ~/Library/Application Support/OpenSupaplex; the patch
# makes it find files in subfolders, and sends the music and sound effects
# (loaded from a relative audio/ path) through it too. Path buffers go from
# 256 to 1024 bytes. Skip if it's already applied.
if ! git apply -R --check "${PATCH_DIR}/msp-macos.patch" 2>/dev/null; then
	git apply "${PATCH_DIR}/msp-macos.patch" || exit 1
fi

# release tags look like v7.2.2
if [ -n "$2" ]; then
	export APP_VERSION="${2#v}"
	echo "Setting version to: $APP_VERSION"
else
	echo "Leaving version at : $APP_VERSION"
fi

rm -rf ${BUILT_PRODUCTS_DIR}
rm -rf build-msp
mkdir -p build-msp

# No Makefile for macOS (upstream uses an Xcode project with its own copies of
# the SDL frameworks), so compile the same sources as that project directly:
# the shared and SDL2 code, with src/apple/file.m in place of src/file.c.
# SDL2 and SDL2_mixer (which plays the .xm music through libxmp) come from
# /usr/local, linked by path; SDKROOT keeps clang and ld from searching
# /usr/local on their own.
# On Apple the code includes <SDL2_mixer/SDL_mixer.h> (the framework
# layout), so that name is pointed at /usr/local's SDL2 headers.
export SDKROOT="$(xcrun --sdk macosx --show-sdk-path)"
mkdir -p build-msp/include
ln -sfn /usr/local/include/SDL2 build-msp/include/SDL2_mixer
SOURCES="$(ls src/*.c | grep -v '^src/file.c$') src/sdl2/*.c src/sdl_common/*.c src/lib/ini/ini.c src/null/virtualKeyboard.c src/apple/file.m"
clang -arch arm64 -arch x86_64 -mmacosx-version-min=${MINIMUM_SYSTEM_VERSION} \
	-O2 -fobjc-arc -fmodules \
	-DHAVE_SDL2 -D_THREAD_SAFE -DNDEBUG \
	-Isrc -Ibuild-msp/include -I/usr/local/include/SDL2 -I/usr/local/include \
	${SOURCES} \
	/usr/local/lib/libSDL2_mixer-2.0.0.dylib /usr/local/lib/libSDL2-2.0.0.dylib \
	-framework Foundation -lm \
	-o build-msp/${EXECUTABLE_NAME} || exit 1

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
cp build-msp/${EXECUTABLE_NAME} "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}"

# the full freeware game (levels, graphics, demos, audio) is in the repo
RESOURCES="${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"
ditto resources "${RESOURCES}"
cp README.md "${RESOURCES}/"

# bundle the /usr/local libraries (SDL2, SDL2_mixer and theirs)
cd ${BUILT_PRODUCTS_DIR}
"../../MSPBuildSystem/common/copy_dependencies.sh" "${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" "${FRAMEWORKS_FOLDER_PATH}"
cd ..

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
