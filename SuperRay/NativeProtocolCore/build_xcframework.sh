#!/usr/bin/env bash
set -euo pipefail

export PATH="/Users/majiangyi/.local/goroot/bin:$PATH"
SRC_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SRC_DIR}/.." && pwd)"
WORK_DIR="${SRC_DIR}/.build_xcf"
DEST_XCF="${PROJECT_ROOT}/Frameworks/SuperExtraCore.xcframework"

rm -rf "${WORK_DIR}"
mkdir -p "${WORK_DIR}/macos" "${WORK_DIR}/ios" "${WORK_DIR}/iossim"

MACOS_SDK="$(xcrun --sdk macosx --show-sdk-path)"
IOS_SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
IOSSIM_SDK="$(xcrun --sdk iphonesimulator --show-sdk-path)"
CLANG="$(xcrun --find clang)"

cd "${SRC_DIR}"

echo "==> [1/4] Building universal c-archive for macOS (arm64 + x86_64)..."
CGO_ENABLED=1 GOOS=darwin GOARCH=arm64 \
  CC="${CLANG}" \
  CGO_CFLAGS="-isysroot ${MACOS_SDK} -mmacosx-version-min=14.0 -arch arm64" \
  CGO_LDFLAGS="-isysroot ${MACOS_SDK} -mmacosx-version-min=14.0 -arch arm64" \
  go build -trimpath -ldflags="-s -w" -buildmode=c-archive -o "${WORK_DIR}/macos/libcore_arm64.a" .

CGO_ENABLED=1 GOOS=darwin GOARCH=amd64 \
  CC="${CLANG}" \
  CGO_CFLAGS="-isysroot ${MACOS_SDK} -mmacosx-version-min=14.0 -arch x86_64" \
  CGO_LDFLAGS="-isysroot ${MACOS_SDK} -mmacosx-version-min=14.0 -arch x86_64" \
  go build -trimpath -ldflags="-s -w" -buildmode=c-archive -o "${WORK_DIR}/macos/libcore_x86_64.a" .

"${CLANG}" -dynamiclib \
  -isysroot "${MACOS_SDK}" \
  -arch arm64 \
  -mmacosx-version-min=14.0 \
  -install_name "@rpath/SuperExtraCore.framework/Versions/A/SuperExtraCore" \
  -Wl,-force_load,"${WORK_DIR}/macos/libcore_arm64.a" \
  -Wl,-exported_symbols_list,"${SRC_DIR}/exports.txt" \
  -framework CoreFoundation -framework Security -lresolv \
  -o "${WORK_DIR}/macos/SuperExtraCore_arm64"

"${CLANG}" -dynamiclib \
  -isysroot "${MACOS_SDK}" \
  -arch x86_64 \
  -mmacosx-version-min=14.0 \
  -install_name "@rpath/SuperExtraCore.framework/Versions/A/SuperExtraCore" \
  -Wl,-force_load,"${WORK_DIR}/macos/libcore_x86_64.a" \
  -Wl,-exported_symbols_list,"${SRC_DIR}/exports.txt" \
  -framework CoreFoundation -framework Security -lresolv \
  -o "${WORK_DIR}/macos/SuperExtraCore_x86_64"

lipo -create \
  "${WORK_DIR}/macos/SuperExtraCore_arm64" \
  "${WORK_DIR}/macos/SuperExtraCore_x86_64" \
  -output "${WORK_DIR}/macos/SuperExtraCore_bin"

MAC_FW="${WORK_DIR}/macos/SuperExtraCore.framework"
mkdir -p "${MAC_FW}/Versions/A/Headers" "${MAC_FW}/Versions/A/Modules" "${MAC_FW}/Versions/A/Resources"
cp -f "${WORK_DIR}/macos/SuperExtraCore_bin" "${MAC_FW}/Versions/A/SuperExtraCore"
cp -f "${SRC_DIR}/SuperExtraCore.h" "${MAC_FW}/Versions/A/Headers/SuperExtraCore.h"
cp -f "${SRC_DIR}/module.modulemap" "${MAC_FW}/Versions/A/Modules/module.modulemap"
cat > "${MAC_FW}/Versions/A/Resources/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key>
  <string>SuperExtraCore</string>
  <key>CFBundleIdentifier</key>
  <string>com.superray.app.extracore</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>SuperExtraCore</string>
  <key>CFBundlePackageType</key>
  <string>FMWK</string>
  <key>CFBundleShortVersionString</key>
  <string>1.0.0</string>
  <key>CFBundleVersion</key>
  <string>1</string>
  <key>CFBundleSupportedPlatforms</key>
  <array>
    <string>MacOSX</string>
  </array>
  <key>LSMinimumSystemVersion</key>
  <string>14.0</string>
</dict>
</plist>
EOF
ln -s A "${MAC_FW}/Versions/Current"
ln -s Versions/Current/SuperExtraCore "${MAC_FW}/SuperExtraCore"
ln -s Versions/Current/Headers "${MAC_FW}/Headers"
ln -s Versions/Current/Modules "${MAC_FW}/Modules"
ln -s Versions/Current/Resources "${MAC_FW}/Resources"

echo "==> [2/4] Building c-archive for iOS Device (arm64)..."
CGO_ENABLED=1 GOOS=ios GOARCH=arm64 \
  CC="${CLANG}" \
  CGO_CFLAGS="-isysroot ${IOS_SDK} -miphoneos-version-min=17.0 -arch arm64 -fembed-bitcode=off" \
  CGO_LDFLAGS="-isysroot ${IOS_SDK} -miphoneos-version-min=17.0 -arch arm64" \
  go build -trimpath -ldflags="-s -w" -buildmode=c-archive -o "${WORK_DIR}/ios/libcore.a" .

