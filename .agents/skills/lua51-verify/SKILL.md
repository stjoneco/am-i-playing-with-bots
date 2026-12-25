---
name: lua51-verify
description: Verify Lua 5.1 syntax, WoW 5.4.8 API compatibility, static diagnostics, unit/integration tests, and docs/STATE.json validity for AmIPlayingWithBots.
---

# Lua 5.1 & WoW 5.4.8 Verification Skill

Use this skill whenever editing Lua files under `AmIPlayingWithBots/` or `tests/`, or closing out a milestone.

## 1. Validate `docs/STATE.json`
```powershell
python -m json.tool docs/STATE.json > $null
```
Must exit 0 with valid JSON conforming to the project schema.

## 2. WoW 5.4.8 API, `.toc`, Taint & Lua 5.1 Static Checker
Run the bundled WoW 5.4.8 checker against the addon directory:
```powershell
python "C:\Users\marlon\.gemini\config\skills\wow-548-addon-dev\scripts\check_addon.py" AmIPlayingWithBots
```
- Fix every `ERROR`.
- Investigate every `WARN` using `lookup.py`:
  ```powershell
  python "C:\Users\marlon\.gemini\config\skills\wow-548-addon-dev\scripts\lookup.py" <SymbolName>
  ```
- Confirm zero Retail/Classic/3.3.5 API leaks (`C_Timer`, `C_FriendList`, `C_AuctionHouse`, `CombatLogGetCurrentEventInfo`, `BackdropTemplate`, `table.unpack`, `bit32`, `//`, `goto`).
- Scan `AmIPlayingWithBots/` for forbidden sandbox calls (`dofile`, `loadfile`, `io.`, `os.execute`, `os.remove`, `package.`).

## 3. LuaLS Diagnostics (WoW 5.4.8 Config)
Run `lua-language-server --check` using the shared WoW 5.4.8 config (never create a per-project `.luarc.json`):
```powershell
$tmp = Join-Path $env:TEMP "aipwb-luals-check"
New-Item -ItemType Directory -Force -Path $tmp | Out-Null
lua-language-server --check="AmIPlayingWithBots" --configpath="C:\Users\marlon\.gemini\config\skills\wow-548-addon-dev\wow-548.luarc.json" --checklevel=Warning --check_format=json --logpath="$tmp"
Get-Content (Join-Path $tmp "check.json")
```
An empty `{}` means zero diagnostics. Group any findings into syntax errors, `undefined-global` (verify against 5.4.8 `lookup.py` and `.toc` `SavedVariables`), and other warnings.

## 4. Lua 5.1 Unit & Integration Tests
- If `lua5.1` / `luajit` / `luacheck` / `busted` are installed locally, run:
  - `luacheck AmIPlayingWithBots tests` (configured for Lua 5.1)
  - `lua5.1 tests/run_all.lua` (or `busted tests/`)
- Note: Passing mocked tests outside WoW NEVER proves in-game compatibility. Keep `test_status.in_game` in `docs/STATE.json` as `"not_run"` or `"pending_maintainer"` until real 5.4.8 client results are supplied.
