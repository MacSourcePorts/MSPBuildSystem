# Olduvai (ksokolowski/olduvai) -- a new engine for Prehistorik (Titus, 1991)
# Built from the project's release tags (v0.9.12 etc.); Buildbot passes the tag
# it built as $2
#
# DON'T PATCH THIS ONE. The project's LEGAL.md claims the name "Olduvai" and the
# logo as trademarks: only unmodified redistribution that clearly points back to
# https://github.com/ksokolowski/olduvai may keep them. A patched build would
# need another name and icon.

# game/app specific values
export APP_VERSION="0.9.12"
export PRODUCT_NAME="Olduvai"
export PROJECT_NAME="olduvai"
export PORT_NAME="Olduvai"
export ICONSFILENAME="olduvai"
export EXECUTABLE_NAME="Olduvai"
export PKGINFO="APPLOLDV"

# constants
source ../common/constants.sh
source ../common/signing_values.local
# the /usr/local libraries are 11.0+
export MINIMUM_SYSTEM_VERSION="11.0"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}

cd ../../${PROJECT_NAME}

# release tags look like v0.9.12
if [ -n "$2" ]; then
	export APP_VERSION="${2#v}"
	echo "Setting version to: $APP_VERSION"
else
	echo "Leaving version at : $APP_VERSION"
fi

rm -rf ${BUILT_PRODUCTS_DIR}
rm -rf build-msp

# upstream's own app target. No game data is bundled: the first launch asks for
# the folder of the player's copy (a GOG folder works) and remembers it in
# ~/.config/olduvai. The MT-32, General MIDI and AdLib emulators are in the
# source. No build rpath, so the bundle can't pick up /usr/local's libraries.
cmake -S . -B build-msp \
	-DCMAKE_BUILD_TYPE=Release \
	-DCMAKE_OSX_ARCHITECTURES="arm64;x86_64" \
	-DCMAKE_OSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION} \
	-DCMAKE_PREFIX_PATH=/usr/local \
	-DCMAKE_EXE_LINKER_FLAGS="-Wl,-headerpad_max_install_names" \
	-DCMAKE_SKIP_RPATH=ON || exit 1

cmake --build build-msp --target olduvai_app --parallel $NCPU || exit 1

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
RESOURCES="${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"
cp build-msp/Olduvai.app/Contents/MacOS/Olduvai "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" || exit 1
cp -R build-msp/Olduvai.app/Contents/Resources/fonts "${RESOURCES}/" || exit 1

# upstream's documents (the README points back to the project) and the licenses
# every binary has to carry
cp README.md LEGAL.md LICENSE "${RESOURCES}/" || exit 1
mkdir -p "${RESOURCES}/licenses"
cp THIRD-PARTY-NOTICES.md "${RESOURCES}/licenses/" || exit 1
source packaging/licenses.sh
copy_license_texts . "${RESOURCES}/licenses" desktop || exit 1

# bundle the /usr/local library (SDL2)
cd ${BUILT_PRODUCTS_DIR}
"../../MSPBuildSystem/common/copy_dependencies.sh" ${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME} ${FRAMEWORKS_FOLDER_PATH}
cd ..

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
