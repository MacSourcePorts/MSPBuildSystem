# Open Rune (Rune Classic)
# Built from the project's release tags (v1.2.22 etc.); Buildbot passes the
# tag it built as $2

# game/app specific values
export APP_VERSION="1.2.22"
export PRODUCT_NAME="Open Rune"
export PROJECT_NAME="open-rune"
export PORT_NAME="Open Rune"
export ICONSFILENAME="open-rune"
export EXECUTABLE_NAME="OpenRune"
export PKGINFO="APPLORUN"

# constants
source ../common/constants.sh
source ../common/signing_values.local
export BUNDLE_ID="com.macsourceports.OpenRune"
# MoltenVK 1.4.2 (downloaded by upstream's CMake) is 12.0+. Internet
# discovery needs 13.5 (bundled Node 24; its native add-ons are 13.0+), the
# rest of the game runs on 12.
export MINIMUM_SYSTEM_VERSION="12.0"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}

PATCH_DIR=$PWD

# Node.js runs the HyperDHT discovery runtime behind Multiplayer > Find games
# and public hosting. Upstream's Mac zip expects Homebrew's node; we bundle
# the official arm64 and x64 builds, lipo'd. Downloaded once (sha256-pinned),
# next to the other checkouts, and also used for npm ci below, so the build
# machine needs no Node of its own.
NODE_VERSION="24.24.0"
NODE_SHA256_ARM64="a729e07b7a04780eaf657544ab0a6d6c25a64a06f835cbc4caf50d9fe4126e14"
NODE_SHA256_X64="584e8ea7a28ae61bd74d550c23883026b6febf7c0def35588a0ff62128875272"
NODE_DIR="$(cd ../.. && pwd)/node-v${NODE_VERSION}"
for NODE_ARCH in arm64 x64; do
	NODE_NAME="node-v${NODE_VERSION}-darwin-${NODE_ARCH}"
	if [ ! -x "${NODE_DIR}/${NODE_NAME}/bin/node" ]; then
		if [ "${NODE_ARCH}" == "arm64" ]; then NODE_SHA256=${NODE_SHA256_ARM64}; else NODE_SHA256=${NODE_SHA256_X64}; fi
		mkdir -p "${NODE_DIR}"
		rm -rf "${NODE_DIR}/${NODE_NAME}"
		curl -fsSL -o "${NODE_DIR}/${NODE_NAME}.tar.gz" "https://nodejs.org/dist/v${NODE_VERSION}/${NODE_NAME}.tar.gz" || exit 1
		echo "${NODE_SHA256}  ${NODE_DIR}/${NODE_NAME}.tar.gz" | shasum -a 256 -c - || exit 1
		tar -xzf "${NODE_DIR}/${NODE_NAME}.tar.gz" -C "${NODE_DIR}" || exit 1
		rm "${NODE_DIR}/${NODE_NAME}.tar.gz"
	fi
done
NODE_HOST_ARCH=$([ "$(uname -m)" == "arm64" ] && echo arm64 || echo x64)
NODE_BIN="${NODE_DIR}/node-v${NODE_VERSION}-darwin-${NODE_HOST_ARCH}/bin"

cd ../../${PROJECT_NAME}

# release tags look like v1.2.22
if [ -n "$2" ]; then
	export APP_VERSION="${2#v}"
	echo "Setting version to: $APP_VERSION"
else
	echo "Leaving version at : $APP_VERSION"
fi

rm -rf ${BUILT_PRODUCTS_DIR}
rm -rf build-msp

# No patch: upstream builds for macOS as is. Its first-run window asks for
# the Rune Classic (Steam) or Rune Gold (GOG) folder and copies the files to
# ~/.config/OpenRune/game. OpenAL Soft is built from Thirdparty (its
# examples, utilities and PortAudio backend off, so nothing from /usr/local
# is picked up) and MoltenVK comes from its release download, already
# universal.
cmake -G Ninja -S . -B build-msp \
	-DCMAKE_BUILD_TYPE=Release \
	-DCMAKE_OSX_ARCHITECTURES="arm64;x86_64" \
	-DCMAKE_OSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION} \
	-DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
	-DOPENRUNE_ENABLE_NETWORK=ON \
	-DALSOFT_UTILS=OFF \
	-DALSOFT_EXAMPLES=OFF \
	-DALSOFT_BACKEND_PORTAUDIO=OFF \
	-DALSOFT_INSTALL=OFF || exit 1

cmake --build build-msp --parallel $NCPU --target SurrealEngine || exit 1

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
UPSTREAM_APP="build-msp/SurrealEngine.app/Contents"
cp "${UPSTREAM_APP}/MacOS/SurrealEngine" "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}"
# MoltenVK, OpenAL Soft and the Indeo video decoder, found via
# @executable_path/../Frameworks
mkdir -p "${BUILT_PRODUCTS_DIR}/${FRAMEWORKS_FOLDER_PATH}"
cp "${UPSTREAM_APP}"/Frameworks/*.dylib "${BUILT_PRODUCTS_DIR}/${FRAMEWORKS_FOLDER_PATH}/"

RESOURCES="${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"
cp "${UPSTREAM_APP}/Resources/SurrealEngine.pk3" "${RESOURCES}/"
cp LICENSE.md NOTICE.txt README.md "${RESOURCES}/"

# the discovery runtime, where the engine looks for it
# (Resources/discovery/runtime.cjs and Resources/discovery/node)
DISCOVERY="${RESOURCES}/discovery"
mkdir -p "${DISCOVERY}"
cp Tools/RuneDiscovery/*.cjs Tools/RuneDiscovery/package.json Tools/RuneDiscovery/package-lock.json Tools/RuneDiscovery/NOTICE.txt "${DISCOVERY}/"
cp -R Tools/RuneDiscovery/thirdparty-notices "${DISCOVERY}/"
rm -f "${DISCOVERY}/test.cjs"
(cd "${DISCOVERY}" && PATH="${NODE_BIN}:$PATH" npm ci --omit=dev --no-audit --no-fund) || exit 1
# only the macOS prebuilt add-ons, and only Node's (.node): the .bare ones
# are for the Bare runtime upstream uses on Android
find "${DISCOVERY}/node_modules" -path "*/prebuilds/*" -type d -mindepth 3 -maxdepth 3 ! -name "darwin-*" -exec rm -rf {} +
find "${DISCOVERY}/node_modules" -name "*.bare" -delete
lipo -create \
	"${NODE_DIR}/node-v${NODE_VERSION}-darwin-arm64/bin/node" \
	"${NODE_DIR}/node-v${NODE_VERSION}-darwin-x64/bin/node" \
	-output "${DISCOVERY}/node" || exit 1
cp "${NODE_DIR}/node-v${NODE_VERSION}-darwin-arm64/LICENSE" "${DISCOVERY}/node-LICENSE"

# codesign --deep doesn't look in Resources, so sign these first: the add-ons
# (any Mach-O in node_modules) with the hardened runtime, node with the JIT
# entitlements V8 needs
find "${DISCOVERY}/node_modules" -type f -exec file {} + | grep "Mach-O" | cut -d: -f1 | sort -u | while read -r MACHO; do
	codesign --force --options runtime --timestamp --sign "${SIGNING_IDENTITY}" "${MACHO}" || exit 1
done || exit 1
codesign --force --options runtime --timestamp --entitlements "${PATCH_DIR}/node.entitlements" --sign "${SIGNING_IDENTITY}" "${DISCOVERY}/node" || exit 1

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
