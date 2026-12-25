# PORTING_GUIDE.md — Client Version Support Tiers & Porting Guide

## 1. Support Tiers

| Client / Version | Interface TOC | Support Tier | Notes |
|---|---|---|---|
| **WoW 5.4.8 (Mists of Pandaria, build 18414)** | `50400` | **Implemented — Awaiting In-Game Verification** | Primary MVP target. All APIs verified against stock 5.4.8 FrameXML source and live-verified build 18414 rules; mocked Lua 5.1 tests pass; live Stormstout client test pending maintainer execution. |
| **WoW 3.3.5a (WotLK)** | `30300` | **Research-Only** | Requires adapter swap for `GetNumPartyMembers`/`GetNumRaidMembers` (no `GetNumGroupMembers`) and 8-arg `CLEU` (no `hideCaster` or `*RaidFlags`). |
| **WoW 4.3.4 (Cataclysm)** | `40300` | **Research-Only** | Requires adapter swap for `GetNumPartyMembers`/`GetNumRaidMembers`; 11-arg `CLEU` matches 5.4.8. |
| **WoW 2.4.3 (TBC)** | `20400` | **Research-Only** | 8-arg `CLEU`, legacy group APIs, legacy AH. |
| **WoW 1.12.1 (Vanilla)** | `11200` | **Unsupported** | Uses **Lua 5.0** (not Lua 5.1) and has no `COMBAT_LOG_EVENT_UNFILTERED`. |
| **WoW MoP Classic (`5.5.0+`) / Classic Era (`1.13+`)** | `50500+` / `11302+` | **Research-Only** | Modern engine: requires `C_Timer`, `CombatLogGetCurrentEventInfo()`, `C_FriendList` (hardware-event protected `SendWho`), `C_GuildInfo.GuildRoster`, `C_AuctionHouse` (MoP Classic), and `BackdropTemplate`. **Not API-compatible with 5.4.8.** |
| **WoW Retail (`10.x`–`12.0+`)** | `100000`–`120000` | **Unsupported** | Hardware-event `SendWho`; Patch 12.0.0 restricts/removes `COMBAT_LOG_EVENT_UNFILTERED` for addons. |

---

## 2. How to Port to Another Lua 5.1 Client
Because `Core/`, `Storage/`, `Census/`, `Collectors/`, and `Analysis/` contain zero direct WoW API calls:
1. Create a new adapter under `Compatibility/Adapter<Version>.lua` implementing the same interface as `Adapter548.lua` (`GetClientInfo`, `DetectCapabilities`, `GetEpochTime`, `GetMonotonicTime`, `GetRealmKey`, `GetZoneName`, `Print`, `ScheduleAfter`, `ScheduleRepeating`, `CancelTimer`).
2. Update UI backdrop/options helpers in `UI/Dashboard.lua` if targeting `BackdropTemplate` (9.0+/modern Classic).
3. Add a version-specific mock in `tests/mocks/` and run `python tests/run_tests.py`.
4. Never mark a port as **Verified in-game** until tested on a live target client.
