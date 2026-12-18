# GNU FreeDink
# FreeDink's last release is 109.6 (2019) and its repository hasn't changed
# since, so this builds the release tarball (it ships a ready configure
# script, so no gnulib checkout or bootstrap is needed). The script downloads
# everything it needs, checked against known hashes, into download-cache:
# - the FreeDink 109.6 source
# - freedink-data, the Dink Smallwood game (freeware), with free
#   replacements for a few non-free sounds -- the full game, bundled
# - the GeneralUser GS soundfont, for the MIDI music (same commit as d2tm)
# SDL2_gfx comes from /usr/local (libraries/sdl2_gfx.sh), with the other
# SDL2 libraries.

# game/app specific values
export APP_VERSION="109.6"
export PRODUCT_NAME="FreeDink"
export PROJECT_NAME="freedink"
export PORT_NAME="FreeDink"
export ICONSFILENAME="freedink"
export EXECUTABLE_NAME="freedink"
export PKGINFO="APPLFDNK"

# constants
source ../common/constants.sh
source ../common/signing_values.local
# the /usr/local SDL2 libraries are 11.0+
export MINIMUM_SYSTEM_VERSION="11.0"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}

# pkg-config comes from /usr/local
export PATH="/usr/local/bin:$PATH"

PATCH_DIR=$PWD

if [ ! -f /usr/local/lib/libSDL2_gfx-1.0.0.dylib ]; then
	echo "SDL2_gfx isn't installed: run MSPBuildSystem/libraries/sdl2_gfx.sh"
	exit 1
fi

CACHE="${PATCH_DIR}/download-cache"
mkdir -p "${CACHE}"

# fetch $1 (URL) to $2 (file name in the cache) unless it's there with the
# right sha256 ($3)
fetch() {
	if [ ! -f "${CACHE}/$2" ] || ! echo "$3  ${CACHE}/$2" | shasum -a 256 -c - >/dev/null 2>&1; then
		curl -fL -o "${CACHE}/$2.part" "$1" || exit 1
		mv "${CACHE}/$2.part" "${CACHE}/$2"
		echo "$3  ${CACHE}/$2" | shasum -a 256 -c - || exit 1
	fi
}
fetch "https://ftp.gnu.org/gnu/freedink/freedink-109.6.tar.gz" \
	"freedink-109.6.tar.gz" "5e0b35ac8f46d7bb87e656efd5f9c7c2ac1a6c519a908fc5b581e52657981002"
fetch "https://ftp.gnu.org/gnu/freedink/freedink-data-1.08.20190120.tar.gz" \
	"freedink-data-1.08.20190120.tar.gz" "715f44773b05b73a9ec9b62b0e152f3f281be1a1512fbaaa386176da94cffb9d"
SOUNDFONT_COMMIT="684543d5e5efaef08d02be50dcda8d552478fa60"
SOUNDFONT_URL="https://raw.githubusercontent.com/mrbumpy409/GeneralUser-GS/${SOUNDFONT_COMMIT}"
if [ ! -f "${CACHE}/GeneralUser-GS.sf2" ]; then
	curl -fL -o "${CACHE}/GeneralUser-GS.sf2.part" "${SOUNDFONT_URL}/GeneralUser-GS.sf2" || exit 1
	mv "${CACHE}/GeneralUser-GS.sf2.part" "${CACHE}/GeneralUser-GS.sf2"
fi
if [ ! -f "${CACHE}/GeneralUser-GS-LICENSE.txt" ]; then
	curl -fL -o "${CACHE}/GeneralUser-GS-LICENSE.txt" "${SOUNDFONT_URL}/documentation/LICENSE.txt" || exit 1
fi

# start from a clean copy of the release every time
mkdir -p "../../${PROJECT_NAME}"
cd "../../${PROJECT_NAME}" || exit 1
find . -mindepth 1 -maxdepth 1 -exec rm -rf {} +
tar -xzf "${CACHE}/freedink-109.6.tar.gz" --strip-components=1 || exit 1

# macOS changes -- see the patch: the game data, font and translations are
# read from the bundle's Resources, saves go in
# ~/Library/Application Support/DinkSmallwood (instead of ~/.dink), and the
# bundled soundfont is used for the MIDI music.
git apply "${PATCH_DIR}/msp-macos.patch" || exit 1

