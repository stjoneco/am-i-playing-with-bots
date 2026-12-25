# API_COMPATIBILITY.md — WoW 5.4.8 & Cross-Version API Matrix

**Primary Target:** World of Warcraft: Mists of Pandaria **5.4.8** (build `18414`, `## Interface: 50400`, **Lua 5.1**)

All 5.4.8 APIs below were verified directly against stock 5.4.8 Blizzard FrameXML source (`wow-548-addon-dev/source/` via `lookup.py`) and live-verified build 18414 rules (`scripts/rules.py`). Server-side behaviors (throttling, caps, custom patches) are explicitly flagged as **Server-Dependent (Pending In-Game Test)**.

---

## 1. Cross-Version Compatibility Matrix

| Feature | 1.12.1 (`11200`) | 2.4.3 (`20400`) | 3.3.5a (`30300`) | 4.3.4 (`40300`) | **5.4.8 (`50400`) [TARGET]** | 6.x–7.x (`60000`–`70300`) | 8.x–9.x (`80000`–`90207`) | Classic Era (`11302+`) | MoP Classic (`50500+`) | Retail (`100000`–`120000`) |
|---|---|---|---|---|---|---|---|---|---|---|
| **Lua Runtime** | Lua 5.0 | Lua 5.1 | Lua 5.1 | Lua 5.1 | **Lua 5.1** | Lua 5.1 | Lua 5.1 | Lua 5.1 | Lua 5.1 | Lua 5.1 |
| **`/who` API** | Global `SendWho`, `GetWhoInfo` (tuple) | Global `SendWho`, `GetWhoInfo` (tuple) | Global `SendWho`, `GetWhoInfo` (tuple) | Global `SendWho`, `GetWhoInfo` (tuple) | **Global `SendWho`, `SetWhoToUI`, `GetNumWhoResults`, `GetWhoInfo` (tuple)** | Same globals | `C_FriendList.*` (`WhoInfo` table) | `C_FriendList.*` | `C_FriendList.*` (table) | `C_FriendList.*` (table) |
| **`SendWho` Hardware Event?** | No | No | No | No | **No (unprotected in 5.4.8 client)** | No | **Yes (from 8.2.5)** | **Yes (Sep 2019 / 1.13.2)** | **Yes** | **Yes** |
| **Combat Log** | Chat string parsing (no `CLEU`) | `CLEU` varargs (8 base args) | `CLEU` varargs (8 base args) | `CLEU` varargs (11 base args: `hideCaster` 4.1, `*RaidFlags` 4.2) | **`CLEU` varargs (11 base args directly in `OnEvent`)** | `CLEU` varargs (11 base args) | `CombatLogGetCurrentEventInfo()` (8.0.1+) | `CombatLogGetCurrentEventInfo()` | `CombatLogGetCurrentEventInfo()` | Restricted/removed in 12.0.0 |
| **Guild Roster** | Global `GuildRoster` | Global `GuildRoster` | Global `GuildRoster` | Global `GuildRoster` | **Global `GuildRoster()`, `GetNumGuildMembers()`, `GetGuildRosterInfo(i)`** | Same globals | `C_GuildInfo.GuildRoster()` (8.0.1+) | `C_GuildInfo.GuildRoster()` | `C_GuildInfo.GuildRoster()` | `C_GuildInfo.GuildRoster()` |
| **Auction House** | Legacy `QueryAuctionItems` (no `getAll`) | Legacy `QueryAuctionItems` | Legacy `QueryAuctionItems` (`getAll` 3.2+) | Legacy `QueryAuctionItems` | **Legacy `QueryAuctionItems`, `GetNumAuctionItems`, `GetAuctionItemInfo`, `CanSendAuctionQuery`** | Legacy `QueryAuctionItems` | `C_AuctionHouse` (8.3.0+) | Legacy `QueryAuctionItems` | `C_AuctionHouse` | `C_AuctionHouse` |
| **Group Roster** | `GetNumPartyMembers` / `GetNumRaidMembers` | Same | Same | Same | **`IsInGroup`, `IsInRaid`, `GetNumGroupMembers`, `GetNumSubgroupMembers`, `GROUP_ROSTER_UPDATE`** (5.0.4+) | Same | Same | Same | Same | Same |
| **Timers** | `OnUpdate` | `OnUpdate` | `OnUpdate` | `OnUpdate` | **`OnUpdate` frame only (NO `C_Timer`)** | `C_Timer.After` (6.0.2+) | `C_Timer.After` | `C_Timer.After` | `C_Timer.After` | `C_Timer.After` |
| **UI Backdrops / Options** | `SetBackdrop` / custom | `SetBackdrop` / `InterfaceOptions_AddCategory` | Same | Same | **Plain frame `:SetBackdrop`, `InterfaceOptions_AddCategory`** | Same | `BackdropTemplate` (9.0+) | `BackdropTemplate` (modern) | `BackdropTemplate` + `Settings` | `BackdropTemplate` + `Settings` |

