-- Storage/Database.lua
-- Schema-versioned SavedVariables manager with corruption recovery, retention pruning,
-- local salt management, and confirmed wipe (Lua 5.1, no WoW API dependencies).

local _, ns = ...

local Database = {}
ns.Database = Database

local pairs = pairs
local type = type
local tonumber = tonumber
local floor = math.floor

function Database.CreateDefault(nowEpoch, seedExtra)
    local C = ns.Constants
    local salt = ns.Utils.GenerateSalt(nowEpoch, seedExtra)
    return {
        schemaVersion = C.SCHEMA_VERSION,
        addonVersion = C.ADDON_VERSION,
        createdAt = tonumber(nowEpoch) or 0,
        updatedAt = tonumber(nowEpoch) or 0,
        salt = salt,
        settings = {
            passiveEnabled = true,
            activeWhoEnabled = C.DEFAULT_ACTIVE_WHO_ENABLED, -- false by default (Gate B)
            activeWhoOptInConfirmed = false,
            whoIntervalSec = C.DEFAULT_WHO_INTERVAL_SEC,
            retentionDays = C.DEFAULT_RETENTION_DAYS,
            debugEnabled = false,
        },
        realms = {},
        recoveryCount = 0,
    }
end

-- Normalize legacy faction-suffixed realm keys ("Stormstout-Alliance") to unified realm ("Stormstout")
function Database.NormalizeRealmKey(rawKey)
    if type(rawKey) ~= "string" or rawKey == "" then
        return "UnknownRealm"
    end
    local clean = ns.Utils.Trim(rawKey)
        :gsub("%-Alliance$", "")
        :gsub("%-Horde$", "")
        :gsub("%-Neutral$", "")
        :gsub("%-UnknownFaction$", "")
    clean = ns.Utils.Trim(clean)
    if clean == "" then
        return "UnknownRealm"
    end
    return clean
end

function Database.CreateRealmBucket(realmName, faction, nowEpoch)
    local unifiedRealm = Database.NormalizeRealmKey(realmName or "UnknownRealm")
    return {
        realm = unifiedRealm,
        faction = "Unified",
        createdAt = tonumber(nowEpoch) or 0,
        announcedOnline = nil,
        announcedAt = 0,
        hourly = {}, -- keyed by hourIndex (floor(epoch / 3600))
        entityState = {}, -- bounded 48h rolling pseudonymous-only state (p_xxxxxxxx -> compact counters; zero raw names)
        sessions = {
            totalSessions = 0,
            lastSessionStart = 0,
            lastSessionEnd = 0,
        },
    }
end

function Database.CreateHourBucket(hourIndex)
    return {
        hourIndex = hourIndex,
        observations = 0,
        uniqueCount = 0,
        corroboratedInWorld = 0,
        whoOnly = 0,
        bySource = {},
        categories = {
            human_corroborated = 0,
            automation_anomaly = 0,
            unknown = 0,
        },
        tiers = {
            human_like = 0,
            likely_human = 0,
            unknown = 0,
            likely_bot_like = 0,
            bot_like = 0,
        },
        whoScans = {
            runs = 0,
            cappedQueries = 0,
            unresolvedPartitions = 0,
            timeoutQueries = 0,
            okQueries = 0,
        },
    }
end

-- Ensure an hour bucket has all v2 fields initialized
function Database.EnsureHourBucketFields(b)
    if type(b.bySource) ~= "table" then b.bySource = {} end
    if type(b.categories) ~= "table" then
        b.categories = { human_corroborated = 0, automation_anomaly = 0, unknown = 0 }
    end
    if type(b.tiers) ~= "table" then
        b.tiers = {
            human_like = 0,
            likely_human = tonumber(b.categories.human_corroborated) or 0,
            unknown = tonumber(b.categories.unknown) or 0,
            likely_bot_like = tonumber(b.categories.automation_anomaly) or 0,
            bot_like = 0,
        }
    end
    if type(b.whoScans) ~= "table" then
        b.whoScans = { runs = 0, cappedQueries = 0, unresolvedPartitions = 0, timeoutQueries = 0, okQueries = 0 }
    end
    b.corroboratedInWorld = tonumber(b.corroboratedInWorld) or 0
    b.whoOnly = tonumber(b.whoOnly) or 0
    b.whoScans.unresolvedPartitions = tonumber(b.whoScans.unresolvedPartitions) or 0
    return b
