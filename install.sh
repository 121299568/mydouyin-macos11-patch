#!/bin/bash
#
# Patch a MyDouyin macOS build (v0.3.24) so it runs on macOS 11 Big Sur.
#
# What it does:
#   1. Lowers LSMinimumSystemVersion from 13.0 to 11.0 in Info.plist
#   2. Re-signs the app bundle ad-hoc and clears quarantine
#   3. Builds the compatibility shim (libmydouyin_shim.dylib)
#   4. Renames the real binary to MyDouyin.bin and installs a launcher
#      that injects the shim via DYLD_INSERT_LIBRARIES
#
# Usage:
#   ./install.sh /path/to/mydouyin-0.3.24-amd64.dmg
#
# Tested on: macOS 11.7.10, MacBookPro11,3 (Intel i7-4870HQ)

set -euo pipefail

APP="/Applications/MyDouyin.app"
DMG="${1:-}"

if [ -z "$DMG" ] || [ ! -f "$DMG" ]; then
    echo "Usage: $0 /path/to/mydouyin-0.3.24-amd64.dmg" >&2
    exit 1
fi

echo "==> Mounting $DMG"
MOUNT=$(mktemp -d /tmp/mydouyin-mount.XXXXXX)
hdiutil attach "$DMG" -readonly -nobrowse -mountpoint "$MOUNT" >/dev/null

echo "==> Installing to $APP"
[ -d "$APP" ] && rm -rf "$APP"
cp -R "$MOUNT/MyDouyin.app" "$APP"

echo "==> Lowering minimum OS version to 11.0"
/usr/libexec/PlistBuddy -c "Set :LSMinimumSystemVersion 11.0" \
    "$APP/Contents/Info.plist"

echo "==> Clearing quarantine and re-signing"
xattr -dr com.apple.quarantine "$APP" 2>/dev/null || true
codesign --force --deep --sign - "$APP" >/dev/null 2>&1

echo "==> Building compatibility shim"
mkdir -p "$APP/Contents/Frameworks"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
clang -shared -fPIC \
    -o "$APP/Contents/Frameworks/libmydouyin_shim.dylib" \
    "$SCRIPT_DIR/mydouyin_shim.c" \
    -framework CoreFoundation -framework Security

echo "==> Installing launcher"
cd "$APP/Contents/MacOS"
mv MyDouyin MyDouyin.bin
cat > MyDouyin <<'LAUNCHER'
#!/bin/sh
# MyDouyin macOS 11 compatibility launcher
export DYLD_INSERT_LIBRARIES="/Applications/MyDouyin.app/Contents/Frameworks/libmydouyin_shim.dylib"
export DYLD_FORCE_FLAT_NAMESPACE=1
exec "/Applications/MyDouyin.app/Contents/MacOS/MyDouyin.bin" "$@"
LAUNCHER
chmod +x MyDouyin

echo "==> Final re-sign"
codesign --force --deep --sign - "$APP" >/dev/null 2>&1
codesign --verify --deep --strict "$APP" >/dev/null 2>&1 || {
    echo "WARNING: signature verification failed" >&2
}

echo "==> Unmounting"
hdiutil detach "$MOUNT" >/dev/null 2>&1 || true
rmdir "$MOUNT" 2>/dev/null || true

echo ""
echo "Done. Launch with: open /Applications/MyDouyin.app"
echo "NOTE: Do NOT use the app's built-in updater - it will overwrite the"
echo "      launcher and shim. Re-run this script after any version upgrade."
