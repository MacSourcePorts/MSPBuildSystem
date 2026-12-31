# hode (cyxx/hode) -- an engine for Heart of Darkness (1998)
# Built from the last code on main, which is the last release, 0.2.9g. The
# repository is archived, so that won't change. MaximLopez/HeartOfDarkness-SDL
# is a copy of an older version (0.2.9f) without changes to the code.

# game/app specific values
export APP_VERSION="0.2.9g"
export PRODUCT_NAME="hode"
export PROJECT_NAME="hode"
export PORT_NAME="hode"
export ICONSFILENAME="hode"
export EXECUTABLE_NAME="hode"
export PKGINFO="APPLHODE"

# constants
source ../common/constants.sh
source ../common/signing_values.local
# the /usr/local libraries are 11.0+
export MINIMUM_SYSTEM_VERSION="11.0"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}

PATCH_DIR=$PWD

cd ../../${PROJECT_NAME}

# macOS changes -- see the patch: game data, settings (hode.ini), progress and
# screenshots are in ~/Library/Application Support/HeartOfDarkness, with an
# alert if the data is missing. The game is found in subfolders and read
# straight from the CD-ROM's installer or a disc image (.iso, or raw
# .bin/.img). Larger window, Retina resolution, Command-Return for fullscreen.
# Start and Back on a controller ask before quitting. Also fixes for the
# nearest and linear scalers when the screen shakes.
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

# SDKROOT keeps clang and ld from searching /usr/local on their own; its
# library is linked by path, and zlib is the system's
export SDKROOT="$(xcrun --sdk macosx --show-sdk-path)"
ARCHS="-arch arm64 -arch x86_64 -mmacosx-version-min=${MINIMUM_SYSTEM_VERSION}"

make clean
make -j$NCPU \
	CXX=clang++ \
	CXXFLAGS="${ARCHS} -O2" \
	SDL_CFLAGS="-I/usr/local/include/SDL2" \
	LDFLAGS="${ARCHS} -Wl,-headerpad_max_install_names" \
	SDL_LIBS="/usr/local/lib/libSDL2.dylib" \
	hode || exit 1

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
cp hode "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" || exit 1

# the default settings; no game data is bundled
cp hode.ini README.txt "${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}/" || exit 1

# bundle the /usr/local library (SDL2)
cd ${BUILT_PRODUCTS_DIR}
"../../MSPBuildSystem/common/copy_dependencies.sh" "${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" "${FRAMEWORKS_FOLDER_PATH}"
cd ..

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
