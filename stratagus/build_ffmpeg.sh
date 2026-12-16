#!/bin/bash
# Builds a minimal, static, universal `ffmpeg` command-line tool for the
# Wargus/War1gus data extractors (wartool, war1tool). They shell out to a bare
# `ffmpeg` to turn the original Smacker/AVI/FLC-frame videos into Theora .ogv
# and the Battle.net Edition's .wav music into .ogg. The launcher puts the
# app's Contents/MacOS on PATH, so the tool built here is bundled there.
#
# Only what the extractors' command lines need is enabled, and libogg,
# libvorbis and libtheora are built static from Xiph's releases, so the result
# is one self-contained binary that depends on nothing but the system.
#
# usage: build_ffmpeg.sh <cache-dir> <minimum-macos>
# result: <cache-dir>/universal/ffmpeg (kept between builds)

CACHE_DIR="$1"
MIN_MACOS="$2"
if [ -z "${CACHE_DIR}" ] || [ -z "${MIN_MACOS}" ]; then
	echo "usage: $0 <cache-dir> <minimum-macos>"
	exit 1
fi

FFMPEG_VERSION=8.1
OGG_VERSION=1.3.6
VORBIS_VERSION=1.3.7
THEORA_VERSION=1.2.0
NCPU=${NCPU:-$(sysctl -n hw.ncpu)}

# rebuilt whenever this script (versions, configure options) or the minimum
# macOS changes
STAMP="$(shasum "$0" | cut -c1-12)_macos-${MIN_MACOS}"
if [ -x "${CACHE_DIR}/universal/ffmpeg" ] && [ "$(cat "${CACHE_DIR}/stamp" 2>/dev/null)" = "${STAMP}" ]; then
	echo "Using cached ffmpeg in ${CACHE_DIR}/universal"
	exit 0
fi

rm -rf "${CACHE_DIR}"
mkdir -p "${CACHE_DIR}/src"
cd "${CACHE_DIR}" || exit 1

fetch() {
	curl -fsSL -o "src/$(basename "$1")" "$1" || exit 1
	tar -xf "src/$(basename "$1")" -C src || exit 1
}
fetch "https://downloads.xiph.org/releases/ogg/libogg-${OGG_VERSION}.tar.xz"
fetch "https://downloads.xiph.org/releases/vorbis/libvorbis-${VORBIS_VERSION}.tar.xz"
fetch "https://downloads.xiph.org/releases/theora/libtheora-${THEORA_VERSION}.tar.xz"
fetch "https://ffmpeg.org/releases/ffmpeg-${FFMPEG_VERSION}.tar.xz"
# libvorbis 1.3.7's configure passes -force_cpusubtype_ALL on Darwin, which
# current ld rejects
sed -i '' 's/ -force_cpusubtype_ALL//g' "src/libvorbis-${VORBIS_VERSION}/configure"

# keep clang away from /usr/local/include (and its ogg/vorbis/theora headers)
export SDKROOT=$(xcrun --show-sdk-path)
# GNU tools in /usr/local shadow Apple's; ffmpeg's and libtool's archives
# must be made with Apple's
export AR=/usr/bin/ar RANLIB=/usr/bin/ranlib NM="/usr/bin/nm" STRIP=/usr/bin/strip
unset PKG_CONFIG_PATH

for arch in arm64 x86_64; do
	PREFIX="${CACHE_DIR}/install-${arch}"
	if [ "${arch}" = "arm64" ]; then HOST=aarch64-apple-darwin; else HOST=x86_64-apple-darwin; fi
	FLAGS="-arch ${arch} -mmacosx-version-min=${MIN_MACOS} -O2"

	for lib in "libogg-${OGG_VERSION}" "libvorbis-${VORBIS_VERSION}" "libtheora-${THEORA_VERSION}"; do
		rm -rf "build-${arch}/${lib}"
		mkdir -p "build-${arch}/${lib}"
		(cd "build-${arch}/${lib}" && \
			CC=clang CFLAGS="${FLAGS}" LDFLAGS="${FLAGS}" \
			PKG_CONFIG_LIBDIR="${PREFIX}/lib/pkgconfig" \
			"${CACHE_DIR}/src/${lib}/configure" --host=${HOST} --prefix="${PREFIX}" \
				--enable-static --disable-shared --disable-dependency-tracking \
				--with-ogg="${PREFIX}" --disable-examples --disable-oggtest \
				--disable-vorbistest --disable-sdltest --disable-spec --disable-doc \
			&& make -j${NCPU} && make install) > "build-${arch}/${lib}.log" 2>&1 \
			|| { echo "${lib} (${arch}) failed, see ${CACHE_DIR}/build-${arch}/${lib}.log"; exit 1; }
	done

	rm -rf "build-${arch}/ffmpeg"
	mkdir -p "build-${arch}/ffmpeg"
	(cd "build-${arch}/ffmpeg" && \
		PKG_CONFIG_LIBDIR="${PREFIX}/lib/pkgconfig" \
		"${CACHE_DIR}/src/ffmpeg-${FFMPEG_VERSION}/configure" \
			--prefix="${PREFIX}" \
			--enable-cross-compile --target-os=darwin --arch=${arch} \
			--cc="clang -arch ${arch}" \
			--ar=/usr/bin/ar --ranlib=/usr/bin/ranlib --nm="/usr/bin/nm -g" \
			--strip=/usr/bin/strip \
			--pkg-config-flags=--static \
			--extra-cflags="-mmacosx-version-min=${MIN_MACOS} -I${PREFIX}/include" \
			--extra-ldflags="-mmacosx-version-min=${MIN_MACOS} -L${PREFIX}/lib" \
			--enable-static --disable-shared --disable-doc --disable-debug \
			--disable-autodetect --disable-network --disable-asm \
			--disable-ffplay --disable-ffprobe --enable-ffmpeg \
			--disable-everything --disable-avdevice \
			--enable-zlib --enable-libtheora --enable-libvorbis \
			--enable-protocol=file,pipe \
			--enable-demuxer=smacker,avi,wav,image2,concat,ogg \
			--enable-decoder=smacker,smackaud,png,huffyuv,ffvhuff,rawvideo,pcm_u8,pcm_s16le,adpcm_ima_wav,adpcm_ms,theora,vorbis \
			--enable-parser=png \
			--enable-encoder=libtheora,libvorbis,huffyuv,pcm_s16le,pcm_u8 \
			--enable-muxer=ogg,ogv,avi,wav \
			--enable-filter=scale,setsar,crop,format,aformat,aresample,null,anull,copy,acopy \
		&& make -j${NCPU} && make install) > "build-${arch}/ffmpeg.log" 2>&1 \
		|| { echo "ffmpeg (${arch}) failed, see ${CACHE_DIR}/build-${arch}/ffmpeg.log"; exit 1; }
done

mkdir -p "${CACHE_DIR}/universal"
lipo -create -output "${CACHE_DIR}/universal/ffmpeg" \
	"${CACHE_DIR}/install-arm64/bin/ffmpeg" "${CACHE_DIR}/install-x86_64/bin/ffmpeg" || exit 1
/usr/bin/strip -x "${CACHE_DIR}/universal/ffmpeg"
echo "${STAMP}" > "${CACHE_DIR}/stamp"
echo "Built ${CACHE_DIR}/universal/ffmpeg"
