# game/app specific values
export APP_VERSION="0.20"
export ICONSFILENAME="xash3d-fwgs"
export PRODUCT_NAME="Xash3D-FWGS"
export PROJECT_NAME="xash3d-fwgs"
export PORT_NAME="Xash3D-FWGS"
export EXECUTABLE_NAME="xash3d"
export PKGINFO="APPLMLST"
export ENTITLEMENTS_FILE="../MSPBuildSystem/xash3d-fwgs/xash3d-fwgs.entitlements"

# constants
source ../common/constants.sh

PATCH_DIR=$PWD

cd ../../${PROJECT_NAME}

# macOS changes -- see the patch: inside the app bundle the engine uses
# Contents/MacOS as its read-only root (-rodir), so each game folder there
# (valve, gearbox, bshift) supplies its own client and server libraries.
# Skip if it's already applied.
if ! git apply -R --check "${PATCH_DIR}/msp-macos.patch" 2>/dev/null; then
	git apply "${PATCH_DIR}/msp-macos.patch" || exit 1
fi

# Step 1: Xash3D-FWGS
echo "Step 1: Xash3D-FWGS"

rm -rf build
rm -rf ${BUILT_PRODUCTS_DIR}

rm -rf ${X86_64_BUILD_FOLDER}
mkdir ${X86_64_BUILD_FOLDER}
rm -rf ${ARM64_BUILD_FOLDER}
mkdir ${ARM64_BUILD_FOLDER}

TEMP_PATH="$PATH"

echo TEMP_PATH = $TEMP_PATH

# Step 1.1: Xash3D-FWGS - Apple Silicon (arm64)
echo "Step 1.1: Xash3D-FWGS - Apple Silicon (arm64)"

export RANLIB=/usr/bin/ranlib
export AR=/usr/bin/ar

(CC="clang -arch arm64 -mmacosx-version-min=10.7" CXX="clang++ -arch arm64 -mmacosx-version-min=10.7" LDFLAGS="-mmacosx-version-min=10.7 -headerpad_max_install_names" PATH="/opt/homebrew/Cellar/binutils/2.39_1/bin:$TEMP_PATH" ./waf configure --64bits -T release --sdl-use-pkgconfig)

echo PATH = $PATH
./waf build
./waf install --destdir=${ARM64_BUILD_FOLDER}/${EXECUTABLE_FOLDER_PATH}
./waf install --destdir=${ARM64_BUILD_FOLDER}/install

# Step 1.2: Xash3D-FWGS - Intel (amd64)
echo "Step 1.2: Xash3D-FWGS - Intel (amd64)"

(CC="clang -arch x86_64 -mmacosx-version-min=10.7" CXX="clang++ -arch x86_64 -mmacosx-version-min=10.7" LDFLAGS="-mmacosx-version-min=10.7 -headerpad_max_install_names" PATH="/usr/local/Cellar/binutils/2.39_1/bin:$TEMP_PATH" PKGCONFIG=/usr/local/bin/pkg-config ./waf configure --64bits -T release --sdl-use-pkgconfig)
echo PATH = $PATH
./waf build
./waf install --destdir=${X86_64_BUILD_FOLDER}/${EXECUTABLE_FOLDER_PATH}
./waf install --destdir=${X86_64_BUILD_FOLDER}/install

# Step 2: HLSDK
echo "Step 2: HLSDK"

# Each hlsdk-portable branch has its own client and server library. They're
# staged per game folder in gamelibs/<gamedir>/{cl_dlls,dlls} and end up in
# Contents/MacOS/<gamedir>/ -- the engine looks for them there for the
# running game (see msp-macos.patch). Opposing Force in particular needs
# its own client: with the Half-Life client its weapons only play their
# idle animations.
GAMELIBS_DIR="$PWD/gamelibs"
rm -rf "${GAMELIBS_DIR}"

cd ../hlsdk-portable

# copy_hlsdk_lib <path without suffix> <destination folder> <arch suffix>
copy_hlsdk_lib() {
	if [ -f $1_$3.dylib ]; then
		cp $1_$3.dylib "$2/" || exit 1
	else
		cp $1.dylib "$2/$(basename $1)_$3.dylib" || exit 1
	fi
}

