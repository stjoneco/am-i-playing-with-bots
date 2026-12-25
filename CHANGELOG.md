# Changelog

All notable changes to **Am I Playing With Bots?** are documented here following [Semantic Versioning](https://semver.org/).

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