end

-- Merge two hour buckets (used during v1 -> v2 cross-faction realm unification)
local function MergeHourBucket(dest, src)
    Database.EnsureHourBucketFields(dest)
    Database.EnsureHourBucketFields(src)
    dest.observations = (tonumber(dest.observations) or 0) + (tonumber(src.observations) or 0)
    dest.uniqueCount = (tonumber(dest.uniqueCount) or 0) + (tonumber(src.uniqueCount) or 0)
    dest.corroboratedInWorld = (tonumber(dest.corroboratedInWorld) or 0) + (tonumber(src.corroboratedInWorld) or 0)
    dest.whoOnly = (tonumber(dest.whoOnly) or 0) + (tonumber(src.whoOnly) or 0)
    for s, cnt in pairs(src.bySource) do
        dest.bySource[s] = (tonumber(dest.bySource[s]) or 0) + (tonumber(cnt) or 0)
    end
    for c, cnt in pairs(src.categories) do
        dest.categories[c] = (tonumber(dest.categories[c]) or 0) + (tonumber(cnt) or 0)
    end
    for t, cnt in pairs(src.tiers) do
        dest.tiers[t] = (tonumber(dest.tiers[t]) or 0) + (tonumber(cnt) or 0)
    end
    dest.whoScans.runs = (tonumber(dest.whoScans.runs) or 0) + (tonumber(src.whoScans.runs) or 0)
    dest.whoScans.cappedQueries = (tonumber(dest.whoScans.cappedQueries) or 0) + (tonumber(src.whoScans.cappedQueries) or 0)
    dest.whoScans.unresolvedPartitions = (tonumber(dest.whoScans.unresolvedPartitions) or 0) + (tonumber(src.whoScans.unresolvedPartitions) or 0)
    dest.whoScans.timeoutQueries = (tonumber(dest.whoScans.timeoutQueries) or 0) + (tonumber(src.whoScans.timeoutQueries) or 0)
    dest.whoScans.okQueries = (tonumber(dest.whoScans.okQueries) or 0) + (tonumber(src.whoScans.okQueries) or 0)
end

-- Schema v1 -> v2 migration: unify faction-split realm buckets into cross-faction realm keys
function Database.MigrateV1ToV2(db, nowEpoch)
    if type(db) ~= "table" or type(db.realms) ~= "table" then
        return db
    end
    local unifiedRealms = {}
    for oldKey, oldRealm in pairs(db.realms) do
        if type(oldRealm) == "table" then
            local unifiedKey = Database.NormalizeRealmKey(oldRealm.realm or oldKey)
            local dest = unifiedRealms[unifiedKey]
            if not dest then
                dest = Database.CreateRealmBucket(unifiedKey, "Unified", oldRealm.createdAt or nowEpoch)
                unifiedRealms[unifiedKey] = dest
            else
                if (tonumber(oldRealm.createdAt) or 0) > 0 and (dest.createdAt == 0 or oldRealm.createdAt < dest.createdAt) then
                    dest.createdAt = oldRealm.createdAt
                end
            end

            if type(oldRealm.sessions) == "table" then
                dest.sessions.totalSessions = (dest.sessions.totalSessions or 0) + (tonumber(oldRealm.sessions.totalSessions) or 0)
                if (tonumber(oldRealm.sessions.lastSessionStart) or 0) > (dest.sessions.lastSessionStart or 0) then
                    dest.sessions.lastSessionStart = oldRealm.sessions.lastSessionStart
                end
                if (tonumber(oldRealm.sessions.lastSessionEnd) or 0) > (dest.sessions.lastSessionEnd or 0) then
                    dest.sessions.lastSessionEnd = oldRealm.sessions.lastSessionEnd
                end
            end

            if type(oldRealm.hourly) == "table" then
                for hourKey, srcBucket in pairs(oldRealm.hourly) do
                    if type(srcBucket) == "table" then
                        local hIdx = tonumber(hourKey) or tonumber(srcBucket.hourIndex)
                        if hIdx then
                            if not dest.hourly[hIdx] then
                                dest.hourly[hIdx] = Database.CreateHourBucket(hIdx)
                            end
                            MergeHourBucket(dest.hourly[hIdx], srcBucket)
                        end
                    end
                end
            end
        end
    end
    db.realms = unifiedRealms
    db.schemaVersion = 2
    return db
