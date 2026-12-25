export MACOSX_DEPLOYMENT_TARGET="10.7"
export NCPU=`sysctl -n hw.ncpu`

rm -rf build
mkdir -p build/build_x86_64
mkdir -p build/build_arm64
mkdir -p build/build_universal2

rm -rf source
mkdir source
cd source

curl -JLO https://www.openssl.org/source/openssl-3.0.0.tar.gz
tar -xzvf openssl-3.0.0.tar.gz
cd openssl-3.0.0

mkdir build_x86_64
cd build_x86_64
../Configure darwin64-x86_64-cc --prefix=/Users/tomkidd/Documents/GitHub/MacSourcePorts/MSPBuildSystem/libraries/build/build_x86_64
make -j$NCPU
make install
cd ..

mkdir build_arm64
cd build_arm64
../Configure darwin64-arm64-cc --prefix=/Users/tomkidd/Documents/GitHub/MacSourcePorts/MSPBuildSystem/libraries/build/build_arm64
make -j$NCPU
make install
cd ..

cd ../../build

cp -v -R build_arm64/. build_universal2
cd build_arm64
for i in `find . -name "*.dylib" -type f`; do
    # echo "$i"
    LIB_NAME=${i##*/}
    LIB_PATH=${i##./}

    echo lipo -create -output ../build_universal2/${LIB_PATH} ../build_arm64/${LIB_PATH} ../build_x86_64/${LIB_PATH}
    lipo -create -output ../build_universal2/${LIB_PATH} ../build_arm64/${LIB_PATH} ../build_x86_64/${LIB_PATH}
done
cd ..

# OpenSSL uses its full path in the build folder (one per architecture) as its
# install name, which would end up in everything that links to it, and in the
# apps that bundle it. Use @rpath, like the other libraries. The modules and
# the openssl tool only run from /usr/local, so they find libcrypto from there.
for i in build_universal2/lib/libssl.3.dylib build_universal2/lib/libcrypto.3.dylib; do
    install_name_tool -id "@rpath/${i##*/}" "$i"
done
for arch in arm64 x86_64; do
    BUILD_LIB="$PWD/build_${arch}/lib"
    install_name_tool -change "$BUILD_LIB/libcrypto.3.dylib" "@rpath/libcrypto.3.dylib" build_universal2/lib/libssl.3.dylib
    for i in build_universal2/lib/engines-3/*.dylib build_universal2/lib/ossl-modules/*.dylib; do
        install_name_tool -change "$BUILD_LIB/libcrypto.3.dylib" "@loader_path/../libcrypto.3.dylib" "$i"
    done
    install_name_tool -change "$BUILD_LIB/libssl.3.dylib" "/usr/local/lib/libssl.3.dylib" \
        -change "$BUILD_LIB/libcrypto.3.dylib" "/usr/local/lib/libcrypto.3.dylib" build_universal2/bin/openssl
done

# Nothing may still point at the build folder. Stop here instead of installing it.
if otool -L build_universal2/bin/openssl build_universal2/lib/*.dylib build_universal2/lib/*/*.dylib | grep -E "^[[:space:]]+$PWD/"; then
    echo "Error: the libraries above still point at the build folder"
    exit 1
fi

# The .pc files name the build folder as the prefix, which other scripts delete
# (and libcurl.pc pulls these in, so a dead path breaks pkg-config users)
sed -i '' 's|^prefix=.*|prefix=/usr/local|' build_universal2/lib/pkgconfig/*.pc

sudo cp -v -R build_universal2/* /usr/local/