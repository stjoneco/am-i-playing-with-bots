# DECISIONS.md — Architecture & Research Decision Log

This log records significant technical, methodological, ethical, and tooling decisions with their rationale and consequences.

---

## ADR-001: Primary-Source Verification Strategy for WoW 5.4.8 APIs
- **Date:** 2026-12-25
- **Status:** Accepted
- **Context:** Training data and online wikis frequently conflate WoW 3.3.5a, 5.4.8, Classic (modern engine), and Retail APIs. Wrong APIs fail silently or throw Lua errors in-game.
- **Decision:** Verify all WoW 5.4.8 APIs, events, and FrameXML signatures against the bundled stock 5.4.8 (build 18414) Blizzard UI source and live-verified rules via `wow-548-addon-dev/scripts/lookup.py` and `check_addon.py`, supplemented by `lua-language-server` with the shared `wow-548.luarc.json` config. Any API not verified in primary 5.4.8 sources is marked `Unverified` and requires an in-game `/dump` check.
- **Consequences:** Eliminates Retail/Classic API leaks (`C_Timer`, `C_FriendList`, `CombatLogGetCurrentEventInfo`, etc.). Server-side behavior (throttling, custom patches) remains explicitly marked as unverified until live testing on Stormstout.

## ADR-002: Local Lua 5.1 Tooling Gap Identified at Milestone 0
- **Date:** 2026-12-25
- **Status:** Open (to resolve in Milestone 1 after Gate A)
- **Context:** Local environment check found `python` (3.12), `node`, `git`, `gh`, and `lua-language-server`, plus `wow-548-addon-dev/scripts/check_addon.py`, but did not find `lua5.1`, `luajit`, `luacheck`, or `busted` on `PATH`.
- **Decision:** Document this gap honestly in `docs/STATE.json`. For Milestone 1 (after Gate A approval), propose installing a genuine Lua 5.1 runtime (e.g., Lua 5.1 / LuaJIT binary or Python `lupa` bound to Lua 5.1/LuaJIT) so unit and integration tests execute under a real Lua 5.1 VM rather than a higher Lua version.
- **Consequences:** Ensures Milestone 1 tests catch genuine Lua 5.1 compatibility issues (`unpack` vs `table.unpack`, 200-local limit, `loadstring` vs `load`).

## ADR-003: Statistical Feasibility Verdict — Reject Calibrated Human-% Point Estimates
- **Date:** 2026-12-25
- **Status:** Proposed (Awaiting Gate A Approval)
- **Context:** Phase I statistical review (`docs/METHODOLOGY.md`) evaluated `W/C`, capture-recapture, PU-learning, latent-class mixtures, bootstrap CIs, and Manski partial-identification bounds.
- **Decision:** Do **not** implement a calibrated "% human" or "% bots" point estimator or realm-wide confidence intervals in Milestone 4, because SCAR, irreducibility, local independence, equal catchability, and probability sampling all fail under client-side 5.4.8 observation. Instead, implement descriptive observable metrics, explicit `Unknown / Insufficiently Observed` accounting, Manski (1990) observed-sample partial-identification bounds with sensitivity analysis, and the explicit notice: *"Insufficient evidence to estimate the human-controlled population reliably."*
- **Consequences:** Preserves strict scientific integrity and prevents false precision or confirmation bias.

## ADR-004: Policy-Gated Active `/who` Census (Disabled by Default — Gate B)
- **Date:** 2026-12-25
- **Status:** Proposed (Awaiting Gate A / Gate B Approval)
- **Context:** Whitemane does not publicly index standalone addon or `/who` census rules on `whitemane.gg`; policies are Discord-gated and ambiguous.
- **Decision:** Keep passive observation as the sole default mode. Implement the `/who` census engine in Milestone 2 strictly **disabled by default**, gated behind an explicit manual opt-in confirmation warning users to check server rules first, with a conservative rate limit (default ≥ 10s, minimum floor ≥ 5s), immediate pause/stop controls, and full truncation/timeout tracking.
- **Consequences:** Protects user accounts while preserving full reproducibility on realms where `/who` census scanning is permitted.
