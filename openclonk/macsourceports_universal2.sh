# OpenClonk -- the free successor to the Clonk games (Clonk Rage and earlier)
# Built from the latest code on GitHub (9.0 in development). The last release
# is 8.1, from 2018. The version is the one in Version.txt and a dated build
# (MSP_VERSION_DATE) makes it e.g. 9.0-20261231. Set before constants.sh so it
# gets dated.

# game/app specific values
export APP_VERSION=`sed -n 's/^SET(C4XVER[12] *\([0-9]*\))/\1/p' ../../openclonk/Version.txt | paste -s -d . -`
export PRODUCT_NAME="OpenClonk"
export PROJECT_NAME="openclonk"
export PORT_NAME="OpenClonk"
export ICONSFILENAME="openclonk"
export EXECUTABLE_NAME="openclonk"
export PKGINFO="APPLOCLK"

# constants
source ../common/constants.sh
# the /usr/local libraries are 11.0+
export MINIMUM_SYSTEM_VERSION="11.0"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}

cd ../../${PROJECT_NAME}

# std::format needs macOS 13.3, so use {fmt} (the library it came from)
# instead. It's used header-only, from /usr/local/include.
grep -rlE 'std::format\(|#include <format>' src | while read -r FILE; do
	sed -i '' -e 's/std::format(/fmt::format(/g' -e 's/#include <format>/#include <fmt\/format.h>/' "${FILE}"
done

# Upstream's library bundling only knows Homebrew's layout;
# copy_dependencies.sh does that job below.
sed -i '' 's|"${CMAKE_CURRENT_SOURCE_DIR}/tools/osx_bundle_libs"|/usr/bin/true|' CMakeLists.txt

rm -rf ${BUILT_PRODUCTS_DIR} build-msp
mkdir ${BUILT_PRODUCTS_DIR} build-msp

# SDKROOT keeps clang and ld from searching /usr/local on their own.
# curl and zlib are the system's own; pkg-config is off because CMake would
# link the /usr/local curl it finds on top of that. OpenAL Soft is named since
# upstream only looks for Homebrew's and would use Apple's OpenAL.framework.
# Without Qt there's no scenario editor.
export SDKROOT="$(xcrun --sdk macosx --show-sdk-path)"
cmake -G Ninja -S . -B build-msp \
	"-DCMAKE_OSX_ARCHITECTURES=arm64;x86_64" \
	-DCMAKE_BUILD_TYPE=RelWithDebInfo \
	-DCMAKE_OSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION} \
	-DCMAKE_PREFIX_PATH=/usr/local \
	-DCMAKE_IGNORE_PREFIX_PATH="/opt/homebrew;/opt/local" \
	-DCMAKE_SKIP_BUILD_RPATH=ON \
	"-DCMAKE_CXX_FLAGS=-DFMT_HEADER_ONLY -isystem /usr/local/include" \
	-DCMAKE_EXE_LINKER_FLAGS=-Wl,-headerpad_max_install_names \
	-DCMAKE_DISABLE_FIND_PACKAGE_Qt6=ON \
	-DCMAKE_DISABLE_FIND_PACKAGE_tinyxml2=ON \
	-DCMAKE_DISABLE_FIND_PACKAGE_PkgConfig=ON \
	-DUSE_CCACHE=OFF \
	-DAudio_TK=OpenAL \
	-DOpenALSoft_INCLUDE_DIR=/usr/local/include/AL \
	-DOpenALSoft_LIBRARY=/usr/local/lib/libopenal.dylib \
	-DCURL_NO_CURL_CMAKE=ON \
	-DCURL_USE_PKGCONFIG=OFF \
	-DCURL_LIBRARY="${SDKROOT}/usr/lib/libcurl.tbd" \
	-DCURL_INCLUDE_DIR="${SDKROOT}/usr/include" \
	-DZLIB_LIBRARY="${SDKROOT}/usr/lib/libz.tbd" \
	-DZLIB_INCLUDE_DIR="${SDKROOT}/usr/include" \
	-Wno-dev || exit 1
# this also packs the game data
cmake --build build-msp --parallel $NCPU --target openclonk || exit 1

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
cp build-msp/openclonk.app/Contents/MacOS/openclonk "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" || exit 1

# the game data, from the project's repository
RESOURCES="${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"
cp build-msp/openclonk.app/Contents/Resources/*.oc[dfg] "${RESOURCES}/" || exit 1
for GROUP in Graphics.ocg Material.ocg Sound.ocg System.ocg Music.ocg Objects.ocd Decoration.ocd Missions.ocf Tutorials.ocf Worlds.ocf; do
	if [ ! -s "${RESOURCES}/${GROUP}" ]; then
		echo "Error: ${GROUP} is missing from the app bundle"
		exit 1
	fi
done
# the licenses and the trademark notice have to come along
cp COPYING TRADEMARK Credits.txt "${RESOURCES}/" || exit 1
cp planet/COPYING "${RESOURCES}/COPYING-gamedata" || exit 1
cp planet/AUTHORS "${RESOURCES}/AUTHORS-gamedata" || exit 1

# the file types and the clonk:// links (to join network games) that upstream's app opens
PLIST="${BUILT_PRODUCTS_DIR}/${CONTENTS_FOLDER_PATH}/Info.plist"
for KEY in CFBundleDocumentTypes CFBundleURLTypes; do
	VALUE=$(plutil -extract ${KEY} xml1 -o - src/res/Info.plist | sed -n '/<array>/,$p' | sed '/<\/plist>/d') || exit 1
	plutil -insert ${KEY} -xml "${VALUE}" "${PLIST}" || exit 1
done
cp src/res/oc[dfgsu].icns src/res/C4P.icns "${RESOURCES}/" || exit 1

# bundle the /usr/local libraries
cd ${BUILT_PRODUCTS_DIR}
"../../MSPBuildSystem/common/copy_dependencies.sh" "${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" "${FRAMEWORKS_FOLDER_PATH}"

# Every library must be in the bundle or part of the system
LIBS=$(otool -L "${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" "${FRAMEWORKS_FOLDER_PATH}"/*.dylib | grep -E '^\s' | awk '{print $1}' | sort -u)
for LIB in ${LIBS}; do
	case "${LIB}" in
		/usr/lib/*|/System/*) ;;
		@rpath/libcurl*)
			echo "Error: linked to /usr/local's curl instead of the system's"
			exit 1 ;;
		@rpath/*)
			if [ ! -e "${FRAMEWORKS_FOLDER_PATH}/${LIB#@rpath/}" ]; then
				echo "Error: ${LIB#@rpath/} is not in the bundle (is it installed in /usr/local/lib?)"
				exit 1
			fi ;;
		*)
			echo "Error: something in the bundle links to ${LIB}"
			exit 1 ;;
	esac
done
cd ..

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
