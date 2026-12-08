# Enemy Nations Revival (Enemy Nations, Windward Studios 1996; freeware since
# 2005, source released 2006)
# Built from the project's release tags (3.00.016 etc.); Buildbot passes the
# tag it built as $2

# game/app specific values
export APP_VERSION="3.00.016"
export PRODUCT_NAME="Enemy Nations"
export PROJECT_NAME="EnemyNationsRevival"
export PORT_NAME="Enemy Nations Revival"
export ICONSFILENAME="enemynations"
export EXECUTABLE_NAME="enations"
export PKGINFO="APPLENAT"

# constants
source ../common/constants.sh
source ../common/signing_values.local
export BUNDLE_ID="com.macsourceports.EnemyNations"
# the /usr/local SDL2 is 11.0+
export MINIMUM_SYSTEM_VERSION="11.0"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}

PATCH_DIR=$PWD

cd ../../${PROJECT_NAME}

# macOS changes -- see the patch: in an .app the game data is read from
# Contents/Resources and saves, settings, vdmplay.ini and logs go to
# ~/Library/Application Support/EnemyNations; also an opt-out for upstream's
# sdl2-compat post-build check, which can't follow our @rpath SDL2 link.
# Skip if it's already applied.
if ! git apply -R --check "${PATCH_DIR}/msp-macos.patch" 2>/dev/null; then
	git apply "${PATCH_DIR}/msp-macos.patch" || exit 1
fi

# release tags look like 3.00.016
if [ -n "$2" ]; then
	export APP_VERSION="$2"
	echo "Setting version to: $APP_VERSION"
else
	export APP_VERSION=$(sed -n 's/^#define[[:space:]]*VER_STRING[[:space:]]*"\([0-9.]*\)".*/\1/p' enations_latest/src/version.h)
	echo "Version from version.h: $APP_VERSION"
fi

