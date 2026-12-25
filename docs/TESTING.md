# TESTING.md — Manual In-Game Testing & Field Study Protocol (WoW 5.4.8)

> **Important:** Automated tests in `tests/` run against a mocked Lua 5.1 environment. Passing mocked tests **never** proves in-game compatibility. Follow this protocol on a real WoW 5.4.8 (build 18414) client to verify the addon and conduct reproducible field observations.

---

## 1. Step-by-Step Installation (No Programming Required)
1. Locate your World of Warcraft 5.4.8 installation folder (the folder containing `Wow.exe`).
2. Open `Interface` → `AddOns`.
3. Extract the release ZIP (`AmIPlayingWithBots-v0.1.0-alpha.1.zip`) directly into `Interface\AddOns\`.
4. Verify the folder path is exactly:
   `Interface\AddOns\AmIPlayingWithBots\AmIPlayingWithBots.toc`
   *(Do NOT nest `AmIPlayingWithBots\AmIPlayingWithBots\`.)*
5. Start WoW 5.4.8. At Character Select, click **AddOns** (bottom-left) and confirm **Am I Playing With Bots?** is checked and NOT marked "Out of Date."

---

## 2. Enable Lua Error Reporting Before Testing
Before logging in or right after entering the world, type in chat:
```text
/console scriptErrors 1
```
If any Lua error popup appears, copy the full error message, note what you were doing, and open a GitHub Issue. (To turn off popups later: `/console scriptErrors 0`.)

---

## 3. Smoke Test Checklist (5–10 Minutes)
Run each check in order and record Pass/Fail:

1. **Client & API Verification:**
   ```text
   /dump GetBuildInfo()
   /dump MAX_WHOS_FROM_SERVER
   /dump C_Timer
   ```
   - Expected: `GetBuildInfo()` shows `"5.4.8"`, `"18414"`, `50400`; `MAX_WHOS_FROM_SERVER` is `50`; `C_Timer` is `nil` (unless another addon polyfills it).
2. **Dashboard Open & Close:**
   - Type `/aipwb`. Confirm the movable window opens without Lua errors, shows the non-ground-truth banner, shows `Passive observation: ACTIVE (default)` and `Active /who census: DISABLED (policy-gated default)`, and closes cleanly with `Esc` or the `X` button.
3. **Passive Observation Smoke Test:**
   - Target and mouseover 2–3 nearby players in a capital city, observe a few lines in `/trade` or `/general`, and engage in brief combat or open the Auction House.
   - Type `/aipwb status` and `/aipwb bounds`.
   - Expected: `Obs` and `Unique` increment; `Unknown` equals `Unique`; mandatory non-identifiability notice displays.
4. **Pause / Resume & Export:**
   - Type `/aipwb stop`, then `/aipwb start`.
   - Type `/aipwb export`. Confirm the printed JSON contains **zero** character names and **zero** chat text.
5. **Reload & Persistence:**
   - Type `/reload`. After reload, type `/aipwb history` and confirm `Hours: 1` (or more) persisted cleanly without errors.
6. **Optional Policy-Gated `/who` Check (ONLY if server rules permit):**
   - Check your server's current Discord rules first.
   - Type `/aipwb census start` BEFORE opting in → Expected: refused with opt-in warning.
   - Only if permitted: `/aipwb census optin confirm`, then `/aipwb census start`, observe 1–2 queries (or `/etrace` for `WHO_LIST_UPDATE`), then test `/aipwb census stop` immediately.

---

## 4. Field Study Protocol (24-Hour / 7-Day / Optional 30-Day)
**Zero AFK-automation rule:** Do **not** use anti-AFK scripts, macros, or bots to keep your character logged in. Record observations strictly during normal, manual play sessions.

### 24-Hour Exploratory Study
- Play normally across at least 2–3 distinct time blocks (e.g., morning, EU/NA evening peak, late night).
- At the start and end of each session, log `/aipwb status` and `/aipwb history`.
- If comparing against a website online counter (`C`), manually note the exact UTC timestamp, website count, and your faction at the same moment—never compare counts from different hours.

### 7-Day (and Optional 30-Day) Longitudinal Study
- Continue normal passive collection across weekdays and weekends (at least 6+ distinct hourly buckets are required before `/aipwb history` enables trend summaries).
- At the end of Day 7 (or Day 30), run `/aipwb export` to save your aggregate JSON into your local notes.
- Note any server restarts, patches, or special events (e.g., launch week, raid reset day) that naturally shift player volume.

### Manual Experiment Log Template
```markdown
- Date (UTC): YYYY-MM-DD
- Realm & Faction: Stormstout — Alliance / Horde
- Session Window (UTC): HH:MM – HH:MM
- Primary Zones Visited: (e.g., Shrine of Seven Stars, Jade Forest, Dungeon/BG)
- /aipwb status output:
- /aipwb history output:
- Optional manual website counter C (exact UTC timestamp & scope):
- Lua errors or anomalies observed:
```

### Failure Conditions (When to Stop & Report a Bug)
- Any Lua error popup (`scriptErrors 1`).
- Noticeable FPS drop or stutter in combat/cities.
- `FriendsFrame` (`/who` window) breaking or failing to update after stopping an opted-in census.
- Any raw character name or chat message appearing in `/aipwb export`.

---

## 5. Uninstall & Complete Data Deletion
1. In-game, run `/aipwb wipe confirm` to delete all saved aggregates and rotate the local salt.
2. Log out completely (`/logout` or exit WoW).
3. Delete `Interface\AddOns\AmIPlayingWithBots\`.
4. Delete `WTF\Account\<YOUR_ACCOUNT>\SavedVariables\AmIPlayingWithBots.lua` (and `.lua.bak` if present).
