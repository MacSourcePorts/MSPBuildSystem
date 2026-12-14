# F-15 Strike Eagle II (f15se2-ex)
# Built from the project's release tags (v0.9.8 etc.); Buildbot passes the
# tag it built as $2

# game/app specific values
export APP_VERSION=$(git -C ../../f15se2-ex describe --tags --abbrev=0 2>/dev/null | sed 's/^v//' || echo "0.9.8")
export PRODUCT_NAME="f15se2-ex"
export PROJECT_NAME="f15se2-ex"
export PORT_NAME="f15se2-ex"
export ICONSFILENAME="f15se2-ex"
export EXECUTABLE_NAME="f15se2-ex"
export PKGINFO="APPLF15E"

# constants
source ../common/constants.sh
source ../common/signing_values.local
# the /usr/local SDL3 is 11.0+
export MINIMUM_SYSTEM_VERSION="11.0"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}

PATCH_DIR=$PWD

cd ../../${PROJECT_NAME}

# macOS changes -- see the patch: the game's files (the DOS v451.03 install)
# are read from ~/Library/Application Support/F15StrikeEagle2, which is
# created on first launch, and the HallFame pilot roster is written there.
# F15SE2_DIR and --game still override it. The in-game version string drops
# git's -dirty suffix (the patch itself dirties the tree). Skip if it's
# already applied.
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

# SDL3 from /usr/local; Nuked-OPL3 is fetched by upstream's CMake (no
# releases, pinned commit). Upstream's rpath is @executable_path only.
cmake -G Ninja -S . -B build-msp \
	-DCMAKE_BUILD_TYPE=Release \
	-DCMAKE_OSX_ARCHITECTURES="arm64;x86_64" \
	-DCMAKE_OSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION} \
	-DCMAKE_PREFIX_PATH=/usr/local \
	-DDOWNLOAD_DEPENDENCIES=OFF \
	-Wno-dev || exit 1

cmake --build build-msp --target f15se2 mirror_assets --parallel $NCPU || exit 1

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
cp build-msp/f15se2-ex "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" || exit 1

# The optional HD sprite overlays are looked up beside SDL_GetBasePath(),
# which is Contents/Resources in an app bundle. No game data is bundled:
# the player copies the DOS game's files into
# ~/Library/Application Support/F15StrikeEagle2.
RESOURCES="${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"
ditto assets "${RESOURCES}/assets" || exit 1
rm -f "${RESOURCES}/assets/README.md"
cp LICENSE README.md "${RESOURCES}"

# bundle the /usr/local libraries (SDL3)
cd ${BUILT_PRODUCTS_DIR}
"../../MSPBuildSystem/common/copy_dependencies.sh" "${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" "${FRAMEWORKS_FOLDER_PATH}"
cd ..

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
