# OpenCiv3 (Civilization III)
# Built from the project's release tags (v0.3-dutch-2 etc.); Buildbot passes
# the tag it built as $2
#
# A Godot game written in C#. Needs the .NET 8 SDK (arm64 installer, which
# also builds the x86_64 half). Godot itself is downloaded below.

# game/app specific values
export APP_VERSION="0.3-dutch-2"
export PRODUCT_NAME="OpenCiv3"
export PROJECT_NAME="OpenCiv3"
export PORT_NAME="OpenCiv3"
export ICONSFILENAME="OpenCiv3"
export EXECUTABLE_NAME="OpenCiv3"
export PKGINFO="APPLOCV3"

# constants
source ../common/constants.sh
source ../common/signing_values.local
# The .NET 8 runtime: 10.15 on Intel, 11.0 on Apple Silicon (the first macOS
# there anyway). .NET 9 and up need 12.0.
export MINIMUM_SYSTEM_VERSION="10.15"
export BUNDLE_ID="com.macsourceports.openciv3"
export ENTITLEMENTS_FILE="../MSPBuildSystem/${PROJECT_NAME}/${PROJECT_NAME}.entitlements"

PATCH_DIR=$PWD

export PATH="$PATH:/usr/local/share/dotnet"
export DOTNET_CLI_TELEMETRY_OPTOUT=1
export DOTNET_NOLOGO=1
if ! dotnet --list-sdks 2>/dev/null | grep -q '^8\.'; then
	echo "error: the .NET 8 SDK is needed: https://dotnet.microsoft.com/download/dotnet/8.0"
	exit 1
fi

# Godot, .NET edition, and its Mac export template. The version has to match
# the Godot.NET.Sdk version in C7.csproj (checked below). Downloaded once
# (sha512-pinned), next to the other checkouts. The ._sc_ file makes Godot
# keep its settings and templates in this folder instead of ~/Library.
GODOT_VERSION="4.4.1"
GODOT_DIR="$(cd ../.. && pwd)/godot-${GODOT_VERSION}-mono"
GODOT="${GODOT_DIR}/Godot_mono.app/Contents/MacOS/Godot"
GODOT_TEMPLATES="${GODOT_DIR}/editor_data/export_templates/${GODOT_VERSION}.stable.mono"
GODOT_URL="https://github.com/godotengine/godot-builds/releases/download/${GODOT_VERSION}-stable"
GODOT_EDITOR_ZIP="Godot_v${GODOT_VERSION}-stable_mono_macos.universal.zip"
GODOT_EDITOR_SHA512="062ec6e2595f1de6b2a13feb6381db309fecc31a11d86d0eb0fcc508ae4349574573797cf553dbf2e7c5a30c60e7dcc9e5f5abecbd63a9cc87ff94292099015b"
GODOT_TEMPLATES_TPZ="Godot_v${GODOT_VERSION}-stable_mono_export_templates.tpz"
GODOT_TEMPLATES_SHA512="06375452a39815796369a2e7f145e1446cea009e387bc03ca40338cac407f864d026b1c09148cc703e54f5c27cfcc581df254d00b040da1a8a18d0f240e71f48"

fetch_godot() {
	curl -fsSL --retry 3 -o "${GODOT_DIR}/$1" "${GODOT_URL}/$1" || exit 1
	echo "$2  ${GODOT_DIR}/$1" | shasum -a 512 -c - || exit 1
}
mkdir -p "${GODOT_TEMPLATES}"
touch "${GODOT_DIR}/._sc_"
if [ ! -x "${GODOT}" ]; then
	fetch_godot "${GODOT_EDITOR_ZIP}" "${GODOT_EDITOR_SHA512}"
	ditto -x -k "${GODOT_DIR}/${GODOT_EDITOR_ZIP}" "${GODOT_DIR}" || exit 1
	rm "${GODOT_DIR}/${GODOT_EDITOR_ZIP}"
