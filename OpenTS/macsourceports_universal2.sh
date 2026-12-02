# OpenTS (Command & Conquer: Tiberian Sun)
# Built from the latest code on main of kanechen-bit/OpenTS_AppleSilicon, a
# macOS port of OpenTS-Developers/OpenTS (upstream is Windows/MSVC only). The
# port has no release tags; builds of the latest code add the date
# (constants.sh).

# game/app specific values
export APP_VERSION="0.2.0"
export PRODUCT_NAME="OpenTS"
export PROJECT_NAME="OpenTS"
export PORT_NAME="OpenTS"
export ICONSFILENAME="opents"
export EXECUTABLE_NAME="OpenTS"
export PKGINFO="APPLOPTS"

# constants
source ../common/constants.sh
source ../common/signing_values.local
# the port's own floor is 12.0, but nothing it uses needs more than 11.0
# (Xcode 27's libc++ floor)
export MINIMUM_SYSTEM_VERSION="11.0"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}

# LAN games broadcast UDP, which macOS 15+ asks the player to allow
export EXTRA_INFO_PLIST_ENTRIES="
    <key>NSLocalNetworkUsageDescription</key>
    <string>OpenTS uses the local network to find and join LAN multiplayer games hosted by other players.</string>"

PATCH_DIR=$PWD

cd ../../${PROJECT_NAME}

# macOS changes -- see the patch: universal (x86_64 as well as arm64) build
# fixes, and the launcher uses ~/Library/Application Support/TiberianSun for
# settings and saves, and for the game files when they're copied there.
# Skip if it's already applied.
if ! git apply -R --check "${PATCH_DIR}/msp-macos.patch" 2>/dev/null; then
	git apply "${PATCH_DIR}/msp-macos.patch" || exit 1
fi

# the version from project(OpenTS VERSION x.y.z), plus the date
BASE_VERSION=$(sed -n 's/^project(OpenTS VERSION \([0-9.]*\).*/\1/p' CMakeLists.txt)
if [ -n "${BASE_VERSION}" ]; then
	export APP_VERSION="${BASE_VERSION}${MSP_VERSION_DATE:+-${MSP_VERSION_DATE}}"
	echo "Version: ${APP_VERSION}"
fi

rm -rf ${BUILT_PRODUCTS_DIR}
rm -rf build-msp

# the engine links only system frameworks (bgfx/Metal, miniaudio/CoreAudio)
cmake -G Ninja -S . -B build-msp \
	-DCMAKE_BUILD_TYPE=Release \
	-DCMAKE_OSX_ARCHITECTURES="arm64;x86_64" \
	-DCMAKE_OSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION} \
	-DOPENTS_EXPERIMENTAL_NONWIN32=ON || exit 1

cmake --build build-msp --target Game --parallel $NCPU || exit 1

# create the app bundle: MacOS/OpenTS is the port's launcher, which finds the
# game files and execs MacOS/OpenTS-engine
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
MACOS="${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}"
RESOURCES="${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"

clang -x objective-c -arch arm64 -arch x86_64 \
	-mmacosx-version-min=${MINIMUM_SYSTEM_VERSION} \
	-framework Cocoa -O2 \
	-o "${MACOS}/${EXECUTABLE_NAME}" tools/macos-app/launcher.m || exit 1
cp build-msp/bin/Game "${MACOS}/OpenTS-engine"

# the launcher seeds the user folder with this SUN.INI
cp tools/macos-app/SUN.INI "${RESOURCES}/"
cp LICENSE.md THIRD_PARTY_NOTICES.md ACKNOWLEDGEMENTS.md README.md "${RESOURCES}/"

for f in "${MACOS}/${EXECUTABLE_NAME}" "${MACOS}/OpenTS-engine"; do
	# lipo -archs, not -verify_arch: older lipo rejects "-verify_arch arm64 x86_64"
	ARCHS=" $(lipo -archs "$f") "
	for a in arm64 x86_64; do
		case "$ARCHS" in
			*" $a "*) ;;
			*) echo "$f isn't universal (${ARCHS})"; exit 1 ;;
		esac
	done
done

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
