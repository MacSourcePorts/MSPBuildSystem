# Antares (Ares)
# Antares' last release (v0.9.1, 2018) is far behind main, which is still
# worked on, so this builds the latest code, versioned from the latest tag
# plus the date (e.g. 0.9.1-20261129, see constants.sh)

# game/app specific values
export APP_VERSION=$(git -C ../../antares describe --tags --abbrev=0 2>/dev/null | sed 's/^v//' || echo "0.9.1")
export PRODUCT_NAME="Antares"
export PROJECT_NAME="antares"
export PORT_NAME="Antares"
export ICONSFILENAME="antares"
export EXECUTABLE_NAME="Antares"
export PKGINFO="APPLANTR"

# constants
source ../common/constants.sh
source ../common/signing_values.local
# Xcode 27's libc++ warns below 11.0, and Antares builds with -Werror.
# Older Xcodes can go as low as upstream does (10.7).
if [ "$(xcodebuild -version | head -1 | awk '{print int($2)}')" -ge 27 ]; then
	export MINIMUM_SYSTEM_VERSION="11.0"
else
	export MINIMUM_SYSTEM_VERSION="10.7"
fi
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}

PATCH_DIR=$PWD

# Antares is built with GN, using the version upstream gets from its own
# Homebrew tap (sfiera/gn): current GN rejects its build files. Build it
# once, next to the other checkouts.
GN_VERSION="0.0.1792"
GN_SHA256="1b2383128125fee4f79f549a91fd65782adbe3a89cdb793ec3069403b24388bd"
GN_DIR="$(cd ../.. && pwd)/gn-sfiera"
if [ ! -x "${GN_DIR}/gn-${GN_VERSION}/out/gn" ]; then
	rm -rf "${GN_DIR}"
	mkdir -p "${GN_DIR}"
	curl -fsSL -o "${GN_DIR}/gn.tar.gz" "https://github.com/sfiera/gn/releases/download/${GN_VERSION}/gn-${GN_VERSION}.tar.gz"
	echo "${GN_SHA256}  ${GN_DIR}/gn.tar.gz" | shasum -a 256 -c - || exit 1
	tar -xzf "${GN_DIR}/gn.tar.gz" -C "${GN_DIR}"
	(cd "${GN_DIR}/gn-${GN_VERSION}" && CXX=clang++ AR=/usr/bin/ar python3 build/gen.py && ninja -C out gn) || exit 1
fi
export PATH="${GN_DIR}/gn-${GN_VERSION}/out:${PATH}"

# Ares-1.2.0.zip, the original Ares release. On first run Antares extracts
# the original sounds missing from the free data from it (otherwise it
# uses stand-ins), downloading it if it isn't in App Support/Antares/
# Downloads; with no network the Mac app quits. We bundle it and the
# patch copies it there. Downloaded once, next to the other checkouts.
# The SHA-1 is the one Antares checks (src/data/extractor.cpp).
ARES_ZIP_URL="https://downloads.arescentral.org/Ares/Ares-1.2.0.zip"
ARES_ZIP_SHA1="246c393ca598af68a58cfdd18e1601c1f4f30931"
ARES_ZIP_DIR="$(cd ../.. && pwd)/ares-data"
if ! echo "${ARES_ZIP_SHA1}  ${ARES_ZIP_DIR}/Ares-1.2.0.zip" | shasum -a 1 -c - >/dev/null 2>&1; then
	rm -rf "${ARES_ZIP_DIR}"
	mkdir -p "${ARES_ZIP_DIR}"
	curl -fsSL -o "${ARES_ZIP_DIR}/Ares-1.2.0.zip" "${ARES_ZIP_URL}" || exit 1
	echo "${ARES_ZIP_SHA1}  ${ARES_ZIP_DIR}/Ares-1.2.0.zip" | shasum -a 1 -c - || exit 1
fi

cd ../../${PROJECT_NAME}

# the build needs the submodules (build rules, libraries, game data)
git submodule update --init --recursive

# macOS changes -- see the patch: no Homebrew check in configure (gn is
# built above, ninja comes from pip), the minimum macOS comes from us, and
# the bundled Ares-1.2.0.zip is used instead of downloading it.
# Skip if it's already applied.
if ! git apply -R --check "${PATCH_DIR}/msp-macos.patch" 2>/dev/null; then
	git apply "${PATCH_DIR}/msp-macos.patch"
fi

if [ -n "$2" ]; then
	export APP_VERSION="${2/v/}"
	echo "Setting version to: $APP_VERSION"
else
	echo "Leaving version at : $APP_VERSION"
fi

rm -rf ${BUILT_PRODUCTS_DIR}
rm -rf out

# Upstream builds a universal (x86_64 + arm64) Antares.app with its game
# data in Resources, linked only to system frameworks. The original sounds
# are extracted on first run into ~/Library/Application Support/Antares.
MSP_BUILD=1 python3 ./configure --mode opt --target-os mac --antares-version "${APP_VERSION}" || exit 1
out/cur/ninja -C out/cur || exit 1

# use their bundle (it has the nibs, icon and plugin document types)
mkdir -p ${BUILT_PRODUCTS_DIR}
ditto out/cur/Antares.app "${BUILT_PRODUCTS_DIR}/${WRAPPER_NAME}"
PLIST="${BUILT_PRODUCTS_DIR}/${CONTENTS_FOLDER_PATH}/Info.plist"
/usr/libexec/PlistBuddy \
	-c "Set :CFBundleIdentifier ${BUNDLE_ID}" \
	-c "Set :CFBundleShortVersionString ${APP_VERSION}" \
	-c "Set :CFBundleVersion ${APP_VERSION}" \
	-c "Set :LSMinimumSystemVersion ${MINIMUM_SYSTEM_VERSION}" \
	-c "Add :LSApplicationCategoryType string public.app-category.games" \
	"${PLIST}"
echo -n ${PKGINFO} > "${BUILT_PRODUCTS_DIR}/${CONTENTS_FOLDER_PATH}/PkgInfo"
# our icon in place of theirs (same name, which their Info.plist points to)
rm -f "${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}/${ICONS}"
cp "${ICONSDIR}/${ICONS}" "${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}/${ICONS}" || exit 1
cp "${ARES_ZIP_DIR}/Ares-1.2.0.zip" "${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"
cp README.rst COPYING COPYING.LESSER AUTHORS "${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"

# no /usr/local libraries to bundle, but check
cd ${BUILT_PRODUCTS_DIR}
"../../MSPBuildSystem/common/copy_dependencies.sh" ${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME} ${FRAMEWORKS_FOLDER_PATH}
cd ..

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
