#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
BUILD_DIR="${PROJECT_ROOT}/build"
OUTPUT_DIR="${PROJECT_ROOT}/output"
CONFIGURATION="${CONFIGURATION:-Release}"
DEVELOPMENT_TEAM="${DEVELOPMENT_TEAM:-6VPX28436N}"
# Modes:
#   unsigned     -> Local run macOS app (with embedded SuperRayTunnel.appex) + Unsigned Universal iOS/iPadOS IPA + Permission Pack
#   signed       -> Auto-signed iOS/iPadOS IPA + local macOS app
#   signed-utun  -> Full Provisioned NetworkExtension (utun) + SystemExtension + iCloud E2EE signed macOS & iOS packages
MODE="${1:-signed}"

mkdir -p "${OUTPUT_DIR}"

# Always export the standalone NetworkExtension (utun) + E2EE iCloud Permission Pack into output/
PERM_PACK_DIR="${OUTPUT_DIR}/NetworkExtension-iCloud-Permission-Pack"
rm -rf "${PERM_PACK_DIR}"
mkdir -p "${PERM_PACK_DIR}"
cp -f "${PROJECT_ROOT}/App/SuperRay-iCloud-UTUN.entitlements" "${PERM_PACK_DIR}/"
cp -f "${PROJECT_ROOT}/App/SuperRay-macOS-UTUN.entitlements" "${PERM_PACK_DIR}/"
cp -f "${PROJECT_ROOT}/Tunnel/SuperRayTunnel.entitlements" "${PERM_PACK_DIR}/"
cp -f "${PROJECT_ROOT}/Tunnel/SuperRayTunnel-macOS-UTUN.entitlements" "${PERM_PACK_DIR}/"
cat > "${PERM_PACK_DIR}/README-UTUN-iCloud-Provisioning.md" <<'EOF'
# SuperRay — NetworkExtension (utun) 虚拟网卡 + 端到端加密 iCloud 权限包说明

## 1. Identifiers & Capabilities (Apple Developer Portal)
在 Apple Developer 后台 (`Certificates, Identifiers & Profiles -> Identifiers`) 为以下两个 App ID 开启对应权限：

1. **主应用 `com.superray.app` (iOS / iPadOS / macOS)**
   - `App Groups`: `group.com.superray.app`
   - `Network Extensions`: `Packet Tunnel`
   - `Personal VPN`
   - `Access Wi-Fi Information` (`com.apple.developer.networking.wifi-info`，用于后台智能识别当前 Wi-Fi SSID)
   - `System Extension` (macOS 独立分发版)
   - `iCloud`: `CloudKit` + `iCloud Documents` -> 容器 `iCloud.com.superray.app`

2. **虚拟网卡隧道扩展 `com.superray.app.tun` (iOS / iPadOS / macOS)**
   - `App Groups`: `group.com.superray.app`
   - `Network Extensions`: `Packet Tunnel`
   - `Access Wi-Fi Information` (`com.apple.developer.networking.wifi-info`)

## 2. 一键构建完整内核级 `utun` + `iCloud` 签名包
在终端执行：
```bash
./scripts/build_ipa.sh signed-utun
```
脚本将自动为 macOS 主程序、macOS `SuperRayTunnel.appex` 以及通用 iOS/iPadOS IPA 注入本目录下的完整 `utun + iCloud` 权限文件并完成签名打包。
EOF

if [[ "${MODE}" == "signed-utun" ]]; then
  echo "==> [1/2] Building Provisioned macOS App with Full NetworkExtension (utun) + iCloud Entitlements (${DEVELOPMENT_TEAM})..."
  rm -rf "${BUILD_DIR}/DerivedDataMacUTUN/Build/Intermediates.noindex/SuperRay.build"/*/SuperRay.build/assetcatalog_output \
         "${BUILD_DIR}/DerivedDataMacUTUN/Build/Products/${CONFIGURATION}/SuperRay.app"
  chmod +x "${PROJECT_ROOT}/scripts/build_ipa.sh" 2>/dev/null || true
  xcodebuild \
    -project "${PROJECT_ROOT}/SuperRay.xcodeproj" \
    -scheme "SuperRay" \
    -configuration "${CONFIGURATION}" \
    -destination "platform=macOS" \
    -derivedDataPath "${BUILD_DIR}/DerivedDataMacUTUN" \
    DEVELOPMENT_TEAM="${DEVELOPMENT_TEAM}" \
    CODE_SIGN_STYLE=Automatic \
    CODE_SIGN_IDENTITY="Apple Development" \
    SUPERRAY_APP_MAC_ENTITLEMENTS="App/SuperRay-macOS-UTUN.entitlements" \
    SUPERRAY_TUN_MAC_ENTITLEMENTS="Tunnel/SuperRayTunnel-macOS-UTUN.entitlements" \
    -allowProvisioningUpdates \
    -allowProvisioningDeviceRegistration \
    build

  MAC_APP_SRC="${BUILD_DIR}/DerivedDataMacUTUN/Build/Products/${CONFIGURATION}/SuperRay.app"
  MAC_APP_DEST="${OUTPUT_DIR}/SuperRay-macOS-UTUN.app"
  rm -rf "${MAC_APP_DEST}"
  cp -R "${MAC_APP_SRC}" "${MAC_APP_DEST}"
  touch -c "${MAC_APP_DEST}"
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "${MAC_APP_DEST}" >/dev/null 2>&1 || true
  echo "==> Packaged Provisioned macOS utun App:"
  ls -ld "${MAC_APP_DEST}"
else
  echo "==> [1/2] Building Native macOS App (Embedded SuperRayTunnel.appex / Sign to Run Locally)..."
  rm -rf "${BUILD_DIR}/DerivedDataMac/Build/Intermediates.noindex/SuperRay.build"/*/SuperRay.build/assetcatalog_output \
         "${BUILD_DIR}/DerivedDataMac/Build/Products/${CONFIGURATION}/SuperRay.app"
  xcodebuild \
    -project "${PROJECT_ROOT}/SuperRay.xcodeproj" \
    -scheme "SuperRay" \
    -configuration "${CONFIGURATION}" \
    -destination "platform=macOS" \
    -derivedDataPath "${BUILD_DIR}/DerivedDataMac" \
    SWIFT_ACTIVE_COMPILATION_CONDITIONS="\$(inherited) SUPERRAY_LOCAL_DEV_PREVIEW" \
    build

  MAC_APP_SRC="${BUILD_DIR}/DerivedDataMac/Build/Products/${CONFIGURATION}/SuperRay.app"
  MAC_APP_DEST="${OUTPUT_DIR}/SuperRay-macOS.app"
  rm -rf "${MAC_APP_DEST}"
  cp -R "${MAC_APP_SRC}" "${MAC_APP_DEST}"
  touch -c "${MAC_APP_DEST}"
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "${MAC_APP_DEST}" >/dev/null 2>&1 || true
  echo "==> Packaged Native macOS App (with Contents/PlugIns/SuperRayTunnel.appex):"
  ls -ld "${MAC_APP_DEST}" "${MAC_APP_DEST}/Contents/PlugIns/SuperRayTunnel.appex"
