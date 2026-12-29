#!/usr/bin/env bash
set -euo pipefail

REPO_URL="${KEASY_REPO_URL:-https://github.com/ZeengFong/keasy.git}"
INSTALL_APP="/Applications/keasy.app"
INSTALL_CLI="$HOME/.local/bin/keasy"

if [[ "${1:-}" == "--uninstall" ]]; then
  pkill -x keasy 2>/dev/null || true
  rm -rf "$INSTALL_APP" "$INSTALL_CLI"
  echo "Uninstalled keasy."
  exit 0
fi

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "keasy only supports macOS." >&2
  exit 1
fi

if ! command -v swiftc >/dev/null 2>&1; then
  echo "Swift compiler not found. Install Xcode Command Line Tools first:" >&2
  echo "  xcode-select --install" >&2
  exit 1
fi

SCRIPT_DIR=""
if [[ -n "${BASH_SOURCE[0]:-}" && -f "${BASH_SOURCE[0]}" ]]; then
  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
fi

if [[ -n "$SCRIPT_DIR" && -f "$SCRIPT_DIR/build.sh" ]]; then
  SRC_DIR="$SCRIPT_DIR"
  CLEANUP=""
else
  TMP_DIR="$(mktemp -d)"
  CLEANUP="$TMP_DIR"
  trap '[[ -n "$CLEANUP" ]] && rm -rf "$CLEANUP"' EXIT
  echo "Cloning keasy..."
  git clone --depth 1 "$REPO_URL" "$TMP_DIR/keasy" >/dev/null
  SRC_DIR="$TMP_DIR/keasy"
fi

echo "Building & installing keasy..."
bash "$SRC_DIR/build.sh" --install

if [[ ":${PATH}:" != *":$HOME/.local/bin:"* ]]; then
  echo ""
  echo "Note: add ~/.local/bin to your PATH to run the \`keasy\` CLI from anywhere:"
  echo "  export PATH=\"\$HOME/.local/bin:\$PATH\""
fi

open -a "$INSTALL_APP"
echo ""
echo "keasy is installed and running in your menu bar."
