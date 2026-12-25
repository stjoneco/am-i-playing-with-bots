# Security & Privacy Policy

## Scope
**Am I Playing With Bots?** is a strictly local WoW 5.4.8 Lua addon that makes zero network requests and collects only aggregate local observations.

## Reporting a Security or Privacy Issue
If you discover a privacy leak (e.g., raw character names or chat text appearing in `SavedVariables` or `/aipwb export`), a taint/security issue, or an unsafe server-policy interaction:
1. Do **not** post unredacted player data or personal `SavedVariables` publicly.
2. Open a GitHub Security Advisory (or a redacted issue if no private data is involved) describing the reproduction steps and affected version.

## Data Guarantees
- Zero automatic telemetry or HTTP calls.
- Zero raw chat logs or private whispers collected.
- Raw character names excluded from persistent history and default exports.
- Confirmed wipe (`/aipwb wipe confirm`) deletes all saved data and rotates the local pseudonymization salt.