fi

if [[ "${MODE}" == "signed" || "${MODE}" == "signed-utun" ]]; then
  echo "==> [2/2] Archiving & Auto-Signing SuperRay Universal iOS/iPadOS IPA (${DEVELOPMENT_TEAM})..."
  ARCHIVE_PATH="${BUILD_DIR}/SuperRay.xcarchive"
  EXPORT_DIR="${BUILD_DIR}/SignedExport"
  rm -rf "${ARCHIVE_PATH}" "${EXPORT_DIR}"

  IOS_ENTITLEMENTS="App/SuperRay.entitlements"
  if [[ "${MODE}" == "signed-utun" ]]; then
    IOS_ENTITLEMENTS="App/SuperRay-iCloud-UTUN.entitlements"
  fi

  xcodebuild \
    -project "${PROJECT_ROOT}/SuperRay.xcodeproj" \
    -scheme "SuperRay" \
    -configuration "${CONFIGURATION}" \
    -destination "generic/platform=iOS" \
    -archivePath "${ARCHIVE_PATH}" \
    DEVELOPMENT_TEAM="${DEVELOPMENT_TEAM}" \
    CODE_SIGN_STYLE=Automatic \
    SUPERRAY_APP_IOS_ENTITLEMENTS="${IOS_ENTITLEMENTS}" \
    -allowProvisioningUpdates \
    -allowProvisioningDeviceRegistration \
    archive

  EXPORT_PLIST="${BUILD_DIR}/ExportOptions-Active.plist"
  sed "s/6VPX28436N/${DEVELOPMENT_TEAM}/g" "${SCRIPT_DIR}/ExportOptions-Development.plist" > "${EXPORT_PLIST}"

  xcodebuild \
    -exportArchive \
    -archivePath "${ARCHIVE_PATH}" \
    -exportOptionsPlist "${EXPORT_PLIST}" \
    -exportPath "${EXPORT_DIR}" \
    -allowProvisioningUpdates

  SIGNED_IPA="${OUTPUT_DIR}/SuperRay-Signed-Universal-iOS27.ipa"
  cp -f "${EXPORT_DIR}"/*.ipa "${SIGNED_IPA}"
  echo "==> Exported Signed Universal IPA (iPhone + iPhone Duo + iPad):"
  ls -lh "${SIGNED_IPA}"
else
  echo "==> [2/2] Building Unsigned Universal iOS/iPadOS IPA (with SuperRayTunnel.appex + SuperRayWidget.appex)..."
  rm -rf "${BUILD_DIR}/DerivedData/Build/Intermediates.noindex/SuperRay.build"/*/SuperRay.build/assetcatalog_output \
         "${BUILD_DIR}/DerivedData/Build/Products/${CONFIGURATION}-iphoneos/SuperRay.app"
  xcodebuild \
    -project "${PROJECT_ROOT}/SuperRay.xcodeproj" \
    -scheme "SuperRay" \
    -configuration "${CONFIGURATION}" \
    -destination "generic/platform=iOS" \
    -derivedDataPath "${BUILD_DIR}/DerivedData" \
    CODE_SIGN_IDENTITY="" \
    CODE_SIGNING_REQUIRED=NO \
    CODE_SIGNING_ALLOWED=NO \
    SWIFT_ACTIVE_COMPILATION_CONDITIONS="\$(inherited) SUPERRAY_LOCAL_DEV_PREVIEW" \
    build

  APP_PATH="${BUILD_DIR}/DerivedData/Build/Products/${CONFIGURATION}-iphoneos/SuperRay.app"
  PAYLOAD_DIR="${BUILD_DIR}/ipa_stage/Payload"
  rm -rf "${BUILD_DIR}/ipa_stage"
  mkdir -p "${PAYLOAD_DIR}"
  cp -R "${APP_PATH}" "${PAYLOAD_DIR}/SuperRay.app"

  IPA_PATH="${OUTPUT_DIR}/SuperRay-Universal-iOS27.ipa"
  rm -f "${IPA_PATH}"
  (
    cd "${BUILD_DIR}/ipa_stage"
    ditto -c -k --sequesterRsrc --keepParent Payload "${IPA_PATH}"
  )
  echo "==> Packaged Unsigned Universal IPA & Permission Pack:"
  ls -lh "${IPA_PATH}" "${PERM_PACK_DIR}"
fi
