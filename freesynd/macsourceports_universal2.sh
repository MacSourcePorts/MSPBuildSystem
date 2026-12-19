# FreeSynd (Syndicate)
# Built from the project's release tags (v0.9 etc.); Buildbot passes the tag
# it built as $2. The repository isn't listed on the SourceForge page (that
# still shows the old SVN one): https://git.code.sf.net/p/freesynd/freesynd

# game/app specific values
export APP_VERSION="0.9"
export PRODUCT_NAME="FreeSynd"
export PROJECT_NAME="freesynd"
export PORT_NAME="FreeSynd"
export ICONSFILENAME="freesynd"
export EXECUTABLE_NAME="FreeSynd"
export PKGINFO="APPLFSYN"

# constants
source ../common/constants.sh
source ../common/signing_values.local
# the /usr/local SDL2 libraries are 11.0+
export MINIMUM_SYSTEM_VERSION="11.0"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}

PATCH_DIR=$PWD

# Upstream gets these three header-only libraries through Conan; the
# versions are the ones in its conanfile.py. Downloaded once into
# download-cache and checked against known hashes.
CACHE="${PATCH_DIR}/download-cache"
mkdir -p "${CACHE}"
fetch() {
	if [ ! -f "${CACHE}/$2" ] || ! echo "$3  ${CACHE}/$2" | shasum -a 256 -c - >/dev/null 2>&1; then
		curl -fL -o "${CACHE}/$2.part" "$1" || exit 1
		mv "${CACHE}/$2.part" "${CACHE}/$2"
		echo "$3  ${CACHE}/$2" | shasum -a 256 -c - || exit 1
	fi
}
fetch "https://github.com/CLIUtils/CLI11/archive/refs/tags/v2.4.2.tar.gz" \
	"CLI11-2.4.2.tar.gz" "f2d893a65c3b1324c50d4e682c0cdc021dd0477ae2c048544f39eed6654b699a"
fetch "https://github.com/d-bahr/CRCpp/archive/refs/tags/release-1.2.0.0.tar.gz" \
	"CRCpp-1.2.0.0.tar.gz" "382d399b939207d81537a874ec4b05abc7f59772be58425a0dd048711d43db14"
fetch "https://github.com/nemtrif/utfcpp/archive/refs/tags/v4.0.8.tar.gz" \
	"utfcpp-4.0.8.tar.gz" "f808b26d8c3a59def27fea207182ece77a8930bd121a69f80d328ecf3cfef925"

cd ../../${PROJECT_NAME}

# release tags look like v0.9
if [ -n "$2" ]; then
	export APP_VERSION="${2#v}"
	echo "Setting version to: $APP_VERSION"
else
	echo "Leaving version at : $APP_VERSION"
fi

# macOS changes -- see the patch: the original game's files, user.conf and
# the saves are in ~/Library/Application Support/Syndicate, GOG's release of
# the game is accepted (its briefings aren't the ones upstream has checksums
# for), the window opens at twice the size and can be resized, and Catch2 is
# only looked for when building the tests. Skip if it's already applied.
if ! git apply -R --check "${PATCH_DIR}/msp-macos.patch" 2>/dev/null; then
	git apply "${PATCH_DIR}/msp-macos.patch" || exit 1
fi

# std::format needs macOS 13.3, so use {fmt} (the library it came from)
# instead. It's used header-only, from /usr/local/include.
grep -rlE 'std::(format|vformat|make_format_args)\(|#include <format>' --include='*.cpp' --include='*.h' utils engine kernel game | while read -r FILE; do
	sed -i '' -E -e 's/std::(format|vformat|make_format_args)\(/fmt::\1(/g' -e 's/#include <format>/#include <fmt\/format.h>/' "${FILE}"
done

rm -rf ${BUILT_PRODUCTS_DIR}
rm -rf build-msp
mkdir -p build-msp/deps

# the header-only libraries, with the CMake package files Conan would make
tar -xzf "${CACHE}/CLI11-2.4.2.tar.gz" -C build-msp/deps || exit 1
tar -xzf "${CACHE}/CRCpp-1.2.0.0.tar.gz" -C build-msp/deps || exit 1
tar -xzf "${CACHE}/utfcpp-4.0.8.tar.gz" -C build-msp/deps || exit 1
DEPS="${PWD}/build-msp/deps"
header_package() {
	cat > "${DEPS}/$1Config.cmake" <<-EOF
	if(NOT TARGET $2)
	  add_library($2 INTERFACE IMPORTED)
	  set_target_properties($2 PROPERTIES INTERFACE_INCLUDE_DIRECTORIES "${DEPS}/$3")
	endif()
	EOF
}
header_package CLI11 CLI11::CLI11 CLI11-2.4.2/include
header_package CRCpp crcpp::crcpp CRCpp-release-1.2.0.0/inc
header_package utf8cpp utf8cpp utfcpp-4.0.8/source

# Universal in one pass. SDL2, SDL2_mixer, SDL2_image and libpng come from
# /usr/local; CMake downloads and statically links libADLMIDI (the music) at
# the commit upstream pins. The rpath to /usr/local is left out so the app
# only loads its own copies.
cmake -S . -B build-msp/build \
	-DCMAKE_BUILD_TYPE=Release \
	-DCMAKE_OSX_ARCHITECTURES="arm64;x86_64" \
	-DCMAKE_OSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION} \
	-DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
	-DCMAKE_PREFIX_PATH=/usr/local \
	-DCMAKE_SKIP_BUILD_RPATH=ON \
	-DCMAKE_CXX_FLAGS="-DFMT_HEADER_ONLY" \
	-DCMAKE_DISABLE_FIND_PACKAGE_Doxygen=ON \
	-DBUILD_TESTING=OFF \
	-DCLI11_DIR="${DEPS}" \
	-DCRCpp_DIR="${DEPS}" \
	-Dutf8cpp_DIR="${DEPS}" \
	|| exit 1
cmake --build build-msp/build --parallel $NCPU --target freesynd || exit 1

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
cp "build-msp/build/game/FreeSynd.app/Contents/MacOS/FreeSynd" "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" || exit 1

# FreeSynd's own data (cursors, translations, weapon/research tables)
RESOURCES="${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"
cp -R data/cursors data/lang data/ref "${RESOURCES}/" || exit 1
cp COPYING AUTHORS README "${RESOURCES}/"

# bundle the /usr/local libraries (SDL2 and its add-ons, libpng and theirs)
cd ${BUILT_PRODUCTS_DIR}
"../../MSPBuildSystem/common/copy_dependencies.sh" "${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" "${FRAMEWORKS_FOLDER_PATH}"
cd ..

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
