# CLAUDE.md

Guidance for Claude Code when working in this repository.

## What this is

`omarchy-vpn` surfaces NetworkManager's VPN connections in the
[Omarchy](https://omarchy.org/) menu and status bar. It is a single Bash script
plus an installer — no build step, no package manager, no test suite.

```
bin/omarchy-vpn   the entire tool (~500 lines of Bash)
install.sh        symlink the command, sync the menu, add the bar module
uninstall.sh      undo install.sh (never touches NetworkManager connections)
config.example    documented template for ~/.config/omarchy-vpn/config
```

Dependencies: `nmcli`, `jq`, `awk`. `unzip` only for `import` of a `.zip`.
`notify-send` and `xdg-terminal-exec` are used when present and skipped otherwise.

## Core invariants

Break these and the tool becomes dangerous rather than merely broken.

1. **Importing never activates.** `nmcli connection import` defaults to
   `autoconnect=yes`, which brings the tunnel up immediately and can drop the
   user offline if the peer is unreachable. `import_conf` therefore uses
   `nmcli connection add ... autoconnect no save yes` and then attaches the peers
   with `connection modify`. Never introduce `nmcli connection import`, and never
   drop `autoconnect no` from the `add` argument list.
2. **One tunnel at a time.** `cmd_connect` calls `vpn_down_all` before bringing a
   connection up, so two `AllowedIPs = 0.0.0.0/0` tunnels can't fight over the
   default route.
3. **NetworkManager is the only source of truth for connection state.** We keep no
   state file and no list of connections; everything is derived from
   `nmcli -t -f TYPE,NAME connection show`. The optional user config
   (`~/.config/omarchy-vpn/config`) holds presentation only — icons, labels,
   locations, bar settings — and must never cache or duplicate connection data.
4. **Never write an invalid menu file.** `cmd_menu_sync` builds into a temp file,
   strips JSONC comments, validates with `jq empty`, and only then backs up the
   original and replaces it. Any new write path must keep that order.
5. **Only rewrite our own menu block.** Everything between `BEGIN_MARK` and
   `END_MARK` in `omarchy-menu.jsonc` is ours; the rest of the user's file is
   theirs.

## User configuration

`~/.config/omarchy-vpn/config` (override the path with `OMARCHY_VPN_CONFIG`) is
sourced as Bash by all three scripts before any default is applied. Precedence is
**environment variable > config file > built-in default**.

* In `bin/omarchy-vpn`, defaults are applied with the `_default <var> <value>`
  helper rather than `${VAR:-default}` — the latter does **not** expand the
  `$'\U...'` escapes the icon defaults are written with, it yields the literal
  text `$'\U000f033e'`. Use `_default` for any new default that could contain an
  escape, and never revert those lines to plain parameter expansion.
* The installers capture `BIN_DIR`/`SHELL_JSON`/`MENU_FILE` from the environment
  into `_env_*` before sourcing, then restore them afterwards — that's what keeps
  environment above config.
* Adding a config key means: a `_default` call (or `${KEY:-…}` in the installers),
  a commented entry in `config.example` showing its default, and — if it changes
  what gets written — a mention in the README's Configuring section.
* `BAR_MODULE_ID` must stay in sync between `install.sh` and `uninstall.sh`, or
  uninstall leaves an orphaned bar module behind.
* `BAR_INTERVAL` is fed to `jq --argjson`, so `install.sh` validates it is an
  integer first; otherwise a typo produces a confusing jq parse error.

## Things that look like bugs but aren't

* `_conns` puts `NAME` last in `nmcli -t -f` and unescapes `\:` by hand — `nmcli`
  escapes colons inside values, so a name containing `:` would otherwise split
  wrong. Don't reorder those fields.
* `cmd_bar` must keep its JSON on the **last line** of stdout: Omarchy's
  `Util.parseModuleJson` only parses the final line.
* `_strip_jsonc` only strips whole-line `//` comments. An inline `//` could be part
  of a URL, so it is deliberately left alone.
* `_fix_commas` only touches single-line `"id": {...},` entries. Hand-written
  multi-line entries are intentionally out of scope.
* `_ifname_for` truncates the slug to 12 characters (`wg-` + 12 = 15), which is the
  Linux interface-name limit.
* `_ini_get` and `_peer_specs` split on the *first* `=`. Base64 keys can end in `=`,
  and that trailing `=` correctly stays in the value.
* Nerd Font glyphs are written as `$'\U000f....'` escapes rather than literal
  characters so copy-pasting the file can't mangle the encoding.
* `set -uo pipefail` in `bin/omarchy-vpn` — deliberately **no** `-e`, because many
  commands are probes whose non-zero exit is meaningful (`vpn_has`, `vpn_is_active`,
  `cmd_status`). The two installer scripts do use `set -euo pipefail`.

## Exit codes are an API

The menu's `when` and `checked` fields shell out to `omarchy-vpn has <name>` and
`omarchy-vpn active <name>`, and `vpn.disconnect`'s `when` runs
`omarchy-vpn status >/dev/null`. Those three subcommands must keep returning 0/1
based on state, not on whether they printed something.

## Conventions

* English throughout — comments, user-facing strings, docs.
* Two-space indent, `snake_case` functions. Internal helpers are `_`-prefixed;
  subcommand implementations are `cmd_<name>`.
* Interpolate into `jq` with `--arg` / `--argjson`, never by string concatenation.
  Build JSON strings with `_json_str`, shell words with `_sh_quote`.
* Any file the tool rewrites gets a `cp "$f" "$f.bak.$(date +%s)"` first, and every
  entry point is idempotent.
* Adding a subcommand means: a `cmd_*` function, a `case` arm at the bottom, and a
  line in `cmd_help`.

## Testing

There is no test suite; verify by hand:

```bash
bash -n bin/omarchy-vpn && bash -n install.sh && bash -n uninstall.sh
./bin/omarchy-vpn list
./bin/omarchy-vpn bar | jq .            # must be valid JSON on the last line
./bin/omarchy-vpn menu-sync --print     # inspect without writing anything
```

`menu-sync --print` is the safe way to check menu output — it writes nothing.
To exercise a full sync without touching the real config, point the env vars at a
scratch path:

```bash
OMARCHY_VPN_MENU_FILE=/tmp/menu.jsonc ./bin/omarchy-vpn menu-sync
```

`install.sh` and `uninstall.sh` honour `BIN_DIR`, `SHELL_JSON` and `MENU_FILE` for
the same reason, so a full install/uninstall cycle can be exercised against scratch
paths without touching the real desktop:

```bash
OMARCHY_VPN_CONFIG=/tmp/t/cfg BIN_DIR=/tmp/t/bin \
  SHELL_JSON=/tmp/t/shell.json MENU_FILE=/tmp/t/menu.jsonc ./install.sh
```

Use `OMARCHY_VPN_CONFIG=/nonexistent` to confirm behaviour with no user config.

**Public repo** — keep examples generic. No real connection names, employers, hosts
or paths under a specific `$HOME` in tracked files.

**Do not run `connect` / `disconnect` / `import` against the user's real
NetworkManager state without being asked to** — they change live networking and can
drop the machine offline.
