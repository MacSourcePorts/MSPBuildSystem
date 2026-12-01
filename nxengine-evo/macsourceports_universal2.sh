# NXEngine-evo (Cave Story)
# Built from the latest code on master: the newest release (v2.6.5-1) is
# from 2021. Builds of the latest code add the date (constants.sh).

# game/app specific values
export APP_VERSION="2.6.5"
export PRODUCT_NAME="NXEngine"
export PROJECT_NAME="nxengine-evo"
export PORT_NAME="NXEngine-evo"
export ICONSFILENAME="nxengine"
export EXECUTABLE_NAME="NXEngine"
export PKGINFO="APPLNXEV"

# constants
source ../common/constants.sh
source ../common/signing_values.local
# the /usr/local libraries (SDL2, SDL2_mixer, SDL2_image, libpng, libjpeg)
# are 11.0+
export MINIMUM_SYSTEM_VERSION="11.0"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}

PATCH_DIR=$PWD

# Like upstream's own macOS build, the app comes with the freeware Cave
# Story data (resources extracted from Doukutsu.exe with nxextract) and the
# NXEngine translations. The URLs and checksums are the ones in upstream's
# Flatpak manifest; downloaded once, next to the other checkouts.
EXTERN_DIR="$(cd ../.. && pwd)/nxengine-extern"
mkdir -p "${EXTERN_DIR}"
download_extern() { # url sha512 file
	if [ ! -f "${EXTERN_DIR}/$3" ]; then
		curl -fsSL -o "${EXTERN_DIR}/$3.part" "$1" || exit 1
		mv "${EXTERN_DIR}/$3.part" "${EXTERN_DIR}/$3"
	fi
	echo "$2  ${EXTERN_DIR}/$3" | shasum -a 512 -c - || exit 1
}
download_extern "https://sarcasticat.com/cavestoryen.zip" \
	"9c7c2c6c8114974df14b1dce379b86da48caf299716e1de3d743e47c3ac6a8c13c4a0ada85778e69f11c2428f991dcbfcb0020212279f9c1787260102988cbc3" \
	cavestoryen.zip
download_extern "https://github.com/nxengine/translations/releases/download/v1.14/all.zip" \
	"095d04f374b73b711eb32309d7dbd1c16a098dbe421866e0c422be126b84659ad7791e580b65c299d48412b58fa0c61ce0f670218b08b68b899aae9d17d3161a" \
	translations-v1.14.zip

cd ../../${PROJECT_NAME}

# macOS changes -- see the patch. Data in
# ~/Library/Application Support/CaveStory/data (shared with doukutsu-rs) is
# used ahead of the bundled freeware data; upstream's
# Application Support/nxengine/data still comes first.
# Skip if it's already applied.
if ! git apply -R --check "${PATCH_DIR}/msp-macos.patch" 2>/dev/null; then
	git apply "${PATCH_DIR}/msp-macos.patch" || exit 1
fi

if [ -n "$2" ]; then
	export APP_VERSION="${2/v/}"
	echo "Setting version to: $APP_VERSION"
else
	echo "Leaving version at : $APP_VERSION"
fi

rm -rf ${BUILT_PRODUCTS_DIR}
rm -rf build-msp

# no build rpath, so the bundle can't pick up /usr/local's libraries
cmake -G Ninja -S . -B build-msp \
	-DCMAKE_BUILD_TYPE=Release \
	-DCMAKE_OSX_ARCHITECTURES="arm64;x86_64" \
	-DCMAKE_OSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION} \
	-DCMAKE_PREFIX_PATH=/usr/local \
	-DCMAKE_SKIP_BUILD_RPATH=ON

cmake --build build-msp --parallel $NCPU || exit 1

# extract the freeware game's resources (nxextract works in the current
# directory, next to Doukutsu.exe)
rm -rf build-msp/extern
mkdir -p build-msp/extern/Translations
unzip -q -d build-msp/extern "${EXTERN_DIR}/cavestoryen.zip" || exit 1
unzip -q -d build-msp/extern/Translations "${EXTERN_DIR}/translations-v1.14.zip" || exit 1
NXEXTRACT="$PWD/build-msp/nxextract"
# a build-time tool, not bundled: it can load /usr/local's SDL2
install_name_tool -add_rpath /usr/local/lib "${NXEXTRACT}" 2>/dev/null || true
( cd build-msp/extern/CaveStory && "${NXEXTRACT}" ) || exit 1

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
cp build-msp/nxengine-evo "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}"

# the data is read from Resources/data (SDL_GetBasePath() in a bundle):
# NXEngine's own, then the freeware game's, then the translations
RESOURCES="${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"
cp -R data "${RESOURCES}/data"
cp -R build-msp/extern/CaveStory/data/. "${RESOURCES}/data/"
mkdir -p "${RESOURCES}/data/lang"
cp -R build-msp/extern/Translations/data/lang/. "${RESOURCES}/data/lang/"
cp LICENSE README.md "${RESOURCES}"

# bundle the /usr/local libraries
cd ${BUILT_PRODUCTS_DIR}
"../../MSPBuildSystem/common/copy_dependencies.sh" ${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME} ${FRAMEWORKS_FOLDER_PATH}
cd ..

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
