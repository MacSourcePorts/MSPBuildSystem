# D2Decomp (psi29a/d2decomped) -- a reimplementation of Diablo II: Lord of
# Destruction (2000/2001), version 1.14d
# Built from the project's release tags (v0.19.1 etc.); Buildbot passes the
# tag it built as $2
#
# The app opens D2Decomp's launcher (d2d-launcher), which finds or installs the
# game's files and starts the game (d2d, next to it in Contents/MacOS).

# game/app specific values
export APP_VERSION="0.19.1"
export PRODUCT_NAME="D2Decomp"
export PROJECT_NAME="d2decomped"
export PORT_NAME="D2Decomp"
export ICONSFILENAME="d2decomped"
export EXECUTABLE_NAME="d2d-launcher"
export PKGINFO="APPLD2D_"

# constants
source ../common/constants.sh
source ../common/signing_values.local
# std::format of floating point numbers needs 13.3's libc++
export MINIMUM_SYSTEM_VERSION="13.3"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}

PATCH_DIR=$PWD

CACHE="${PATCH_DIR}/download-cache"
mkdir -p "${CACHE}"

# Qt for the launcher: Qt's own universal build (11.0+). If it isn't there it's
# installed with aqtinstall, from a Python environment of its own in the cache.
QT_VERSION="6.6.3"
QT_DIR="${HOME}/Qt/${QT_VERSION}/macos"
if [ ! -x "${QT_DIR}/bin/macdeployqt" ]; then
	AQT="${CACHE}/aqt"
	if ! "${AQT}/bin/python3" -m aqt version >/dev/null 2>&1; then
		rm -rf "${CACHE:?}/aqt"
		python3 -m venv "${AQT}" || exit 1
		"${AQT}/bin/python3" -m pip install --disable-pip-version-check aqtinstall==3.3.0 || exit 1
	fi
	# a half-finished install is removed, so the next run starts over
	(cd "${CACHE}" && "${AQT}/bin/python3" -m aqt install-qt mac desktop ${QT_VERSION} clang_64 \
		--archives qtbase qttools --outputdir "${HOME}/Qt") || { rm -rf "${HOME:?}/Qt/${QT_VERSION:?}/macos"; exit 1; }
fi

# FFmpeg, for the cinematics; the same version and hash as D2Decomp's own
# apps/d2d/CMakeLists.txt. Downloaded once.
FFMPEG_VERSION="9.0.2"
FFMPEG_SHA256="8c3850283eb25fa026482078a04051e0be17347b09ef81a0849bec15a96e002e"
FFMPEG_TAR="${CACHE}/ffmpeg-${FFMPEG_VERSION}.tar.xz"
if ! echo "${FFMPEG_SHA256}  ${FFMPEG_TAR}" | shasum -a 256 -c - >/dev/null 2>&1; then
	curl -fL -o "${FFMPEG_TAR}.part" "https://ffmpeg.org/releases/ffmpeg-${FFMPEG_VERSION}.tar.xz" || exit 1
	mv "${FFMPEG_TAR}.part" "${FFMPEG_TAR}"
	echo "${FFMPEG_SHA256}  ${FFMPEG_TAR}" | shasum -a 256 -c - || exit 1
fi

cd ../../${PROJECT_NAME}

# release tags look like v0.19.1
if [ -n "$2" ]; then
	export APP_VERSION="${2#v}"
	echo "Setting version to: $APP_VERSION"
else
	echo "Leaving version at : $APP_VERSION"
fi

# macOS changes -- see the patch: the game's files are also looked for in
# ~/Library/Application Support/DiabloII, which is where the launcher installs
# them from disc images by default and "Fetch patch..." saves the 1.14d patch
# (checked against the hash of Blizzard's signed file). Settings and saved games stay where
# D2Decomp puts them, ~/Library/Preferences/d2d. The version leaves out the
# "-dirty" the patch itself would cause. Skip if it's already applied.
if ! git apply -R --check "${PATCH_DIR}/msp-macos.patch" 2>/dev/null; then
	git apply "${PATCH_DIR}/msp-macos.patch" || exit 1