end

-- Validate root DB structure; returns ok (boolean), reason (string|nil)
function Database.Validate(db)
    if type(db) ~= "table" then
        return false, "root_not_table"
    end
    if type(db.schemaVersion) ~= "number" or db.schemaVersion < 1 then
        return false, "invalid_schema_version"
    end
    if type(db.settings) ~= "table" then
        return false, "missing_settings"
    end
    if type(db.realms) ~= "table" then
        return false, "missing_realms"
    end
    if type(db.salt) ~= "string" or db.salt == "" then
        return false, "missing_salt"
    end
    return true, nil
end

-- Sanitize settings to enforce hard invariants (e.g., active /who cannot be enabled without opt-in)
function Database.SanitizeSettings(settings)
    local C = ns.Constants
    if type(settings.passiveEnabled) ~= "boolean" then
        settings.passiveEnabled = true
    end
    if type(settings.activeWhoOptInConfirmed) ~= "boolean" then
        settings.activeWhoOptInConfirmed = false
    end
    if type(settings.activeWhoEnabled) ~= "boolean" then
        settings.activeWhoEnabled = false
    end
    -- Hard Gate B invariant: cannot enable active /who without explicit opt-in confirmation
    if not settings.activeWhoOptInConfirmed then
        settings.activeWhoEnabled = false
    end
    settings.whoIntervalSec = ns.Utils.Clamp(
        tonumber(settings.whoIntervalSec) or C.DEFAULT_WHO_INTERVAL_SEC,
        C.MIN_WHO_INTERVAL_SEC,
        300
    )
    settings.retentionDays = ns.Utils.Clamp(
        floor(tonumber(settings.retentionDays) or C.DEFAULT_RETENTION_DAYS),
        1,
        365
    )
    if type(settings.debugEnabled) ~= "boolean" then
        settings.debugEnabled = false
    end
end

-- Initialize, migrate, or recover from corrupted SavedVariables
-- Returns dbTable, recovered (boolean), reason (string|nil), backup (table|nil)
function Database.LoadOrRecover(rawDb, nowEpoch, seedExtra)
    local C = ns.Constants
    if rawDb == nil then
        return Database.CreateDefault(nowEpoch, seedExtra), false, nil, nil
    end

    local ok, reason = Database.Validate(rawDb)
    if not ok then
        local backup = (type(rawDb) == "table") and ns.Utils.DeepCopy(rawDb) or nil
        local fresh = Database.CreateDefault(nowEpoch, seedExtra)
        fresh.recoveryCount = 1
        return fresh, true, reason, backup
    end

    -- Future-version incompatibility guard
    if rawDb.schemaVersion > C.SCHEMA_VERSION then
        local backup = ns.Utils.DeepCopy(rawDb)
        local fresh = Database.CreateDefault(nowEpoch, seedExtra)
        fresh.recoveryCount = 1
        return fresh, true, "unsupported_future_schema", backup
    end

    -- Schema v1 -> v2 migration (cross-faction unified realm storage)
    if rawDb.schemaVersion < C.SCHEMA_VERSION then
        if rawDb.schemaVersion == 1 then
            Database.MigrateV1ToV2(rawDb, nowEpoch)
        end
    end

    -- Schema normalization
    Database.SanitizeSettings(rawDb.settings)
    rawDb.schemaVersion = C.SCHEMA_VERSION
    rawDb.addonVersion = C.ADDON_VERSION
    rawDb.updatedAt = tonumber(nowEpoch) or rawDb.updatedAt or 0
    if type(rawDb.recoveryCount) ~= "number" then
        rawDb.recoveryCount = 0
    end
    return rawDb, false, nil, nil
