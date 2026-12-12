# Cytadela
# The 2013 1.1.0 release is the last one and there's no repository, so this
# downloads the source tarball from SourceForge (checked against a known
# hash) into ../../cytadela and builds that. The game data (the GPL'd
# conversion of the 1995 Amiga game's art, levels, music and videos) is in
# the tarball and goes in the bundle's Resources.

# game/app specific values
export APP_VERSION="1.1.0"
export PRODUCT_NAME="Cytadela"
export PROJECT_NAME="cytadela"
export PORT_NAME="Cytadela"
export ICONSFILENAME="cytadela"
export EXECUTABLE_NAME="cytadela"
export PKGINFO="APPLCYTA"

# constants
source ../common/constants.sh
source ../common/signing_values.local
# the libraries from /usr/local (libvpx, libvorbis, SDL) are built for 11.0
export MINIMUM_SYSTEM_VERSION="11.0"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}
export BUNDLE_ID="com.macsourceports.cytadela"

SOURCE_URL="https://downloads.sourceforge.net/project/cytadela/cytadela/1.1.0/cytadela-1.1.0.tar.bz2"
SOURCE_FILE="cytadela-1.1.0.tar.bz2"
SOURCE_SHA256="90497fe473639ff2fefc68ab44d22936ea5b335e05595b966454cb53f1f42fbe"

PATCH_DIR=$PWD

# fetch the tarball once and keep it next to the source folder
mkdir -p "../../${PROJECT_NAME}"
cd "../../${PROJECT_NAME}" || exit 1
if [ ! -f "../${SOURCE_FILE}" ] || ! echo "${SOURCE_SHA256}  ../${SOURCE_FILE}" | shasum -a 256 -c - >/dev/null 2>&1; then
	curl -fL -o "../${SOURCE_FILE}" "${SOURCE_URL}" || exit 1
	echo "${SOURCE_SHA256}  ../${SOURCE_FILE}" | shasum -a 256 -c - || exit 1
fi

# start from a clean copy of the release every time
find . -mindepth 1 -maxdepth 1 -exec rm -rf {} +
tar -xjf "../${SOURCE_FILE}" --strip-components=1 || exit 1

# macOS changes -- see the patch: the intro and outro videos are played
# with libvpx/libvorbis and a small built-in WebM reader instead of libVLC,
# and the config and saves go in ~/Library/Application Support/Cytadela
# instead of ~/.cytadela. The game already finds its data in the bundle's
# Resources on macOS.
git apply "${PATCH_DIR}/msp-macos.patch" || exit 1

rm -rf ${BUILT_PRODUCTS_DIR}
rm -rf build-msp
mkdir -p build-msp

# no configure: it looks for GL/gl.h and libGL. The game is a plain list of
# C++ files, compiled for both architectures at once. SDL 1.2 is
# sdl12-compat (libraries/sdl12-compat.sh), with SDL_mixer 1.2 for the
# .mod music; libvpx goes in statically.
CXXFLAGS="-O2 -arch arm64 -arch x86_64 -mmacosx-version-min=${MINIMUM_SYSTEM_VERSION} \
	-DGL_SILENCE_DEPRECATION -Wno-deprecated-declarations -Wno-non-c-typedef-for-linkage \
	-Wno-c++11-narrowing -Isrc -I/usr/local/include"
OBJS=""
for src in src/*.cpp src/cmf/*.cpp; do
	obj="build-msp/$(basename "${src%.cpp}").o"
	clang++ ${CXXFLAGS} -c "$src" -o "$obj" &
	OBJS="$OBJS $obj"
	# keep at most NCPU compiles running
	while [ $(jobs -rp | wc -l) -ge ${NCPU} ]; do sleep 0.1; done
done
for job in $(jobs -p); do wait $job || exit 1; done

clang++ -arch arm64 -arch x86_64 -mmacosx-version-min=${MINIMUM_SYSTEM_VERSION} ${OBJS} \
	-L/usr/local/lib -lSDLmain -lSDL -lSDL_mixer /usr/local/lib/libvpx.a -lvorbis -logg \
	-framework OpenGL -framework Cocoa \
	-o "build-msp/${EXECUTABLE_NAME}" || exit 1

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
cp "build-msp/${EXECUTABLE_NAME}" "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" || exit 1

# the game chdirs to Contents/Resources and reads obj, tex, sounds, music,
# video and locale from there
RESOURCES="${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"
for dir in locale music obj sounds tex video; do
	cp -R "data/$dir" "${RESOURCES}/$dir" || exit 1
done
find "${RESOURCES}" -name 'Makefile*' -delete
cp -R data/doc "${RESOURCES}/doc"
cp COPYING README AUTHORS ChangeLog "${RESOURCES}"

"../MSPBuildSystem/common/copy_dependencies.sh" "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" "${BUILT_PRODUCTS_DIR}/${FRAMEWORKS_FOLDER_PATH}"

# sdl12-compat loads SDL2 at runtime, so nothing links to it: copy it in
cp /usr/local/lib/libSDL2-2.0.0.dylib "${BUILT_PRODUCTS_DIR}/${FRAMEWORKS_FOLDER_PATH}" || exit 1

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
