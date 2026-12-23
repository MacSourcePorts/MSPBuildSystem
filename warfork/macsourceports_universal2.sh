# Warfork (Qfusion-based free arena shooter, Team Forbidden)
# Built from the latest code on master: upstream ships to Steam from master
# and has tagged only a few releases. APP_VERSION is the version in
# source/qcommon/version.h; builds of the latest code add the date
# (constants.sh).
#
# Built without Steam (its SDK isn't redistributable) and without Crashpad.
# Public servers are pure and mostly use Steam authentication, so this build
# plays offline with bots, on LAN and on servers it (or anyone) hosts with
# sv_pure 0; the game modules are loose files, so a server this build hosts
# turns pure mode off by itself and Steam players can join it too.

# game/app specific values
VERSION_H=../../warfork-qfusion/source/qcommon/version.h
version_part() { sed -n "s/^#define APP_VERSION_$1 *\([0-9]*\).*/\1/p" "${VERSION_H}" 2>/dev/null; }
export APP_VERSION="$(version_part MAJOR).$(version_part MINOR).$(version_part UPDATE)"
[ "${APP_VERSION}" = ".." ] && export APP_VERSION="2.16.0"
export PRODUCT_NAME="Warfork"
export PROJECT_NAME="warfork"
export PORT_NAME="Warfork"
export ICONSFILENAME="warfork"
export EXECUTABLE_NAME="Warfork"
export PKGINFO="APPLWFRK"

# constants
source ../common/constants.sh
source ../common/signing_values.local
export BUNDLE_ID="com.macsourceports.Warfork"
# the arm64 and libc++ floor
export MINIMUM_SYSTEM_VERSION="11.0"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}
export EXTRA_INFO_PLIST_ENTRIES="
    <key>NSLocalNetworkUsageDescription</key>
    <string>Warfork uses the local network to find and join games hosted by other players.</string>
    <key>CFBundleURLTypes</key>
    <array>
        <dict>
            <key>CFBundleURLName</key>
            <string>Warfork</string>
            <key>CFBundleURLSchemes</key>
            <array>
                <string>warfork</string>
            </array>
        </dict>
    </array>"

PATCH_DIR=$PWD

cd ../../warfork-qfusion

# the build's dependencies are submodules; zlib's CMake moves its zconf.h
# out of the way, so put it back for a second build of the same checkout
git submodule update --init --recursive || exit 1
git -C source/extern/zlib checkout -- zconf.h 2>/dev/null || true

# macOS changes -- see the patch: modules are loaded by absolute path (the
# hardened runtime refuses relative ones); the dedicated and TV servers start
# in the app's Resources folder like the client, so they find basewf; the
# app bundle step only copies the Steam and Crashpad files when they're built.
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
rm -rf source/build-msp

# One universal build with upstream's Xcode generator: the bundle steps of
# its CMake files are written for it. RelWithDebInfo is upstream's release
# configuration (its Release flags add -msse2, which arm64 can't take).
# cURL is the system's (it has TLS; the bundled one is built HTTP-only), and
# pkg-config is kept from finding /usr/local's instead. OpenAL Soft, SDL2,
# freetype, ogg, vorbis and zlib are built from the submodules.
SDK="$(xcrun --show-sdk-path)"
EMPTY_PKG_DIR="$(mktemp -d)"
PKG_CONFIG_LIBDIR="${EMPTY_PKG_DIR}" PKG_CONFIG_PATH="" \
cmake -G Xcode -S source -B source/build-msp \
	-DCMAKE_OSX_ARCHITECTURES="arm64;x86_64" \
	-DCMAKE_OSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION} \
	-DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
	-DBUILD_STEAMLIB=0 \
	-DUSE_CRASHPAD=0 \
	-DUSE_GRAPHICS_NRI=1 \
	-DUSE_SYSTEM_CURL=1 \
	-DCURL_NO_CURL_CMAKE=ON \
	-DCURL_LIBRARY="${SDK}/usr/lib/libcurl.tbd" \
	-DCURL_INCLUDE_DIR="${SDK}/usr/include" \
	-DALSOFT_BACKEND_PORTAUDIO=OFF \
	-DALSOFT_BACKEND_JACK=OFF \
	-DALSOFT_BACKEND_SDL2=OFF || exit 1
rmdir "${EMPTY_PKG_DIR}"

cmake --build source/build-msp --config RelWithDebInfo -- -quiet || exit 1
UPSTREAM_APP="source/build-msp/warfork-qfusion/RelWithDebInfo/Warfork.app"

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
MACOS="${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}"
RESOURCES="${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"

# the client, the dedicated and TV servers, and the engine's modules (in
# Resources/libs) and game modules (in Resources/basewf), which the engine
# finds from the Resources folder it starts in
for f in Warfork wf_server wftv_server; do
	cp "${UPSTREAM_APP}/Contents/MacOS/$f" "${MACOS}/" || exit 1
done
mkdir -p "${RESOURCES}/libs" "${RESOURCES}/basewf"
cp "${UPSTREAM_APP}"/Contents/Resources/libs/*.dylib "${RESOURCES}/libs/" || exit 1
cp "${UPSTREAM_APP}"/Contents/Resources/basewf/*.dylib "${RESOURCES}/basewf/" || exit 1

# the game data, packed the way upstream's deploy step (package_assets.cmake)
# does it, without its timestamps
BASEWF="${PWD}/${RESOURCES}/basewf"
for pak in data0_000_21 data0_000_21pure data0_21 data0_21pure data1_21pure; do
	(cd "assets/${pak}" && zip -q -r -X -D "${BASEWF}/${pak}.pk3" *) || exit 1
done
cp -R assets/profiles assets/configs "${RESOURCES}/basewf/" || exit 1
cp assets/*.cfg "${RESOURCES}/basewf/" || exit 1
cp README.md source/gnu.txt "${RESOURCES}/" || exit 1

# codesign --deep doesn't reach code in Resources
for module in "${RESOURCES}"/libs/*.dylib "${RESOURCES}"/basewf/*.dylib; do
	codesign --force --options runtime --timestamp --sign "${SIGNING_IDENTITY}" "$module" || exit 1
done

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
