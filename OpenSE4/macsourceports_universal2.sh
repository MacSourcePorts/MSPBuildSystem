# Space Empires IV (OpenSE4)
# Built from the project's release tags (v0.15.1 etc.); Buildbot passes the
# tag it built as $2

# game/app specific values
export APP_VERSION=$(git -C ../../OpenSE4 describe --tags --abbrev=0 2>/dev/null | sed 's/^v//' || echo "0.15.1")
export PRODUCT_NAME="OpenSE4"
export PROJECT_NAME="OpenSE4"
export PORT_NAME="OpenSE4"
export ICONSFILENAME="OpenSE4"
export EXECUTABLE_NAME="opense4"
export PKGINFO="APPLOSE4"

# constants
source ../common/constants.sh
source ../common/signing_values.local
# libc++'s std::format (floating point, inside the header itself) needs 13.3,
# as with mdk-sdl; nothing else needs newer
export MINIMUM_SYSTEM_VERSION="13.3"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}
export BUNDLE_ID="com.macsourceports.opense4"

PATCH_DIR=$PWD

cd ../../${PROJECT_NAME}

# macOS changes -- see the patch: the game data (a copy of the Steam
# install's folder, the one with Data, Pictures and Sounds) is found in
# ~/Library/Application Support/SpaceEmpiresIV as well as in the Steam
# libraries upstream searches, and the mods that come with OpenSE4
# (Hegemon) are read from the bundle's Resources. Settings, saves and logs
# are upstream's own ~/Library/Application Support/OpenSE4.
# Skip if it's already applied.
if ! git apply -R --check "${PATCH_DIR}/msp-macos.patch" 2>/dev/null; then
	git apply "${PATCH_DIR}/msp-macos.patch" || exit 1
fi

# release tags look like v0.15.1
if [ -n "$2" ]; then
	export APP_VERSION="${2#v}"
	echo "Setting version to: $APP_VERSION"
else
	echo "Leaving version at : $APP_VERSION"
fi

rm -rf ${BUILT_PRODUCTS_DIR}
rm -rf build-msp

# upstream's "dist" preset: SDL3 built from source and linked statically,
# fonts and learning content built into the executable, no source-tree paths.
# glslc (shaderc) comes from /usr/local/bin.
cmake -G Ninja -S . -B build-msp \
	-DCMAKE_BUILD_TYPE=Release \
	-DOPENSE4_STATIC=ON \
	-DOPENSE4_EMBED_RESOURCES=ON \
	-DOPENSE4_DEV_PATHS=OFF \
	-DOPENSE4_BUILD_TESTS=OFF \
	-DCMAKE_OSX_ARCHITECTURES="arm64;x86_64" \
	-DCMAKE_OSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION} \
	-DCMAKE_SKIP_BUILD_RPATH=ON || exit 1

cmake --build build-msp --target opense4 --parallel $NCPU || exit 1

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
cp build-msp/opense4 "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" || exit 1

# SDL_GetBasePath() is Contents/Resources in a bundle: the assets folder
# (fonts, lessons, manual; also built in, files on disk win). The bundled
# mods (mods/bundled.txt) go in Resources/mods, where the patch looks.
RESOURCES="${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"
cp -R assets "${RESOURCES}/assets"
mkdir -p "${RESOURCES}/mods"
for mod in $(sed -e 's/#.*//' -e 's/[[:space:]]*$//' -e 's/^[[:space:]]*//' mods/bundled.txt | grep -v '^$'); do
	git ls-files -z -- "mods/$mod" | while IFS= read -r -d '' file; do
		mkdir -p "${RESOURCES}/$(dirname "$file")"
		cp "$file" "${RESOURCES}/$file"
	done
done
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
