# Contributing to Am I Playing With Bots?

Thank you for helping improve open, reproducible WoW 5.4.8 client-side measurement!

## Core Rules for All Contributions
1. **Target WoW 5.4.8 (Interface `50400`, Lua 5.1) faithfully.** Do not introduce Retail, Classic, or Lua 5.2+ APIs (`C_Timer`, `C_FriendList`, `CombatLogGetCurrentEventInfo`, `BackdropTemplate`, `table.unpack`, `//`, `goto`).
2. **Preserve Scientific Integrity:** Never exclude `Unknown / Insufficiently Observed` from denominators, never invent reliability percentages or fake probabilities, and never claim a truncated `/who` scan is complete.
3. **Respect Hard Ethical Red Lines:** Pull requests adding automated whispers, invites, friend requests, remote `NotifyInspect` loops, per-player suspicion scores, public accusation lists, auto-reporting, anti-AFK, or automatic telemetry will be rejected.
4. **Privacy Hygiene:** Never commit `SavedVariables`, `WTF/`, personal logs, screenshots with unredacted player names, or secrets.

## Running Local Tests
```powershell
python tests/run_tests.py
python -m json.tool docs/STATE.json
```
Make sure every test passes under Lua 5.1 (`lupa.lua51`) before opening a pull request.
