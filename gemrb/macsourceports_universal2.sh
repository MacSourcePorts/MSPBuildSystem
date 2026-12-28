# game/app specific values
export APP_VERSION="0.9.3"
export PRODUCT_NAME="gemrb"
export PROJECT_NAME="gemrb"
export PORT_NAME="GemRB"
export ICONSFILENAME="gemrb"
export EXECUTABLE_NAME="gemrb"
export PKGINFO="APPLGRB"
export PYTHON_VERSION=3.14

# constants
source ../common/constants.sh
export MINIMUM_SYSTEM_VERSION="10.12"

export ENTITLEMENTS_FILE="../MSPBuildSystem/gemrb/gemrb.entitlements"
export HIGH_RESOLUTION_CAPABLE="true"
export PRODUCT_BUNDLE_IDENTIFIER="org.gemrb.gemrb"

cd ../../${PROJECT_NAME}

if [ -n "$2" ]; then
	export APP_VERSION="${2/v/}"
	echo "Setting version to: $APP_VERSION"
else
	echo "Leaving version at : $APP_VERSION"
fi

# FONTS_DIR: 0.9.6 needs it to compile but doesn't set it for the Mac bundle
# layout. It's only a fallback, the Mac wrapper sets CustomFontPath at launch.

rm -rf ${BUILT_PRODUCTS_DIR}
mkdir ${BUILT_PRODUCTS_DIR}
cd ${BUILT_PRODUCTS_DIR}
cmake  \
-DDISABLE_WERROR=1  \
-DCMAKE_OSX_ARCHITECTURES="arm64;x86_64" \
-DCMAKE_BUILD_TYPE=Release  \
-DCMAKE_OSX_DEPLOYMENT_TARGET=10.12  \
-DCMAKE_PREFIX_PATH=/usr/local  \
-DFONTS_DIR=/Library/Fonts  \
-DPYTHON_LIBRARIES=/Library/Frameworks/Python.framework/Versions/${PYTHON_VERSION}/lib/libpython${PYTHON_VERSION}.dylib  \
-DPYTHON_INCLUDE_DIRS=/Library/Frameworks/Python.framework/Versions/${PYTHON_VERSION}/include/python${PYTHON_VERSION}  \
..
# -DLIBVLC_INCLUDE_DIR=/Applications/VLC.app/Contents/MacOS/include \
# -DLIBVLC_LIBRARY=/Applications/VLC.app/Contents/MacOS/lib/libvlc.dylib \
cmake --build .
install_name_tool -add_rpath @executable_path/../Frameworks/. gemrb/${PRODUCT_NAME}.app/Contents/MacOS/gemrb
mv gemrb/${PRODUCT_NAME}.app ../release

cd ..

source ../MSPBuildSystem/common/signing_values.local

# FIX for broken links issues that break notarization
rm release/gemrb.app/Contents/Frameworks/libSDL2.dylib
ln -s libSDL2-2.0.0.dylib release/gemrb.app/Contents/Frameworks/libSDL2.dylib

# bin is left out: pip puts unsigned tools there (ninja) that fail notarization
rsync -a --exclude 'lib' --exclude '/Python.framework/Versions/*/bin' --exclude 'Resources/English.lproj' --exclude 'Python.app' /Library/Frameworks/Python.framework release/gemrb.app/Contents/Frameworks/

