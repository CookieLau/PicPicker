#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

APP_NAME="PicPicker"
BUNDLE_ID="com.cookielau.PicPicker"
VERSION="${VERSION:-0.2.0}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"
UNIVERSAL=0

for arg in "$@"; do
    case "${arg}" in
        --universal)
            UNIVERSAL=1
            ;;
        *)
            echo "Unknown argument: ${arg}" >&2
            echo "Usage: $0 [--universal]" >&2
            exit 1
            ;;
    esac
done

DIST_DIR="${ROOT_DIR}/dist"
APP_BUNDLE="${DIST_DIR}/${APP_NAME}.app"
CONTENTS_DIR="${APP_BUNDLE}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"
FRAMEWORKS_DIR="${CONTENTS_DIR}/Frameworks"
RESOURCES_DIR="${CONTENTS_DIR}/Resources"
RESOURCE_BUNDLE_NAME="${APP_NAME}_PicPickerCore.bundle"

cd "${ROOT_DIR}"

select_sdk() {
    local clt_sdks="/Library/Developer/CommandLineTools/SDKs"
    if [[ -d "${clt_sdks}/MacOSX26.5.sdk" ]]; then
        echo "${clt_sdks}/MacOSX26.5.sdk"
    elif [[ -d "${clt_sdks}/MacOSX15.sdk" ]]; then
        echo "${clt_sdks}/MacOSX15.sdk"
    elif [[ -d "${clt_sdks}/MacOSX14.4.sdk" ]]; then
        echo "${clt_sdks}/MacOSX14.4.sdk"
    else
        xcrun --show-sdk-path
    fi
}

SPM_BUILD_ARGS=(-c release)
if [[ "${UNIVERSAL}" -eq 1 ]]; then
    SPM_BUILD_ARGS+=(--arch arm64 --arch x86_64)
    echo "==> Building ${APP_NAME} v${VERSION} (release, universal arm64 + x86_64)..."
else
    echo "==> Building ${APP_NAME} v${VERSION} (release)..."
fi

USE_SWIFTC_FALLBACK=0
if ! swift build "${SPM_BUILD_ARGS[@]}" 2>/tmp/picpicker_spm_err.log; then
    echo "Notice: swift build failed (likely CommandLineTools ManifestAPI mismatch); falling back to direct swiftc build."
    USE_SWIFTC_FALLBACK=1
fi

rm -rf "${APP_BUNDLE}"
mkdir -p "${MACOS_DIR}" "${FRAMEWORKS_DIR}" "${RESOURCES_DIR}"

if [[ "${USE_SWIFTC_FALLBACK}" -eq 0 ]]; then
    BIN_DIR="$(swift build "${SPM_BUILD_ARGS[@]}" --show-bin-path)"
    EXECUTABLE_SRC="${BIN_DIR}/${APP_NAME}"
    RESOURCE_BUNDLE_SRC="${BIN_DIR}/${RESOURCE_BUNDLE_NAME}"

    if [[ ! -f "${EXECUTABLE_SRC}" ]]; then
        echo "Error: Compiled executable not found at ${EXECUTABLE_SRC}" >&2
        exit 1
    fi

    cp "${EXECUTABLE_SRC}" "${MACOS_DIR}/${APP_NAME}"
    chmod +x "${MACOS_DIR}/${APP_NAME}"

    if [[ -d "${RESOURCE_BUNDLE_SRC}" ]]; then
        cp -R "${RESOURCE_BUNDLE_SRC}" "${RESOURCES_DIR}/${RESOURCE_BUNDLE_NAME}"
    else
        echo "Error: Resource bundle not found at ${RESOURCE_BUNDLE_SRC}" >&2
        exit 1
    fi
else
    SDK_PATH="$(select_sdk)"
    ARCH="$(uname -m)"
    BUILD_TMP="${ROOT_DIR}/.build/swiftc-release"
    rm -rf "${BUILD_TMP}"
    mkdir -p "${BUILD_TMP}"

    cat > "${BUILD_TMP}/resource_bundle_accessor.swift" <<'EOF'
import Foundation

extension Foundation.Bundle {
    static let module: Bundle = {
        let bundleName = "PicPicker_PicPickerCore.bundle"
        let candidates: [URL?] = [
            Bundle.main.resourceURL?.appendingPathComponent(bundleName),
            Bundle.main.bundleURL.appendingPathComponent(bundleName),
            Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/\(bundleName)")
        ]
        for case let candidate? in candidates {
            if let bundle = Bundle(url: candidate) {
                return bundle
            }
        }
        return Bundle.main
    }()
}
EOF

    echo "==> Compiling PicPickerCore via swiftc (SDK: ${SDK_PATH})..."
    swiftc -O -swift-version 5 -sdk "${SDK_PATH}" -target "${ARCH}-apple-macosx14.0" \
        -emit-library -emit-module -module-name PicPickerCore \
        -emit-module-path "${BUILD_TMP}/PicPickerCore.swiftmodule" \
        -o "${FRAMEWORKS_DIR}/libPicPickerCore.dylib" \
        -Xlinker -install_name -Xlinker "@rpath/libPicPickerCore.dylib" \
        Sources/PicPickerCore/Models/*.swift \
        Sources/PicPickerCore/Services/*.swift \
        Sources/PicPickerCore/Localization/*.swift \
        Sources/PicPickerCore/State/*.swift \
        "${BUILD_TMP}/resource_bundle_accessor.swift"

    echo "==> Compiling PicPickerApp via swiftc..."
    swiftc -O -swift-version 5 -sdk "${SDK_PATH}" -target "${ARCH}-apple-macosx14.0" \
        -I "${BUILD_TMP}" -L "${FRAMEWORKS_DIR}" -lPicPickerCore \
        -Xlinker -rpath -Xlinker "@executable_path/../Frameworks" \
        -o "${MACOS_DIR}/${APP_NAME}" \
        Sources/PicPickerApp/*.swift \
        Sources/PicPickerApp/Views/*.swift

    chmod +x "${MACOS_DIR}/${APP_NAME}"

    mkdir -p "${RESOURCES_DIR}/${RESOURCE_BUNDLE_NAME}"
    cp -R Sources/PicPickerCore/Resources/* "${RESOURCES_DIR}/${RESOURCE_BUNDLE_NAME}/"
fi

if [[ -f "Sources/PicPickerCore/Resources/AppIcon.icns" ]]; then
    cp "Sources/PicPickerCore/Resources/AppIcon.icns" "${RESOURCES_DIR}/AppIcon.icns"
fi

cat > "${CONTENTS_DIR}/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleDisplayName</key>
    <string>${APP_NAME}</string>
    <key>CFBundleExecutable</key>
    <string>${APP_NAME}</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>${BUNDLE_ID}</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleLocalizations</key>
    <array>
        <string>en</string>
        <string>zh-Hans</string>
    </array>
    <key>CFBundleName</key>
    <string>${APP_NAME}</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${BUILD_NUMBER}</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.photography</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
</dict>
</plist>
EOF

plutil -lint "${CONTENTS_DIR}/Info.plist"

if command -v codesign >/dev/null 2>&1; then
    echo "==> Applying ad-hoc code signature..."
    codesign --force --deep --sign - "${APP_BUNDLE}"
    codesign --verify --deep --strict "${APP_BUNDLE}"
fi

echo ""
echo "==> Build succeeded: ${APP_BUNDLE}"
echo "    Version:    ${VERSION} (${BUILD_NUMBER})"
echo "    To launch:  open \"${APP_BUNDLE}\""
echo "    To install: cp -R \"${APP_BUNDLE}\" /Applications/"
