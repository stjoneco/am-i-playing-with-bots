# AGENTS.md — Am I Playing With Bots?

## Mission & Core Thesis
**Am I Playing With Bots?** is an open-source World of Warcraft 5.4.8 (Mists of Pandaria, Interface `50400`, Lua 5.1) addon designed to measure what observable client-side evidence can and cannot establish about realm population and automation.

*Evidence over assumptions. Transparency over accusations. Reproducibility over trust.*

## Required Reading Order
Before making changes in any new session, read in order:
1. `AGENTS.md` (this file)
2. `docs/PRODUCT.md`
3. `docs/STATE.json`
4. `docs/DECISIONS.md`
5. Relevant topic docs (`docs/RESEARCH.md`, `docs/API_COMPATIBILITY.md`, `docs/METHODOLOGY.md`, `docs/ARCHITECTURE.md`, `docs/PRIVACY.md`, `docs/THREAT_MODEL.md`, etc.)

## Non-Negotiable Hard Constraints
1. **Scientific integrity:** Treat all population claims and bot allegations as unverified hypotheses. Distinguish observations, interpretations, and conclusions. Never fabricate citations, APIs, test results, commit hashes, or statistical confidence.
2. **Preserve unknowns:** Never exclude `Unknown / Insufficiently Observed` characters to inflate a "human %" (e.g., 20 human-like, 10 automation-like, 70 unknown is NOT 67% human).
3. **No fake probabilities:** Never present heuristic scores or arbitrary weights as calibrated probabilities. Never display confidence/credible intervals unless underlying statistical assumptions hold.
4. **Honest incompleteness:** Never claim a census is complete because a queue finished; record capped, timed-out, or unresolved queries explicitly.
5. **Passive by default:** Active `/who` census queries must be conservative, rate-limited, configurable, easy to stop, and **disabled by default** until server policy acceptability is assessed and explicitly opted into by the user. Never claim the addon is ban-proof.
6. **Prohibited features:** No automated whispers, group/guild invites, friend requests, player challenges, repeated remote inspections, anti-cheat evasion, packet/memory manipulation, server-throttle bypasses, AFK prevention, public accusation lists, auto-reporting, per-player suspicion scores, or definitive "bot detected" labels.
7. **Privacy by design:** Prefer aggregates over character-level records; exclude raw character names from default exports; pseudonymize persistent local IDs where feasible; support retention limits and confirmed data deletion; never auto-transmit telemetry; never commit `SavedVariables`, personal logs, or secrets.
8. **Target client fidelity:** Target stock WoW **5.4.8** (build 18414, Interface `50400`, **Lua 5.1**). Never substitute Retail, Classic, or 3.3.5 APIs (no `C_Timer`, `C_FriendList`, `C_AuctionHouse`, `CombatLogGetCurrentEventInfo`, `BackdropTemplate`, `table.unpack`, `//`, `goto`). Verify every WoW API against primary 5.4.8 sources.
9. **Mocked ≠ in-game:** Passing local mocked tests never proves in-game compatibility; never mark `in_game` tests as passed until the maintainer supplies real client test results.
10. **Independent review:** Phase XIV / Milestone 5 adversarial review must be executed via `.agents/agents/adversarial-reviewer.md` in an independent context, never self-reviewed in the same conversation.

## Approval Gates (STOP and ask maintainer)
- **Gate A:** End of Milestone 0 (Feasibility Verdict + Implementation Plan before writing production addon code).
- **Gate B:** Before enabling or implementing active `/who` collection if server policy is unclear or restrictive.
- **Gate C:** Before running `gh repo create` / `git push` (pre-flight checklist, test report, and independent adversarial review sign-off).

## Verification & Maintenance
- Update `docs/STATE.json` and `docs/DECISIONS.md` at the end of every milestone.
- Validate `docs/STATE.json` with `python -m json.tool docs/STATE.json`.
- Follow `.agents/skills/lua51-verify/SKILL.md` for linting, Lua 5.1 verification, and tests.
- Follow `.agents/skills/release-package/SKILL.md` for packaging and pre-publish security checks.
