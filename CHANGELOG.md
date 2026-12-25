# Changelog

All notable changes to **Am I Playing With Bots?** are documented here following [Semantic Versioning](https://semver.org/).

## [0.1.0-alpha.2] — 2026-12-25 (Pre-Release / Stormstout Smoke-Tested Hotfix & Dashboard Upgrade)

### Fixed
- **WoW 5.4.8 32-Bit `string.format` Integer Overflow (`Utils.lua`, `History.lua`):** Fixed `integer overflow attempting to store <VALUE>` in WoW 5.4.8's 32-bit Lua 5.1 VM when formatting unsigned 32-bit hashes `>= 2^31` by splitting into two 16-bit halves (`%04x%04x`) and formatting timestamps with `%.0f`. Added a strict 32-bit signed-int32 `string.format` emulator guard to `tests/run_tests.py`.
- **Cross-Character Sync & `/reload` / Logout Persistence (`Database.lua`, `Pipeline.lua`, `Init.lua`, `Dashboard.lua`, `History.lua`):** Added a bounded 48-hour rolling pseudonymous `entityState` cache (max 5,000 entries, salted `p_xxxxxxxx` keys only, zero raw character names, wiped and salt-rotated on reset) so Dashboard totals, `/aipwb status`, `/aipwb bounds`, Announced Online (`C`) projections, same-hour deduplication, and multi-hour tier promotion persist across `/reload`, logout, and cross-faction character switches.
- **Export Dialog Layout & Highlight Clipping (`UI/Dashboard.lua`):** Wrapped the export `EditBox` inside a `UIPanelScrollFrameTemplate` `ScrollFrame` with a bordered inset container and vertical scrolling so `HighlightText()` and long JSON exports stay cleanly inside the dialog bounds.

### Added
- **Cross-Faction Unified Realm Storage (`Schema v2`, `ADR-005`):** Merges and keys realm data by unified realm name (e.g., `Stormstout`) instead of splitting `Alliance`/`Horde`, with automatic `v1 -> v2` migration for existing `SavedVariables`.
- **Dashboard-First Controls (`UI/Dashboard.lua`):** Added **Start /who** (with an in-UI policy opt-in confirmation modal), **Stop /who**, **Pause/Resume Passive**, **Export JSON**, **Wipe Data** (with confirmation modal), and an **Announced Online (`C`)** input + **Compare** / **Clear** controls directly on the Dashboard.
- **5-Tier Transparent Behavioral Evidence Scorer (`Analysis/EvidenceScorer.lua`):** Categorizes ephemeral pseudonymized entities into `Human-Like`, `Likely Human`, `Unknown / Insufficient`, `Likely Bot-Like`, and `Bot-Like` using explicit inspectable thresholds—never dropping `Unknown` and never emitting per-player accusation lists.
- **On-Demand Projection & Honestly Capped Evidence Strength Meter:** Projects local 5-tier shares onto user-entered `C` only on demand, always paired with `Unobserved Gap (C - N)` and honest Manski `[Min, Max]` bounds. Dynamic Evidence Strength meter scales from `Very Low` up to a hard cap of `Moderate (Client-Side Limit)`.
- **Enriched Aggregate JSON Export:** Now exports unified `realmKey`, 5 `evidenceTiers`, `corroboratedInWorld`, `whoOnly`, `evidenceStrength`, and optional `onDemandProjection` (zero raw character names).

## [0.1.0-alpha.1] — 2026-12-25 (Pre-Release / Pending In-Game Verification)

### Added
- **WoW 5.4.8 (`Interface: 50400`, Lua 5.1) Addon Foundation:** Modular core (`Core/`, `Compatibility/Adapter548.lua`, `Storage/Database.lua`, `Census/WhoCensus.lua`, `Collectors/`, `Analysis/`, `UI/Dashboard.lua`, `Localization/enUS.lua`).
- **Passive Observation (Default):** Low-overhead listeners for world encounters, `COMBAT_LOG_EVENT_UNFILTERED`, aggregate public chat stats (zero raw text retained), guild roster, group/BG, and on-browse Auction House snapshots.
- **Policy-Gated `/who` Census (Disabled by Default):** Opt-in conservative rate-limited scheduler (`>= 10s` default, `>= 5s` floor), recursive level/class/race subdivision, immediate pause/stop controls, and explicit tracking of capped, timed-out, malformed, contradictory, and unresolved partitions.
- **Honest Statistics & Privacy:** Manski (1990) observed-sample bounds, misclassification sensitivity analysis, Chao (1987) observable lower bound, mandatory preservation of `Unknown / Insufficiently Observed`, local salted pseudonymization, 30-day retention cap, confirmed wipe (`/aipwb wipe confirm`), and privacy-safe aggregate JSON export.
- **Automated Lua 5.1 Test Harness:** 40 unit & integration tests running under `lupa.lua51` (`assert(_VERSION == "Lua 5.1")`), plus stock 5.4.8 FrameXML static checks.
- **Research & Documentation:** Primary-source API matrix, qualitative detection matrix, statistical methodology, privacy/threat model, manual testing protocol, and independent adversarial self-critique.

### Known Limitations
- **In-game verification on a live WoW 5.4.8 client is pending.** Mocked tests outside WoW do not prove in-game compatibility.
