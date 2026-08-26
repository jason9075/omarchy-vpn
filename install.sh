#!/usr/bin/env bash
# 安裝 omarchy-vpn：連結指令、加進 Omarchy 選單、掛上狀態列模組。
# 可重複執行；每個會被改到的設定檔都會先備份成 .bak.<時間戳>。
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
BIN_DIR="${BIN_DIR:-$HOME/.local/bin}"
SHELL_JSON="${SHELL_JSON:-$HOME/.config/omarchy/shell.json}"
MENU_FILE="${MENU_FILE:-$HOME/.config/omarchy/extensions/omarchy-menu.jsonc}"
WITH_BAR=yes

while [[ $# -gt 0 ]]; do
  case "$1" in
    --no-bar) WITH_BAR=no; shift ;;
    -h | --help) sed -n '2,4p' "$0"; echo; echo "選項：--no-bar（不要動狀態列）"; exit 0 ;;
    *) echo "未知的選項：$1" >&2; exit 1 ;;
  esac
done

for dep in nmcli jq awk; do
  command -v "$dep" >/dev/null 2>&1 || { echo "缺少相依指令：$dep" >&2; exit 1; }
done

backup() { [[ -f "$1" ]] && cp "$1" "$1.bak.$(date +%s)"; }

# 1) 指令連結 ------------------------------------------------------------
mkdir -p "$BIN_DIR"
target="$BIN_DIR/omarchy-vpn"
if [[ -e "$target" && ! -L "$target" ]]; then
  echo "$target 已存在而且不是符號連結，請先自行處理" >&2
  exit 1
fi
ln -sfn "$ROOT/bin/omarchy-vpn" "$target"
echo "已連結 $target → $ROOT/bin/omarchy-vpn"

case ":$PATH:" in
  *":$BIN_DIR:"*) ;;
  *) echo "提醒：$BIN_DIR 不在 PATH 裡，選單與狀態列不受影響，但終端機要打全路徑" ;;
esac

# 選單／狀態列裡用 ~ 開頭的寫法（Omarchy 的設定支援 ~ 展開）
CMD="$target"
[[ "$target" == "$HOME/"* ]] && CMD="~${target#"$HOME"}"

# 2) 選單 ----------------------------------------------------------------
if grep -q 'bar/scripts/vpn-' "$MENU_FILE" 2>/dev/null; then
  echo "提醒：$MENU_FILE 裡還有指向 bar/scripts/vpn-* 的舊項目，記得手動刪掉"
fi
OMARCHY_VPN_CMD="$CMD" OMARCHY_VPN_MENU_FILE="$MENU_FILE" "$ROOT/bin/omarchy-vpn" menu-sync

# 3) 狀態列模組 ----------------------------------------------------------
if [[ "$WITH_BAR" == yes ]]; then
  if [[ ! -f "$SHELL_JSON" ]]; then
    echo "找不到 $SHELL_JSON，跳過狀態列設定"
  else
    module=$(jq -n --arg exec "$CMD bar" --arg log "$CMD log" '{
      id: "vpn", type: "command", exec: $exec, interval: 5, tooltip: "VPN",
      onClick: "omarchy menu summon vpn", onRightClick: $log
    }')
    tmp=$(mktemp)
    # 先把舊的 vpn 模組拿掉，再插在 omarchy.network 前面（沒有的話放最後）
    jq --argjson m "$module" '
      .bar.layout.right = (
        ((.bar.layout.right // []) | map(select(.id != "vpn"))) as $r
        | ($r | map(.id == "omarchy.network") | index(true)) as $i
        | if $i == null then $r + [$m] else $r[0:$i] + [$m] + $r[$i:] end
      )' "$SHELL_JSON" > "$tmp"
    if jq empty "$tmp" 2>/dev/null && ! cmp -s "$tmp" "$SHELL_JSON"; then
      backup "$SHELL_JSON"
      cat "$tmp" > "$SHELL_JSON"
      echo "已把 VPN 模組加進狀態列（舊檔備份為 .bak.<時間戳>）"
    else
      echo "狀態列已是最新，沒有變更"
    fi
    rm -f "$tmp"
  fi
fi

echo
echo "裝好了。試試看："
echo "  $CMD list"
echo "  按 Omarchy 選單鍵 → VPN（或直接點狀態列的鎖頭）"
