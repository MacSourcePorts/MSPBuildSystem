# Mad Bomber (billkendrick/madbomber)
# Built from the project's release tags (madbomber-0_2_5 etc.); Buildbot
# passes the tag it built as $2
#
# 0.2.5 is SDL 1.2 (sdl12-compat here). Upstream is moving to SDL3 for 0.3.0:
# the make line and libraries below will need to change for that release, like
# vectoroids' script, including its own SDL3_mixer with module support (the
# music is .it, .mod and .s3m).

# game/app specific values
export APP_VERSION="0.2.5"
export PRODUCT_NAME="madbomber"
export PROJECT_NAME="madbomber"
export PORT_NAME="madbomber"
export ICONSFILENAME="madbomber"
export EXECUTABLE_NAME="madbomber"
export PKGINFO="APPLNBS4"

# constants
source ../common/constants.sh

cd ../../${PROJECT_NAME}

# release tags look like madbomber-0_2_5
if [ -n "$2" ]; then
	APP_VERSION="${2#madbomber-}"
	export APP_VERSION="${APP_VERSION//_/.}"
	echo "Setting version to: $APP_VERSION"
else
	echo "Leaving version at : $APP_VERSION"
fi

rm -rf ${BUILT_PRODUCTS_DIR}
mkdir ${BUILT_PRODUCTS_DIR}

# SDKROOT keeps clang and ld from searching /usr/local on their own
export SDKROOT="$(xcrun --sdk macosx --show-sdk-path)"

# Upstream's own Makefile and source, unchanged: the arch flags ride on CC,
# the data is looked for in data/, and msp_bundle_chdir.c starts the game in
# the bundle's Resources folder, where data/ is. Options and high scores stay
# in ~/.madbomber.
MSP_CC="clang -arch arm64 -arch x86_64 -mmacosx-version-min=${MINIMUM_SYSTEM_VERSION}"
make clean || true
${MSP_CC} -c ../MSPBuildSystem/common/msp_bundle_chdir.c -o msp_bundle_chdir.o || exit 1
make -j$NCPU \
	CC="${MSP_CC}" \
	DATA_PREFIX=data/ \
	SDL_CFLAGS="-I/usr/local/include/SDL -D_GNU_SOURCE=1 -D_THREAD_SAFE" \
	SDL_LDFLAGS="" \
	SDL_LIB="msp_bundle_chdir.o -framework CoreFoundation /usr/local/lib/libSDL_mixer-1.2.0.dylib /usr/local/lib/libSDL_image-1.2.0.dylib /usr/local/lib/libSDLmain.a /usr/local/lib/libSDL-1.2.0.dylib -framework Cocoa" \
	madbomber || exit 1

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
cp "${EXECUTABLE_NAME}" "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/"
cp -R data "${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}/data"
"../MSPBuildSystem/common/copy_dependencies.sh" ${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME} ${BUILT_PRODUCTS_DIR}/${FRAMEWORKS_FOLDER_PATH}

# copy over sdl2 manually as shim for sdl12-compat
cp /usr/local/lib/libSDL2-2.0.0.dylib "${BUILT_PRODUCTS_DIR}/${FRAMEWORKS_FOLDER_PATH}"

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
