# GeneralsX (Command & Conquer: Generals and Zero Hour, EA/Westwood 2003;
# source released 2025): two apps, GeneralsX (Generals) and GeneralsXZH
# (Zero Hour), from one build.
# Built from the project's release tags (1.0.9 etc.); Buildbot passes the tag
# it built as $2

# game/app specific values
export APP_VERSION="1.0.9"
export PRODUCT_NAME="GeneralsX"
export PROJECT_NAME="GeneralsX"
export PORT_NAME="GeneralsX"
export ICONSFILENAME="generals"
export EXECUTABLE_NAME="GeneralsX"
export PKGINFO="APPLEGNX"

# constants
source ../common/constants.sh
source ../common/signing_values.local
# MoltenVK (the Vulkan SDK's) is 12.0+, and the game has no renderer but
# DXVK on Vulkan. Upstream's own builds are 15.0+.
export MINIMUM_SYSTEM_VERSION="12.0"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}

PATCH_DIR=$PWD
# "notarize" (or not), for sign_and_notarize.sh in make_app
SIGN_ARG="$1"

# the Vulkan loader and MoltenVK
source ~/VulkanSDK/${VULKAN_SDK_VERSION}/setup-env.sh

cd ../../${PROJECT_NAME}

# macOS changes -- see the patch: the app sets up its own environment
# (Vulkan loader and MoltenVK ICD, DXVK, fontconfig, game data paths) in
# place of upstream's run.sh wrapper and loads DXVK from Frameworks; game data
# is looked for in ~/Library/Application Support/Generals and
# .../GeneralsZeroHour (then upstream's ~/GeneralsX folders); SagePatch is
# linked rather than DYLD_INSERT_LIBRARIES'd; std::format (needs macOS 13.3
# for its floating point code) is replaced in the one file that uses it.
# Skip if it's already applied.
if ! git apply -R --check "${PATCH_DIR}/msp-macos.patch" 2>/dev/null; then
	git apply "${PATCH_DIR}/msp-macos.patch" || exit 1
fi

# release tags look like 1.0.9
if [ -n "$2" ]; then
	export APP_VERSION="$2"
	echo "Setting version to: $APP_VERSION"
else
	export APP_VERSION=$(git describe --tags --abbrev=0 --match '[0-9]*.[0-9]*.[0-9]*')
	echo "Version from git: $APP_VERSION"
fi

# GeneralsOnline (online multiplayer) server settings: upstream's builds get
# them from its CI secrets, and without them online play points at
# localhost (LAN and skirmish are unaffected). If we're given them, put the
# NGMP_SERVER_HOST etc. exports in this (git-ignored) file.
unset NGMP_SERVER_HOST NGMP_DEFAULT_HOST NGMP_SERVER_PORT NGMP_USE_SSL NGMP_WEB_PORTAL_URL NGMP_MOTD_URL
if [ -f "${PATCH_DIR}/ngmp.local" ]; then
	source "${PATCH_DIR}/ngmp.local"
fi

rm -rf ${BUILT_PRODUCTS_DIR}
rm -rf build-msp build-dxvk-x86_64

# One universal CMake build. No vcpkg: the dependencies are /usr/local's
# (curl, freetype, fontconfig, FFmpeg, protobuf/abseil, OpenSSL, zlib); SDL3,
# SDL3_image, GameNetworkingSockets, glm etc. are fetched by CMake. No build
# rpath, so the bundle can't pick up /usr/local's libraries. DXVK is built
# by CMake with meson for the first architecture (arm64) only; its x86_64
# half is built below.
cmake -G Ninja -S . -B build-msp \
	-DCMAKE_BUILD_TYPE=Release \
	-DCMAKE_OSX_ARCHITECTURES="arm64;x86_64" \
	-DCMAKE_OSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION} \
	-DCMAKE_PREFIX_PATH=/usr/local \
	-DCMAKE_FIND_PACKAGE_PREFER_CONFIG=ON \
	-DCMAKE_SKIP_BUILD_RPATH=ON \
	-DSAGE_USE_DX8=OFF \
	-DSAGE_USE_SDL3=ON \
	-DSAGE_USE_OPENAL=OFF \
	-DSAGE_USE_MINIAUDIO=ON \
	-DSAGE_USE_GLM=ON \
	-DSAGE_USE_MOLTENVK=ON \
	-DSAGE_UPDATE_CHECK=OFF \
	-DRTS_CRASHDUMP_ENABLE=OFF \
	-DRTS_BUILD_OPTION_FFMPEG=ON \
	-DRTS_BUILD_OPTION_SAGE_PATCH=ON \
	-DMSP_LINK_SAGE_PATCH=ON || exit 1

cmake --build build-msp --target z_generals g_generals dxvk_d3d8_install --parallel $NCPU || exit 1

# DXVK for x86_64: a meson cross build of the same source (the VM has no
# Rosetta to run a native x86_64 one), then lipo
DXVK_SRC=build-msp/_deps/dxvk-src-generalsx
meson setup build-dxvk-x86_64 ${DXVK_SRC} \
	--cross-file "${PATCH_DIR}/../libraries/cross-x86_64.txt" \
	-Ddxvk_native_wsi=sdl3 --buildtype=release || exit 1
