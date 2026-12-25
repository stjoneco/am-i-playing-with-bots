# RESEARCH.md — Phase I Research & Feasibility Findings

**Date:** 2026-12-25  
**Target Client:** World of Warcraft: Mists of Pandaria **5.4.8** (build `18414`, Interface `50400`, Lua 5.1)  
**Initial Test Realm:** Whitemane — Stormstout (`https://whitemane.gg/en`)

---

## 1. Executive Summary & Feasibility Verdict

**Core Finding:** A client-side WoW 5.4.8 Lua addon **can** measure observable local and realm-visible activity (passive world/chat/guild/combat/AH signals and, if server policy permits, rate-limited `/who` snapshots with explicit truncation tracking). It **cannot** establish a calibrated, statistically defensible point estimate of "% human players" or "% bots" on a realm.

| Evidence Category | What a 5.4.8 Client Addon Can Do | What It Cannot Prove |
|---|---|---|
| **Reliably Measurable (Observation)** | Unique visible same-faction `/who` characters within a time window (`W`), capped/unresolved partition counts, local passive encounters (`V`: combat log, target/mouseover, party/raid/BG, guild roster, public chat activity, AH snapshots), and local session duration / circadian activity curves. | Total concurrent server population (when `/who` is capped, throttled, faction-split, or server-modified), unique human accounts (multiboxing/alts), or ground-truth human vs. bot identity. |
| **Estimable Only Under Explicit, Unverifiable Assumptions** | Lower bounds on observable unique characters (Chao 1987) under imperfect world sampling; Manski (1990) worst-case partial-identification bands on the *observed sample* (preserving `Unknown`). | Calibrated population-wide human/bot percentages (violates SCAR, irreducibility, local independence, and probability sampling). |
| **Requires External / Independent Data** | Comparing optional user-recorded website counts (`C`) or voluntary raid log uploads (`skaldlogs.com`) in an offline tool (never auto-fetched by the addon). | True server-side population, because `whitemane.gg` counters/armories sit inside the server's own trust boundary. |
| **Never Provable Client-Side** | — | Proof that a specific character is a bot, proof that server-side AI playerbots are absent, or proof of a specific server-wide bot percentage (e.g., "40% bots"). |

---

## 2. Provenance of the December 25, 2026 Stormstout "40% Bots" Allegation

### 2.1 Realm Context
- **Whitemane** (`https://whitemane.gg/en`) operates **Stormstout**, a progressive *Mists of Pandaria* 5.4.8 private realm launched in **mid-December 2026** (secondary aggregators cite December 12, 2026, with one aggregator citing December 19, 2026; exact official timestamp could not be primary-source verified because direct HTTP access to `whitemane.gg` was blocked in our research sandbox).
- **Status (2026-12-25):** Live, following a high-turnout launch with reported queues and stability issues.

### 2.2 Verification of the December 25, 2026 "40% Bots" Claim
- **Observation:** Targeted web searches across Reddit (`r/wowservers`), YouTube, and general web indices on **2026-12-25** returned **zero independently verifiable primary sources** for a specific December 25, 2026 "40% bots" claim on Stormstout.
- **Broader Context:** Recurring anecdotal allegations accusing Whitemane ("Botmane") of population inflation or server-side bots *do* exist on `r/wowservers` across prior realms and the Stormstout launch, citing perceived mismatches between website counters and in-game hub activity, repetitive NPC-like movement, or mismatched gear/achievements. However, **no reproducible census dataset, methodology, or audited proof** accompanies these posts.
- **Conclusion:** The December 25, 2026 "40% bots" claim must be treated strictly as an **unverified hypothesis** (likely originating in non-indexed channels such as Discord, in-game chat, or streams, or unsubstantiated hearsay).

### 2.3 Whitemane Server Policies & `/who` Census Risk
- Whitemane does **not** publicly index standalone Terms of Service, Server Rules, or Addon Policies on `whitemane.gg`; rules are managed primarily in Whitemane's Discord server and/or behind account login.
- **Policy status for `/who` census addons:** **Unaddressed / Ambiguous** on the public web.
- **Consequence (Gate B):** Active `/who` census collection **must remain disabled by default**, require explicit manual user confirmation, use conservative rate-limiting (≥ 5–10s per query), offer immediate pause/stop controls, and advise users to confirm Whitemane's current Discord rules before enabling active queries. We will never claim the addon is ban-proof.

---

## 3. Population Inflation & Automation Taxonomy

### (A) Website / Server-Info Counter Inflation vs. Ordinary Counting Differences
- **Benign counting differences** that naturally make a website counter (`C`) higher than a client `/who` scan (`W`):
  1. **Faction scope:** Standard `/who` only returns the querying player's faction unless the server sets `AllowTwoSide.WhoList = 1`. Websites sum Alliance + Horde (and sometimes multiple realms).
  2. **Session vs. in-world character:** Emulators track `WorldSession` connections (including character-select screen and disconnecting sockets) separately from in-world `Player` entities returned by `/who`.
  3. **Caching & rolling windows:** Web portals typically cache counts (5–15 min) or query `characters.online = 1` (which can overcount after ungraceful crashes).
  4. **Hidden GMs:** Game Masters are excluded from `/who`.
- **Deliberate inflation techniques:** Multiplicative scaling, off-peak static floors, counting server-side bots in web totals, or nerfing `/who` (long cooldowns, reduced caps, randomized subsets).
- **Epistemic limit:** A gap between `C` and `W` alone never proves deliberate inflation without controlling for faction split, caching windows, and `/who` truncation.