end

function Database.GetOrCreateRealm(db, realmKey, realmName, faction, nowEpoch)
    local unifiedKey = Database.NormalizeRealmKey(realmKey or realmName)
    if type(db.realms[unifiedKey]) ~= "table" then
        db.realms[unifiedKey] = Database.CreateRealmBucket(realmName or unifiedKey, "Unified", nowEpoch)
    end
    local r = db.realms[unifiedKey]
    r.realm = unifiedKey
    r.faction = "Unified"
    if type(r.hourly) ~= "table" then
        r.hourly = {}
    end
    if type(r.entityState) ~= "table" then
        r.entityState = {}
    end
    if type(r.sessions) ~= "table" then
        r.sessions = { totalSessions = 0, lastSessionStart = 0, lastSessionEnd = 0 }
    end
    return r
end

function Database.GetOrCreateHourBucket(realmBucket, hourIndex)
    local b = realmBucket.hourly[hourIndex]
    if type(b) ~= "table" then
        b = Database.CreateHourBucket(hourIndex)
        realmBucket.hourly[hourIndex] = b
    end
    return b
end

-- Prune hourly buckets older than retentionDays and rolling pseudonymous entityState older than TTL
function Database.PruneExpired(db, nowEpoch)
    local pruned = 0
    if type(db) ~= "table" or type(db.realms) ~= "table" then
        return 0
    end
    local C = ns.Constants
    local nowVal = tonumber(nowEpoch) or 0
    local retentionDays = (db.settings and db.settings.retentionDays) or C.DEFAULT_RETENTION_DAYS
    local cutoffHour = ns.Utils.HourBucket(nowVal - (retentionDays * 86400))
    local entityCutoffHour = ns.Utils.HourBucket(nowVal) - (C.ENTITY_STATE_TTL_HOURS or 48)
    local maxEntities = C.MAX_PERSISTED_ENTITIES or 5000

    for _, realmBucket in pairs(db.realms) do
        if type(realmBucket) == "table" and type(realmBucket.hourly) == "table" then
            for hourKey, _ in pairs(realmBucket.hourly) do
                local h = tonumber(hourKey)
                if h and h < cutoffHour then
                    realmBucket.hourly[hourKey] = nil
                    pruned = pruned + 1
                end
            end
        end
        if type(realmBucket) == "table" and type(realmBucket.entityState) == "table" then
            local kept = {}
            for pid, rec in pairs(realmBucket.entityState) do
                if type(rec) ~= "table" or (tonumber(rec.lh) or 0) < entityCutoffHour then
                    realmBucket.entityState[pid] = nil
                else
                    kept[#kept + 1] = { pid = pid, lh = tonumber(rec.lh) or 0 }
                end
            end
            if #kept > maxEntities then
                table.sort(kept, function(a, b) return a.lh < b.lh end)
                local toDrop = #kept - maxEntities
                for i = 1, toDrop do
                    realmBucket.entityState[kept[i].pid] = nil
                end
            end
        end
    end
    return pruned
end

-- Confirmed wipe: resets all saved data and rotates local salt
function Database.Wipe(nowEpoch, seedExtra)
    return Database.CreateDefault(nowEpoch, tostring(seedExtra or "") .. ":wipe")
end
