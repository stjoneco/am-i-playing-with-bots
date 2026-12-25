# DECISIONS.md — Architecture & Research Decision Log

This log records significant technical, methodological, ethical, and tooling decisions with their rationale and consequences.

---

## ADR-001: Primary-Source Verification Strategy for WoW 5.4.8 APIs
- **Date:** 2026-12-25
- **Status:** Accepted
- **Context:** Training data and online wikis frequently conflate WoW 3.3.5a, 5.4.8, Classic (modern engine), and Retail APIs. Wrong APIs fail silently or throw Lua errors in-game.
- **Decision:** Verify all WoW 5.4.8 APIs, events, and FrameXML signatures against the bundled stock 5.4.8 (build 18414) Blizzard UI source and live-verified rules via `wow-548-addon-dev/scripts/lookup.py` and `check_addon.py`, supplemented by `lua-language-server` with the shared `wow-548.luarc.json` config. Any API not verified in primary 5.4.8 sources is marked `Unverified` and requires an in-game `/dump` check.
- **Consequences:** Eliminates Retail/Classic API leaks (`C_Timer`, `C_FriendList`, `CombatLogGetCurrentEventInfo`, etc.). Server-side behavior (throttling, custom patches) remains explicitly marked as unverified until live testing on Stormstout.

## ADR-002: Local Lua 5.1 Tooling Resolved via `lupa.lua51`
- **Date:** 2026-12-25
- **Status:** Accepted
- **Context:** Local environment check found `python` (3.12), `node`, `git`, `gh`, and `lua-language-server`, plus `wow-548-addon-dev/scripts/check_addon.py`, without standalone `lua5.1`/`luajit` binaries on `PATH`.
- **Decision:** Installed Python `lupa` (2.9) and explicitly bound `lupa.lua51` in `tests/run_tests.py` with a hard `assert(_VERSION == "Lua 5.1")` guard at startup and in every test suite, paired with `check_addon.py` and `lua-language-server --check` (`wow-548.luarc.json`).
- **Consequences:** All addon files and tests compile and execute under a genuine Lua 5.1 VM, catching Lua 5.2+ syntax/API leaks deterministically.

## ADR-003: Statistical Feasibility Verdict — Reject Calibrated Human-% Point Estimates
- **Date:** 2026-12-25
- **Status:** Accepted (Approved at Gate A)
- **Context:** Phase I statistical review (`docs/METHODOLOGY.md`) evaluated `W/C`, capture-recapture, PU-learning, latent-class mixtures, bootstrap CIs, and Manski partial-identification bounds.
- **Decision:** Do **not** implement a calibrated "% human" or "% bots" point estimator or realm-wide confidence intervals in Milestone 4, because SCAR, irreducibility, local independence, equal catchability, and probability sampling all fail under client-side 5.4.8 observation. Instead, implement descriptive observable metrics, explicit `Unknown / Insufficiently Observed` accounting, Manski (1990) observed-sample partial-identification bounds with sensitivity analysis, and the explicit notice: *"Insufficient evidence to estimate the human-controlled population reliably."*
- **Consequences:** Preserves strict scientific integrity and prevents false precision or confirmation bias.

## ADR-004: Policy-Gated Active `/who` Census (Disabled by Default — Gate B)
- **Date:** 2026-12-25
- **Status:** Accepted (Approved at Gate B)
- **Context:** Whitemane does not publicly index standalone addon or `/who` census rules on `whitemane.gg`; policies are Discord-gated and ambiguous.
- **Decision:** Keep passive observation as the sole default mode. Implement the `/who` census engine in Milestone 2 strictly **disabled by default**, gated behind an explicit manual opt-in confirmation warning users to check server rules first, with a conservative rate limit (default ≥ 10s, minimum floor ≥ 5s), immediate pause/stop controls, and full truncation/timeout tracking.
- **Consequences:** Protects user accounts while preserving full reproducibility on realms where `/who` census scanning is permitted.

## ADR-005: Cross-Faction Unified Storage, 5-Tier Behavioral Evidence Scorer, On-Demand Projection & Capped Evidence Strength (`v0.1.0-alpha.2`)
- **Date:** 2026-12-25
- **Status:** Accepted (Maintainer-Directed Scope Evolution post-Stormstout Smoke Test)
- **Context:** Live WoW 5.4.8 smoke testing on Whitemane Stormstout (`v0.1.0-alpha.1`) surfaced (a) a 32-bit `string.format("%08x")` signed-int32 overflow on hashes `>= 2^31`, (b) that Stormstout operates as a cross-faction realm where faction-split keys (`Stormstout-Alliance` / `Stormstout-Horde`) fragment realm aggregates, and (c) maintainer need for dashboard-first controls and a transparent, interpretable behavioral evidence breakdown with an on-demand comparison against an announced population (`C`)—without violating hard scientific constraints.
- **Decision:**
  1. **Unified Cross-Faction Realm Storage (Schema v2):** Key `AmIPlayingWithBotsDB.realms` by unified realm name (e.g., `"Stormstout"`) with automatic `v1 -> v2` migration merging legacy faction-suffixed buckets. Default `C` comparisons to `unified_realm_cross_faction`.
  2. **5-Tier Transparent Behavioral Evidence Scorer (`Analysis/EvidenceScorer.lua`):** Classify ephemeral, pseudonymized in-memory entities into 5 strictly observable tiers (`human_like`, `likely_human`, `unknown`, `likely_bot_like`, `bot_like`) using explicit, inspectable thresholds (`EvidenceScorer.THRESHOLDS`), with zero per-player accusation lists and mandatory preservation of `unknown` in all denominators.
  3. **On-Demand Projection Paired with Manski Bounds:** Show only direct local counts/shares by default. Only when the user enters a static `Announced Online (C)` and clicks **Compare**, project local 5-tier shares onto `C` alongside `unobservedGap = max(0, C - N)`, `projectedRealPlayers` (explicitly excluding `unknown`), and the honest Manski `[min, max]` range, accompanied by the compact disclaimer *"Experimental client-side signal projection—not server ground truth."*
  4. **Honestly Capped Evidence Strength Meter:** Compute a dynamic coverage/density score (`Very Low` → `Low` → `Low-Moderate` → `Moderate (Client-Side Limit)`), hard-capped at `Moderate (Client-Side Limit)` with an explicit tooltip explaining why client-side observation can never reach `High / Certain`.
  5. **WoW 5.4.8 32-Bit `string.format` Fix & Guard:** Split 32-bit hashes into 16-bit halves (`%04x%04x`), format epoch timestamps with `%.0f`, and enforce a strict signed-int32 `string.format` guard in `tests/run_tests.py`.
- **Consequences:** Delivers actionable, dashboard-first UX and cross-faction continuity while preserving non-identifiability, `Unknown` accounting, Manski bounds, and privacy invariants.
