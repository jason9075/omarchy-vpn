#!/usr/bin/env bash
# Remove what install.sh set up. VPN connections in NetworkManager are left alone.
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

# Read the same optional user config as install.sh, so a custom BAR_MODULE_ID or
# menu location is removed rather than left behind. Environment still wins.
CONFIG_FILE="${OMARCHY_VPN_CONFIG:-$HOME/.config/omarchy-vpn/config}"
_env_bin_dir="${BIN_DIR:-}" _env_shell_json="${SHELL_JSON:-}" _env_menu_file="${MENU_FILE:-}"
# shellcheck source=/dev/null
[[ -r "$CONFIG_FILE" ]] && source "$CONFIG_FILE"

BIN_DIR="${_env_bin_dir:-${BIN_DIR:-$HOME/.local/bin}}"
SHELL_JSON="${_env_shell_json:-${SHELL_JSON:-$HOME/.config/omarchy/shell.json}}"
MENU_FILE="${_env_menu_file:-${MENU_FILE:-$HOME/.config/omarchy/extensions/omarchy-menu.jsonc}}"
BAR_MODULE_ID="${BAR_MODULE_ID:-vpn}"

OMARCHY_VPN_MENU_FILE="$MENU_FILE" "$ROOT/bin/omarchy-vpn" menu-sync --remove || true

if [[ -f "$SHELL_JSON" ]]; then
  tmp=$(mktemp)
  jq --arg id "$BAR_MODULE_ID" \
    '.bar.layout.right = ((.bar.layout.right // []) | map(select(.id != $id)))' \
    "$SHELL_JSON" > "$tmp"
  if jq empty "$tmp" 2>/dev/null && ! cmp -s "$tmp" "$SHELL_JSON"; then
    cp "$SHELL_JSON" "$SHELL_JSON.bak.$(date +%s)"
    cat "$tmp" > "$SHELL_JSON"
    echo "removed the VPN module from the status bar"
  fi
  rm -f "$tmp"
fi

target="$BIN_DIR/omarchy-vpn"
if [[ -L "$target" ]]; then
  rm -f "$target"
  echo "removed $target"
fi

command -v omarchy >/dev/null 2>&1 && omarchy menu refresh >/dev/null 2>&1
echo "Uninstalled. The VPN connections themselves are still in NetworkManager (use nmcli connection delete to remove them)."
