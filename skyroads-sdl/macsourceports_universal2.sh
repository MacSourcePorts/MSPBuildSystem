# SkyRoads SDL (SkyRoads + SkyRoads Xmas Special)
# Built from the project's release tags (1.6 etc.); Buildbot passes the tag
# it built as $2

# game/app specific values
export APP_VERSION="1.6"
export PRODUCT_NAME="SkyRoads"
export PROJECT_NAME="skyroads-sdl"
export PORT_NAME="SkyRoads SDL"
export ICONSFILENAME="skyroads"
export EXECUTABLE_NAME="skyroads"
export PKGINFO="APPLSKYR"

# constants
source ../common/constants.sh
source ../common/signing_values.local
# the /usr/local SDL2 is 11.0+
export MINIMUM_SYSTEM_VERSION="11.0"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}

# Like upstream's own macOS app, ours comes with the game: SkyRoads and the
# SkyRoads Xmas Special, both freeware from Bluemoon's site, and the
# TimGM6mb SoundFont for the wavetable music mode. These are the URLs
# upstream's get_data.sh uses; downloaded once, next to the other checkouts.
EXTERN_DIR="$(cd ../.. && pwd)/skyroads-extern"
mkdir -p "${EXTERN_DIR}"
download_extern() { # url sha512 file
	if [ ! -f "${EXTERN_DIR}/$3" ]; then
		curl -fsSL -o "${EXTERN_DIR}/$3.part" "$1" || exit 1
		mv "${EXTERN_DIR}/$3.part" "${EXTERN_DIR}/$3"
	fi
	echo "$2  ${EXTERN_DIR}/$3" | shasum -a 512 -c - || exit 1
}
download_extern "http://www.bluemoon.ee/history/skyroads/skyroads.zip" \
	"164758635eefa1c7ef25b1b823fb84d29ce79281905965e93bed308906c444255833a4e3513ad69c03ab7cb243611b4ff642d8879290011858dc9ae89ae33e55" \
	skyroads.zip
download_extern "http://www.bluemoon.ee/history/skyroads/skyxmas.zip" \
	"4d13a84235d276b86b5233fd87559b3e5e9d327bc42ffceb7f2284560600145852a9772aeac4ae9584bee057a46e30cde3fdf2622dbb202cfc17cefec173a9b6" \
	skyxmas.zip
download_extern "https://sourceforge.net/p/mscore/code/HEAD/tree/trunk/mscore/share/sound/TimGM6mb.sf2?format=raw" \
	"97c39173d63c904f943b3b2d1374f5125ec35f1da6ef2513140807230e20fd64e40fd51e6fa556ad6a9b725aaf4c90686b7afd394013c90d906dcb412cda13e8" \
	TimGM6mb.sf2

PATCH_DIR=$PWD

cd ../../${PROJECT_NAME}

# macOS change -- see the patch: settings, high scores and editor roads go
# to ~/Library/Application Support/SkyRoads instead of upstream's
# SkyRoadsNative/SkyRoads. Skip if it's already applied.
if ! git apply -R --check "${PATCH_DIR}/msp-macos.patch" 2>/dev/null; then
	git apply "${PATCH_DIR}/msp-macos.patch" || exit 1
fi

# release tags look like 1.6
if [ -n "$2" ]; then
	export APP_VERSION="${2#v}"
	echo "Setting version to: $APP_VERSION"
else
	echo "Leaving version at : $APP_VERSION"
fi

rm -rf ${BUILT_PRODUCTS_DIR}
rm -rf build-msp

# no build rpath, so the bundle can't pick up /usr/local's SDL2
cmake -G Ninja -S . -B build-msp \
	-DCMAKE_BUILD_TYPE=Release \
	-DCMAKE_OSX_ARCHITECTURES="arm64;x86_64" \
	-DCMAKE_OSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION} \
	-DCMAKE_PREFIX_PATH=/usr/local \
	-DCMAKE_SKIP_BUILD_RPATH=ON || exit 1

cmake --build build-msp --target skyroads --parallel $NCPU || exit 1

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
cp build-msp/skyroads "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}"

# The game data is read from Resources (SDL_GetBasePath() in a bundle), the
# Xmas Special from Resources/xmas. The engine opens lowercase names (with
# an uppercase fallback); like upstream's app, store them lowercase.
# Settings, high scores and editor roads go to (see the patch)
# ~/Library/Application Support/SkyRoads (SDL_GetPrefPath).
RESOURCES="${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"
unpack_data() { # zip destdir
	rm -rf build-msp/unpack
	mkdir -p build-msp/unpack "$2"
	unzip -q -d build-msp/unpack "$1" || exit 1
	for f in build-msp/unpack/*; do
		name=$(basename "$f" | tr '[:upper:]' '[:lower:]')
		case "$name" in
			*.exe|readme.txt) ;;
			*) cp "$f" "$2/$name" ;;
		esac
	done
	[ -f "$2/roads.lzs" ] || { echo "no roads.lzs in $1"; exit 1; }
}
unpack_data "${EXTERN_DIR}/skyroads.zip" "${RESOURCES}"
unpack_data "${EXTERN_DIR}/skyxmas.zip" "${RESOURCES}/xmas"
cp "${EXTERN_DIR}/TimGM6mb.sf2" "${RESOURCES}/"
cp LICENSE README.md "${RESOURCES}"

# bundle the /usr/local libraries (SDL2)
cd ${BUILT_PRODUCTS_DIR}
"../../MSPBuildSystem/common/copy_dependencies.sh" ${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME} ${FRAMEWORKS_FOLDER_PATH}
cd ..

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
