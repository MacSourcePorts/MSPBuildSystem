# xu4 (xu4-engine/u4) -- a remake of Ultima IV: Quest of the Avatar (1985)
# Built from the project's release tags (v1.4.3 etc.); Buildbot passes the tag
# it built as $2

# game/app specific values
export APP_VERSION="1.4.3"
export PRODUCT_NAME="xu4"
export PROJECT_NAME="xu4"
export PORT_NAME="xu4"
export ICONSFILENAME="xu4"
export EXECUTABLE_NAME="xu4"
export PKGINFO="APPLXU4_"

# constants
source ../common/constants.sh
source ../common/signing_values.local
# the /usr/local libraries are 11.0+
export MINIMUM_SYSTEM_VERSION="11.0"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}

PATCH_DIR=$PWD

# The libraries xu4 needs that aren't in /usr/local are built here, as static
# libraries: GLFW (window and input) and Boron (the script language its game
# modules are made with). Their sources are downloaded once into
# download-cache and checked against known hashes. Faun (audio) is one of
# xu4's submodules.
CACHE="${PATCH_DIR}/download-cache"
mkdir -p "${CACHE}"

# fetch $1 (URL) to $2 (file name in the cache) unless it's there with the
# right sha256 ($3)
fetch() {
	if [ ! -f "${CACHE}/$2" ] || ! echo "$3  ${CACHE}/$2" | shasum -a 256 -c - >/dev/null 2>&1; then
		curl -fL -o "${CACHE}/$2.part" "$1" || exit 1
		mv "${CACHE}/$2.part" "${CACHE}/$2"
		echo "$3  ${CACHE}/$2" | shasum -a 256 -c - || exit 1
	fi
}
fetch "https://github.com/glfw/glfw/releases/download/3.4/glfw-3.4.zip" \
	"glfw-3.4.zip" "b5ec004b2712fd08e8861dc271428f048775200a2df719ccf575143ba749a3e9"
# the version xu4's doc/build.md asks for
fetch "https://downloads.sourceforge.net/project/urlan/Boron/boron-2.0.8.tar.gz" \
	"boron-2.0.8.tar.gz" "362fcb260380042db05c332c835640b9959241d153f7f15ae251f8f95d20cbc3"

cd ../../${PROJECT_NAME}

git submodule update --init src/faun || exit 1

# macOS changes -- see the patch: game data, settings and saved games are in
# ~/Library/Application Support/xu4, with an alert if the data is missing, and
# the game modules come from the bundle's Resources. Faun gets a CoreAudio
# backend (it has none for macOS), and Makefile.macosx is redone for GLFW.
# Skip if it's already applied.
if ! git apply -R --check "${PATCH_DIR}/msp-macos.patch" 2>/dev/null; then
	git apply "${PATCH_DIR}/msp-macos.patch" || exit 1
fi

# release tags look like v1.4.3
if [ -n "$2" ]; then
	export APP_VERSION="${2#v}"
	echo "Setting version to: $APP_VERSION"
else
	echo "Leaving version at : $APP_VERSION"
fi

rm -rf ${BUILT_PRODUCTS_DIR}
rm -rf build-msp
mkdir -p build-msp
BUILD="${PWD}/build-msp"

# SDKROOT keeps clang and ld from searching /usr/local on their own; its
# libraries (vorbis, png) are linked by path
export SDKROOT="$(xcrun --sdk macosx --show-sdk-path)"
ARCHS="-arch arm64 -arch x86_64 -mmacosx-version-min=${MINIMUM_SYSTEM_VERSION}"

# GLFW
unzip -q "${CACHE}/glfw-3.4.zip" -d "${BUILD}" || exit 1
cmake -S "${BUILD}/glfw-3.4" -B "${BUILD}/glfw" \
	-DCMAKE_BUILD_TYPE=Release \
	"-DCMAKE_OSX_ARCHITECTURES=arm64;x86_64" \
	-DCMAKE_OSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION} \
	-DCMAKE_AR=/usr/bin/ar -DCMAKE_RANLIB=/usr/bin/ranlib \
	-DGLFW_LIBRARY_TYPE=STATIC \
	-DGLFW_BUILD_EXAMPLES=OFF -DGLFW_BUILD_TESTS=OFF -DGLFW_BUILD_DOCS=OFF \
	-DGLFW_INSTALL=OFF || exit 1
cmake --build "${BUILD}/glfw" --parallel $NCPU || exit 1

# Boron, with the options xu4's dist/Makefile uses. Its Makefile passes the
# contents of config.opt to every compile, so the arch flags go there. The
# boron program this makes packs the game modules below; it isn't bundled.
mkdir "${BUILD}/boron"
tar -xzf "${CACHE}/boron-2.0.8.tar.gz" --strip-components=1 -C "${BUILD}/boron" || exit 1
(
	cd "${BUILD}/boron"
	./configure --no-execute --no-socket --static --thread
	echo " ${ARCHS}" >> config.opt
	make -j$NCPU AR_LIB="/usr/bin/libtool -static -o" boron
	make DESTDIR="${BUILD}/boron-sdk" install-dev
) || exit 1

# Faun, without FLAC (as in xu4's doc/build.md)
mkdir "${BUILD}/faun"
for source in faun support/tmsg; do
	clang ${ARCHS} -O3 -DNDEBUG -DUSE_LOAD_MEM -DUSE_SFX_GEN \
		-Isrc/faun/support -I/usr/local/include \
		-c src/faun/${source}.c -o "${BUILD}/faun/$(basename ${source}).o" || exit 1
done
/usr/bin/libtool -static -o "${BUILD}/faun/libfaun.a" "${BUILD}"/faun/*.o || exit 1

# xu4 1.4.3's Makefile.common wants an event_glfw.cpp that doesn't exist (the
# GLFW events are in screen_glfw.cpp; fixed after that release)
[ -f src/event_glfw.cpp ] || touch src/event_glfw.cpp
make -C src -f Makefile.macosx clean
make -C src -f Makefile.macosx -j$NCPU \
	CC=clang CXX=clang++ \
	VERSION="${APP_VERSION}" \
	PLATFORM_FLAGS="${ARCHS} -I${BUILD}/glfw-3.4/include -I${BUILD}/boron-sdk/include -Ifaun -I/usr/local/include" \
	PLATFORM_LIBS="${BUILD}/glfw/src/libglfw3.a ${BUILD}/faun/libfaun.a ${BUILD}/boron-sdk/lib/libboron.a /usr/local/lib/libvorbisfile.dylib /usr/local/lib/libpng16.dylib" \
	LDFLAGS="-Wl,-headerpad_max_install_names" \
	xu4 || exit 1

# the game modules (graphics, sound, music and shaders that go with the
# player's own Ultima IV files)
rm -f render.pak Ultima-IV.mod U4-Upgrade.mod
make BORON="${BUILD}/boron/boron" render.pak Ultima-IV.mod U4-Upgrade.mod || exit 1

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
cp src/xu4 "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" || exit 1

# Ultima IV itself isn't bundled
RESOURCES="${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"
cp render.pak Ultima-IV.mod U4-Upgrade.mod COPYING AUTHORS README.md "${RESOURCES}/" || exit 1
cat module/Ultima-IV/Credits module/U4-Upgrade/Credits > "${RESOURCES}/Module Credits.txt"

# bundle the /usr/local libraries (vorbisfile, vorbis, ogg, png)
cd ${BUILT_PRODUCTS_DIR}
"../../MSPBuildSystem/common/copy_dependencies.sh" "${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" "${FRAMEWORKS_FOLDER_PATH}"
cd ..

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
