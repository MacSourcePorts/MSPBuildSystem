# Prehistorik 2 Reboot (ZoliQua/Prehistorik-2-Reboot) -- a fork of the blues
# engine (cyxx/blues) for Prehistorik 2 (Titus, 1993)
# Built from the project's release tags (v0.4.1 etc.); Buildbot passes the tag
# it built as $2

# game/app specific values
export APP_VERSION="0.5.0"
export PRODUCT_NAME="Prehistorik 2 Reboot"
export PROJECT_NAME="prehistorik2"
export PORT_NAME="Prehistorik 2 Reboot"
export ICONSFILENAME="prehistorik2"
export EXECUTABLE_NAME="prehistorik2"
export PKGINFO="APPLPRE2"

# constants
source ../common/constants.sh
source ../common/signing_values.local
export BUNDLE_ID="com.macsourceports.Prehistorik2Reboot"
# the /usr/local libraries are 11.0+
export MINIMUM_SYSTEM_VERSION="11.0"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}

PATCH_DIR=$PWD

cd ../../Prehistorik-2-Reboot

# macOS changes -- see the patch: game data, settings and the saved game are in
# ~/Library/Application Support/Prehistorik2 (the data may be in a subfolder),
# with an alert if the data is missing. The window fits the display, quitting
# works while the game is paused, and changing a setting no longer undoes a
# fullscreen switch made with Alt+Enter. NO_EDITOR leaves out the level editor:
# it's a separate program that needs Emscripten to build.
# Skip if it's already applied.
if ! git apply -R --check "${PATCH_DIR}/msp-macos.patch" 2>/dev/null; then
	git apply "${PATCH_DIR}/msp-macos.patch" || exit 1
fi

# release tags look like v0.4.1
if [ -n "$2" ]; then
	export APP_VERSION="${2#v}"
	echo "Setting version to: $APP_VERSION"
else
	echo "Leaving version at : $APP_VERSION"
fi

rm -rf ${BUILT_PRODUCTS_DIR}
rm -rf build-msp
mkdir -p build-msp

# Upstream's Makefile is for Homebrew and one architecture, so compile the same
# sources directly. The three games (Blues Brothers, Jukebox Adventure and
# Prehistorik 2) use the same symbol names: each is linked into one object that
# only exports its game_xx. SDKROOT keeps clang and ld from searching
# /usr/local on their own; its libraries are linked by path.
export SDKROOT="$(xcrun --sdk macosx --show-sdk-path)"
ARCHS=(-arch arm64 -arch x86_64 "-mmacosx-version-min=${MINIMUM_SYSTEM_VERSION}")
FLAGS=("${ARCHS[@]}" -O2 -fno-common -DNO_EDITOR -I. -I/usr/local/include/SDL2 -I/usr/local/include)
for game in bb ja p2; do
	mkdir -p build-msp/${game}
	for source in ${game}/*.c; do
		clang "${FLAGS[@]}" -fvisibility=hidden -c ${source} -o build-msp/${source%.c}.o || exit 1
	done
	clang "${ARCHS[@]}" -r -nostdlib -Wl,-exported_symbol,_game_${game} \
		-o build-msp/game_${game}.o build-msp/${game}/*.o || exit 1
done
clang "${FLAGS[@]}" \
	main.c mixer.c sys_sdl2.c util.c xbr.c hd.c hud.c mac/datapath.c build-msp/game_*.o \
	/usr/local/lib/libSDL2-2.0.0.dylib /usr/local/lib/libmodplug.1.dylib \
	-Wl,-headerpad_max_install_names \
	-o build-msp/${EXECUTABLE_NAME} || exit 1

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
cp build-msp/${EXECUTABLE_NAME} "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" || exit 1

# no game data is bundled
cp LICENSE README.md THIRD_PARTY_LICENSES.md third_party/LilitaOne-OFL.txt "${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}/" || exit 1

# bundle the /usr/local libraries (SDL2, modplug)
cd ${BUILT_PRODUCTS_DIR}
"../../MSPBuildSystem/common/copy_dependencies.sh" "${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" "${FRAMEWORKS_FOLDER_PATH}"
cd ..

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