# FreeDink only uses fontconfig as a fallback for finding its font, which is
# bundled; configure has no switch for it, so turn it off as it does on
# Windows
sed -i '' 's/use_fontconfig="yes"/use_fontconfig="no"/' configure

rm -rf ${BUILT_PRODUCTS_DIR}
rm -rf build-msp
mkdir -p build-msp
STAGE="${PWD}/build-msp/stage"

# FreeDink itself: SDL2, SDL2_image, SDL2_mixer, SDL2_ttf, SDL2_gfx and
# gettext from /usr/local. Each architecture is configured and built on its
# own and the two are lipo'd, and both are configured as cross builds
# (--build names the other architecture). gnulib's configure works out type
# sizes (size_t etc.) by running test programs, which link the /usr/local
# SDL2 libraries and can't load them (they're @rpath libraries and there's
# no rpath, on purpose), and it can't size types with two -arch flags at
# once either. Either way they come out "unknown", SIZE_MAX becomes 1 and
# every hash table fails to allocate (a crash at startup). Cross builds use
# compile-only checks, which get them right.
# windres (the Windows resource compiler) is ruled out with the empty
# ac_cv_prog_* values: the build machine has GNU binutils in /usr/local/bin,
# and its windres would be picked up and fail (it can't load @rpath/libz).
# The arm64 make install goes to a staging folder, for the translations and
# FreeDink's own data (font, sounds).
export PKG_CONFIG_PATH="/usr/local/lib/pkgconfig"
SRC_DIR="${PWD}"
for ARCH in arm64 x86_64; do
	if [ "${ARCH}" = "arm64" ]; then
		HOST="aarch64-apple-darwin"
		BUILD="x86_64-apple-darwin"
	else
		HOST="x86_64-apple-darwin"
		BUILD="aarch64-apple-darwin"
	fi
	mkdir -p "build-msp/${ARCH}"
	(
		cd "build-msp/${ARCH}" || exit 1
		"${SRC_DIR}/configure" \
			--host=${HOST} \
			--build=${BUILD} \
			--prefix="${STAGE}" \
			--disable-dependency-tracking \
			--disable-tests \
			ac_cv_prog_WINDRES= \
			ac_cv_prog_ac_ct_WINDRES= \
			CC="clang -arch ${ARCH} -mmacosx-version-min=${MINIMUM_SYSTEM_VERSION}" \
			CXX="clang++ -arch ${ARCH} -mmacosx-version-min=${MINIMUM_SYSTEM_VERSION}" \
			CPPFLAGS="-I/usr/local/include" \
			LDFLAGS="-L/usr/local/lib" \
			|| exit 1
		make -j$NCPU || exit 1
	) || exit 1
done
make -C build-msp/arm64 install || exit 1
lipo -create build-msp/arm64/src/freedink build-msp/x86_64/src/freedink -output build-msp/freedink || exit 1

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
cp build-msp/freedink "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}"

RESOURCES="${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"
# the Dink Smallwood game data (dink/graphics, dink/tiles, ...)
mkdir -p build-msp/data
tar -xzf "${CACHE}/freedink-data-1.08.20190120.tar.gz" -C build-msp/data --strip-components=1 || exit 1
ditto build-msp/data/dink "${RESOURCES}/dink"
mkdir -p "${RESOURCES}/freedink-data"
cp -R build-msp/data/README.txt build-msp/data/README-REPLACEMENTS.txt build-msp/data/COPYING build-msp/data/licenses "${RESOURCES}/freedink-data/"
# FreeDink's own data (font, sounds) and translations
ditto "${STAGE}/share/freedink" "${RESOURCES}/freedink"
ditto "${STAGE}/share/locale" "${RESOURCES}/locale"
# the soundfont for the MIDI music
cp "${CACHE}/GeneralUser-GS.sf2" "${RESOURCES}/"
cp "${CACHE}/GeneralUser-GS-LICENSE.txt" "${RESOURCES}/"
cp COPYING README NEWS "${RESOURCES}/"

# bundle the /usr/local libraries (SDL2 and its add-ons incl. SDL2_gfx,
# gettext and theirs)
cd ${BUILT_PRODUCTS_DIR}
"../../MSPBuildSystem/common/copy_dependencies.sh" "${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" "${FRAMEWORKS_FOLDER_PATH}"
cd ..

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
