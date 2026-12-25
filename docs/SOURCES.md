# SOURCES.md — Verified Primary & Secondary Source Registry

Every technical, historical, policy, and statistical claim in this repository is traced to a verified source below. Zero sources are fabricated; where direct verification was blocked (e.g., outbound HTTP 403 or Discord-gated policies), that limitation is recorded explicitly.

**Date Accessed (all web/local checks):** `2026-12-25`

---

## 1. WoW 5.4.8 Client & API Sources

| ID | Source | URL / Path | Source Type | Client / Version | Evidence Provided | Limitations | Confidence | Experimental Status |
|---|---|---|---|---|---|---|---|---|
| S-01 | Stock WoW 5.4.8 Blizzard FrameXML Source (`wow-548-addon-dev` bundle) | Local skill bundle: `wow-548-addon-dev/source/` & `scripts/lookup.py` | Primary (client UI source) | WoW 5.4.8 (build 18414, Interface `50400`, Lua 5.1) | Exact call-site signatures for `SendWho`, `SetWhoToUI`, `GetNumWhoResults`, `GetWhoInfo`, `MAX_WHOS_FROM_SERVER = 50`, `WHO_TAG_*`, `GuildRoster`, `GetNumGuildMembers`, `GetGuildRosterInfo`, `QueryAuctionItems`, `GetAuctionItemInfo`, `COMBAT_LOG_EVENT_UNFILTERED`, `GetNumGroupMembers`, `IsInGroup`, `IsInRaid`, `GROUP_ROSTER_UPDATE`, `InterfaceOptions_AddCategory`, and absence of `C_Timer`. | Client source cannot verify private-server-side throttling, custom patches, or modified `/who` caps. | High | Verified against source; pending in-game test |
| S-02 | Live 5.4.8 Build 18414 Verified Rules (`wow-548-addon-dev/scripts/rules.py`) | Local skill bundle: `wow-548-addon-dev/scripts/rules.py` | Primary (live-verified client dump) | WoW 5.4.8 (build 18414) | Confirms presence of globals/events not called by Blizzard UI (`UnitIsAFK`, `UnitIsDND`, `GetBuildInfo`, `UPDATE_MOUSEOVER_UNIT`), 18-char hex GUIDs, and 5.4.8 combat-locked CVars. | Client-side only; does not cover Stormstout server-side behavior. | High | Verified on stock 5.4.8; pending Stormstout test |
| S-03 | Warcraft Wiki — `SendWho`, `WHO_LIST_UPDATE`, `MACRO_who` | `https://warcraft.wiki.gg/wiki/API_C_FriendList.SendWho`, `https://warcraft.wiki.gg/wiki/WHO_LIST_UPDATE`, `https://warcraft.wiki.gg/wiki/MACRO_who` | Secondary (community API wiki) | 1.12.1–Retail / Classic | `/who` query syntax (`z-`, `c-`, `r-`, `g-`, `n-`), 49/50 cap, ~5s throttle, and Sep 2019 hardware-event restriction (Patch 8.2.5 / Classic 1.13.2). | Community-maintained; cross-checked against S-01 for 5.4.8 accuracy. | High | Reference |
| S-04 | Wowpedia API Archive & Blizzard Patch History | `https://wowpedia.fandom.com` (API pages for `COMBAT_LOG_EVENT`, `C_Timer.After`, `C_AuctionHouse`, `C_GuildInfo`, `GetNumGroupMembers`, `TOC format`) | Secondary (archived API reference) | 1.12.1–12.0.0 | Cross-version API boundary dates: Lua 5.1 (2.0.1), `CLEU` (2.4.0), `hideCaster` (4.1.0), `*RaidFlags` (4.2.0), `GetNumGroupMembers` (5.0.4), `C_Timer` (6.0.2), `CombatLogGetCurrentEventInfo` (8.0.1), `C_AuctionHouse` (8.3.0), MoP Classic (`50500`) modern engine. | Minor deprecation dates for legacy aliases vary across sub-patches. | High | Reference |

