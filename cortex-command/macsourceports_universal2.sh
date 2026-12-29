# Cortex Command Community Project
# Built from the latest code on GitHub (7.0.0 in development). The last release
# is 6.2.2, from February 2024. Buildbot's builds add the date (constants.sh).

# game/app specific values
export APP_VERSION="7.0.0"
export PRODUCT_NAME="Cortex Command"
export PROJECT_NAME="cortex-command"
export PORT_NAME="Cortex Command Community Project"
export ICONSFILENAME="cortex-command"
export EXECUTABLE_NAME="CortexCommand"
export PKGINFO="APPLCRTX"

# constants
source ../common/constants.sh
source ../common/signing_values.local
export BUNDLE_ID="com.macsourceports.CortexCommand"
# the /usr/local libraries are 11.0+
export MINIMUM_SYSTEM_VERSION="11.0"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}
# LuaJIT writes and then runs its own machine code
export ENTITLEMENTS_FILE="../MSPBuildSystem/${PROJECT_NAME}/cortex-command.entitlements"

PATCH_DIR=$PWD

cd ../../${PROJECT_NAME}

# Keeps mods, saves and settings in ~/Library/Application Support/CortexCommand
# and the game data in the app bundle -- see the patch.
# Skip if it's already applied.
if ! git apply -R --check "${PATCH_DIR}/msp-macos.patch" 2>/dev/null; then
	git apply "${PATCH_DIR}/msp-macos.patch" || exit 1
fi

# Apple's C++ library has no parallel algorithms (upstream builds with GCC and
# TBB), so run those loops on libdispatch with MSPParallel.h instead.
grep -rlF 'std::execution::par_unseq' Source | while read -r FILE; do
	perl -0pi -e 's/std::for_each\(\s*std::execution::par_unseq,/RTE::ParallelForEach(/g;
		s/(#include )/#include "System\/MSPParallel.h"\n$1/' "${FILE}"
done
if grep -rnE 'std::execution::(par|unseq)' Source; then
	echo "Error: parallel algorithms the build script doesn't replace"
	exit 1
fi
cp "${PATCH_DIR}/MSPParallel.h" Source/System/ || exit 1
sed -i '' "/dependency('tbb')/d" meson.build

# Allegro's build file turns the Tracy profiler on even when it's left out
sed -i '' "s/, '-DTRACY_ENABLE'//" "external/sources/allegro 4.4.3.1-custom/meson.build"

# std::format needs macOS 13.3, so use {fmt} (the library it came from)
# instead. It's used header-only, from /usr/local/include.
grep -rlE 'std::format\(|#include <format>' Source | while read -r FILE; do
	sed -i '' -e 's/std::format(/fmt::format(/g' -e 's/#include <format>/#include <fmt\/format.h>/' "${FILE}"
done

if [ -n "$2" ]; then
	export APP_VERSION="${2#v}"
	echo "Setting version to: $APP_VERSION"
else
	echo "Leaving version at : $APP_VERSION"
fi

rm -rf ${BUILT_PRODUCTS_DIR}
rm -rf build-msp-arm64 build-msp-x86_64
mkdir build-msp-arm64 build-msp-x86_64

# SDKROOT keeps clang and ld from searching /usr/local on their own
export SDKROOT="$(xcrun --sdk macosx --show-sdk-path)"
export PKG_CONFIG_PATH=/usr/local/lib/pkgconfig

# One build per architecture, lipo'd together below, since meson can't do both
# at once. arm64 is a native build and x86_64 a cross build, so nothing for
# Intel has to run on the build machine. LuaJIT always comes from the
# project's own copy, which has changes the game relies on.
MESON_OPTIONS=(
	--buildtype=release
	# no Tracy profiler (the subproject has to be told separately)
	-Dtracy_enable=false
	-Dtracy_on_demand=false
	-Dtracy:tracy_enable=false
	-Dinstall_data=false
	-Dinstall_runner=false
	# the game only opens BMP, PNG and JPEG images
	-DSDL3_image-3.2.4:avif=disabled
	-DSDL3_image-3.2.4:jxl=disabled
	-DSDL3_image-3.2.4:tif=disabled
	-DSDL3_image-3.2.4:webp=disabled
)

built_in_options() {
	local ARCH_ARGS="'-arch', '$1', '-mmacosx-version-min=${MINIMUM_SYSTEM_VERSION}'"
	cat <<END
[built-in options]
pkg_config_path = '/usr/local/lib/pkgconfig'
c_args = [${ARCH_ARGS}]
cpp_args = [${ARCH_ARGS}, '-DFMT_HEADER_ONLY', '-isystem', '/usr/local/include']
objc_args = [${ARCH_ARGS}]
c_link_args = [${ARCH_ARGS}, '-Wl,-headerpad_max_install_names']
cpp_link_args = [${ARCH_ARGS}, '-Wl,-headerpad_max_install_names']
objc_link_args = [${ARCH_ARGS}, '-Wl,-headerpad_max_install_names']
END
}

built_in_options arm64 > build-msp-arm64/native-msp.txt
cat > build-msp-x86_64/cross-msp.txt <<END
[binaries]
c = '/usr/bin/clang'
cpp = '/usr/bin/clang++'
objc = '/usr/bin/clang'
ar = '/usr/bin/ar'
strip = '/usr/bin/strip'
pkg-config = 'pkg-config'

[properties]
needs_exe_wrapper = true

[host_machine]
system = 'darwin'
cpu_family = 'x86_64'
cpu = 'x86_64'
endian = 'little'

$(built_in_options x86_64)
END

meson setup build-msp-arm64 --native-file=build-msp-arm64/native-msp.txt "${MESON_OPTIONS[@]}" || exit 1
meson setup build-msp-x86_64 --cross-file=build-msp-x86_64/cross-msp.txt "${MESON_OPTIONS[@]}" || exit 1
ninja -C build-msp-arm64 ${EXECUTABLE_NAME} || exit 1
ninja -C build-msp-x86_64 ${EXECUTABLE_NAME} || exit 1

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
EXECUTABLE="${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}"
lipo -create -output "${EXECUTABLE}" \
	build-msp-arm64/${EXECUTABLE_NAME} build-msp-x86_64/${EXECUTABLE_NAME} || exit 1

# the game data is part of the project's repository
RESOURCES="${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"
cp -R Data "${RESOURCES}/" || exit 1
cp LICENSE "${RESOURCES}/" || exit 1
cp -R Licences "${RESOURCES}/" || exit 1

# FMOD is only available as a binary library, which the project includes
mkdir -p "${BUILT_PRODUCTS_DIR}/${FRAMEWORKS_FOLDER_PATH}"
cp external/lib/macos/libfmod.dylib "${BUILT_PRODUCTS_DIR}/${FRAMEWORKS_FOLDER_PATH}/" || exit 1

# bundle the /usr/local libraries (SDL3, FLAC, minizip, lz4, png, jpeg)
cd ${BUILT_PRODUCTS_DIR}
"../../MSPBuildSystem/common/copy_dependencies.sh" "${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" "${FRAMEWORKS_FOLDER_PATH}"

# Every library must be in the bundle or part of the system
LIBS=$(otool -L "${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" "${FRAMEWORKS_FOLDER_PATH}"/*.dylib | grep -E '^\s' | awk '{print $1}' | sort -u)
for LIB in ${LIBS}; do
	case "${LIB}" in
		/usr/lib/*|/System/*) ;;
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
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1" "entitlements"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