# Hotfix for packaging issue
rsync -a /Library/Frameworks/Python.framework/Versions/${PYTHON_VERSION}/lib/libpython${PYTHON_VERSION}.dylib release/gemrb.app/Contents/Frameworks/Python.framework/Versions/${PYTHON_VERSION}/lib/
rsync -a /Library/Frameworks/Python.framework/Versions/${PYTHON_VERSION}/lib/python${PYTHON_VERSION}/*.py release/gemrb.app/Contents/Frameworks/Python.framework/Versions/${PYTHON_VERSION}/lib/python${PYTHON_VERSION}/
rsync -a /Library/Frameworks/Python.framework/Versions/${PYTHON_VERSION}/lib/python${PYTHON_VERSION}/collections release/gemrb.app/Contents/Frameworks/Python.framework/Versions/${PYTHON_VERSION}/lib/python${PYTHON_VERSION}/
rsync -a /Library/Frameworks/Python.framework/Versions/${PYTHON_VERSION}/lib/python${PYTHON_VERSION}/encodings release/gemrb.app/Contents/Frameworks/Python.framework/Versions/${PYTHON_VERSION}/lib/python${PYTHON_VERSION}/
rsync -a /Library/Frameworks/Python.framework/Versions/${PYTHON_VERSION}/lib/python${PYTHON_VERSION}/lib-dynload release/gemrb.app/Contents/Frameworks/Python.framework/Versions/${PYTHON_VERSION}/lib/python${PYTHON_VERSION}/
rsync -a /Library/Frameworks/Python.framework/Versions/${PYTHON_VERSION}/lib/python${PYTHON_VERSION}/re release/gemrb.app/Contents/Frameworks/Python.framework/Versions/${PYTHON_VERSION}/lib/python${PYTHON_VERSION}/
rsync -a /Library/Frameworks/Python.framework/Versions/${PYTHON_VERSION}/Python release/gemrb.app/Contents/Frameworks/Python.framework/Versions/${PYTHON_VERSION}/
rsync -a /Library/Frameworks/Python.framework/Versions/${PYTHON_VERSION}/Python release/gemrb.app/Contents/Frameworks/Python.framework/Versions/${PYTHON_VERSION}/

# FIX for broken links issues that break notarization (from my minimal Python packaging)
"../MSPBuildSystem/common/delete_broken_aliases.sh" release/gemrb.app/Contents/Frameworks/Python.framework

find release/gemrb.app/Contents/Frameworks/Python.framework -type f -name "*.so" -exec echo codesign --force --timestamp --options runtime --sign "${SIGNING_IDENTITY}" {} \;
find release/gemrb.app/Contents/Frameworks/Python.framework -type f -name "*.so" -exec codesign --force --timestamp --options runtime --sign "${SIGNING_IDENTITY}" {} \;

echo codesign --force --timestamp --options runtime --sign "${SIGNING_IDENTITY}" release/gemrb.app/Contents/Frameworks/Python.framework/Versions/${PYTHON_VERSION}/Python
codesign --force --timestamp --options runtime --sign "${SIGNING_IDENTITY}" release/gemrb.app/Contents/Frameworks/Python.framework/Versions/${PYTHON_VERSION}/Python

install_name_tool -change /Library/Frameworks/Python.framework/Versions/${PYTHON_VERSION}/Python @executable_path/../Frameworks/Python.framework/Versions/${PYTHON_VERSION}/Python release/gemrb.app/Contents/PlugIns/GUIScript.so

cp /usr/local/lib/libSDL2_mixer-2.0.0.dylib release/gemrb.app/Contents/Frameworks
"../MSPBuildSystem/common/copy_dependencies.sh" release/gemrb.app/Contents/Frameworks/libSDL2_mixer-2.0.0.dylib

cp /usr/local/lib/libz.1.dylib release/gemrb.app/Contents/Frameworks
"../MSPBuildSystem/common/copy_dependencies.sh" release/gemrb.app/Contents/Frameworks/libz.1.dylib

cp /usr/local/lib/libpng16.16.dylib release/gemrb.app/Contents/Frameworks
"../MSPBuildSystem/common/copy_dependencies.sh" release/gemrb.app/Contents/Frameworks/libpng16.16.dylib

cp /usr/local/lib/libfreetype.6.dylib release/gemrb.app/Contents/Frameworks
"../MSPBuildSystem/common/copy_dependencies.sh" release/gemrb.app/Contents/Frameworks/libfreetype.6.dylib

cp ../MSPBuildSystem/${PROJECT_NAME}/${ICONSFILENAME}.icns ${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}

# Strip absolute rpaths (the build folder, /usr/local/lib) so the app only loads
# its bundled libraries, through the main executable's Frameworks rpath
for binary in release/gemrb.app/Contents/MacOS/gemrb release/gemrb.app/Contents/PlugIns/*.so release/gemrb.app/Contents/Frameworks/*.dylib; do
	[ -L "${binary}" ] && continue
	otool -l "${binary}" | sed -n 's|^ *path \(/.*\) (offset.*|\1|p' | sort -u | while read -r rpath; do
		echo "Removing rpath ${rpath} from ${binary}"
		install_name_tool -delete_rpath "${rpath}" "${binary}"
	done
done

# sign and notarize
"../MSPBuildSystem/common/sign_and_notarize.sh" "$1" entitlements

# create dmg
"../MSPBuildSystem/common/package_dmg.sh"