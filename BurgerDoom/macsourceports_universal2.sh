# game/app specific values
export APP_VERSION="2.0.1"
export PRODUCT_NAME="BurgerDoom"
export PROJECT_NAME="BurgerDoom"
export PORT_NAME="BurgerDoom"
export ICONSFILENAME="BurgerDoom"
export EXECUTABLE_NAME="BurgerDoom"
export PKGINFO="APPLBGDM"

# constants
source ../common/constants.sh
export MINIMUM_SYSTEM_VERSION="10.15"

PATCH_DIR=$PWD

cd ../../${PROJECT_NAME}

if [ -n "$2" ]; then
	export APP_VERSION="${2/v/}"
	echo "Setting version to: $APP_VERSION"
else
	echo "Leaving version at : $APP_VERSION"
fi

# macOS changes -- see the patch:
# - game data (REZFILE, PREZFILE, Music/, Sounds/, startup/, etc.) is read from
#   ~/Library/Application Support/BurgerDoom instead of the bundle's
#   Contents/Resources, since we don't ship it; DoomPrefs goes there too, and the
#   "data not found" dialog names that folder
# - upstream's bundle_deps.cmake POST_BUILD step is dropped: it misreads otool's
#   output for universal binaries and fails the build, and we bundle with
#   copy_dependencies.sh and sign ourselves anyway
# Skip if it's already applied.
if ! git apply -R --check "${PATCH_DIR}/msp-macos.patch" 2>/dev/null; then
	git apply "${PATCH_DIR}/msp-macos.patch" || exit 1
fi

rm -rf ${BUILT_PRODUCTS_DIR}

mkdir ${BUILT_PRODUCTS_DIR}
mkdir -p ${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}
mkdir -p ${BUILT_PRODUCTS_DIR}/${FRAMEWORKS_FOLDER_PATH}
cd ${BUILT_PRODUCTS_DIR}
cmake \
-DCMAKE_OSX_ARCHITECTURES="arm64;x86_64" \
-DCMAKE_OSX_DEPLOYMENT_TARGET=10.15 \
..
cmake --build . --parallel $NCPU
# upstream builds its own DOOM3DO.app; pull the binary and shaders out into our bundle
cp DOOM3DO.app/Contents/MacOS/DOOM3DO ${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}
# shaders are looked up under SDL_GetBasePath(), which is Contents/Resources in a bundle
mkdir -p ${UNLOCALIZED_RESOURCES_FOLDER_PATH}
cp -R DOOM3DO.app/Contents/Resources/shaders ${UNLOCALIZED_RESOURCES_FOLDER_PATH}/
"../../MSPBuildSystem/common/copy_dependencies.sh" ${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME} ${FRAMEWORKS_FOLDER_PATH}

cd ..

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"