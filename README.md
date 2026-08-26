# omarchy-vpn

把所有 VPN 收到 [Omarchy](https://omarchy.org/) 的選單和狀態列裡管理 —— 公司的
vpnc / OpenVPN / OpenConnect，跟自己的 WireGuard 通通在同一個地方。

底層完全交給 NetworkManager，這個專案只做三件事：包一層好用的 CLI、產生選單項目、
提供狀態列模組。

```
󰛳 VPN
  󰣀 astra-vpn      vpnc
  󰌾 Taipei VPN     WireGuard   ✓
  󰌾 Taoyuan VPN    WireGuard
  󰍁 中斷全部
   連線日誌
```

## 為什麼需要它

* **一次只連一條。** 兩條 `AllowedIPs = 0.0.0.0/0` 的 tunnel 同時開著會互搶預設路由，
  連線前會先把其它條切掉。
* **匯入設定不會把你踢下線。** `nmcli connection import` 預設 `autoconnect=yes`，
  匯入當下就會把 tunnel 拉起來 —— 如果那台 peer 不通，你會立刻斷網。
  `omarchy-vpn import` 改用 `nmcli connection add ... autoconnect no` 再補上 peer，
  全程不啟用。
* **選單不用手維護。** `menu-sync` 直接讀 NetworkManager 現有的連線清單產生項目，
  連線中的那條會打勾。
* **WireGuard 不必裝 wireguard-tools。** NetworkManager 1.16+ 原生支援，
  kernel module 也是內建的。`wg(8)` 只有除錯時才會用到。

## 安裝

```bash
git clone <this repo> ~/Projects/omarchy-vpn
cd ~/Projects/omarchy-vpn
./install.sh
```

`install.sh` 會做這些事（可重複執行，被改到的檔案都先備份成 `.bak.<時間戳>`）：

| 動作 | 位置 |
|---|---|
| 連結指令 | `~/.local/bin/omarchy-vpn` → `bin/omarchy-vpn` |
| 產生選單區塊 | `~/.config/omarchy/extensions/omarchy-menu.jsonc` |
| 加上狀態列模組 | `~/.config/omarchy/shell.json` 的 `bar.layout.right` |

不想動狀態列就 `./install.sh --no-bar`。移除用 `./uninstall.sh`
（只清安裝痕跡，NetworkManager 裡的連線不會被刪）。

需要 `nmcli`、`jq`、`awk`；選單和狀態列的部分需要 Omarchy 的 shell。

## 用法

```bash
omarchy-vpn list                     # 列出所有 VPN（* = 連線中）
omarchy-vpn connect "Taipei VPN"     # 連線；已連線時再下一次＝中斷
omarchy-vpn disconnect               # 全部中斷
omarchy-vpn status                   # 印出連線中的那條；沒有的話 exit 1
omarchy-vpn log                      # 看 NetworkManager 的 VPN 日誌

omarchy-vpn import ~/wireguard-export.zip     # 匯入 WireGuard 設定
omarchy-vpn import --replace tokyo.conf       # 覆蓋同名連線
omarchy-vpn menu-sync                         # 匯入或改名後重建選單
```

`import` 吃 `wg-quick` 格式的 `.conf`，也可以直接餵一包 `.zip`。連線名稱取自檔名
（`Taipei VPN.conf` → `Taipei VPN`），介面名稱是 `wg-<slug>`（Linux 上限 15 字元）。
`[Interface]` 的 PrivateKey / Address / DNS / MTU / ListenPort 跟 `[Peer]` 的
PublicKey / PresharedKey / AllowedIPs / Endpoint / PersistentKeepalive 都會帶過去，
IPv4 / IPv6 雙棧與多個 `[Peer]` 也支援。

## 運作方式

* 連線清單就是 `nmcli -t -f TYPE,NAME connection show` 裡型別為 `vpn` 或
  `wireguard` 的項目 —— 這個工具沒有自己的設定檔，NetworkManager 就是唯一的事實來源。
* 選單項目寫在 `omarchy-menu.jsonc` 的標記區塊之間，`menu-sync` 只會重寫那一段：

  ```jsonc
  // >>> omarchy-vpn:begin — 由 `omarchy-vpn menu-sync` 產生，勿手動編輯 >>>
  ...
  // <<< omarchy-vpn:end <<<
  ```

  項目的 `when` / `checked` 分別呼叫 `omarchy-vpn has` 與 `omarchy-vpn active`，
  所以連線被刪掉之後那一列會自己消失、連線中的那列會打勾。
  寫回去之前會先驗過 JSON，壞掉就整個中止、原檔不動。
* 狀態列模組是 `omarchy-vpn bar`，輸出 Waybar 風格的 JSON。左鍵開 VPN 選單、
  右鍵看日誌。已連線／未連線用不同字形（󰌾 / 󰍁），不是只靠顏色。
* 選單項目本來想用 Omarchy 的 `provider` 動態產生，但 provider 是寫死在 shell 的
  QML 裡的（只有 `fonts`、`power-profiles`、`apps`），使用者的 JSONC 沒辦法註冊，
  所以改成用 `menu-sync` 產生靜態項目。

## 已知限制

* 需要密碼的 VPN（例如 vpnc 的 Xauth）如果密碼沒存在 keyring 裡，連線會失敗；
  這時會自動開一個終端機跑 `nmcli --ask connection up`，讓你當場輸入、也看得到真正的錯誤。
* `menu-sync` 只認得單行寫法的選單項目（`"id": {...},`），跨行手寫的項目不會被動到，
  但也不在補逗號的處理範圍內。
* 連線改名之後要再跑一次 `menu-sync`。

## License

MIT
