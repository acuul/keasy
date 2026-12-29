#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="keasy"
BUILD_DIR="$ROOT/build"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
MACOS_DIR="$APP_BUNDLE/Contents/MacOS"
RESOURCES_DIR="$APP_BUNDLE/Contents/Resources"

rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

if [[ ! -f "$ROOT/Resources/AppIcon.icns" ]]; then
  (cd "$ROOT" && swift "$ROOT/scripts/make_icon.swift")
fi

cp "$ROOT/Resources/Info.plist" "$APP_BUNDLE/Contents/Info.plist"
cp "$ROOT/Resources/AppIcon.icns" "$RESOURCES_DIR/AppIcon.icns"

ARCH="$(uname -m)"
if [[ "$ARCH" == "arm64" ]]; then
  TARGET="arm64-apple-macosx13.0"
else
  TARGET="x86_64-apple-macosx13.0"
fi

swiftc \
  -O \
  -whole-module-optimization \
  -target "$TARGET" \
  -parse-as-library \
  -framework AppKit \
  -framework ApplicationServices \
  -framework CoreGraphics \
  -framework ServiceManagement \
  -framework UserNotifications \
  -lsqlite3 \
  -o "$MACOS_DIR/$APP_NAME" \
  "$ROOT/Sources/Models.swift" \
  "$ROOT/Sources/EnvParser.swift" \
  "$ROOT/Sources/KeyRequestStore.swift" \
  "$ROOT/Sources/MarkdownStore.swift" \
  "$ROOT/Sources/AgentIntegrations.swift" \
  "$ROOT/Sources/ProjectDetector.swift" \
  "$ROOT/Sources/GuidePanelController.swift" \
  "$ROOT/Sources/MarkdownEditorView.swift" \
  "$ROOT/Sources/PopoverViewController.swift" \
  "$ROOT/Sources/KeasyApp.swift"

CLI_OUT="$BUILD_DIR/keasy"
swiftc \
  -O \
  -target "$TARGET" \
  -parse-as-library \
  -framework Foundation \
  -o "$CLI_OUT" \
  "$ROOT/Sources/KeasyCLI.swift"

codesign --force --sign - "$APP_BUNDLE" >/dev/null 2>&1 || true

echo "Built: $APP_BUNDLE"
ls -lh "$MACOS_DIR/$APP_NAME" "$CLI_OUT"

if [[ "${1:-}" == "--install" ]]; then
  pkill -x "$APP_NAME" 2>/dev/null || true
  rm -rf "/Applications/$APP_NAME.app"
  cp -R "$APP_BUNDLE" "/Applications/$APP_NAME.app"
  mkdir -p "$HOME/.local/bin"
  cp "$CLI_OUT" "$HOME/.local/bin/keasy"
  chmod +x "$HOME/.local/bin/keasy"
  echo "Installed: /Applications/$APP_NAME.app and $HOME/.local/bin/keasy"
fi
