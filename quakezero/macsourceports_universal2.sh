# Quake Zero (formerly ioquakezero, formerly ioquakelive)
# An open-source Quake Live (build 1069) engine and game code, based on
# ioquake3. Built from the project's release tags, previews included
# (v4.0.0-preview-3 etc.); Buildbot passes the tag it built as $2

# game/app specific values
export APP_VERSION="4.0.0-preview-3"
export PRODUCT_NAME="Quake Zero"
export PROJECT_NAME="quakezero"
export PORT_NAME="Quake Zero"
export ICONSFILENAME="quakezero"
export EXECUTABLE_NAME="quakezero"
export PKGINFO="APPLQZRO"

# constants
source ../common/constants.sh
source ../common/signing_values.local
export BUNDLE_ID="com.macsourceports.QuakeZero"
# the /usr/local SDL3, ogg and vorbis are 11.0+, and the game links
# UniformTypeIdentifiers (11.0+)
export MINIMUM_SYSTEM_VERSION="11.0"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}

PATCH_DIR=$PWD

cd ../../${PROJECT_NAME}

# macOS changes -- see the patch. Upstream runs as a portable install,
# writing config, demos and screenshots to a baseqz folder next to the app;
# the patch has it use ~/Library/Application Support/QuakeLive (upstream's
# macOS home path, renamed from quakezero) instead. That's also where it
# looks for the Quake Live data (baseqz/pak00.pk3), and if it isn't there it
# asks for pak00.pk3 and copies it in. It also fixes exclusive fullscreen
# on Retina displays: the mode lookup now includes 2x modes (without them a
# MacBook switched to native resolution) and the game renders at the size
# the window actually got (it drew into the bottom-left corner when that
# differed). Skip if it's already applied.
if ! git apply -R --check "${PATCH_DIR}/msp-macos.patch" 2>/dev/null; then
	git apply "${PATCH_DIR}/msp-macos.patch" || exit 1
fi

# release tags look like v4.0.0 or v4.0.0-preview-3
if [ -n "$2" ]; then
	export APP_VERSION="${2#v}"
	echo "Setting version to: $APP_VERSION"
else
	echo "Leaving version at : $APP_VERSION"
fi

# FFmpeg (H.264/AAC only) plays the Training Center videos; upstream's
# script builds it from the code/ffmpeg submodule. The other submodules
# aren't needed: SDL3, ogg and vorbis come from /usr/local.
git submodule update --init --depth 1 code/ffmpeg || exit 1

rm -rf ${BUILT_PRODUCTS_DIR}
rm -rf build code/libs/ffmpeg

# SDKROOT keeps clang and ld from searching /usr/local on their own;
# pkg-config hands the Makefile the /usr/local SDL3, ogg and vorbis.
export SDKROOT="$(xcrun --sdk macosx --show-sdk-path)"
export PKG_CONFIG_PATH=/usr/local/lib/pkgconfig

# The git hash in the version string (shown in the console and sent to
# servers) would get -dirty from our patch, so hide the patched files from
# git status while the Makefile writes it.
PATCHED_FILES=$(git apply --numstat "${PATCH_DIR}/msp-macos.patch" | cut -f3)
git update-index --skip-worktree ${PATCHED_FILES}

for ARCH in arm64 x86_64; do
	if [ "$ARCH" == "x86_64" ]; then
		FFMPEG_CROSS="--enable-cross-compile --arch=x86_64 --target-os=darwin --host-cc=/usr/bin/clang"
	else
		FFMPEG_CROSS=""
	fi
	JOBS=$NCPU sh code/tools/build-ffmpeg.sh code/libs/ffmpeg/darwin-${ARCH} \
		--cc="clang -arch ${ARCH}" ${FFMPEG_CROSS} \
		--extra-cflags=-mmacosx-version-min=${MINIMUM_SYSTEM_VERSION} \
		--extra-ldflags=-mmacosx-version-min=${MINIMUM_SYSTEM_VERSION} || exit 1

	make release ARCH=${ARCH} MACOSX_VERSION_MIN=${MINIMUM_SYSTEM_VERSION} \
		USE_INTERNAL_LIBS=0 USE_INTERNAL_ZLIB=1 USE_INTERNAL_JPEG=1 \
		USE_LOCAL_HEADERS=0 -j$NCPU || exit 1
done

git update-index --no-skip-worktree ${PATCHED_FILES}

ARM64_DIR=build/release-darwin-arm64
X86_64_DIR=build/release-darwin-x86_64

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
MACOS="${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}"
RESOURCES="${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"
FRAMEWORKS="${BUILT_PRODUCTS_DIR}/${FRAMEWORKS_FOLDER_PATH}"
mkdir -p "${FRAMEWORKS}" "${RESOURCES}/baseqz"

# the engine; the Makefile's quakezero-vulkan is just a copy of it (the
# renderer is a setting)
lipo -create ${ARM64_DIR}/quakezero.arm64 ${X86_64_DIR}/quakezero.x86_64 \
	-output "${MACOS}/${EXECUTABLE_NAME}" || exit 1

# renderers are loaded by name and architecture (opengl1arm64.dylib etc.),
# so both sets go next to the engine as they are
for ARCH in arm64 x86_64; do
	cp build/release-darwin-${ARCH}/{opengl1,opengl2,vulkan}${ARCH}.dylib "${MACOS}/"
done

# The game code (cgame, qagame, ui) goes in qzbin.pk3, which the game
# extracts to Application Support and loads from there. Under the hardened
# runtime those need our signature, so sign them before packing (upstream's
# release workflow does the same with theirs).
QZBIN_STAGE=build/qzbin-stage
mkdir -p ${QZBIN_STAGE}
for ARCH in arm64 x86_64; do
	cp build/release-darwin-${ARCH}/baseqz/{cgame,qagame,ui}${ARCH}.dylib ${QZBIN_STAGE}/
done
codesign --force --options runtime --timestamp --sign "${SIGNING_IDENTITY}" ${QZBIN_STAGE}/*.dylib || exit 1
python3 code/tools/make_deterministic_pk3.py --input ${QZBIN_STAGE} \
	--output "${RESOURCES}/baseqz/qzbin.pk3" || exit 1

# Quake Zero's own menus, HUDs, medals etc. (same for both architectures)
cp ${ARM64_DIR}/baseqz/pak01.pk3 "${RESOURCES}/baseqz/"

# MoltenVK for the Vulkan renderer, which looks for it in Frameworks
cp /usr/local/lib/libMoltenVK.dylib "${FRAMEWORKS}/"

cp README.md COPYING.txt CREDITS.md "${RESOURCES}/"

# bundle the /usr/local libraries (SDL3, ogg, vorbis)
cd ${BUILT_PRODUCTS_DIR}
"../../MSPBuildSystem/common/copy_dependencies.sh" "${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" "${FRAMEWORKS_FOLDER_PATH}"
for ARCH in arm64 x86_64; do
	for RENDERER in opengl1 opengl2 vulkan; do
		"../../MSPBuildSystem/common/copy_dependencies.sh" "${EXECUTABLE_FOLDER_PATH}/${RENDERER}${ARCH}.dylib" "${FRAMEWORKS_FOLDER_PATH}"
	done
done
cd ..

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
