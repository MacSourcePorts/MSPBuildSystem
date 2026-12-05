# Atlantis Native (Atlantis: The Lost Tales, Atlantis II, Atlantis III,
# Atlantis Evolution and The Secrets of Atlantis): one app, whose game
# library plays each game from its own files.
# Built from the project's release tags (v1.0.0 etc.); Buildbot passes the
# tag it built as $2

# game/app specific values
export APP_VERSION=$(git -C ../../atlantis-native describe --tags --abbrev=0 2>/dev/null | sed 's/^v//')
export APP_VERSION="${APP_VERSION:-1.0.0}"
export PRODUCT_NAME="Atlantis Native"
export PROJECT_NAME="atlantis-native"
export PORT_NAME="Atlantis Native"
export ICONSFILENAME="atlantis-native"
export EXECUTABLE_NAME="atlantis-native"
export PKGINFO="APPLATNA"

# constants
source ../common/constants.sh
source ../common/signing_values.local
export BUNDLE_ID="com.macsourceports.AtlantisNative"

export PATH="$HOME/.cargo/bin:$PATH"

# Pure Rust (no SDL2, no C++), so the only floor is Rust's and the SDK's.
# arm64 can't go below 11.0.
X86_64_MINIMUM="10.13"
ARM64_MINIMUM="11.0"
export MINIMUM_SYSTEM_VERSION="${X86_64_MINIMUM}"

PATCH_DIR=$PWD

cd ../../${PROJECT_NAME}

# macOS changes -- see the patch: each game's files are also looked for in
# its own folder of ~/Library/Application Support (Atlantis, Atlantis2,
# Atlantis3, AtlantisEvolution, SecretsOfAtlantis), and the welcome text
# says so. The saves, settings and game library stay in upstream's
# Application Support/atlantis-native. Skip if it's already applied.
if ! git apply -R --check "${PATCH_DIR}/msp-macos.patch" 2>/dev/null; then
	git apply "${PATCH_DIR}/msp-macos.patch" || exit 1
fi

if [ -n "$2" ]; then
	export APP_VERSION="${2/v/}"
	echo "Setting version to: $APP_VERSION"
else
	echo "Leaving version at : $APP_VERSION"
fi

rm -rf "${BUILT_PRODUCTS_DIR}"

rustup target add aarch64-apple-darwin x86_64-apple-darwin

MACOSX_DEPLOYMENT_TARGET=${ARM64_MINIMUM} \
	cargo build --release -p atlantis-app --target aarch64-apple-darwin || exit 1
MACOSX_DEPLOYMENT_TARGET=${X86_64_MINIMUM} \
	cargo build --release -p atlantis-app --target x86_64-apple-darwin || exit 1

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
lipo -create \
	target/aarch64-apple-darwin/release/${EXECUTABLE_NAME} \
	target/x86_64-apple-darwin/release/${EXECUTABLE_NAME} \
	-output "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" || exit 1

RESOURCES="${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"
cp LICENSE README.md assets/fonts/LICENSE-* assets/licenses/LICENSE-* "${RESOURCES}"

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
