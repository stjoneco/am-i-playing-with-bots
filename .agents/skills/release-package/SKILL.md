---
name: release-package
description: Package AmIPlayingWithBots cleanly for WoW 5.4.8 Interface/AddOns/ and run pre-publish security, privacy, and hygiene checks.
---

# Release Packaging & Pre-Publish Check Skill

Use this skill before creating a GitHub release or pushing a release candidate.

## 1. Pre-Publish Security & Hygiene Scan
1. Verify `.gitignore` excludes `SavedVariables`, `WTF/`, `*.bak`, `*.tmp`, `.env`, local logs, and scratch artifacts.
2. Confirm no secrets, tokens, credentials, real player names, or personal logs exist anywhere in the tracked tree:
   ```powershell
   git status --short
   git ls-files
   ```
3. Run the full verification suite from `.agents/skills/lua51-verify/SKILL.md`.
4. Confirm `AmIPlayingWithBots/AmIPlayingWithBots.toc` has:
   - `## Interface: 50400`
   - Matching `## Version:` (e.g. `0.1.0-alpha.1`)
   - Only existing, correctly ordered files listed.

## 2. Build Clean Release ZIP
The release ZIP **must** extract directly to a single top-level folder `AmIPlayingWithBots/` suitable for dropping into `World of Warcraft/Interface/AddOns/`:
- Include ONLY `AmIPlayingWithBots/` (plus `LICENSE` if copied inside or kept in repo root—do not include `tests/`, `.git/`, `.github/`, `.agents/`, or `docs/` inside the AddOns zip unless explicitly intended as `README.txt`).
- Verify archive layout by listing ZIP entries and checking that every entry begins with `AmIPlayingWithBots/` and `AmIPlayingWithBots/AmIPlayingWithBots.toc` is present at top level.

## 3. Pre-Release Labeling
Until in-game verification on a live 5.4.8 client is completed by the maintainer:
- Tag must use SemVer pre-release format (`v0.1.0-alpha.1`).
- GitHub Release must be marked `--prerelease` and clearly state that in-game verification is pending.