# The game data (the extracted ENATIONS.DAT, ~540 MB of loose files under
# data/) isn't in the repo; upstream builds it with tools outside it and
# ships it in each release's zips. Take it from this version's macOS zip,
# downloaded once per version next to the other checkouts.
EXTERN_DIR="$(cd .. && pwd)/enations-extern"
DATA_ZIP="EnemyNations-${APP_VERSION}-mac-arm64.zip"
DATA_DIR="${EXTERN_DIR}/data-${APP_VERSION}"
mkdir -p "${EXTERN_DIR}"
if [ ! -f "${DATA_DIR}/data/manifest.txt" ]; then
	if [ ! -f "${EXTERN_DIR}/${DATA_ZIP}" ]; then
		# asset names vary (3.00.017 added the commit: ...-mac-arm64-1e7adf3f.zip),
		# so ask the release for its macOS zip
		DATA_URL=$(curl -fsSL "https://api.github.com/repos/EnemyV/EnemyNationsRevival/releases/tags/${APP_VERSION}" | \
			python3 -I -c 'import json,re,sys; v=sys.argv[1]; print(next((a["browser_download_url"] for a in json.load(sys.stdin)["assets"] if re.fullmatch(r"EnemyNations-"+re.escape(v)+r"-mac-arm64(-[0-9a-f]+)?\.zip",a["name"])),""))' "${APP_VERSION}")
		[ -n "${DATA_URL}" ] || { echo "no macOS zip in the ${APP_VERSION} release"; exit 1; }
		curl -fsSL -C - --retry 20 --retry-all-errors --retry-delay 10 -o "${EXTERN_DIR}/${DATA_ZIP}.part" "${DATA_URL}" || exit 1
		mv "${EXTERN_DIR}/${DATA_ZIP}.part" "${EXTERN_DIR}/${DATA_ZIP}"
	fi
	rm -rf "${DATA_DIR}" "${DATA_DIR}.part"
	mkdir -p "${DATA_DIR}.part"
	unzip -q -d "${DATA_DIR}.part" "${EXTERN_DIR}/${DATA_ZIP}" "*/data/*" || exit 1
	mv "${DATA_DIR}.part"/*/data "${DATA_DIR}.part/data" || exit 1
	[ -f "${DATA_DIR}.part/data/manifest.txt" ] || { echo "no data/manifest.txt in ${DATA_ZIP}"; exit 1; }
	find "${DATA_DIR}.part" -mindepth 1 -maxdepth 1 ! -name data -exec rm -rf {} +
	mv "${DATA_DIR}.part" "${DATA_DIR}"
fi
# every file the manifest lists, at its size
while read -r f size hash; do
	[ "$(stat -f %z "${DATA_DIR}/data/$f" 2>/dev/null)" = "$size" ] || { echo "data/$f missing or wrong size"; exit 1; }
done < <(grep -v '^#' "${DATA_DIR}/data/manifest.txt" | grep ' ')

rm -rf ${BUILT_PRODUCTS_DIR}
rm -rf build-msp

# No build rpath, so the bundle can't pick up /usr/local's SDL2. The
# /usr/local SDL2 is the real one, not sdl2-compat (checked below), so
# upstream's post-build relink-from-a-donor-set check is skipped.
cmake -G Ninja -S . -B build-msp \
	-DCMAKE_BUILD_TYPE=Release \
	-DCMAKE_OSX_ARCHITECTURES="arm64;x86_64" \
	-DCMAKE_OSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION} \
	-DCMAKE_PREFIX_PATH=/usr/local \
	-DCMAKE_SKIP_BUILD_RPATH=ON \
	-DEN_MAC_SKIP_SDL2_CHECK=ON \
	-DEN_LOOSE_DATA_DIR="${DATA_DIR}" || exit 1

cmake --build build-msp --target enations --parallel $NCPU || exit 1

OUT=build-msp/enations_latest/src

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
cp ${OUT}/enations "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}"
mkdir -p "${BUILT_PRODUCTS_DIR}/${FRAMEWORKS_FOLDER_PATH}"
cp ${OUT}/libvdmplay_posix.dylib "${BUILT_PRODUCTS_DIR}/${FRAMEWORKS_FOLDER_PATH}/"

# The game looks for data/, res/ and assets/ "beside the exe", which the
# patch points at Resources; the working directory is Application Support.
# Upstream's assets/appicon.png would replace the app icon in the Dock.
RESOURCES="${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"
cp -R ${OUT}/data ${OUT}/res ${OUT}/assets ${OUT}/vdmplay.ini "${RESOURCES}/"
rm -f "${RESOURCES}/assets/appicon.png"
cp license.txt README.txt "${RESOURCES}/"

# libvdmplay_posix and the executable both look in Frameworks
EXE="${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}"
install_name_tool -add_rpath @executable_path/../Frameworks "${EXE}" || exit 1
install_name_tool -id @rpath/libvdmplay_posix.dylib "${BUILT_PRODUCTS_DIR}/${FRAMEWORKS_FOLDER_PATH}/libvdmplay_posix.dylib"
otool -L "${EXE}" | grep -q '@rpath/libvdmplay_posix.dylib' || { echo "enations doesn't link @rpath/libvdmplay_posix.dylib"; exit 1; }

# bundle the /usr/local libraries (SDL2, SDL2_ttf, SDL2_mixer)
cd ${BUILT_PRODUCTS_DIR}
"../../MSPBuildSystem/common/copy_dependencies.sh" "${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" "${FRAMEWORKS_FOLDER_PATH}"
# upstream refuses sdl2-compat (it renders every sprite on magenta); make
# sure that's not what got bundled
if strings "${FRAMEWORKS_FOLDER_PATH}/libSDL2-2.0.0.dylib" | grep -q sdl2-compat; then
	echo "bundled libSDL2 is sdl2-compat"; exit 1
fi
cd ..

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
