# Rust Rally (karjonas/rustrally) -- an open source re-implementation of Death
# Rally (Remedy, 1996) in Rust, based on DreeRally
# Built from the project's release tags (v1.0.0 etc.); Buildbot passes the tag
# it built as $2

# game/app specific values
export APP_VERSION="1.0.0"
export PRODUCT_NAME="Rust Rally"
export PROJECT_NAME="rustrally"
export PORT_NAME="Rust Rally"
export ICONSFILENAME="rustrally"
export EXECUTABLE_NAME="rustrally"
export PKGINFO="APPLRSTR"

# constants
source ../common/constants.sh
source ../common/signing_values.local
export BUNDLE_ID="com.macsourceports.RustRally"
# the file dialog's UniformTypeIdentifiers framework is 11.0+
export MINIMUM_SYSTEM_VERSION="11.0"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}
# without the game files, the launcher looks for their installer in Downloads
export EXTRA_INFO_PLIST_ENTRIES="
    <key>NSDownloadsFolderUsageDescription</key>
    <string>Rust Rally looks for the installer of the free Death Rally release in your Downloads folder.</string>"

export PATH="$HOME/.cargo/bin:$PATH"

# Cargo.toml says 1.92, but the code uses if-let guards, which 1.93 doesn't have
RUST_NEEDED="1.95.0"
RUST_FOUND=$(rustc --version | awk '{print $2}')
if [ "$(printf '%s\n' "${RUST_NEEDED}" "${RUST_FOUND:-0}" | sort -V | head -1)" != "${RUST_NEEDED}" ]; then
	echo "error: Rust Rally needs Rust ${RUST_NEEDED} or newer (found ${RUST_FOUND:-none}): run rustup update stable" >&2
	exit 1
fi

PATCH_DIR=$PWD

cd ../../${PROJECT_NAME}

# macOS changes -- see the patch: the settings, and the game files if they're
# extracted from the installer, go to ~/Library/Application Support/DeathRally,
# and the files are also found in any folder in it (such as the one from Steam).
# Skip if it's already applied.
if ! git apply -R --check "${PATCH_DIR}/msp-macos.patch" 2>/dev/null; then
	git apply "${PATCH_DIR}/msp-macos.patch" || exit 1
fi

# release tags look like v1.0.0
if [ -n "$2" ]; then
	export APP_VERSION="${2#v}"
	echo "Setting version to: $APP_VERSION"
else
	echo "Leaving version at : $APP_VERSION"
fi

rm -rf ${BUILT_PRODUCTS_DIR}

rustup target add aarch64-apple-darwin x86_64-apple-darwin

# The sound library links to a CoreAudio function from macOS 14.2 that the game
# never calls. Without the weak link, the app wouldn't start on older systems.
export RUSTFLAGS="-C link-arg=-Wl,-weak_framework,CoreAudio"
for TARGET in aarch64-apple-darwin x86_64-apple-darwin; do
	cargo build --release --locked --bin ${EXECUTABLE_NAME} --target ${TARGET} || exit 1
	if nm -um "target/${TARGET}/release/${EXECUTABLE_NAME}" | grep 'AudioHardware.*ProcessTap' | grep -v weak; then
		echo "error: the macOS 14.2 CoreAudio functions are not weakly linked" >&2
		exit 1
	fi
done

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
lipo -create \
	target/aarch64-apple-darwin/release/${EXECUTABLE_NAME} \
	target/x86_64-apple-darwin/release/${EXECUTABLE_NAME} \
	-output "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" || exit 1

# no game data is bundled; the translations and the font are in the program
RESOURCES="${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"
cp LICENSE README.md "${RESOURCES}/" || exit 1
cp assets/fonts/OFL.txt "${RESOURCES}/OpenSans-OFL.txt" || exit 1

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
