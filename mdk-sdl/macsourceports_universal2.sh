# MDK (mdk-sdl)
# Built from the project's release tags (v2.0.0 etc.); Buildbot passes the
# tag it built as $2

# game/app specific values
export APP_VERSION=$(git -C ../../mdk-sdl describe --tags --abbrev=0 2>/dev/null | sed 's/^v//' || echo "2.0.0")
export PRODUCT_NAME="mdk-sdl"
export PROJECT_NAME="mdk-sdl"
export PORT_NAME="mdk-sdl"
export ICONSFILENAME="mdk-sdl"
export EXECUTABLE_NAME="mdk-sdl"
export PKGINFO="APPLMDKS"

# constants
source ../common/constants.sh
source ../common/signing_values.local
# libc++'s std::format (floating point) needs 13.3; upstream's own macOS
# builds have the same minimum
export MINIMUM_SYSTEM_VERSION="13.3"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}

PATCH_DIR=$PWD

cd ../../${PROJECT_NAME}

# macOS changes -- see the patch: the game's data (the GOG or Steam
# install's TRAVERSE, MISC, FALL3D and STREAM folders) is read from
# ~/Library/Application Support/MDK, with an alert if it's missing, and the
# settings, saves and mods go there too instead of beside the executable
# (inside the app bundle). Skip if it's already applied.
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

# SDL3 is upstream's vendored copy (third_party/SDL), linked statically;
# the shaders are compiled with dxc and spirv-cross from the Vulkan SDK
# (/usr/local/bin) and embedded. Nothing from /usr/local is linked.
cmake -G Ninja -S . -B build-msp \
	-DCMAKE_BUILD_TYPE=Release \
	-DCMAKE_OSX_ARCHITECTURES="arm64;x86_64" \
	-DCMAKE_OSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION} \
	-DMDK_PLATFORM=osx-arm64 \
	-DMDK_BUILD_TESTS=OFF \
	-DDXC=$(command -v dxc) \
	-DSPIRV_CROSS=$(command -v spirv-cross) || exit 1

cmake --build build-msp --target mdk --parallel $NCPU || exit 1

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
cp build-msp/mdk-sdl "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}"

# No game data is bundled: the player copies the MDK install's folders into
# ~/Library/Application Support/MDK.
RESOURCES="${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"
cp LICENSE README.md "${RESOURCES}"

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
