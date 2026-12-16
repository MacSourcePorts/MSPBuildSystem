# MechCommander 2 (alariq/mc2)
# Built from the latest code on master: the newest tag (v0.1.3) is from
# May 2026 and behind a batch of gameplay and rendering fixes. Builds of the
# latest code add the date (constants.sh).

# game/app specific values
export APP_VERSION="0.1.3"
export PRODUCT_NAME="MechCommander2"
export PROJECT_NAME="mc2"
export PORT_NAME="MechCommander 2"
export ICONSFILENAME="mc2"
export EXECUTABLE_NAME="mc2"
export PKGINFO="APPLMC2O"

# constants
source ../common/constants.sh
source ../common/signing_values.local
# the /usr/local SDL2, GLEW and zlib are 11.0+
export MINIMUM_SYSTEM_VERSION="11.0"
export MACOSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION}

# the fonts are made from mc2srcdata's TrueType fonts, and its 1920 UI
# layouts are bundled (that repo is the whole game's source data, so only
# those files are fetched)
MC2SRCDATA_COMMIT="643a676f0c3ecde642bd24f3f4acdd52310e460b"

PATCH_DIR=$PWD

cd ../../${PROJECT_NAME}

# macOS changes -- see the patch: it builds with clang/libc++ and runs on
# macOS's OpenGL 4.1 (shaders lowered from GLSL 4.20); the game runs in
# ~/Library/Application Support/MechCommander2, where the player copies the
# retail game's files (alert if they're missing); shaders, fonts and the
# string library come from the app bundle; the retail .fst archives
# (Windows paths inside, original LZW compression) are read, along with the
# JPEG terrain colour maps (ImageIO), the ABL script includes and the
# loose music/voice .wav files (system.cfg's Windows paths); files the
# retail game lacks (the 1920 UI layouts) are read from the app bundle;
# the retail .bik movies play through a minimal ffmpeg (built below), and
# missing movies are skipped instead of crashing. Skip if it's already
# applied.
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
rm -rf build-msp

# a minimal static ffmpeg for the retail game's Bink (.bik) movies: only the
# Bink demuxer and decoders, so the bundle doesn't pick up /usr/local's full
# ffmpeg and its dozens of dependencies. Kept between builds.
FFMPEG_VERSION=8.1
NCPU=${NCPU:-$(sysctl -n hw.ncpu)}
FFMPEG_DIR="${PWD}/build-ffmpeg/${FFMPEG_VERSION}"
if [ ! -f "${FFMPEG_DIR}/universal/lib/libavcodec.a" ]; then
	rm -rf "${FFMPEG_DIR}"
	mkdir -p "${FFMPEG_DIR}"
	curl -fsSL -o "${FFMPEG_DIR}/ffmpeg.tar.xz" "https://ffmpeg.org/releases/ffmpeg-${FFMPEG_VERSION}.tar.xz" || exit 1
	tar -xJf "${FFMPEG_DIR}/ffmpeg.tar.xz" -C "${FFMPEG_DIR}" || exit 1
	for arch in arm64 x86_64; do
		mkdir -p "${FFMPEG_DIR}/build-${arch}"
		(cd "${FFMPEG_DIR}/build-${arch}" && \
			"${FFMPEG_DIR}/ffmpeg-${FFMPEG_VERSION}/configure" \
				--prefix="${FFMPEG_DIR}/install-${arch}" \
				--enable-cross-compile --target-os=darwin --arch=${arch} \
				--cc="clang -arch ${arch}" \
				--ar=/usr/bin/ar --ranlib=/usr/bin/ranlib --nm="/usr/bin/nm -g" \
				--strip=/usr/bin/strip \
				--extra-cflags="-mmacosx-version-min=${MINIMUM_SYSTEM_VERSION}" \
				--extra-ldflags="-mmacosx-version-min=${MINIMUM_SYSTEM_VERSION}" \
				--enable-static --disable-shared --disable-programs --disable-doc \
				--disable-autodetect --disable-network --disable-asm \
				--disable-everything --disable-avdevice --disable-avfilter \
				--disable-swscale --disable-swresample \
				--enable-demuxer=bink --enable-protocol=file \
				--enable-decoder=bink,binkaudio_rdft,binkaudio_dct && \
			make -j$NCPU && make install) || exit 1
	done
	mkdir -p "${FFMPEG_DIR}/universal/lib"
	ditto "${FFMPEG_DIR}/install-arm64/include" "${FFMPEG_DIR}/universal/include" || exit 1
	for lib in libavformat libavcodec libavutil; do
		lipo -create -output "${FFMPEG_DIR}/universal/lib/${lib}.a" \
			"${FFMPEG_DIR}/install-arm64/lib/${lib}.a" \
			"${FFMPEG_DIR}/install-x86_64/lib/${lib}.a" || exit 1
	done