---

## 2. Emulator & Server-Side Automation Sources

| ID | Source | URL | Source Type | Client / Version | Evidence Provided | Limitations | Confidence | Experimental Status |
|---|---|---|---|---|---|---|---|---|
| S-05 | ProjectSkyfire `SkyFire_548` | `https://github.com/ProjectSkyfire/SkyFire_548` | Primary (open-source C++ emulator) | WoW 5.4.8 (build 18414) | `WorldSession::HandleWhoOpcode` in `src/server/game/Handlers/MiscHandler.cpp`; standard 5.4.8 server-side `/who` handling and display cap. | Whitemane's exact server core is closed-source; SkyFire represents standard 5.4.8 emulator architecture. | High | Reference |
| S-06 | TrinityCore | `https://github.com/TrinityCore/TrinityCore` | Primary (open-source C++ emulator) | Multi-branch (3.3.5a / master) | `HandleWhoOpcode`, `WhoListStorageMgr`, `ObjectAccessor::GetPlayers()`, `WorldSession` vs. in-world `Player` distinction. | Closed-source private servers may customize these handlers. | High | Reference |
| S-07 | AzerothCore | `https://github.com/azerothcore/azerothcore-wotlk` | Primary (open-source C++ emulator) | 3.3.5a | `HandleWhoOpcode`, `AllowTwoSide.WhoList` config, standard MaNGOS/TC lineage. | 3.3.5a codebase; architectural patterns generalize to 5.4.8 forks. | High | Reference |
| S-08 | `mod-playerbots` & `cmangos/playerbots` | `https://github.com/mod-playerbots/mod-playerbots`, `https://github.com/cmangos/playerbots` | Primary (open-source server AI bots) | 1.12–3.3.5a | Demonstrates full pseudo-`Player` bots appearing in `/who`, zones, combat log, guilds, chat, and AH (`ahbot`). | Public repos target 1.12–3.3.5a; any 5.4.8 deployment would be a custom port. | High | Reference |
| S-09 | `Trinity-Bots` & `azerothcore-wotlk-with-NPCBots` | `https://github.com/trickerer/Trinity-Bots`, `https://github.com/trickerer/azerothcore-wotlk-with-NPCBots` | Primary (open-source NPCBot companions) | 3.3.5a | Architectural contrast: NPC/Creature companions rather than autonomous `/who` player sessions. | 3.3.5a codebase. | High | Reference |

---

## 3. Whitemane, Stormstout & External Cross-Validation Sources

| ID | Source | URL | Source Type | Client / Version | Evidence Provided | Limitations | Confidence | Experimental Status |
|---|---|---|---|---|---|---|---|---|
| S-10 | Whitemane Official Portal | `https://whitemane.gg/en` | Primary (server-operated) | MoP 5.4.8 (Stormstout) | Official host for Whitemane / Stormstout. | Direct HTTP fetch blocked (`403 Forbidden`) in sandbox; sub-routes and live counters not directly scraped; **inside server trust boundary**. | Medium | Unverified directly |
| S-11 | Private Server Aggregators & Community Threads | `https://privateserverhub.com`, `https://realmlist.org`, `https://www.reddit.com/r/wowservers` | Secondary / Community | MoP 5.4.8 (Stormstout) | Stormstout mid-Dec 2026 launch context (Dec 12 vs Dec 19 discrepancy); anecdotal bot allegations against Whitemane; confirmation that no public indexed primary source for a Dec 25, 2026 "40% bots" claim was found. | Anecdotal; polarized community sentiment; no reproducible datasets. | Medium (context) / High (absence of public Dec 25 primary source) | Unverified allegations |
| S-12 | Skaldlogs | `https://skaldlogs.com` | Independent 3rd-party log parser | MoP 5.4.8 private servers | Independent combat-log upload platform supporting 5.4.8. | Voluntary-upload selection bias (raiders only); specific Stormstout volume not directly scraped. | Medium | Optional offline reference only |
| S-13 | Official WoW Trackers (Disambiguation Only) | `https://www.warcraftlogs.com`, `https://ironforge.pro`, `https://raider.io` | Independent 3rd-party (Blizzard realms only) | Official Classic / Retail | Confirms Blizzard has an official Classic realm also named "Whitemane"; these sites do NOT track `whitemane.gg`. | Out of scope for Stormstout; documented to prevent conflation. | High | Disambiguation |