fi

rm -rf ${BUILT_PRODUCTS_DIR}
rm -rf build-msp
mkdir -p build-msp/ffmpeg
BUILD="${PWD}/build-msp"

# SDKROOT keeps clang and ld from searching /usr/local on their own
export SDKROOT="$(xcrun --sdk macosx --show-sdk-path)"

# A static FFmpeg with only the Bink decoders, built once per architecture
# (its configure can't do both at once) with the options D2Decomp uses
mkdir "${BUILD}/ffmpeg/src"
tar -xJf "${FFMPEG_TAR}" --strip-components=1 -C "${BUILD}/ffmpeg/src" || exit 1
build_ffmpeg() {
	mkdir "${BUILD}/ffmpeg/build-$1" && cd "${BUILD}/ffmpeg/build-$1" || return 1
	../src/configure --prefix="${BUILD}/ffmpeg/$1" \
		--enable-cross-compile --target-os=darwin --arch=$1 \
		--cc="clang -arch $1 -mmacosx-version-min=${MINIMUM_SYSTEM_VERSION}" \
		--ar=/usr/bin/ar --ranlib=/usr/bin/ranlib --nm=/usr/bin/nm --strip=/usr/bin/strip \
		--disable-everything --disable-autodetect --disable-programs --disable-doc \
		--disable-network --disable-avdevice --disable-avfilter \
		--disable-faan --disable-iamf --disable-swscale-alpha \
		--disable-pthreads --disable-runtime-cpudetect --disable-debug \
		--enable-static --disable-shared --enable-pic --disable-x86asm \
		--enable-demuxer=bink --enable-decoder=bink,binkaudio_rdft,binkaudio_dct || return 1
	make -j$(( (NCPU + 1) / 2 )) install
}
build_ffmpeg arm64 > "${BUILD}/ffmpeg/arm64.log" 2>&1 &
ARM64_PID=$!
build_ffmpeg x86_64 > "${BUILD}/ffmpeg/x86_64.log" 2>&1 &
X86_64_PID=$!
wait $ARM64_PID || { tail -30 "${BUILD}/ffmpeg/arm64.log"; exit 1; }
wait $X86_64_PID || { tail -30 "${BUILD}/ffmpeg/x86_64.log"; exit 1; }
mkdir -p "${BUILD}/ffmpeg/universal/lib"
cp -R "${BUILD}/ffmpeg/arm64/include" "${BUILD}/ffmpeg/universal/"
for LIB in avformat avcodec swscale swresample avutil; do
	lipo -create "${BUILD}/ffmpeg/arm64/lib/lib${LIB}.a" "${BUILD}/ffmpeg/x86_64/lib/lib${LIB}.a" \
		-output "${BUILD}/ffmpeg/universal/lib/lib${LIB}.a" || exit 1
done

