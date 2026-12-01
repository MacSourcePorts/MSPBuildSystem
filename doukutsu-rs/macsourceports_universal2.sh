# doukutsu-rs (Cave Story)
# Built from the project's release tags (1.0.0 etc.); Buildbot passes the
# tag it built as $2

# game/app specific values
export APP_VERSION=$(git -C ../../doukutsu-rs describe --tags --abbrev=0 2>/dev/null || echo "1.0.0")
export PRODUCT_NAME="doukutsu-rs"
export PROJECT_NAME="doukutsu-rs"
export PORT_NAME="doukutsu-rs"
export ICONSFILENAME="doukutsu-rs"
export EXECUTABLE_NAME="doukutsu-rs"
export PKGINFO="APPLDKRS"

# constants
source ../common/constants.sh
source ../common/signing_values.local

export PATH="$HOME/.cargo/bin:$PATH"

# Everything (SDL2 included) is linked statically, so the only floor is
# Rust's and the SDK's. arm64 can't go below 11.0.
X86_64_MINIMUM="10.13"
ARM64_MINIMUM="11.0"
export MINIMUM_SYSTEM_VERSION="${X86_64_MINIMUM}"

PATCH_DIR=$PWD

cd ../../${PROJECT_NAME}

# macOS changes -- see the patch. Game data is looked for outside the bundle:
# ~/Library/Application Support/CaveStory (the freeware folder with
# Doukutsu.exe, or a Cave Story+ data folder), then a Steam Cave Story+
# install with the classic data/base layout (Steam: pick the "legacy"
# version under Game Versions & Betas). Upstream's hard-coded 10.15
# deployment target gives way to MACOSX_DEPLOYMENT_TARGET.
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

rustup target add aarch64-apple-darwin x86_64-apple-darwin

MACOSX_DEPLOYMENT_TARGET=${ARM64_MINIMUM} \
	cargo build --release --target aarch64-apple-darwin || exit 1
MACOSX_DEPLOYMENT_TARGET=${X86_64_MINIMUM} \
	cargo build --release --target x86_64-apple-darwin || exit 1

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
lipo -create \
	target/aarch64-apple-darwin/release/${EXECUTABLE_NAME} \
	target/x86_64-apple-darwin/release/${EXECUTABLE_NAME} \
	-output "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" || exit 1

RESOURCES="${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"
cp LICENSE README.md AUTHORS.md "${RESOURCES}"

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