> **Critical Portability Finding:** Original **5.4.8 (`50400`)** and **MoP Classic (`50500`)** are **NOT API-compatible** despite sharing the MoP expansion. All WoW calls must be isolated behind a thin `Compatibility/` adapter layer (`Adapter548.lua`) so future ports swap only the adapter while keeping `Core/`, `Census/`, `Storage/`, and `Analysis/` pure Lua 5.1.

---

## 2. Verified WoW 5.4.8 APIs & Exact Signatures

### 2.1 `/who` Census APIs (Policy-Gated — Disabled by Default)
| Symbol | Verified 5.4.8 Signature / Value | Protected / Hardware Event | Throttling & Server Dependency |
|---|---|---|---|
| `SendWho(filter)` | `SendWho(msg)` (`FrameXML/ChatFrame.lua:1989`, `FriendsFrame.lua:1184`) | Unprotected in 5.4.8 client | ~3–5s server cooldown; use ≥ 5–10s conservative interval. **Server-dependent** on Stormstout. |
| `SetWhoToUI(flag)` | `SetWhoToUI(1)` / `SetWhoToUI(0)` (`FriendsFrame.xml:1926-1932`) | Unprotected | Routes `SMSG_WHO` to UI buffer instead of chat. |
| `GetNumWhoResults()` | `local numWhos, totalCount = GetNumWhoResults()` (`FriendsFrame.lua:817`) | Unprotected | `MAX_WHOS_FROM_SERVER = 50` (`FriendsFrame.lua:13`); cores often cap at 49. |
| `GetWhoInfo(index)` | `name, guild, level, race, class, zone, classFileName = GetWhoInfo(whoIndex)` (`FriendsFrame.lua:838`) | Unprotected | Returns 7-tuple (NOT a table). |
| `WHO_LIST_UPDATE` | Event (`FriendsFrame.lua:202, 981`) | N/A | Async server response; must handle timeouts and out-of-order/dropped replies. |
| `WHO_TAG_*` | `WHO_TAG_EXACT = "x-"`, `WHO_TAG_ZONE = "z-"`, `WHO_TAG_CLASS = "c-"`, `WHO_TAG_RACE = "r-"`, `WHO_TAG_GUILD = "g-"` (`GlobalStrings.lua`) | N/A | Filter token support depends on server `HandleWhoOpcode`. |