# SDL3 and OpenAL Soft come from /usr/local, zlib and bzip2 from macOS;
# StormLib and CLI11 are fetched by CMake. No update check: it would replace
# this app with one of D2Decomp's own packages. Qt 6.6 also asks for the AGL
# framework, which newer SDKs don't have; it uses nothing from it.
# D2_PATCH_URL turns on the launcher's "Fetch patch..." button, with Blizzard's
# own copy of the 1.14d patch (their server has no working https).
cmake -G Ninja -S . -B "${BUILD}/d2d" \
	-DCMAKE_BUILD_TYPE=Release \
	"-DCMAKE_OSX_ARCHITECTURES=arm64;x86_64" \
	-DCMAKE_OSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION} \
	"-DCMAKE_PREFIX_PATH=${QT_DIR};/usr/local" \
	-DCMAKE_AR=/usr/bin/ar -DCMAKE_RANLIB=/usr/bin/ranlib \
	-DCMAKE_SKIP_BUILD_RPATH=ON \
	-DZLIB_INCLUDE_DIR="${SDKROOT}/usr/include" -DZLIB_LIBRARY="${SDKROOT}/usr/lib/libz.tbd" \
	-DBZIP2_INCLUDE_DIR="${SDKROOT}/usr/include" -DBZIP2_LIBRARY_RELEASE="${SDKROOT}/usr/lib/libbz2.tbd" \
	-DD2D_FFMPEG_PREFIX="${BUILD}/ffmpeg/universal" \
	-DD2D_BUNDLED_STORMLIB=ON \
	-DD2D_BUILD_TESTS=OFF -DD2D_BUILD_TOOLS=OFF \
	-DD2D_WERROR=OFF -DD2D_CCACHE=OFF \
	-DWrapOpenGL_AGL="${SDKROOT}/System/Library/Frameworks/OpenGL.framework" \
	-DD2LAUNCHER_UPDATE_URL="" \
	-DD2_PATCH_URL="http://ftp.blizzard.com/pub/diablo2exp/patches/PC/LODPatch_114d.exe" || exit 1
cmake --build "${BUILD}/d2d" --target d2d d2d-launcher --parallel $NCPU || exit 1

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
cp "${BUILD}/d2d/apps/launcher/d2d-launcher.app/Contents/MacOS/d2d-launcher" "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" || exit 1
cp "${BUILD}/d2d/apps/d2d/d2d" "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/d2d" || exit 1
# (Apple's tools by full path here and below: some build machines have GNU
# ones that don't work first in the PATH)
/usr/bin/strip -x "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/"* || exit 1
cp LICENSE LEGAL.md README.md "${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}/"

# bundle the /usr/local libraries (SDL3, OpenAL), then Qt
cd ${BUILT_PRODUCTS_DIR}
"../../MSPBuildSystem/common/copy_dependencies.sh" "${EXECUTABLE_FOLDER_PATH}/d2d" "${FRAMEWORKS_FOLDER_PATH}" || exit 1
install_name_tool -add_rpath @executable_path/../Frameworks "${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" || exit 1
PATH="/usr/bin:/bin:${PATH}" "${QT_DIR}/bin/macdeployqt" "${WRAPPER_NAME}" -verbose=1 || exit 1

# as D2Decomp's own package: the launcher needs only the cocoa, mac style and
# Apple TLS / network plugins
PLUGINS="${CONTENTS_FOLDER_PATH}/PlugIns"
rm -rf "${PLUGINS}/imageformats" "${PLUGINS}/iconengines" "${PLUGINS}/platforminputcontexts"
rm -f "${PLUGINS}/tls/libqopensslbackend.dylib" "${PLUGINS}/tls/libqcertonlybackend.dylib"
rm -rf "${FRAMEWORKS_FOLDER_PATH}/QtSvg.framework" "${FRAMEWORKS_FOLDER_PATH}/QtPdf.framework"

# Qt 6.6's libraries load AGL without using it, and wouldn't load on a macOS
# without it: name a small library every macOS has instead (one they don't
# load already, as newer versions of dyld refuse duplicates)
AGL="/System/Library/Frameworks/AGL.framework/Versions/A/AGL"
find "${CONTENTS_FOLDER_PATH}" -type f | while read -r FILE; do
	if otool -L "${FILE}" 2>/dev/null | grep -qF "${AGL}"; then
		SYMBOLS="$(/usr/bin/nm -mu "${FILE}")" || exit 1
		if grep -q 'from AGL' <<< "${SYMBOLS}"; then
			echo "error: ${FILE} uses AGL" >&2
			exit 1
		fi
		install_name_tool -change "${AGL}" "/usr/lib/libbz2.1.0.dylib" "${FILE}" || exit 1
	fi
done || exit 1
cd ..

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
