#!/usr/bin/env bash
# Install omarchy-vpn: link the command, add it to the Omarchy menu, attach the bar module.
# Safe to re-run; every config file it touches is backed up as .bak.<timestamp> first.
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

# Same optional user config bin/omarchy-vpn reads; see config.example.
# Environment still wins over it.
CONFIG_FILE="${OMARCHY_VPN_CONFIG:-$HOME/.config/omarchy-vpn/config}"
_env_bin_dir="${BIN_DIR:-}" _env_shell_json="${SHELL_JSON:-}" _env_menu_file="${MENU_FILE:-}"
# shellcheck source=/dev/null
[[ -r "$CONFIG_FILE" ]] && source "$CONFIG_FILE"

BIN_DIR="${_env_bin_dir:-${BIN_DIR:-$HOME/.local/bin}}"
SHELL_JSON="${_env_shell_json:-${SHELL_JSON:-$HOME/.config/omarchy/shell.json}}"
MENU_FILE="${_env_menu_file:-${MENU_FILE:-$HOME/.config/omarchy/extensions/omarchy-menu.jsonc}}"
BAR_MODULE_ID="${BAR_MODULE_ID:-vpn}"
BAR_INTERVAL="${BAR_INTERVAL:-5}"
BAR_BEFORE="${BAR_BEFORE:-omarchy.network}"   # empty = append to the right side
MENU_ROOT="${MENU_ROOT:-vpn}"
WITH_BAR=yes

while [[ $# -gt 0 ]]; do
  case "$1" in
    --no-bar) WITH_BAR=no; shift ;;
    -h | --help) sed -n '2,3p' "$0"; echo; echo "Options: --no-bar (leave the status bar alone)"; exit 0 ;;
    *) echo "unknown option: $1" >&2; exit 1 ;;
  esac
done

for dep in nmcli jq awk; do
  command -v "$dep" >/dev/null 2>&1 || { echo "missing dependency: $dep" >&2; exit 1; }
done

[[ "$BAR_INTERVAL" =~ ^[0-9]+$ ]] ||
  { echo "BAR_INTERVAL must be a whole number of seconds, got: $BAR_INTERVAL" >&2; exit 1; }

backup() { [[ -f "$1" ]] && cp "$1" "$1.bak.$(date +%s)"; }

# 1) Command symlink -----------------------------------------------------
mkdir -p "$BIN_DIR"
target="$BIN_DIR/omarchy-vpn"
if [[ -e "$target" && ! -L "$target" ]]; then
  echo "$target already exists and is not a symlink; deal with it first" >&2
  exit 1
fi
ln -sfn "$ROOT/bin/omarchy-vpn" "$target"
echo "linked $target → $ROOT/bin/omarchy-vpn"

case ":$PATH:" in
  *":$BIN_DIR:"*) ;;
  *) echo "note: $BIN_DIR is not on PATH — the menu and bar still work, but you need the full path in a terminal" ;;
esac

# Use a leading ~ in the menu/bar config (Omarchy's config expands it)
CMD="$target"
[[ "$target" == "$HOME/"* ]] && CMD="~${target#"$HOME"}"

# 2) Menu ----------------------------------------------------------------
if grep -q 'bar/scripts/vpn-' "$MENU_FILE" 2>/dev/null; then
  echo "note: $MENU_FILE still has entries pointing at bar/scripts/vpn-*, remove them by hand"
fi
OMARCHY_VPN_CMD="$CMD" OMARCHY_VPN_MENU_FILE="$MENU_FILE" "$ROOT/bin/omarchy-vpn" menu-sync

# 3) Status bar module ---------------------------------------------------
if [[ "$WITH_BAR" == yes ]]; then
  if [[ ! -f "$SHELL_JSON" ]]; then
    echo "$SHELL_JSON not found, skipping the status bar setup"
  else
    module=$(jq -n --arg exec "$CMD bar" --arg log "$CMD log" --arg id "$BAR_MODULE_ID" \
      --argjson interval "$BAR_INTERVAL" --arg summon "omarchy menu summon $MENU_ROOT" '{
      id: $id, type: "command", exec: $exec, interval: $interval, tooltip: "VPN",
      onClick: $summon, onRightClick: $log
    }')
    tmp=$(mktemp)
    # Drop any old module with our id first, then insert before BAR_BEFORE
    # (appended to the end when that module is absent or BAR_BEFORE is empty)
    jq --argjson m "$module" --arg id "$BAR_MODULE_ID" --arg before "$BAR_BEFORE" '
      .bar.layout.right = (
        ((.bar.layout.right // []) | map(select(.id != $id))) as $r
        | (if $before == "" then null
           else ($r | map(.id == $before) | index(true)) end) as $i
        | if $i == null then $r + [$m] else $r[0:$i] + [$m] + $r[$i:] end
      )' "$SHELL_JSON" > "$tmp"
    if jq empty "$tmp" 2>/dev/null && ! cmp -s "$tmp" "$SHELL_JSON"; then
      backup "$SHELL_JSON"
      cat "$tmp" > "$SHELL_JSON"
      echo "added the VPN module to the status bar (previous version backed up as .bak.<timestamp>)"
    else
      echo "status bar already up to date, no changes"
    fi
    rm -f "$tmp"
  fi
fi

echo
echo "Installed. Try:"
echo "  $CMD list"
echo "  press the Omarchy menu key → VPN (or click the padlock in the bar)"
[[ -r "$CONFIG_FILE" ]] ||
  echo "  cp $ROOT/config.example $CONFIG_FILE   # to re-theme icons and labels"