### 2.2 Passive Observation APIs (Default Mode)
| Signal Family | Verified 5.4.8 APIs & Events | Exact 5.4.8 Signature / Notes | Observability Scope |
|---|---|---|---|
| **Combat Log** | `COMBAT_LOG_EVENT_UNFILTERED` | 11 base `OnEvent` varargs: `timestamp, subevent, hideCaster, sourceGUID, sourceName, sourceFlags, sourceRaidFlags, destGUID, destName, destFlags, destRaidFlags`. GUIDs are 18-char hex (`0x...`). | **Local range only** (nearby combat events). Zero server requests. |
| **Public Chat** | `CHAT_MSG_CHANNEL`, `CHAT_MSG_SAY`, `CHAT_MSG_YELL`, `CHAT_MSG_TRADE` (via channel), `GetChannelList()` | Passive event listener. We collect **aggregate metrics only** (message counts, unique pseudonymized speakers, length/entropy statistics)—**never raw chat logs** by default. | **Channel/zone scope** (only channels the player joined; never private whispers). |
| **World Encounters** | `UPDATE_MOUSEOVER_UNIT`, `PLAYER_TARGET_CHANGED`, `UnitGUID`, `UnitIsPlayer`, `UnitClass`, `UnitLevel`, `UnitRace`, `UnitFactionGroup`, `UnitIsAFK`, `UnitIsDND`, `GetGuildInfo` | Passive unit inspection of player's natural target/mouseover. **Strictly NO `NotifyInspect` loops.** | **Local convenience sample** (strictly wherever the user travels and hovers/targets). |
| **Guild Roster** | `GUILD_ROSTER_UPDATE`, `IsInGuild()`, `GetNumGuildMembers()`, `GetGuildRosterInfo(i)` | Passive listener on natural `GUILD_ROSTER_UPDATE` (no aggressive `GuildRoster()` polling). `GetNumGuildMembers()` returns `totalMembers, onlineMembers, onlineAndMobileMembers`. | **Single-guild scope** (user's own guild only). |
| **Group / BG / Instance** | `GROUP_ROSTER_UPDATE`, `IsInGroup()`, `IsInRaid()`, `GetNumGroupMembers()`, `GetNumSubgroupMembers()`, `UPDATE_BATTLEFIELD_SCORE`, `GetNumBattlefieldScores()`, `GetBattlefieldScore(i)`, `GetInstanceInfo()`, `GetLFGMode()` | Passive observation when user is in a group, dungeon, raid, or battleground. | **Instance/group scope** (only activities the user joins). |
| **Auction House** | `AUCTION_HOUSE_SHOW`, `AUCTION_ITEM_LIST_UPDATE`, `GetNumAuctionItems("list")`, `GetAuctionItemInfo("list", i)` | Passive listener when the user naturally browses the AH (no automated `QueryAuctionItems` scanning loops by default). `GetAuctionItemInfo` returns 18 values (`owner` at #14, `ownerFullName` at #15). | **Faction AH snapshot** (only when user opens/browses AH). |
| **Client / Context** | `GetBuildInfo()`, `GetRealmName()`, `GetZoneText()`, `GetRealZoneText()`, `GetSubZoneText()`, `GetTime()`, `time()`, `date()`, `GetNetStats()`, `IsAddOnLoaded()` | `GetBuildInfo` verified on live 5.4.8 build 18414. Used for build/feature detection, timestamps, and network-latency context. | **Client-local**. |

### 2.3 Explicitly Excluded / Prohibited APIs
- `NotifyInspect` / `CanInspect` (prohibited for automated remote inspection).
- `SendChatMessage` / `InviteUnit` / `GuildInvite` / `AddFriend` (prohibited: no automated whispers, invites, friend requests, or player challenges).
- `C_Timer`, `C_FriendList`, `C_AuctionHouse`, `C_GuildInfo`, `CombatLogGetCurrentEventInfo`, `BackdropTemplate`, `Settings.RegisterAddOnCategory`, `SOUNDKIT` (do not exist in stock 5.4.8).
- Lua 5.2+ features: `table.unpack`, `table.pack`, `bit32`, `//`, `goto`, `::label::`, `load(str)` (use `unpack`, `bit.*`, `math.floor`, `loadstring`).

---

## 3. Portability & Adapter Strategy
All WoW API calls live in `AmIPlayingWithBots/Compatibility/Adapter548.lua` (selected at load time via `GetBuildInfo()`). The analytical core (`Core/`, `Census/Scheduler.lua`, `Storage/`, `Analysis/`) depends **only** on standard Lua 5.1 + injected adapter callbacks (clock, hash/pseudonymizer, event bus, optional `/who` transport), allowing 100% standalone unit and integration testing outside WoW.
