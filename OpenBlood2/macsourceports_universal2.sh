# OpenBlood2 (Blood II: The Chosen)
# Built from the project's release tags (v0.6.2 etc.); Buildbot passes the
# tag it built as $2

# game/app specific values
export APP_VERSION=$(git -C ../../OpenBlood2 describe --tags --abbrev=0 2>/dev/null | sed 's/^v//' || echo "0.6.2")
export PRODUCT_NAME="OpenBlood2"
export PROJECT_NAME="OpenBlood2"
export PORT_NAME="OpenBlood2"
export ICONSFILENAME="openblood2"
export EXECUTABLE_NAME="OpenBlood2"
export PKGINFO="APPLOBL2"

# constants
source ../common/constants.sh
source ../common/signing_values.local
# Xcode 27's libc++ floor. Upstream defaults to 26.0 because of the
# floating-point std::from_chars -- see msp_charconv.h.
export MINIMUM_SYSTEM_VERSION="11.0"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}

PATCH_DIR=$PWD

cd ../../${PROJECT_NAME}

# macOS changes -- see the patch. The game data (a Blood II installation,
# the folder with BLOOD2.REZ) goes in ~/Library/Application Support/Blood2,
# which also holds the settings, saves, logs and a downloaded demo; a copy
# in a Steam library (steamapps/common/Blood II) is found too. Either is
# played without the setup screen when no other choice is stored. Also:
# the fetched SDL3 and ENet includes aren't SYSTEM, since Apple clang puts
# its own -I/usr/local/include ahead of -isystem paths and would pick the
# older SDL3/ENet headers installed there.
# Skip if it's already applied.
if ! git apply -R --check "${PATCH_DIR}/msp-macos.patch" 2>/dev/null; then
	git apply "${PATCH_DIR}/msp-macos.patch"
fi

# std::from_chars for float/double is macOS 26+ and std::to_chars 13.3+: the
# game's calls go through msp::from_chars/msp::to_chars (msp_charconv.h,
# force-included) instead. Idempotent.
grep -rlE 'std::(from|to)_chars\(' src | xargs sed -i '' -E 's/std::(from|to)_chars\(/msp::\1_chars(/g'

if [ -n "$2" ]; then
	export APP_VERSION="${2/v/}"
	echo "Setting version to: $APP_VERSION"
else
	echo "Leaving version at : $APP_VERSION"
fi

rm -rf ${BUILT_PRODUCTS_DIR}
rm -rf build-msp

# SDL3, ENet, spdlog and Dear ImGui are fetched at pinned revisions and
# linked statically, so nothing comes from /usr/local. No inspector (the
# upstream "release" preset), no tests.
CHARCONV="-include ${PATCH_DIR}/msp_charconv.h"
cmake -G Ninja -S . -B build-msp \
	-DCMAKE_BUILD_TYPE=Release \
	-DCMAKE_OSX_ARCHITECTURES="arm64;x86_64" \
	-DCMAKE_OSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION} \
	-DCMAKE_CXX_FLAGS="${CHARCONV}" \
	-DCMAKE_OBJCXX_FLAGS="${CHARCONV}" \
	-DBLOOD2_INSPECTOR=OFF \
	-DBUILD_TESTING=OFF \
	-DBLOOD2_APPLE_BUNDLE=OFF

cmake --build build-msp --parallel $NCPU --target blood2_app || exit 1

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
cp build-msp/blood2 "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}"

# the translations and their font (read from Resources/lang), plus the
# license notices
RESOURCES="${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"
cp -R lang "${RESOURCES}/lang"
mkdir -p "${RESOURCES}/licenses"
cp LICENSE README.md CHANGES.md "${RESOURCES}"
cp licenses/* build-msp/licenses/* "${RESOURCES}/licenses"

# no /usr/local libraries to bundle, but check
cd ${BUILT_PRODUCTS_DIR}
"../../MSPBuildSystem/common/copy_dependencies.sh" ${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME} ${FRAMEWORKS_FOLDER_PATH}
cd ..

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
