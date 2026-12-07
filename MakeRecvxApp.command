#!/bin/zsh
set -eu

DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$DIR"

# Ensure Homebrew tools are in PATH
if [[ -f "/opt/homebrew/bin/brew" ]]; then
    eval "$(/opt/homebrew/bin/brew shellenv)"
elif [[ -f "/usr/local/bin/brew" ]]; then
    eval "$(/usr/local/bin/brew shellenv)"
fi

if ! command -v swiftc >/dev/null 2>&1; then
    echo "Xcode Command Line Tools are required (no full Xcode app needed)."
    xcode-select --install || true
    exit 1
fi

ARCH="$(uname -m)"
APP_DIR="$DIR/build-macos/RECVX Builder.app"
APP_BIN="$APP_DIR/Contents/MacOS/RecvxBuilder"
SWIFT_SRC="$DIR/pc/tools/macos/RecvxBuilderApp.swift"

if [[ ! -x "$APP_BIN" || "$SWIFT_SRC" -nt "$APP_BIN" ]]; then
    echo "Building RECVX Builder..."
    mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"
    swiftc -parse-as-library -Osize -Xlinker -dead_strip -target "${ARCH}-apple-macosx14.0" \
        -framework SwiftUI -framework AppKit -framework UniformTypeIdentifiers \
        "$SWIFT_SRC" -o "$APP_BIN"
    strip -rSTx "$APP_BIN" || true

    cat > "$APP_DIR/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key>
    <string>com.recvx.builder.macos</string>
    <key>CFBundleName</key>
    <string>RECVX Builder</string>
    <key>CFBundleDisplayName</key>
    <string>RECVX Builder</string>
    <key>CFBundleExecutable</key>
    <string>RecvxBuilder</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>1.0.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>RecvxRepoRoot</key>
    <string>${DIR}</string>
</dict>
</plist>
PLIST
    codesign -s - --force --deep "$APP_DIR" >/dev/null 2>&1 || true
fi

if (( $# > 0 )); then
    RECVX_REPO_ROOT="$DIR" exec "$APP_BIN" "$@"
fi

exec /usr/bin/open "$APP_DIR"
