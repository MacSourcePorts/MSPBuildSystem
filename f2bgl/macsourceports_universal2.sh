# f2bgl (cyxx/f2bgl) -- an engine for Fade to Black (1995)
# Built from the last code on master. The repository is archived, so that won't
# change; it's a few commits newer than the last release tag, 0.3.1, and says
# it's that version.

# game/app specific values
export APP_VERSION="0.3.1"
export PRODUCT_NAME="f2bgl"
export PROJECT_NAME="f2bgl"
export PORT_NAME="f2bgl"
export ICONSFILENAME="f2bgl"
export EXECUTABLE_NAME="f2bgl"
export PKGINFO="APPLF2BG"

# constants
source ../common/constants.sh
source ../common/signing_values.local
# the /usr/local libraries are 11.0+
export MINIMUM_SYSTEM_VERSION="11.0"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}

PATCH_DIR=$PWD

cd ../../${PROJECT_NAME}

# macOS changes -- see the patch: game data, settings (f2bgl.cfg, controls.cfg)
# and saved games are in ~/Library/Application Support/FadeToBlack, with an
# alert if the data is missing. The game is found in subfolders and read
# straight from a disc image (.iso, or raw .img/.bin). WildMidi also plays the
# SoundFonts, so FluidSynth isn't needed. Larger window, Retina resolution,
# Command-Return for fullscreen, which keeps the 4:3 picture instead of
# cropping it. Also fixes for the Gravis Ultrasound music (the AdLib version
# was played) and saving after resizing the window with the save menu open.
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
# libraries are linked by path, and zlib is the system's
export SDKROOT="$(xcrun --sdk macosx --show-sdk-path)"
ARCHS="-arch arm64 -arch x86_64 -mmacosx-version-min=${MINIMUM_SYSTEM_VERSION}"

make clean
make -j$NCPU \
	CXX=clang++ \
	CXXFLAGS="${ARCHS} -O2 -DGL_SILENCE_DEPRECATION -MMD -I/usr/local/include/SDL2 -I/usr/local/include" \
	LDFLAGS="${ARCHS} -Wl,-headerpad_max_install_names" \
	LIBS="/usr/local/lib/libSDL2.dylib /usr/local/lib/libWildMidi.dylib -framework OpenGL -lz" \
	f2bgl || exit 1

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
cp f2bgl "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" || exit 1

# the default settings; no game data is bundled
cp f2bgl.cfg controls.cfg README.txt "${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}/" || exit 1

# bundle the /usr/local libraries (SDL2, WildMidi)
cd ${BUILT_PRODUCTS_DIR}
"../../MSPBuildSystem/common/copy_dependencies.sh" "${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" "${FRAMEWORKS_FOLDER_PATH}"
cd ..

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
