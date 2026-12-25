# DATA_SCHEMA.md — SavedVariables Schema & Corruption Recovery

**SavedVariable Global:** `AmIPlayingWithBotsDB` (account-wide, keyed internally by unified cross-faction realm name, e.g., `Stormstout`)  
**Current Schema Version:** `2` (automatic `v1 -> v2` migration merges legacy `Realm-Alliance` / `Realm-Horde` buckets into `Realm`)

---

## 1. Root Object (`AmIPlayingWithBotsDB`)

```lua
AmIPlayingWithBotsDB = {
    schemaVersion = 2,                  -- integer >= 1 (v2 = cross-faction unified realm + 5-tier counts)
    addonVersion  = "0.1.0-alpha.2",    -- SemVer string
    createdAt     = 1798220000,         -- Unix epoch seconds
    updatedAt     = 1798220120,         -- Unix epoch seconds
    salt          = "p_a1b2c3d4",       -- Local per-install salt (rotated on wipe)
    recoveryCount = 0,                  -- Incremented if corruption recovery triggered
    settings = {
        passiveEnabled          = true,  -- Default: passive observation active
        activeWhoEnabled        = false, -- Gate B hard default: disabled
        activeWhoOptInConfirmed = false, -- Must be true before activeWhoEnabled can be true
        whoIntervalSec          = 10,    -- Clamped to [5, 300]
        retentionDays           = 30,    -- Clamped to [1, 365]
        debugEnabled            = false, -- Diagnostic logging toggle
    },
    realms = {
        ["Stormstout"] = {
            realm           = "Stormstout",
            faction         = "Unified",
            createdAt       = 1798220000,
            announcedOnline = nil,      -- Optional static C entered by user on Dashboard
            announcedAt     = 0,
            sessions = {
                totalSessions    = 1,
                lastSessionStart = 1798220000,
                lastSessionEnd   = 1798223600,
            },
            hourly = {
                [499505] = {            -- floor(epoch / 3600)
                    hourIndex           = 499505,
                    observations        = 42,
                    uniqueCount         = 18, -- deduplicated via ephemeral in-RAM pseudonyms
                    corroboratedInWorld = 10,
                    whoOnly             = 8,
                    bySource = {
                        world_encounter = 15,
                        combat_log      = 20,
                        public_chat     = 7,
                    },
                    categories = {
                        human_corroborated = 10,
                        automation_anomaly = 1,
                        unknown            = 7, -- NEVER dropped
                    },
                    tiers = {
                        human_like      = 3,
                        likely_human    = 7,
                        unknown         = 7,
                        likely_bot_like = 1,
                        bot_like        = 0,
                    },
                    whoScans = {
                        runs                 = 0,
                        okQueries            = 0,
                        cappedQueries        = 0,
                        unresolvedPartitions = 0,
                        timeoutQueries       = 0,
                    },
                },
            },
        },
    },
}
```

---

## 2. Privacy & Size Invariants
1. **No raw character names or chat text** are persisted in `AmIPlayingWithBotsDB`.
2. Deduplication happens in ephemeral RAM (`Pipeline.session.entities`) using salted pseudonyms (`p_<8hex>`) bounded by `MAX_SESSION_ENTITIES = 10000` and cleared on logout/reload.
3. `Database.PruneExpired(db, nowEpoch)` runs on login and deletes hourly buckets older than `settings.retentionDays` (default 30 days).

## 3. Validation, Migration & Corruption Recovery
On `ADDON_LOADED`:
1. `Database.LoadOrRecover` validates root type, `schemaVersion`, `settings`, `realms`, and `salt`.
2. If corrupted (e.g., client crash during logout write) or from an unsupported future schema (`schemaVersion > 1`), it safely resets to clean defaults, increments `recoveryCount`, and emits a plain-English warning.
3. `Database.SanitizeSettings` enforces Gate B invariants: `activeWhoEnabled` is forced `false` if `activeWhoOptInConfirmed` is not `true`, and `whoIntervalSec` is clamped to `>= 5` seconds.
4. `/aipwb wipe confirm` resets all saved data and rotates `salt`.