fi

# SDL2, SDL2_mixer, SDL2_ttf (text_tool), GLEW and zlib from /usr/local; no
# build rpath, so the bundle can't pick up /usr/local's copies
cmake -G Ninja -S . -B build-msp \
	-DCMAKE_BUILD_TYPE=Release \
	-DCMAKE_OSX_ARCHITECTURES="arm64;x86_64" \
	-DCMAKE_OSX_DEPLOYMENT_TARGET=${MINIMUM_SYSTEM_VERSION} \
	-DCMAKE_PREFIX_PATH=/usr/local \
	-DCMAKE_SKIP_BUILD_RPATH=ON \
	-DMSP_FFMPEG_DIR="${FFMPEG_DIR}/universal" \
	-Wno-dev || exit 1

cmake --build build-msp --target mc2 mc2res_64 text_tool --parallel $NCPU || exit 1

# create the app bundle
"../MSPBuildSystem/common/build_app_bundle.sh" "skiplipo"
cp build-msp/mc2 "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" || exit 1

RESOURCES="${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"

# the game's string table library, dlopen'd from Frameworks (where it's signed)
mkdir -p "${BUILT_PRODUCTS_DIR}/${FRAMEWORKS_FOLDER_PATH}"
cp build-msp/out/res/libmc2res_64.dylib "${BUILT_PRODUCTS_DIR}/${FRAMEWORKS_FOLDER_PATH}/" || exit 1

# shaders
ditto shaders "${RESOURCES}/shaders" || exit 1

# the game's bitmap fonts, made the way mc2srcdata's build_scripts/fonts.mk
# makes them (the retail game drew its fonts with Windows)
# (text_tool only runs here, so it can use /usr/local's SDL2_ttf)
install_name_tool -add_rpath /usr/local/lib build-msp/out/text_tool/text_tool 2>/dev/null
FONT_SRC=build-msp/fonts-src
FONTS="${RESOURCES}/assets/graphics"
mkdir -p "${FONT_SRC}" "${FONTS}"
for ttf in emulogic.ttf Mecha.ttf 6px2bus.ttf; do
	curl -fsSL -o "${FONT_SRC}/${ttf}" \
		"https://raw.githubusercontent.com/alariq/mc2srcdata/${MC2SRCDATA_COMMIT}/fonts/${ttf}" || exit 1
done
for font in arial8 arial9game arial9chat arialnarrow8 arialnarrow9 arialblack9 agencyfb8 agencyfb11; do
	build-msp/out/text_tool/text_tool "${FONT_SRC}/emulogic.ttf" 8 "${FONTS}/${font}" > /dev/null || exit 1
done
for font in agencyfb14 agencyfb17 agencyfb20; do
	build-msp/out/text_tool/text_tool "${FONT_SRC}/Mecha.ttf" 14 "${FONTS}/${font}" > /dev/null || exit 1
done
build-msp/out/text_tool/text_tool "${FONT_SRC}/6px2bus.ttf" 6 "${FONTS}/arialnarrow6" > /dev/null || exit 1

# the 1920-wide UI layouts this engine adds (the retail game has none, and
# the game won't start a mission without them)
mkdir -p "${RESOURCES}/data/art"
for fit in buttonlayout1920.fit mcl_loadingscreen_1920.fit mcui_keyref_1920.fit; do
	curl -fsSL -o "${RESOURCES}/data/art/${fit}" \
		"https://raw.githubusercontent.com/alariq/mc2srcdata/${MC2SRCDATA_COMMIT}/art/${fit}" || exit 1
done

# No game data is bundled: the player copies the retail game's files (the
# .fst archives, the data folder, the .cfg files) into
# ~/Library/Application Support/MechCommander2.
cp license.txt EULA.txt README.md "${RESOURCES}"

# bundle the /usr/local libraries
cd ${BUILT_PRODUCTS_DIR}
"../../MSPBuildSystem/common/copy_dependencies.sh" ${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME} ${FRAMEWORKS_FOLDER_PATH}
cd ..

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1"

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"