# build_hlsdk <branch> <gamedir> <server library name>
build_hlsdk() {
	local branch=$1 gamedir=$2 server=$3

	echo "HLSDK - ${branch} -> ${gamedir}"
	git checkout ${branch} || exit 1

	for arch in arm64 x86_64; do
		local folder suffix
		if [ "$arch" == "arm64" ]; then
			folder=${ARM64_BUILD_FOLDER}
			suffix=arm64
		else
			folder=${X86_64_BUILD_FOLDER}
			suffix=amd64
		fi

		echo "HLSDK - ${branch} - ${arch}"

		rm -rf ${folder}
		mkdir ${folder}
		cd ${folder}
		cmake -DCMAKE_OSX_ARCHITECTURES=${arch} -DCMAKE_OSX_DEPLOYMENT_TARGET=10.7 .. || exit 1
		make -j$NCPU || exit 1

		# hlsdk's CMake names them client_arm64.dylib etc. itself; older
		# versions didn't add the suffix
		mkdir -p "${GAMELIBS_DIR}/${gamedir}/cl_dlls" "${GAMELIBS_DIR}/${gamedir}/dlls"
		copy_hlsdk_lib cl_dll/client "${GAMELIBS_DIR}/${gamedir}/cl_dlls" ${suffix}
		copy_hlsdk_lib dlls/${server} "${GAMELIBS_DIR}/${gamedir}/dlls" ${suffix}

		cd ..
	done
}

build_hlsdk master valve hl
build_hlsdk opfor gearbox opfor
build_hlsdk bshift bshift bshift

# Step 3: Build the Universal 2 bundle
cd ../${PROJECT_NAME}

"../MSPBuildSystem/common/build_app_bundle.sh"

echo install_name_tool -add_rpath @executable_path/. "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}"
install_name_tool -add_rpath @executable_path/. "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}"
echo "@rpath added"

# create any app-specific directories
if [ ! -d "${ARM64_BUILD_FOLDER}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}" ]; then
	mkdir -p "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}" || exit 1;
fi

cp -a ${ARM64_BUILD_FOLDER}/${EXECUTABLE_FOLDER_PATH}/valve ${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}/valve

# lipo any app-specific things
lipo ${X86_64_BUILD_FOLDER}/${EXECUTABLE_FOLDER_PATH}/filesystem_stdio.dylib ${ARM64_BUILD_FOLDER}/${EXECUTABLE_FOLDER_PATH}/filesystem_stdio.dylib -output "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/filesystem_stdio.dylib" -create
lipo ${X86_64_BUILD_FOLDER}/${EXECUTABLE_FOLDER_PATH}/libmenu.dylib ${ARM64_BUILD_FOLDER}/${EXECUTABLE_FOLDER_PATH}/libmenu.dylib -output "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/libmenu.dylib" -create
lipo ${X86_64_BUILD_FOLDER}/${EXECUTABLE_FOLDER_PATH}/libref_gl.dylib ${ARM64_BUILD_FOLDER}/${EXECUTABLE_FOLDER_PATH}/libref_gl.dylib -output "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/libref_gl.dylib" -create
# lipo ${X86_64_BUILD_FOLDER}/${EXECUTABLE_FOLDER_PATH}/libref_soft.dylib ${ARM64_BUILD_FOLDER}/${EXECUTABLE_FOLDER_PATH}/libref_soft.dylib -output "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/libref_soft.dylib" -create
lipo ${X86_64_BUILD_FOLDER}/${EXECUTABLE_FOLDER_PATH}/libxash.dylib ${ARM64_BUILD_FOLDER}/${EXECUTABLE_FOLDER_PATH}/libxash.dylib -output "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/libxash.dylib" -create

"../MSPBuildSystem/common/copy_dependencies.sh" "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${EXECUTABLE_NAME}" "${BUILT_PRODUCTS_DIR}/${FRAMEWORKS_FOLDER_PATH}"
"../MSPBuildSystem/common/copy_dependencies.sh" "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/libxash.dylib" "${BUILT_PRODUCTS_DIR}/${FRAMEWORKS_FOLDER_PATH}"

# copy over game libraries, one folder per game
for gamedir in valve gearbox bshift; do
	mkdir -p "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${gamedir}" || exit 1
	cp -a gamelibs/${gamedir}/cl_dlls gamelibs/${gamedir}/dlls "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/${gamedir}/" || exit 1
done

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1" entitlements

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"