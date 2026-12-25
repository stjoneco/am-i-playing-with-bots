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

function Database.CreateRealmBucket(realmName, faction, nowEpoch)
    return {
        realm = realmName or "UnknownRealm",
        faction = faction or "UnknownFaction",
        createdAt = tonumber(nowEpoch) or 0,
        hourly = {}, -- keyed by hourIndex (floor(epoch / 3600))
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
        bySource = {},
        categories = {
            human_corroborated = 0,
            automation_anomaly = 0,
            unknown = 0,
        },
        whoScans = {
            runs = 0,
            cappedQueries = 0,
            timeoutQueries = 0,
            okQueries = 0,
        },
    }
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

    -- Schema v1 normalization
    Database.SanitizeSettings(rawDb.settings)
    rawDb.addonVersion = C.ADDON_VERSION
    rawDb.updatedAt = tonumber(nowEpoch) or rawDb.updatedAt or 0
    if type(rawDb.recoveryCount) ~= "number" then
        rawDb.recoveryCount = 0
    end
    return rawDb, false, nil, nil
end

function Database.GetOrCreateRealm(db, realmKey, realmName, faction, nowEpoch)
    if type(db.realms[realmKey]) ~= "table" then
        db.realms[realmKey] = Database.CreateRealmBucket(realmName, faction, nowEpoch)
    end
    local r = db.realms[realmKey]
    if type(r.hourly) ~= "table" then
        r.hourly = {}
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

-- Prune hourly buckets older than retentionDays
function Database.PruneExpired(db, nowEpoch)
    local pruned = 0
    if type(db) ~= "table" or type(db.realms) ~= "table" then
        return 0
    end
    local retentionDays = (db.settings and db.settings.retentionDays) or ns.Constants.DEFAULT_RETENTION_DAYS
    local cutoffHour = ns.Utils.HourBucket((tonumber(nowEpoch) or 0) - (retentionDays * 86400))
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
    end
    return pruned
end

-- Confirmed wipe: resets all saved data and rotates local salt
function Database.Wipe(nowEpoch, seedExtra)
    return Database.CreateDefault(nowEpoch, tostring(seedExtra or "") .. ":wipe")
end
