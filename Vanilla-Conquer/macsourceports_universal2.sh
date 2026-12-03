# Vanilla Conquer (Command & Conquer and Command & Conquer: Red Alert): two
# apps, VanillaTD (Tiberian Dawn) and VanillaRA (Red Alert), from one build.
# Built from the latest code on the vanilla branch (its default) of TheAssemblyArmada/Vanilla-Conquer,
# which has no release tags (just a rolling "latest" release); builds of the
# latest code add the date (constants.sh).

# game/app specific values
export APP_VERSION="1.0"
export PRODUCT_NAME="VanillaTD"
export PROJECT_NAME="Vanilla-Conquer"
export PORT_NAME="VanillaTD"
export ICONSFILENAME="vanillatd"
export EXECUTABLE_NAME="vanillatd"
export PKGINFO="APPLVNTD"

# constants
source ../common/constants.sh
source ../common/signing_values.local
# Xcode 27's libc++ floor; /usr/local's SDL2 and OpenAL are 11.0 too
export MINIMUM_SYSTEM_VERSION="11.0"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}

# LAN games broadcast UDP, which macOS 15+ asks the player to allow
export EXTRA_INFO_PLIST_ENTRIES="
    <key>NSLocalNetworkUsageDescription</key>
    <string>Vanilla Conquer uses the local network to find and join LAN multiplayer games hosted by other players.</string>"

PATCH_DIR=$PWD
# "notarize" (or not), for sign_and_notarize.sh in make_app
SIGN_ARG="$1"

cd ../../${PROJECT_NAME}

# macOS changes -- see the patch: the game files, settings and saves go in
# ~/Library/Application Support/CommandAndConquer and .../RedAlert; Red Alert
# from The Ultimate Collection (Steam, EA app), which has MAIN1.MIX to
# MAIN4.MIX in place of each disc's MAIN.MIX, gets the disc folders the game
# looks for, linked to them; a dialog says where to put the game files when
# they're missing. Skip if it's already applied.
if ! git apply -R --check "${PATCH_DIR}/msp-macos.patch" 2>/dev/null; then
	git apply "${PATCH_DIR}/msp-macos.patch" || exit 1
fi

rm -rf ${BUILT_PRODUCTS_DIR}
rm -rf build-msp

# one universal build against /usr/local's SDL2 and OpenAL; no build rpath,
# so the bundles can't pick up /usr/local's libraries
cmake -G Ninja -S . -B build-msp \
	-DCMAKE_BUILD_TYPE=Release \
	-DCMAKE_OSX_ARCHITECTURES="arm64;x86_64" \
	-DCMAKE_OSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION} \
	-DCMAKE_SKIP_BUILD_RPATH=ON \
	-DBUILD_VANILLATD=ON \
	-DBUILD_VANILLARA=ON || exit 1

cmake --build build-msp --parallel $NCPU || exit 1

# builds one app; arguments: product name, executable, icon, PkgInfo
make_app() {
	export PRODUCT_NAME="$1"
	export PORT_NAME="$1"
	export EXECUTABLE_NAME="$2"
	export ICONSFILENAME="$3"
	export PKGINFO="$4"

	# have to re-do all the variables cascading down from PRODUCT_NAME
	export WRAPPER_NAME="${PRODUCT_NAME}.app"
	export CONTENTS_FOLDER_PATH="${WRAPPER_NAME}/Contents"
	export EXECUTABLE_FOLDER_PATH="${CONTENTS_FOLDER_PATH}/MacOS"
	export UNLOCALIZED_RESOURCES_FOLDER_PATH="${CONTENTS_FOLDER_PATH}/Resources"
	export FRAMEWORKS_FOLDER_PATH="${CONTENTS_FOLDER_PATH}/Frameworks"
	export BUNDLE_ID="com.macsourceports.${PRODUCT_NAME}"
	export ICONS="${ICONSFILENAME}.icns"

	"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
	local EXE="${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}"
	local FRAMEWORKS="${BUILT_PRODUCTS_DIR}/${FRAMEWORKS_FOLDER_PATH}"
	local RESOURCES="${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"
	cp "build-msp/${EXECUTABLE_NAME}.app/Contents/MacOS/${EXECUTABLE_NAME}" "${EXE}"
	mkdir -p "${FRAMEWORKS}"
	cp License.txt README.md "${RESOURCES}/"

	# lipo -archs, not -verify_arch: older lipo rejects "-verify_arch arm64 x86_64"
	local ARCHS=" $(lipo -archs "${EXE}") "
	for a in arm64 x86_64; do
		case "$ARCHS" in
			*" $a "*) ;;
			*) echo "${EXE} isn't universal (${ARCHS})"; exit 1 ;;
		esac
	done

	# bundle SDL2 and OpenAL
	cd ${BUILT_PRODUCTS_DIR}
	"../../MSPBuildSystem/common/copy_dependencies.sh" "${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" "${FRAMEWORKS_FOLDER_PATH}"
	cd ..

	# sign and notarize
	"../MSPBuildSystem/common/sign_and_notarize.sh" "${SIGN_ARG}"
}

make_app "VanillaTD" "vanillatd" "vanillatd" "APPLVNTD"
"../MSPBuildSystem/common/package_dmg.sh" "skipcleanup"

make_app "VanillaRA" "vanillara" "vanillara" "APPLVNRA"
"../MSPBuildSystem/common/package_dmg.sh" "skipdelete"
