# Jump 'n Bump
# Built from the project's release tags (1.70 etc.); Buildbot passes the tag
# it built as $2

# game/app specific values
export APP_VERSION="1.70"
export PRODUCT_NAME="JumpnBump"
export PROJECT_NAME="jumpnbump"
export PORT_NAME="Jump 'n Bump"
export ICONSFILENAME="jumpnbump"
export EXECUTABLE_NAME="jumpnbump"
export PKGINFO="APPLJNBP"

# constants
source ../common/constants.sh
source ../common/signing_values.local
# the /usr/local SDL2 libraries are 11.0+
export MINIMUM_SYSTEM_VERSION="11.0"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}

PATCH_DIR=$PWD

cd ../../${PROJECT_NAME}

# macOS change -- see the patch: jumpbump.dat is read from the bundle's
# Resources (SDL_GetBasePath) instead of a path relative to the working
# directory. Skip if it's already applied.
if ! git apply -R --check "${PATCH_DIR}/msp-macos.patch" 2>/dev/null; then
	git apply "${PATCH_DIR}/msp-macos.patch" || exit 1
fi

# release tags look like 1.70
if [ -n "$2" ]; then
	export APP_VERSION="${2#v}"
	echo "Setting version to: $APP_VERSION"
else
	echo "Leaving version at : $APP_VERSION"
fi

rm -rf ${BUILT_PRODUCTS_DIR}

# Plain Makefile build, both architectures in one pass (the arch flags ride
# on CC because the Makefile appends to CFLAGS). The SDL2 libraries are
# linked by path rather than -L/usr/local/lib, and only SDL2's own include
# folder is added, so zlib and bzip2 come from the SDK, not /usr/local.
# The data step runs the freshly built gobpack/jnbpack to make
# data/jumpbump.dat from the repo's game files; those tools are built first,
# on their own, as the LIBS override below would pass to them too.
# SDKROOT keeps clang and ld from searching /usr/local on their own
export SDKROOT="$(xcrun --sdk macosx --show-sdk-path)"
MSP_CC="clang -arch arm64 -arch x86_64 -mmacosx-version-min=${MINIMUM_SYSTEM_VERSION}"
make clean
make -j$NCPU CC="${MSP_CC}" modify || exit 1
make -C data || exit 1
make -j$NCPU \
	CC="${MSP_CC}" \
	AR=/usr/bin/ar \
	SDL_CFLAGS="-I/usr/local/include/SDL2 -D_THREAD_SAFE" \
	LIBS="/usr/local/lib/libSDL2_mixer-2.0.0.dylib /usr/local/lib/libSDL2_net-2.0.0.dylib /usr/local/lib/libSDL2-2.0.0.dylib -lbz2 -lz -lm" \
	jumpnbump || exit 1
[ -f data/jumpbump.dat ] || { echo "no data/jumpbump.dat"; exit 1; }

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
cp jumpnbump "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}"

# the game data, built from the repo above
RESOURCES="${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"
cp data/jumpbump.dat "${RESOURCES}/"
cp COPYING AUTHORS README.md "${RESOURCES}/"

# bundle the /usr/local libraries (SDL2, SDL2_mixer, SDL2_net and theirs)
cd ${BUILT_PRODUCTS_DIR}
"../../MSPBuildSystem/common/copy_dependencies.sh" ${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME} ${FRAMEWORKS_FOLDER_PATH}
cd ..

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
