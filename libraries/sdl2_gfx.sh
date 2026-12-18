source "./source_urls.sh"

# SDL2_gfx (FreeDink needs it). Built per architecture and lipo'd like
# sdl_gfx.sh; the MMX code is x86-only.
export SOURCE_URL=${SDL2_GFX_URL}
export CONFIGURE_ARGS="--disable-dependency-tracking --disable-sdltest"
export CONFIGURE_ARM64_ARGS="--disable-mmx"

source "../common/get_source.sh"

# The release's config.sub/config.guess (2014) don't know
# aarch64-apple-darwin, so use automake's current ones
AUTOMAKE_DIR=$(ls -d /usr/local/share/automake-* | sort -V | tail -1)
cp "${AUTOMAKE_DIR}/config.sub" "${AUTOMAKE_DIR}/config.guess" "source/${SOURCE_FOLDER}/"

source "../common/make_build_lipo.sh"

sudo install_name_tool -id "@rpath/libSDL2_gfx-1.0.0.dylib" /usr/local/lib/libSDL2_gfx-1.0.0.dylib