### (B) Phantom `/who` Entries in WoW Emulators
- In MaNGOS / TrinityCore / AzerothCore / **SkyFire 5.4.8** (`src/server/game/Handlers/MiscHandler.cpp`, `WorldSession::HandleWhoOpcode`), the server processes `CMSG_WHO` and serializes matching entries into `SMSG_WHO` up to the display cap (typically 49–50).
- Known emulator patches hook `HandleWhoOpcode` to append fabricated rows from a custom table (e.g., `characters_fake`) when `displaycount < 49`.
- **Client-side observability:** Phantom entries exist *only* in `SMSG_WHO`; they have no in-world `Player` object and never emit `COMBAT_LOG_EVENT_UNFILTERED`. However, failing to see a character in-world does not prove they are phantom (they may be instanced, phased, AFK, or in another zone).

### (C) Server-Side AI: Playerbots vs. NPCBots
- **Playerbots** (`mod-playerbots`, `cmangos/playerbots`, or custom 5.4.8 ports): Instantiate real `Player` entities and simulated sessions. They appear in `/who`, physically spawn in zones, emit genuine player-GUID combat log events, join guilds, use the Auction House (`ahbot`), and can even emit scripted chat replies.
- **NPCBots** (`Trinity-Bots`, `azerothcore-wotlk-with-NPCBots`): Creature/NPC companions rather than autonomous player sessions; typically do not appear as normal players in `/who`.
- **Implication:** Sophisticated server-side Playerbots can mimic almost every passive signal visible to a 5.4.8 Lua addon.

### (D) Third-Party Client-Side Bots
- Academic studies (Gianvecchio et al. 2009; Pao et al. 2010; Kang et al. 2016) detect bots using server-side or client-hooked telemetry: exact $(x, y, z)$ avatar trajectories, turning-angle distributions, millisecond input timing, full trade/mail graphs, and memory inspection.
- **WoW 5.4.8 Lua Sandbox Limit:** An unprivileged Lua addon **cannot** read arbitrary strangers' world coordinates (`GetPlayerMapPosition` only works for self/party/raid), cannot inspect input events, cannot read memory, and cannot observe third-party trades/mail/whispers.

### (E) Legitimate Behaviors Causing False Positives
Single-signal or heuristic bot detectors systematically misclassify legitimate players:
1. **AFK players** parked in cities for hours.
2. **Bank alts** (level 1–10, unguilded/personal guild, high AH/mail usage, zero leveling).
3. **AH traders ("goblins")** using legitimate addons (TSM, Auctionator) with rapid cancel/repost cycles.
4. **Solo / quiet / non-English-speaking players** who never speak in public chat and ignore whispers.
5. **Roleplayers (RPers)** stationary in hubs/inns without combat or leveling.
6. **Multiboxers** with correlated login times and synchronized actions.
7. **Unusual schedules / international timezones** active during server off-peak hours.
8. **Accessibility & assistive-hardware users** with regular macro/input timing.
9. **Repetitive legitimate farmers** grinding herbs/ore/mobs/dungeons for long sessions.
10. **Queued / disconnecting / instanced players** sitting in BG/LFR/arena queues.

---

## 4. Historical `CensusPlus` Mechanics (WoW 5.4.8)

- **Client API (5.4.8 verified):** `SendWho(query)` is **unprotected** in stock 5.4.8 (hardware-event protection was added later in September 2019: Retail 8.2.5 & Classic 1.13.2). `SetWhoToUI(1)` routes results to the UI buffer (`WHO_LIST_UPDATE`), read via `GetNumWhoResults()` and `GetWhoInfo(i)`. Client FrameXML defines `MAX_WHOS_FROM_SERVER = 50`; stock TrinityCore/SkyFire cores cap at 49.
- **Failure Modes:**
  1. **Truncation at 49/50:** High-pop strata require recursive subdivision (level → class → race → zone → name prefix). Even atomic leaves can exceed 49 on crowded realms.
  2. **Player turnover:** At ≥ 5s per query, 100–300 queries take 8–25+ minutes. Deduplicated names reflect *unique characters over the scan window*, not instantaneous concurrency.
  3. **Mid-scan state transitions:** Players leveling up or changing zones mid-scan can be missed or double-queried.
  4. **Private server modifications:** Cores may enforce stricter cooldowns, lower caps, break filter tokens (`z-`, `c-`, `r-`), or return randomized subsets.

---

## 5. External Cross-Validation Audit

- **Critical Disambiguation:** Blizzard's official Classic NA PvP realm is also named **Whitemane**. Warcraft Logs, Ironforge.pro, Raider.IO, Classic WoW Armory, and AtlasForge track **Blizzard's official realm only** and must never be conflated with `whitemane.gg`.
- **Whitemane Portal (`whitemane.gg`) & Discord:** Server-operated — **same trust boundary** as server administration.
- **Public Whitemane API:** None verified on the public web.
- **Skaldlogs (`https://skaldlogs.com`):** Independent 3rd-party MoP 5.4.8 combat log parser. Subject to heavy voluntary-upload selection bias; useful *only* as an offline lower-bound sanity check on endgame raiding characters, never for total population or bot share.
- **UwU Logs (`https://uwu-logs.xyz`):** Primarily WotLK 3.3.5a; not applicable to 5.4.8 Stormstout.
- **Addon Boundary:** The addon makes **zero HTTP calls**. Any cross-check with external data belongs in a separate, optional offline script.