---

## 4. Academic Bot-Detection & Statistical Literature

| ID | Citation | DOI / URL | Source Type | Evidence Provided | Limitations | Confidence | Experimental Status |
|---|---|---|---|---|---|---|---|
| S-14 | Gianvecchio, Wu, Xie & Wang (2009), *"Battle of Botcraft"*, ACM CCS 2009 | `https://doi.org/10.1145/1653662.1653694` | Peer-reviewed | Passive human observational proofs using WoW input/timing traces. | Requires input-level telemetry unavailable to a 5.4.8 Lua addon. | High | Theoretical foundation |
| S-15 | Pao, Chen & Chang (2010), *"Game Bot Detection via Avatar Trajectory Analysis"*, IEEE TCIAIG 2(3):162–175 | `https://doi.org/10.1109/TCIAIG.2010.2072506` | Peer-reviewed | Spatial trajectory geometry for bot detection. | Requires exact $(x, y, z)$ coordinates of other players, unavailable in WoW Lua sandbox. | High | Theoretical foundation |
| S-16 | Kang, Jeong, Mohaisen & Kim (2016), *"Multimodal Game Bot Detection"*, SpringerPlus 5:523 | `https://doi.org/10.1186/s40064-016-2122-8` | Peer-reviewed | Multimodal server-side features and false-positive risks of single-signal heuristics. | Server-side telemetry; client addon sees a tiny subset. | High | Theoretical foundation |
| S-17 | Schnabel (1938); Chapman (1951); Jolly (1965); Seber (1965); Chao (1987) | `10.2307/2304025`, `10.1093/biomet/52.1-2.225`, `10.1093/biomet/52.1-2.249`, `10.2307/2531532` | Peer-reviewed | Capture-recapture assumptions (closure, equal catchability, independence) and Chao's nonparametric lower bound under $M_h$. | Assumptions fail for truncated `/who` and convenience world sampling; Chao is a lower bound on observable characters only. | High | Methodology |
| S-18 | Elkan & Noto (2008); Blanchard, Lee & Scott (2010); Bekker & Davis (2020) | `10.1145/1401890.1401920`, `https://www.jmlr.org/papers/v11/blanchard10a.html`, `10.1007/s10994-020-05877-5` | Peer-reviewed | PU-learning SCAR and irreducibility requirements for class-prior identifiability. | Both SCAR and irreducibility fail in client-side WoW observation. | High | Methodology |
| S-19 | Goodman (1974); Allman, Matias & Rhodes (2009) | `10.1093/biomet/61.2.215`, `10.1214/09-AOS689` | Peer-reviewed | Latent-class model identifiability and local-independence requirement. | Correlated WoW heuristics break local independence. | High | Methodology |
| S-20 | Manski (1990), *"Nonparametric Bounds on Treatment Effects"*, AER 80(2):319–323 | `https://www.jstor.org/stable/2006610` | Peer-reviewed | Nonparametric partial-identification (worst-case) bounds preserving missing/unknown units. | Applies to observed sample; does not solve non-probability selection bias or label error. | High | Methodology |
| S-21 | Künsch (1989); Politis & Romano (1994); Meng (2018) | `10.1214/aos/1176347265`, `10.1080/01621459.1994.10476870`, `10.1214/18-AOAS1161SF` | Peer-reviewed | Block/stationary bootstrap under temporal dependence; Big Data Paradox under non-probability sampling. | Resampling cannot correct selection bias; naive bootstrap CIs collapse around biased values. | High | Methodology |