IOS_FW="${WORK_DIR}/ios/SuperExtraCore.framework"
mkdir -p "${IOS_FW}/Headers" "${IOS_FW}/Modules"
"${CLANG}" -dynamiclib \
  -isysroot "${IOS_SDK}" \
  -arch arm64 \
  -miphoneos-version-min=17.0 \
  -install_name "@rpath/SuperExtraCore.framework/SuperExtraCore" \
  -Wl,-force_load,"${WORK_DIR}/ios/libcore.a" \
  -Wl,-exported_symbols_list,"${SRC_DIR}/exports.txt" \
  -framework CoreFoundation -framework Security -lresolv \
  -o "${IOS_FW}/SuperExtraCore"
cp -f "${SRC_DIR}/SuperExtraCore.h" "${IOS_FW}/Headers/SuperExtraCore.h"
cp -f "${SRC_DIR}/module.modulemap" "${IOS_FW}/Modules/module.modulemap"
cat > "${IOS_FW}/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key>
  <string>SuperExtraCore</string>
  <key>CFBundleIdentifier</key>
  <string>com.superray.app.extracore</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>SuperExtraCore</string>
  <key>CFBundlePackageType</key>
  <string>FMWK</string>
  <key>CFBundleShortVersionString</key>
  <string>1.0.0</string>
  <key>CFBundleVersion</key>
  <string>1</string>
  <key>CFBundleSupportedPlatforms</key>
  <array>
    <string>iPhoneOS</string>
  </array>
  <key>MinimumOSVersion</key>
  <string>17.0</string>
</dict>
</plist>
EOF

echo "==> [3/4] Building universal c-archive for iOS Simulator (arm64 + x86_64)..."
CGO_ENABLED=1 GOOS=ios GOARCH=arm64 \
  CC="${CLANG}" \
  CGO_CFLAGS="-isysroot ${IOSSIM_SDK} -target arm64-apple-ios17.0-simulator" \
  CGO_LDFLAGS="-isysroot ${IOSSIM_SDK} -target arm64-apple-ios17.0-simulator" \
  go build -trimpath -ldflags="-s -w" -buildmode=c-archive -o "${WORK_DIR}/iossim/libcore_arm64.a" .

CGO_ENABLED=1 GOOS=ios GOARCH=amd64 \
  CC="${CLANG}" \
  CGO_CFLAGS="-isysroot ${IOSSIM_SDK} -target x86_64-apple-ios17.0-simulator" \
  CGO_LDFLAGS="-isysroot ${IOSSIM_SDK} -target x86_64-apple-ios17.0-simulator" \
  go build -trimpath -ldflags="-s -w" -buildmode=c-archive -o "${WORK_DIR}/iossim/libcore_x86_64.a" .

SIM_FW="${WORK_DIR}/iossim/SuperExtraCore.framework"
mkdir -p "${SIM_FW}/Headers" "${SIM_FW}/Modules"
"${CLANG}" -dynamiclib \
  -isysroot "${IOSSIM_SDK}" \
  -target arm64-apple-ios17.0-simulator \
  -install_name "@rpath/SuperExtraCore.framework/SuperExtraCore" \
  -Wl,-force_load,"${WORK_DIR}/iossim/libcore_arm64.a" \
  -Wl,-exported_symbols_list,"${SRC_DIR}/exports.txt" \
  -framework CoreFoundation -framework Security -lresolv \
  -o "${WORK_DIR}/iossim/SuperExtraCore_arm64"

"${CLANG}" -dynamiclib \
  -isysroot "${IOSSIM_SDK}" \
  -target x86_64-apple-ios17.0-simulator \
  -install_name "@rpath/SuperExtraCore.framework/SuperExtraCore" \
  -Wl,-force_load,"${WORK_DIR}/iossim/libcore_x86_64.a" \
  -Wl,-exported_symbols_list,"${SRC_DIR}/exports.txt" \
  -framework CoreFoundation -framework Security -lresolv \
  -o "${WORK_DIR}/iossim/SuperExtraCore_x86_64"

lipo -create \
  "${WORK_DIR}/iossim/SuperExtraCore_arm64" \
  "${WORK_DIR}/iossim/SuperExtraCore_x86_64" \
  -output "${SIM_FW}/SuperExtraCore"
cp -f "${SRC_DIR}/SuperExtraCore.h" "${SIM_FW}/Headers/SuperExtraCore.h"
cp -f "${SRC_DIR}/module.modulemap" "${SIM_FW}/Modules/module.modulemap"
cat > "${SIM_FW}/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key>
  <string>SuperExtraCore</string>
  <key>CFBundleIdentifier</key>
  <string>com.superray.app.extracore</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>SuperExtraCore</string>
  <key>CFBundlePackageType</key>
  <string>FMWK</string>
  <key>CFBundleShortVersionString</key>
  <string>1.0.0</string>
  <key>CFBundleVersion</key>
  <string>1</string>
  <key>CFBundleSupportedPlatforms</key>
  <array>
    <string>iPhoneSimulator</string>
  </array>
  <key>MinimumOSVersion</key>
  <string>17.0</string>
</dict>
</plist>
EOF

echo "==> [4/4] Packaging SuperExtraCore.xcframework..."
rm -rf "${DEST_XCF}"
xcodebuild -create-xcframework \
  -framework "${MAC_FW}" \
  -framework "${IOS_FW}" \
  -framework "${SIM_FW}" \
  -output "${DEST_XCF}"

rm -rf "${WORK_DIR}"
echo "==> Built clean-room 0-GPL SuperExtraCore.xcframework:"
ls -lh "${DEST_XCF}"/*/*/SuperExtraCore 2>/dev/null || ls -lh "${DEST_XCF}"
