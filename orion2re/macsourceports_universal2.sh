# Orion2 Redone (orion2re, Master of Orion II)
# Built from the project's release tags (v2.0.2 etc.); Buildbot passes the
# tag it built as $2

# game/app specific values
export APP_VERSION=$(cat ../../orion2re/VERSION 2>/dev/null || echo "2.0.2")
export PRODUCT_NAME="orion2re"
export PROJECT_NAME="orion2re"
export PORT_NAME="orion2re"
export ICONSFILENAME="orion2re"
export EXECUTABLE_NAME="orion2re"
export PKGINFO="APPLO2RE"

# constants
source ../common/constants.sh
source ../common/signing_values.local
# C++20 std::filesystem needs 10.15, and Xcode's libc++ floor is 11.0
export MINIMUM_SYSTEM_VERSION="11.0"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}
export BUNDLE_ID="com.macsourceports.orion2re"

PATCH_DIR=$PWD

cd ../../${PROJECT_NAME}

# SDL3, libuv, lz4, miniz, yyjson, Lua and Dear ImGui are vendored
# submodules, built and linked statically
git submodule update --init --recursive || exit 1

# macOS changes -- see the patch. The game uses upstream's user-paths mode
# (Linux's XDG mode) with every directory in
# ~/Library/Application Support/MasterOfOrion2: the original game files (a
# copy of the GOG or Steam install, the folder with ORION2.EXE and the LBX
# files) along with saves, settings (user.cfg, ORION2RE.SET), user mods and
# logs. The app's runtime data (data/base.zip, the mod ZIPs and the default
# orion2re.cfg) is read from the bundle's Resources.
# Skip if it's already applied.
if ! git apply -R --check "${PATCH_DIR}/msp-macos.patch" 2>/dev/null; then
	git apply "${PATCH_DIR}/msp-macos.patch" || exit 1
fi

# release tags look like v2.0.2
if [ -n "$2" ]; then
	export APP_VERSION="${2#v}"
	echo "Setting version to: $APP_VERSION"
else
	echo "Leaving version at : $APP_VERSION"
fi

rm -rf ${BUILT_PRODUCTS_DIR}
rm -rf build-msp

cmake -G Ninja -S . -B build-msp \
	-DCMAKE_BUILD_TYPE=Release \
	-DORION2RE_BUILD_TESTS=OFF \
	-DCMAKE_OSX_ARCHITECTURES="arm64;x86_64" \
	-DCMAKE_OSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION} \
	-DCMAKE_SKIP_BUILD_RPATH=ON || exit 1

cmake --build build-msp --target orion2re --parallel $NCPU || exit 1

# create the app bundle (upstream's own .app is only a symlink to the
# executable beside the game files)
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
cp build-msp/orion2re "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}"

# runtime data: SDL_GetBasePath() is Contents/Resources in a bundle
RESOURCES="${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"
mkdir -p "${RESOURCES}/data/mods"
cp build-msp/data/base.zip "${RESOURCES}/data/"
cp build-msp/data/mods/*.zip "${RESOURCES}/data/mods/"
cp data/orion2re.cfg "${RESOURCES}/data/"
cp LICENSE README.md "${RESOURCES}"

# no third-party dylibs: everything is static
cd ${BUILT_PRODUCTS_DIR}
if otool -L "${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" | grep "^[[:space:]]" | grep -v -e /usr/lib/ -e /System/Library/; then
	echo "unexpected dynamic library dependency"
	exit 1
fi
cd ..

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
