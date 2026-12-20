# REminiscence (Flashback)
# bni's fork, with SDL3, Metal and a CRT shader. Built from the latest code on
# main, as the fork has no tags; APP_VERSION is the version of REminiscence it
# is based on (README.txt). Builds of the latest code add the date
# (constants.sh).

# game/app specific values
export APP_VERSION=$(sed -n 's/^Release version: *//p' ../../REminiscence/README.txt 2>/dev/null | tr -d '\r')
export APP_VERSION="${APP_VERSION:-0.5.6}"
export PRODUCT_NAME="REminiscence"
export PROJECT_NAME="REminiscence"
export PORT_NAME="REminiscence"
export ICONSFILENAME="REminiscence"
export EXECUTABLE_NAME="REminiscence"
export PKGINFO="APPLREMI"

# constants
source ../common/constants.sh
source ../common/signing_values.local
# the arm64 and libc++ floor
export MINIMUM_SYSTEM_VERSION="11.0"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}

# Two source files upstream leaves to the builder: the AdLib emulator
# (Nuked-OPL3, LGPL 2.1+) and the Ogg Vorbis decoder (stb, public domain).
# Pinned commits, downloaded once, next to the other checkouts.
EXTERN_DIR="$(cd ../.. && pwd)/reminiscence-extern"
mkdir -p "${EXTERN_DIR}"
download_extern() { # url sha256 file
	if [ ! -f "${EXTERN_DIR}/$3" ]; then
		curl -fsSL -o "${EXTERN_DIR}/$3.part" "$1" || exit 1
		mv "${EXTERN_DIR}/$3.part" "${EXTERN_DIR}/$3"
	fi
	echo "$2  ${EXTERN_DIR}/$3" | shasum -a 256 -c - || exit 1
}
OPL3_URL="https://raw.githubusercontent.com/nukeykt/Nuked-OPL3/267ec689abd2792469698a85bec1ebb4d57254ce"
STB_URL="https://raw.githubusercontent.com/nothings/stb/033efa1bcb750136ac98e997d53833b758e0089b"
download_extern "${OPL3_URL}/opl3.c" \
	"bb8b987c31760efe1a2d9da4a8815f1a66ef4567749d320f2bca0259ee5ff454" opl3.c
download_extern "${OPL3_URL}/opl3.h" \
	"a84266b8d71a4929f15f573afbe407fd24310b77757d855835dacabf68763679" opl3.h
download_extern "${STB_URL}/stb_vorbis.c" \
	"97a8febc738e6a29fafc8d8bc557c7f17ad3db7ba6544485f59395cc6008b764" stb_vorbis.c

PATCH_DIR=$PWD

cd ../../${PROJECT_NAME}

# macOS changes -- see the patch: game data, settings (rs.cfg), saves,
# screenshots and MT-32 ROMs are in ~/Library/Application Support/Flashback,
# with an alert if the data is missing; AdLib music by default (MT-32 if its
# ROMs are there); Alt+Enter switches between fullscreen and a window; the
# window fits the display; game data isn't needed to build.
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

# ignored by upstream's .gitignore
cp "${EXTERN_DIR}/opl3.c" "${EXTERN_DIR}/opl3.h" "${EXTERN_DIR}/stb_vorbis.c" . || exit 1

rm -rf ${BUILT_PRODUCTS_DIR}
rm -rf build-msp

# no build rpath, so the bundle can't pick up /usr/local's libraries; mt32emu
# is only there as a static library, which upstream's find_library won't find
cmake -G Ninja -S . -B build-msp \
	-DCMAKE_BUILD_TYPE=Release \
	-DCMAKE_OSX_ARCHITECTURES="arm64;x86_64" \
	-DCMAKE_OSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION} \
	-DCMAKE_PREFIX_PATH=/usr/local \
	-DCMAKE_SKIP_BUILD_RPATH=ON \
	-DMT32EMU_LIBRARY=/usr/local/lib/libmt32emu.a || exit 1

cmake --build build-msp --target rs --parallel $NCPU || exit 1

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
cp build-msp/rs "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" || exit 1

# the default settings and the CRT shader; no game data is bundled
RESOURCES="${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"
cp rs.cfg shader.metal README.md README.txt "${RESOURCES}/" || exit 1

# bundle the /usr/local libraries (SDL3, modplug, zlib)
cd ${BUILT_PRODUCTS_DIR}
"../../MSPBuildSystem/common/copy_dependencies.sh" ${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME} ${FRAMEWORKS_FOLDER_PATH}
cd ..

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
