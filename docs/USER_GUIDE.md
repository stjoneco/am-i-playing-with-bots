# USER_GUIDE.md — Plain-English User Guide

## 1. Getting Started
After installing `AmIPlayingWithBots` into `Interface/AddOns/` and logging into WoW 5.4.8:
- **Passive observation starts automatically** with zero server requests and zero popups.
- Type `/aipwb` to open or close the dashboard window. You can drag the window anywhere on screen and press `Esc` to close it.

## 2. Understanding the Dashboard
- **Status Section:** Shows whether passive observation is active or paused, whether active `/who` census is disabled (the safe default), your detected client build (`5.4.8`, Interface `50400`), and your `Realm-Faction`.
- **Session Observations & Unique Pseudonymized Entities:** Counts how many passive sightings occurred this session and how many distinct characters were seen (deduplicated locally using a salted pseudonym `p_<8hex>`).
- **Unknown / Insufficiently Observed:** Characters seen only passively or via `/who` remain in `Unknown` because passive sighting alone never proves whether someone is human or automated. **Unknowns are never removed from percentages.**
- **Data Quality & History:** Displays how many distinct hours have been observed and a qualitative label (`none`, `sparse_local_sample`, `multi_hour_local_sample`, or `multi_hour_with_truncation_or_timeouts`). Trend averages are hidden until at least 6 distinct hours are recorded.
- **Non-Identifiability Notice:** Explains honestly when client-side evidence cannot establish a reliable human-controlled percentage.

## 3. Policy-Gated Active `/who` Census (Optional, Disabled by Default)
Active `/who` scanning is **off by default** because private server rules on automated `/who` queries vary and are often ambiguous.
1. Check your server's current rules (e.g., Discord rules) before enabling.
2. Run `/aipwb census optin` to read the warning, then `/aipwb census optin confirm` if you choose to opt in.
3. Run `/aipwb census start` to begin a conservative scan (default 10s between queries, minimum 5s).
4. Click **Stop /who** on the dashboard or run `/aipwb census stop` at any time to halt immediately.
5. Check completeness (`complete`, `incomplete_truncated`, `incomplete_timeout`, or `aborted`). Never treat a truncated scan as a full realm count.

## 4. Exporting & Deleting Your Data
- **Export:** Run `/aipwb export` to print a privacy-safe aggregate JSON string (contains only hourly counts, source totals, and disclaimers—zero character names or chat text).
- **Delete Everything:** Run `/aipwb wipe confirm` to permanently clear all saved aggregates and rotate your local pseudonymization salt.
