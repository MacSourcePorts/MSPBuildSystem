# World of Padman (ioquake3-based freeware shooter, PadWorld Entertainment)
# Built from the project's release tags (v1.7.0 etc.); Buildbot passes the
# tag it built as $2

# game/app specific values
export APP_VERSION="1.7.0"
export PRODUCT_NAME="World of Padman"
export PROJECT_NAME="worldofpadman"
export PORT_NAME="World of Padman"
export ICONSFILENAME="worldofpadman"
export EXECUTABLE_NAME="worldofpadman"
export PKGINFO="APPLWOPM"

# constants
source ../common/constants.sh
source ../common/signing_values.local
export BUNDLE_ID="com.macsourceports.WorldOfPadman"
# the /usr/local SDL2 is 11.0+
export MINIMUM_SYSTEM_VERSION="11.0"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}
# Pure servers (sv_pure 1, the default) make the client run the cgame and ui
# QVMs from the pk3s. On Intel the engine compiles those to machine code, and
# the hardened runtime kills it for running that without
# allow-unsigned-executable-memory.
export ENTITLEMENTS_FILE="../MSPBuildSystem/worldofpadman/worldofpadman.entitlements"
export EXTRA_INFO_PLIST_ENTRIES="
    <key>NSMicrophoneUsageDescription</key>
    <string>World of Padman uses the microphone for voice chat in multiplayer games.</string>
    <key>NSLocalNetworkUsageDescription</key>
    <string>World of Padman uses the local network to find and join games hosted by other players.</string>
    <key>CFBundleURLTypes</key>
    <array>
        <dict>
            <key>CFBundleURLName</key>
            <string>World of Padman</string>
            <key>CFBundleURLSchemes</key>
            <array>
                <string>worldofpadman</string>
            </array>
        </dict>
    </array>"

PATCH_DIR=$PWD

cd ../../${PROJECT_NAME}

# macOS changes -- see the patch: pk3 files are read from the app's
# Contents/Resources/wop; a universal build gets the Intel asm files.
# Joining a pure server with different pk3 files disconnects with a message
# instead of quitting the game.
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

# The pk3 files come from upstream's release, not from the repo's git-lfs
# content: pure servers compare checksums of the client's pk3s (the QVMs'
# one included) with their own, and repacked ones wouldn't match.
# Downloaded once per version, next to the other checkouts. (WOP_PK3_DIR can
# point at a folder of other pk3s, for test builds only.)
EXTERN_DIR="$(cd .. && pwd)/wop-extern"
DATA_ZIP="wop-${APP_VERSION}-unified.zip"
PK3_DIR="${WOP_PK3_DIR:-${EXTERN_DIR}/pk3-${APP_VERSION}}"
if [ ! -d "${PK3_DIR}" ]; then
	mkdir -p "${EXTERN_DIR}"
	if [ ! -f "${EXTERN_DIR}/${DATA_ZIP}" ]; then
		curl -fsSL -C - --retry 20 --retry-all-errors --retry-delay 10 -o "${EXTERN_DIR}/${DATA_ZIP}.part" \
			"https://github.com/PadWorld-Entertainment/worldofpadman/releases/download/v${APP_VERSION}/${DATA_ZIP}" || exit 1
		mv "${EXTERN_DIR}/${DATA_ZIP}.part" "${EXTERN_DIR}/${DATA_ZIP}"
	fi
	# unzip checks each file's CRC; -o replaces what an interrupted run left
	mkdir -p "${PK3_DIR}.part"
	unzip -q -o -j -d "${PK3_DIR}.part" "${EXTERN_DIR}/${DATA_ZIP}" "wop/*.pk3" || exit 1
	mv "${PK3_DIR}.part" "${PK3_DIR}"
fi
ls "${PK3_DIR}"/wop_vm*.pk3 "${PK3_DIR}"/wop_maps*.pk3 > /dev/null || exit 1

rm -rf ${BUILT_PRODUCTS_DIR}
rm -rf build-msp

# One universal build: the build runs tools it compiles, so a separate Intel
# build would need Rosetta. fdopen=fdopen keeps the old bundled zlib from
# defining it away, which breaks the current SDK's stdio.h. Without
# find_package(OpenAL) the engine loads the system's OpenAL by its own default
# path; with it, it would look in this Mac's Xcode SDK.
# (Upstream's fixup_bundle step needs the build rpath to find SDL2, and
# removes it.)
cmake -G Ninja -S . -B build-msp \
	-DCMAKE_BUILD_TYPE=Release \
	-DCMAKE_OSX_ARCHITECTURES="arm64;x86_64" \
	-DCMAKE_PREFIX_PATH=/usr/local \
	-DCMAKE_C_FLAGS=-Dfdopen=fdopen \
	-DCMAKE_DISABLE_FIND_PACKAGE_OpenAL=ON \
	-DBUILD_SERVER=OFF \
	-DBUILD_TESTS=OFF || exit 1

cmake --build build-msp --target wop renderer_opengl1 renderer_opengl2 --parallel $NCPU || exit 1

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
MACOS="${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}"
RESOURCES="${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"
cp wop.arm64.app/Contents/MacOS/wop.arm64 "${MACOS}/${EXECUTABLE_NAME}" || exit 1

# each architecture looks for renderers with its own name
for renderer in renderer_opengl1 renderer_opengl2; do
	for arch in arm64 x86_64; do
		lipo ${renderer}_arm64.dylib -thin ${arch} -output "${MACOS}/${renderer}_${arch}.dylib" || exit 1
		install_name_tool -id "@rpath/${renderer}_${arch}.dylib" "${MACOS}/${renderer}_${arch}.dylib" || exit 1
	done
done

# The game code is only the QVMs in the pk3s, which is what the engine uses
# by default (vm_cgame, vm_game and vm_ui are 2).
mkdir -p "${RESOURCES}/wop"
cp "${PK3_DIR}"/*.pk3 wop/*.cfg "${RESOURCES}/wop/" || exit 1
cp README.md COPYING.md GPL-2.0.md LICENSES.md "${RESOURCES}/" || exit 1

# SDL2: upstream's fixup_bundle has already pointed the executable at its own
# copy in Frameworks; the renderers find it through the executable's rpath
mkdir -p "${BUILT_PRODUCTS_DIR}/${FRAMEWORKS_FOLDER_PATH}"
cd ${BUILT_PRODUCTS_DIR}
"../../MSPBuildSystem/common/copy_dependencies.sh" "${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" "${FRAMEWORKS_FOLDER_PATH}"
cd ..
if [ ! -e "${BUILT_PRODUCTS_DIR}/${FRAMEWORKS_FOLDER_PATH}/libSDL2-2.0.0.dylib" ]; then
	cp wop.arm64.app/Contents/Frameworks/libSDL2-2.0.0.dylib "${BUILT_PRODUCTS_DIR}/${FRAMEWORKS_FOLDER_PATH}/" || exit 1
fi

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1" "entitlements"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
