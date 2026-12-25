# PRODUCT.md — Am I Playing With Bots?

## 1. Purpose
**Am I Playing With Bots?** is an independent, open-source World of Warcraft addon targeting **Mists of Pandaria 5.4.8** (Interface `50400`, Lua 5.1) with a portable core architecture.

Its purpose is to investigate what observable client-side evidence can—and cannot—establish about a realm's online population and potential automation. It is **not** designed to prove or disprove any specific server allegation (including the unverified December 25, 2026 "40% bots" claim on Whitemane's Stormstout realm). Negative or inconclusive findings are valid, first-class outcomes.

## 2. Core Principles
- **Evidence over assumptions:** Clearly separate raw observations, statistical interpretations, and conclusions.
- **Transparency over accusations:** Report aggregate measurements, coverage, and unknowns—never public player accusation lists or per-player suspicion scores.
- **Reproducibility over trust:** Open-source MIT code, documented methodology, privacy-safe aggregate exports, and explicit limitations.
- **Passive by default:** Passive observation is the default mode. Active `/who` census queries are opt-in, conservative, rate-limited, easy to stop, and disabled by default pending server policy clarity.
- **Independence:** Completely unaffiliated with Blizzard Entertainment, Whitemane, or any private server administration.

## 3. Target Environment
- **Primary Client:** World of Warcraft 5.4.8 (build 18414, Interface `50400`, Lua 5.1)
- **Initial Test Realm:** Whitemane — Stormstout (5.4.8)
- **Distribution:** GitHub Releases (`am-i-playing-with-bots`, MIT License, SemVer; initial pre-validation release `v0.1.0-alpha.1`)
- **Portability:** Version-independent analytical core with thin client-version adapters for future backports/forward-ports.

## 4. Non-Goals & Prohibited Features
- No automated whispers, group/guild invites, friend requests, player challenges, or repeated remote inspections.
- No anti-cheat evasion, packet/memory manipulation, server-throttle bypass, or AFK prevention.
- No public player accusation lists, auto-reporting, per-player suspicion scores, definitive "bot detected" labels, or sensationalized realm legitimacy ratings.
- No automatic external telemetry or HTTP calls from the addon.
