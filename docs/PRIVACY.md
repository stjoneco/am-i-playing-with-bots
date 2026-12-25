# PRIVACY.md — Privacy-by-Design Architecture & Data Governance

**Core Principle:** Collect the minimum aggregate data necessary to measure observable activity. Protect player privacy, never build accusation lists, and keep all data strictly local under user control.

---

## 1. Data Minimization & Aggregate-First Policy
- **Prefer aggregates over character-level records:** Persistent `SavedVariables` store time-bucketed aggregate counters (hourly/session unique counts, zone/level/class histograms, census completeness metadata, passive event densities) rather than permanent per-character dossiers.
- **No raw chat logs by default:** Public chat collectors compute aggregate metrics in memory (message counts, unique pseudonymized speakers, message length/entropy bins) and **immediately discard message text**.
- **Strictly never collected:** Private whispers (`CHAT_MSG_WHISPER`), Battle.net/RealID messages, account credentials, IP addresses, session tokens, guild officer notes, mail contents, or real-world identities.

## 2. Local Pseudonymization
- When deduplicating characters within a rolling session or census window (`W`, `V`), character identifiers (`Name-Realm` or 5.4.8 hex `UnitGUID`) are immediately mapped through a **local per-install salted non-cryptographic hash** (e.g., Lua 5.1 bitwise FNV-1a / DJB2 with a randomly generated local salt stored separately or regenerated on wipe) into a short pseudonymous token (`p_<hex>`).
- Raw character names are **never stored** in long-term historical buckets and are **excluded from default exports**.
- Because short session hashes are keyed by a local install salt, resetting/wiping data rotates the salt and breaks linkability across resets.

## 3. Retention Limits & Confirmed Deletion
- **Bounded storage:** Rolling historical buckets enforce configurable retention limits (default: **30 days** of hourly aggregates; ephemeral session deduplication tables cleared on session close/rollover) to prevent `SavedVariables` bloat and stale personal data.
- **Confirmed data deletion:** Provide an explicit slash command (`/aipwb wipe confirm`) and UI button with confirmation prompt that immediately clears all `SavedVariables` data, rotates the local pseudonymization salt, and reports deletion confirmation.

## 4. Zero Automatic Telemetry & Export Safety
- **Zero network / HTTP calls:** WoW 5.4.8 addons cannot make HTTP requests, and we will never bundle any companion auto-uploader.
- **Privacy-safe exports:** Manual export strings (copyable from a UI box for optional offline analysis) contain **only** schema version, addon version, client build, anonymized aggregate time-series, census completeness stats, and methodology disclaimers—**never raw character names or chat text**.
- **Repository hygiene:** `.gitignore` permanently excludes `SavedVariables`, `WTF/`, personal logs, `.env`, and scratch files.
