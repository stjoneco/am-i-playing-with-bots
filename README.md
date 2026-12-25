# Am I Playing With Bots?

**An open-source World of Warcraft 5.4.8 (Mists of Pandaria, Interface `50400`, Lua 5.1) addon designed to measure what observable client-side evidence can—and cannot—establish about realm population and automation.**

> **Important Disclaimers (Read First)**
> - **Not Ground Truth:** Client-side observations cannot prove that any individual character is a bot, nor can they produce a statistically defensible point estimate of "% human" or "% bots" on a realm. When human-controlled population cannot be reliably isolated, this addon explicitly displays: *"Insufficient evidence to estimate the human-controlled population reliably."*
> - **Pre-Release / Experimental (`v0.1.0-alpha.1`):** All automated tests currently run against a mocked WoW 5.4.8 Lua 5.1 environment. **In-game verification on a live 5.4.8 client is pending.**
> - **Independent Project:** Completely unaffiliated with Blizzard Entertainment, Whitemane, or any private server administration.
> - **Not Ban-Proof:** Passive observation is the default. Active `/who` census queries are **disabled by default** and require explicit user opt-in after reviewing your server's rules.

---

## Why Does This Project Exist?

Private-server communities frequently debate whether realm online counters are inflated or whether large portions of a realm consist of automated accounts or server-side bots—including an unverified December 25, 2026 allegation claiming "40% bots" on Whitemane's Stormstout (5.4.8) realm.

The goal of **Am I Playing With Bots?** is **not** to prove or disprove that allegation. Its goal is to replace rumors and hand-waving with transparent, reproducible client-side measurement—and to be brutally honest about the statistical and technical limits of what a WoW 5.4.8 client can actually see.

*Evidence over assumptions. Transparency over accusations. Reproducibility over trust.*

---

## What It Does (and Explicitly Refuses to Do)

### Included
- **Passive Observation (Default):** Low-overhead listeners for local world encounters (target/mouseover), `COMBAT_LOG_EVENT_UNFILTERED`, aggregate public chat volume (message text is immediately discarded), guild roster, group/battleground participation, and on-browse Auction House snapshots.
- **Policy-Gated `/who` Census (Disabled by Default):** Conservative, rate-limited (`>= 10s` default, `>= 5s` hard floor) `/who` scheduler with recursive subdivision, pseudonymized deduplication, immediate pause/stop controls, and explicit tracking of capped (49/50), timed-out, and unresolved partitions.
- **Honest Statistics:** Always preserves `Unknown / Insufficiently Observed` in every denominator (e.g., 20 human-corroborated, 10 anomaly, 70 unknown is **never** reported as "67% human"). Reports Manski (1990) observed-sample bounds and sensitivity ranges rather than fabricated probabilities or invalid confidence intervals.
- **Privacy by Design:** Aggregate-only `SavedVariables`, local salted pseudonymization (`p_<8hex>`), 30-day rolling retention, confirmed wipe (`/aipwb wipe confirm`), zero raw character names in exports, and zero automatic telemetry.

### Strictly Prohibited (Never Implemented)
- No automated whispers, group/guild invites, friend requests, player challenges, or repeated remote `NotifyInspect` loops.
- No public player accusation lists, per-player suspicion scores, auto-reporting, or definitive "bot detected" labels.
- No anti-cheat evasion, memory/packet manipulation, server-throttle bypasses, or AFK prevention.

---

## Installation (WoW 5.4.8)

1. Download `AmIPlayingWithBots-v0.1.0-alpha.1.zip` from GitHub Releases.
2. Extract it into your WoW 5.4.8 `Interface/AddOns/` directory so that `Interface/AddOns/AmIPlayingWithBots/AmIPlayingWithBots.toc` exists.
3. Launch WoW 5.4.8, enable **Am I Playing With Bots?** on the Character Select AddOns screen, and log in.
4. Type `/aipwb` in chat to open the dashboard, or `/aipwb help` for all commands.

---

## Slash Commands

| Command | Action |
|---|---|
| `/aipwb` | Toggle the dashboard window |
| `/aipwb start` / `/aipwb stop` | Resume or pause passive observation (and stop any active `/who` scan) |
| `/aipwb status` | Print build info, session counts, and non-identifiability notice |
| `/aipwb history` | Print multi-hour summary and qualitative data-quality status |
| `/aipwb bounds` | Print Manski observed-sample bounds and 25%-error sensitivity band |
| `/aipwb export` | Print privacy-safe aggregate JSON (zero character names or chat text) |
| `/aipwb census optin` | Read the server-policy warning for active `/who` queries |
| `/aipwb census optin confirm` | Explicitly opt into active `/who` census queries |
| `/aipwb census start\|pause\|resume\|stop\|status\|disable` | Control an opted-in `/who` scan |
| `/aipwb census interval <sec>` | Set `/who` query interval (minimum 5s, default 10s) |
| `/aipwb debug` | Toggle diagnostic debug logging |
| `/aipwb wipe confirm` | Permanently delete all saved data and rotate the local pseudonymization salt |

---

## Documentation
- [User Guide](docs/USER_GUIDE.md)
- [Manual Testing & Field Study Protocol](docs/TESTING.md)
- [Limitations](docs/LIMITATIONS.md)
- [Research & Feasibility Findings](docs/RESEARCH.md)
- [Statistical Methodology](docs/METHODOLOGY.md)
- [WoW 5.4.8 & Cross-Version API Matrix](docs/API_COMPATIBILITY.md)
- [Detection Methods Matrix](docs/DETECTION_MATRIX.md)
- [Architecture](docs/ARCHITECTURE.md) & [Data Schema](docs/DATA_SCHEMA.md)
- [Privacy](docs/PRIVACY.md) & [Threat Model](docs/THREAT_MODEL.md)
- [Independent Adversarial Self-Critique](docs/SELF_CRITIQUE.md)

## License
MIT License — see [LICENSE](LICENSE).
