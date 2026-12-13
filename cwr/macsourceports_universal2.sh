# CWR (Arma: Cold War Assault Remastered source, BohemiaInteractive/CWR)
# Built from the project's releases: upstream has no git tags, each release
# is one commit on main titled with the version (3.05 etc.). Buildbot passes
# that version as $2.
#
# The license's added terms forbid distributing a modified build under the
# "ARMA" or "Operation Flashpoint" names, so the app is called CWR (the
# repository's own name).

# game/app specific values
export APP_VERSION=$(git -C ../../cwr log --format=%s 2>/dev/null | grep -E '^[0-9]+([.][0-9]+)+$' | head -1)
[ -n "$APP_VERSION" ] || export APP_VERSION="3.05"
export PRODUCT_NAME="CWR"
export PROJECT_NAME="cwr"
export PORT_NAME="CWR"
export ICONSFILENAME="cwr"
export EXECUTABLE_NAME="PoseidonGame"
export PKGINFO="APPLCWRP"

# constants
source ../common/constants.sh
source ../common/signing_values.local
# C++20 and libc++'s floor with current Xcode
export MINIMUM_SYSTEM_VERSION="11.0"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}
# With the SDK implicit, Apple clang puts -I/usr/local/include ahead of the
# vcpkg headers, and /usr/local's fmt, SDL3 etc. win. With SDKROOT set it
# doesn't. The triplets pass it through to the vcpkg port builds.
export SDKROOT="$(xcrun --show-sdk-path)"

PATCH_DIR=$PWD
VCPKG_ROOT="$(cd ../.. && pwd)/vcpkg"

cd ../../${PROJECT_NAME}

# macOS changes -- see the patch:
# - fmt pinned to 11.2.0 in vcpkg.json: the baseline's fmt 12 breaks
#   upstream's OpenAL Soft overlay port (fmt::format via fmt/core.h)
# - with no -C, the game data is read from
#   ~/Library/Application Support/ColdWarAssault (launched from Finder the
#   working directory is "/"); the folder is created, and an alert says what
#   to copy there if the data is missing
# - OpenAL Soft is loaded from the app's Frameworks folder first
# - startup errors show an alert on macOS too (upstream only did so when
#   DISPLAY or WAYLAND_DISPLAY was set)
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

# The dependencies come from vcpkg, as upstream builds them, pinned by the
# manifest's baseline (vcpkg.json): mostly static, except OpenAL Soft (LGPL,
# kept as a replaceable dylib). vcpkg is cloned next to the other projects
# and the built packages are cached in ~/.cache/vcpkg, so only the first
# build compiles them all. vcpkg builds one architecture at a time, so the
# game is built twice and the results lipo'd.
if [ ! -x "${VCPKG_ROOT}/vcpkg" ]; then
	if [ ! -d "${VCPKG_ROOT}" ]; then
		git clone https://github.com/microsoft/vcpkg "${VCPKG_ROOT}" || exit 1
	fi
	"${VCPKG_ROOT}/bootstrap-vcpkg.sh" -disableMetrics || exit 1
fi
# the manifest's baseline commit has to be in the clone's history
git -C "${VCPKG_ROOT}" pull --ff-only || true

case "$(uname -m)" in
	arm64) HOST_TRIPLET=arm64-osx-msp ;;
	*) HOST_TRIPLET=x64-osx-msp ;;
esac

rm -rf ${BUILT_PRODUCTS_DIR}
rm -rf ${ARM64_BUILD_FOLDER} ${X86_64_BUILD_FOLDER}

for ARCH in arm64 x86_64; do
	if [ "$ARCH" = "arm64" ]; then
		TRIPLET=arm64-osx-msp
		BUILD_DIR=${ARM64_BUILD_FOLDER}
	else
		TRIPLET=x64-osx-msp
		BUILD_DIR=${X86_64_BUILD_FOLDER}
	fi

	# Each architecture gets its own installed folder: a manifest install
	# removes whatever else is in the folder, other triplets included.
	# Ninja without upstream's presets (they want ccache). clang-format is
	# only for upstream's Format targets but configure requires it.
	cmake -G Ninja -S . -B ${BUILD_DIR} \
		-DCMAKE_BUILD_TYPE=Release \
		-DCMAKE_TOOLCHAIN_FILE="${VCPKG_ROOT}/scripts/buildsystems/vcpkg.cmake" \
		-DVCPKG_TARGET_TRIPLET=${TRIPLET} \
		-DVCPKG_HOST_TRIPLET=${HOST_TRIPLET} \
		-DVCPKG_OVERLAY_TRIPLETS="${PATCH_DIR}/vcpkg-triplets" \
		-DVCPKG_OVERLAY_PORTS="$PWD/cmake/vcpkg-overlay-ports" \
		-DVCPKG_INSTALLED_DIR="$PWD/vcpkg_installed-${ARCH}" \
		-DCMAKE_OSX_ARCHITECTURES=${ARCH} \
		-DCMAKE_OSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION} \
		-DCLANG_FORMAT_EXE=/usr/bin/true || exit 1

	cmake --build ${BUILD_DIR} --target PoseidonGame --parallel $NCPU || exit 1
done

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"

GAME_PATH=apps/cwr/Game
lipo -create \
	${ARM64_BUILD_FOLDER}/${GAME_PATH}/PoseidonGame \
	${X86_64_BUILD_FOLDER}/${GAME_PATH}/PoseidonGame \
	-output "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" || exit 1

# OpenAL Soft goes in Frameworks: the game dlopens it at runtime (not
# linked), and the patch has it look there first
mkdir -p "${BUILT_PRODUCTS_DIR}/${FRAMEWORKS_FOLDER_PATH}"
lipo -create \
	vcpkg_installed-arm64/arm64-osx-msp/lib/libopenal.1.dylib \
	vcpkg_installed-x86_64/x64-osx-msp/lib/libopenal.1.dylib \
	-output "${BUILT_PRODUCTS_DIR}/${FRAMEWORKS_FOLDER_PATH}/libopenal.1.dylib" || exit 1
install_name_tool -id @rpath/libopenal.1.dylib "${BUILT_PRODUCTS_DIR}/${FRAMEWORKS_FOLDER_PATH}/libopenal.1.dylib"

# No game data is bundled: the player copies the Remaster's data into
# ~/Library/Application Support/ColdWarAssault.
RESOURCES="${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"
cp LICENSE README.md THIRD_PARTY_NOTICES.md "${RESOURCES}"
cp vcpkg_installed-arm64/arm64-osx-msp/share/openal-soft/copyright "${RESOURCES}/OpenAL-Soft-LICENSE.txt"

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
