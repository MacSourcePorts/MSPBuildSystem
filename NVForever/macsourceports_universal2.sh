# NVForever (Fallout: New Vegas)
# Built from the project's release tags (v0.10.2 etc.); Buildbot passes the
# tag it built as $2

# game/app specific values
export APP_VERSION=$(git -C ../../NVForever describe --tags --abbrev=0 2>/dev/null | sed 's/^v//')
export APP_VERSION="${APP_VERSION:-0.10.2}"
export PRODUCT_NAME="NVForever"
export PROJECT_NAME="NVForever"
export PORT_NAME="NVForever"
export ICONSFILENAME="NVForever"
export EXECUTABLE_NAME="nvforever"
export PKGINFO="APPLNVFE"

# constants
source ../common/constants.sh
source ../common/signing_values.local
export ENTITLEMENTS_FILE="../MSPBuildSystem/NVForever/NVForever.entitlements"

export PATH="$HOME/.cargo/bin:$PATH"

# Pure Rust with a Metal renderer, nothing from /usr/local
export MINIMUM_SYSTEM_VERSION="11.0"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}

# Bevy 0.20 needs this much; cargo's own error lists dozens of packages
RUST_NEEDED="1.97.1"
RUST_FOUND=$(rustc --version | awk '{print $2}')
if [ "$(printf '%s\n' "${RUST_NEEDED}" "${RUST_FOUND}" | sort -V | head -1)" != "${RUST_NEEDED}" ]; then
	echo "error: NVForever needs Rust ${RUST_NEEDED} or newer (found ${RUST_FOUND:-none}): run rustup update stable" >&2
	exit 1
fi

PATCH_DIR=$PWD

cd ../../${PROJECT_NAME}

# macOS changes -- see the patch: the game's files are looked for in
# ~/Library/Application Support/FalloutNewVegas, then Steam's library and
# CrossOver's bottles, and otherwise asked for with a folder dialog (upstream
# only has that on Windows); MetalFX is linked weakly, as it needs macOS 13.
# Settings and saves stay in upstream's Application Support/NVForever.
# Skip if it's already applied.
if ! git apply -R --check "${PATCH_DIR}/msp-macos.patch" 2>/dev/null; then
	git apply "${PATCH_DIR}/msp-macos.patch" || exit 1
fi

if [ -n "$2" ]; then
	export APP_VERSION="${2#v}"
	echo "Setting version to: $APP_VERSION"
else
	echo "Leaving version at : $APP_VERSION"
fi

rm -rf ${BUILT_PRODUCTS_DIR}

rustup target add aarch64-apple-darwin x86_64-apple-darwin

# Only the game: the launcher (mod management) is a separate program.
# One architecture at a time: two of the game's own crates are around half a
# million lines each, and building both copies of one together is too much for
# a Mac with 8 GB of memory. The build tools are still shared between the runs.
# The line tables upstream keeps for Windows crash reports would stay behind in
# the object files here, so they're left out, which saves gigabytes of disk space.
export CARGO_PROFILE_RELEASE_DEBUG=0
for target in aarch64-apple-darwin x86_64-apple-darwin; do
	cargo build --release --locked --manifest-path engine/Cargo.toml --bin ${EXECUTABLE_NAME} \
		--target ${target} || exit 1
done

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
lipo -create \
	engine/target/aarch64-apple-darwin/release/${EXECUTABLE_NAME} \
	engine/target/x86_64-apple-darwin/release/${EXECUTABLE_NAME} \
	-output "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" || exit 1

# the game looks for its schemas and languages beside the executable; they
# have to be in Resources for the signature
RESOURCES="${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"
for folder in schemas lang; do
	cp -R ${folder} "${RESOURCES}" || exit 1
	ln -s ../Resources/${folder} "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${folder}" || exit 1
done
cp LICENSE LEGAL.md README.md "${RESOURCES}" || exit 1
# the notices of the crates it's built from
python3 tools/release/third_party_licenses.py --target aarch64-apple-darwin \
	--out "${RESOURCES}/THIRD-PARTY-LICENSES.txt" || exit 1

# sign and notarize; code mods are WebAssembly, compiled as the game runs
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1" entitlements

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