ninja -C build-dxvk-x86_64 src/d3d9/libdxvk_d3d9.0.dylib src/d3d8/libdxvk_d3d8.0.dylib || exit 1
mkdir -p build-msp/dxvk-universal
for d in d3d8 d3d9; do
	lipo -create build-msp/_deps/dxvk-build-macos/src/${d}/libdxvk_${d}.0.dylib \
		build-dxvk-x86_64/src/${d}/libdxvk_${d}.0.dylib \
		-output build-msp/dxvk-universal/libdxvk_${d}.0.dylib || exit 1
done

# the generalsx.big upstream's launcher copies into the game data folder
python3 scripts/tooling/build_big.py pack assets/generalsx-big build-msp/generalsx.big || exit 1

# libraries built here rather than taken from /usr/local
BUILT_LIBS=(
	build-msp/dxvk-universal/libdxvk_d3d8.0.dylib
	build-msp/dxvk-universal/libdxvk_d3d9.0.dylib
	build-msp/_deps/sdl3-build/libSDL3.0.dylib
	build-msp/_deps/sdl3_image-build/libSDL3_image.0.dylib
	build-msp/libgamespy.dylib
	build-msp/Patches/SagePatch/libsage_patch.dylib
)
while IFS= read -r lib; do
	BUILT_LIBS+=("$lib")
done < <(find build-msp -name 'libglm*.dylib' -o -name 'libGameNetworkingSockets*.dylib' | grep -v '/CMakeFiles/')

# builds one app; arguments: product name, executable, icon, build output
make_app() {
	export PRODUCT_NAME="$1"
	export EXECUTABLE_NAME="$2"
	export ICONSFILENAME="$3"
	local OUT="$4"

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
	cp "${OUT}" "${EXE}"
	mkdir -p "${FRAMEWORKS}"

	for lib in "${BUILT_LIBS[@]}"; do
		cp -L "$lib" "${FRAMEWORKS}/"
	done
	# the versioned names the executable and libraries ask for
	ln -sf libSDL3_image.0.dylib "${FRAMEWORKS}/libSDL3_image.0.4.0.dylib"
	# the names the game dlopens DXVK by
	ln -sf libdxvk_d3d8.0.dylib "${FRAMEWORKS}/libdxvk_d3d8.dylib"
	ln -sf libdxvk_d3d9.0.dylib "${FRAMEWORKS}/libdxvk_d3d9.dylib"

	# MoltenVK, found by the Vulkan loader through the ICD in Resources
	cp "${VULKAN_SDK}/lib/libMoltenVK.dylib" "${FRAMEWORKS}/"
	mkdir -p "${RESOURCES}/vulkan/icd.d"
	cp "${PATCH_DIR}/MoltenVK_icd.json" "${RESOURCES}/vulkan/icd.d/"

	# DXVK settings, fonts, fontconfig, the GeneralsX extras archive
	cp resources/dxvk/dxvk.conf "${RESOURCES}/"
	mkdir -p "${RESOURCES}/fonts"
	cp assets/fonts/*.ttf assets/fonts/LICENSE.liberation assets/fonts/LICENSE.fontawesome "${RESOURCES}/fonts/"
	mkdir -p "${RESOURCES}/fontconfig"
	cp /usr/local/etc/fonts/fonts.conf "${RESOURCES}/fontconfig/"
	cp -RL /usr/local/etc/fonts/conf.d "${RESOURCES}/fontconfig/"
	cp build-msp/generalsx.big "${RESOURCES}/"
	cp LICENSE.md README.md "${RESOURCES}/"

	# bundle the /usr/local libraries for the executable and for each library
	# built here
	cd ${BUILT_PRODUCTS_DIR}
	"../../MSPBuildSystem/common/copy_dependencies.sh" "${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" "${FRAMEWORKS_FOLDER_PATH}" "${VULKAN_SDK}/"
	# (copy_dependencies.sh follows the /usr/local libraries' own dependencies)
	for lib in "${BUILT_LIBS[@]}"; do
		"../../MSPBuildSystem/common/copy_dependencies.sh" "${FRAMEWORKS_FOLDER_PATH}/$(basename "$lib")" "${FRAMEWORKS_FOLDER_PATH}" "${VULKAN_SDK}/"
	done
	cd ..

	# everything the executable and libraries link through @rpath is there
	local missing=0
	for f in "${EXE}" "${FRAMEWORKS}"/*.dylib; do
		for dep in $(otool -L "$f" | awk '$1 ~ /^@rpath\// {print substr($1, 8)}'); do
			if [ ! -e "${FRAMEWORKS}/${dep}" ]; then
				echo "missing ${dep} (needed by ${f})"
				missing=1
			fi
		done
	done
	[ $missing = 0 ] || exit 1

	# sign and notarize
	"../MSPBuildSystem/common/sign_and_notarize.sh" "${SIGN_ARG}"
}

make_app "GeneralsX" "GeneralsX" "generals" build-msp/Generals/GeneralsX
"../MSPBuildSystem/common/package_dmg.sh" "skipcleanup"

make_app "GeneralsXZH" "GeneralsXZH" "generalszh" build-msp/GeneralsMD/GeneralsXZH
"../MSPBuildSystem/common/package_dmg.sh" "skipdelete"