fi
if [ ! -f "${GODOT_TEMPLATES}/macos.zip" ]; then
	# 1.1 GB for every platform; only the Mac one is kept
	fetch_godot "${GODOT_TEMPLATES_TPZ}" "${GODOT_TEMPLATES_SHA512}"
	unzip -joq "${GODOT_DIR}/${GODOT_TEMPLATES_TPZ}" templates/version.txt templates/macos.zip -d "${GODOT_TEMPLATES}" || exit 1
	rm "${GODOT_DIR}/${GODOT_TEMPLATES_TPZ}"
fi

cd ../../${PROJECT_NAME}

# release tags look like v0.3-dutch-2
if [ -n "$2" ]; then
	export APP_VERSION="${2#v}"
	echo "Setting version to: $APP_VERSION"
else
	echo "Leaving version at : $APP_VERSION"
fi

if ! grep -q "Godot.NET.Sdk/${GODOT_VERSION}\"" C7/C7.csproj; then
	echo "error: OpenCiv3 now uses another Godot version, update GODOT_VERSION and the checksums:"
	grep "Godot.NET.Sdk" C7/C7.csproj
	exit 1
fi

# the Assets submodule has an SSH address; use HTTPS so no GitHub key is needed
git submodule init
git config submodule.C7/Assets.url https://github.com/C7-Game/Assets.git
git submodule update --force || exit 1

# macOS changes -- see the patch: Civ3 data found in
# ~/Library/Application Support/Civilization3 as well as Steam (a copy
# unpacked from GOG's installer works too), the game's own Assets, Lua and
# Text read from the bundle's Resources, and settings, log and saves kept in
# ~/Library/Application Support/OpenCiv3.
# Skip if it's already applied.
if ! git apply -R --check "${PATCH_DIR}/msp-macos.patch" 2>/dev/null; then
	git apply "${PATCH_DIR}/msp-macos.patch" || exit 1
fi

rm -rf ${BUILT_PRODUCTS_DIR}
rm -rf build-msp
mkdir -p build-msp

# Godot runs dotnet publish for both architectures and makes a universal app.
# It can exit 0 after a failed export, so check what it made.
(cd C7 && dotnet build C7.sln -c Debug) || exit 1
"${GODOT}" --headless --path C7 --export-release "macOS" "$PWD/build-msp/OpenCiv3.app" || exit 1
EXPORTED="build-msp/OpenCiv3.app/Contents"
for FILE in MacOS/OpenCiv3 Resources/OpenCiv3.pck Resources/data_C7_macos_arm64/C7.dll Resources/data_C7_macos_x86_64/C7.dll; do
	if [ ! -f "${EXPORTED}/${FILE}" ]; then
		echo "error: Godot's export has no ${FILE}"
		exit 1
	fi
done

python3 .github/scripts/generate_asset_credits.py C7 || exit 1

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
cp "${EXPORTED}/MacOS/OpenCiv3" "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" || exit 1
RESOURCES="${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"
cp -R "${EXPORTED}/Resources/OpenCiv3.pck" "${EXPORTED}/Resources/PrivacyInfo.xcprivacy" \
	"${EXPORTED}/Resources/data_C7_macos_arm64" "${EXPORTED}/Resources/data_C7_macos_x86_64" "${RESOURCES}/" || exit 1

# loose data files, which upstream ships next to the app
cp -R C7/Assets C7/Lua C7/Text "${RESOURCES}/" || exit 1
rm -rf "${RESOURCES}/Assets/.git" "${RESOURCES}/Assets/.github" "${RESOURCES}/Assets/.gitignore" "${RESOURCES}/Assets/.gitattributes"
# paint.net sources and Godot import settings, not read by the game
find "${RESOURCES}/Assets" \( -name "*.pdn" -o -name "*.import" \) -delete
cp NOTICE.md "${RESOURCES}/Text/NOTICE.md"
cp LICENSE "${RESOURCES}/LICENSE"

# codesign --deep doesn't look in Resources, so sign the .NET runtime first
find "${RESOURCES}"/data_C7_macos_* -type f \( -name "*.dylib" -o -name createdump \) -print0 | \
	xargs -0 codesign --force --options runtime --timestamp --sign "${SIGNING_IDENTITY}" || exit 1

# sign and notarize (.NET compiles at run time, so it needs the JIT entitlements)
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1" entitlements

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
