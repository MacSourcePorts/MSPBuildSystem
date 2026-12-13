# Pinball Fantasies: Encore! (Pinball Fantasies, Digital Illusions 1994)
# Built from the project's release tags (v1.1.0 etc.); Buildbot passes the
# tag it built as $2

# game/app specific values
export APP_VERSION="1.1.0"
export PRODUCT_NAME="Pinball Fantasies"
export PROJECT_NAME="pinball-fantasies-encore"
export PORT_NAME="Pinball Fantasies Encore"
export ICONSFILENAME="pinballfantasies"
export EXECUTABLE_NAME="pinball-fantasies"
export PKGINFO="APPLPBFE"

# constants
source ../common/constants.sh
source ../common/signing_values.local
export BUNDLE_ID="com.macsourceports.PinballFantasies"
# C++20 / std::filesystem, and Xcode 27's libc++ floor
export MINIMUM_SYSTEM_VERSION="11.0"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}

# .RPL recordings open in the game (from upstream's Info.plist.in)
export EXTRA_INFO_PLIST_ENTRIES="
    <key>UTExportedTypeDeclarations</key>
    <array>
        <dict>
            <key>UTTypeIdentifier</key>
            <string>${BUNDLE_ID}.recording</string>
            <key>UTTypeDescription</key>
            <string>Pinball Fantasies recording</string>
            <key>UTTypeConformsTo</key>
            <array>
                <string>public.data</string>
            </array>
            <key>UTTypeTagSpecification</key>
            <dict>
                <key>public.filename-extension</key>
                <array>
                    <string>rpl</string>
                </array>
            </dict>
        </dict>
    </array>
    <key>CFBundleDocumentTypes</key>
    <array>
        <dict>
            <key>CFBundleTypeName</key>
            <string>Pinball Fantasies recording</string>
            <key>CFBundleTypeRole</key>
            <string>Viewer</string>
            <key>LSHandlerRank</key>
            <string>Owner</string>
            <key>LSItemContentTypes</key>
            <array>
                <string>${BUNDLE_ID}.recording</string>
            </array>
        </dict>
    </array>"

cd ../../${PROJECT_NAME}

# upstream code as-is: game files (FANTASY), settings, high scores, recordings
# and the HD art go to ~/Library/Application Support/Encore/Pinball Fantasies

# release tags look like v1.1.0
if [ -n "$2" ]; then
	export APP_VERSION="${2#v}"
	echo "Setting version to: $APP_VERSION"
else
	echo "Leaving version at : $APP_VERSION"
fi

rm -rf ${BUILT_PRODUCTS_DIR}
rm -rf build-msp

# ENCORE_VERSION is left empty on purpose: with it set the game offers
# upstream's own downloads when they release, instead of ours.
# No build rpath, so the bundle can't pick up /usr/local's SDL3.
cmake -G Ninja -S . -B build-msp \
	-DCMAKE_BUILD_TYPE=Release \
	-DCMAKE_OSX_ARCHITECTURES="arm64;x86_64" \
	-DCMAKE_OSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION} \
	-DCMAKE_PREFIX_PATH=/usr/local \
	-DCMAKE_SKIP_BUILD_RPATH=ON || exit 1

cmake --build build-msp --target pinball-fantasies encore_shaders --parallel $NCPU || exit 1

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
UPSTREAM_APP="build-msp/Pinball Fantasies.app/Contents"
cp "${UPSTREAM_APP}/MacOS/Pinball Fantasies" "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}"

# shaders and the letters of the screens before the game are read from
# Resources (SDL_GetBasePath() in a bundle). The game files themselves are
# not redistributable: on first run the game offers to download them.
RESOURCES="${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"
cp -R "${UPSTREAM_APP}/Resources/shaders" "${RESOURCES}/" || exit 1
cp "${UPSTREAM_APP}/Resources/font.png" "${RESOURCES}/" || exit 1
cp LICENSE NOTICE.md README.md "${RESOURCES}"

# bundle the /usr/local libraries (SDL3)
cd ${BUILT_PRODUCTS_DIR}
"../../MSPBuildSystem/common/copy_dependencies.sh" "${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" "${FRAMEWORKS_FOLDER_PATH}"
cd ..

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
