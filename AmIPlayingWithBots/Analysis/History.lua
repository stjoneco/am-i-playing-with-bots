-- Analysis/History.lua
-- Time-windowed historical rollups, density-gated trends, qualitative data-quality indicators,
-- and privacy-safe aggregate export (ZERO raw character names or chat text). Pure Lua 5.1.

local _, ns = ...

local History = {}
ns.History = History

local pairs = pairs
local ipairs = ipairs
local tinsert = table.insert
local tsort = table.sort
local tconcat = table.concat
local format = string.format
local tonumber = tonumber

-- Minimum distinct hourly buckets before showing trend summaries
History.MIN_HOURS_FOR_TRENDS = 6

function History.SummarizeRealm(realmBucket, nowEpoch, windowHours)
    local out = {
        hoursObserved = 0,
        totalObservations = 0,
        sumHourlyUnique = 0,
        avgHourlyUnique = 0,
        minHourlyUnique = nil,
        maxHourlyUnique = nil,
        whoRuns = 0,
        whoCapped = 0,
        whoUnresolved = 0,
        whoTimeouts = 0,
        bySource = {},
        categories = {
            human_corroborated = 0,
            automation_anomaly = 0,
            unknown = 0,
        },
        trendAvailable = false,
        dataQuality = "insufficient",
        buckets = {},
    }

    if type(realmBucket) ~= "table" or type(realmBucket.hourly) ~= "table" then
        return out
    end

    local cutoffHour = nil
    if windowHours and windowHours > 0 and tonumber(nowEpoch) then
        cutoffHour = ns.Utils.HourBucket(nowEpoch) - windowHours + 1
    end

    local keys = {}
    for k, b in pairs(realmBucket.hourly) do
        local h = tonumber(k)
        if h and type(b) == "table" and (not cutoffHour or h >= cutoffHour) then
            tinsert(keys, h)
        end
    end
    tsort(keys)

    for _, h in ipairs(keys) do
        local b = realmBucket.hourly[h]
        local u = tonumber(b.uniqueCount) or 0
        local obs = tonumber(b.observations) or 0
        out.hoursObserved = out.hoursObserved + 1
        out.totalObservations = out.totalObservations + obs
        out.sumHourlyUnique = out.sumHourlyUnique + u
        if out.minHourlyUnique == nil or u < out.minHourlyUnique then
            out.minHourlyUnique = u
        end
        if out.maxHourlyUnique == nil or u > out.maxHourlyUnique then
            out.maxHourlyUnique = u
        end

        if type(b.bySource) == "table" then
            for src, cnt in pairs(b.bySource) do
                out.bySource[src] = (out.bySource[src] or 0) + (tonumber(cnt) or 0)
            end
        end
        if type(b.categories) == "table" then
            out.categories.human_corroborated = out.categories.human_corroborated + (tonumber(b.categories.human_corroborated) or 0)
            out.categories.automation_anomaly = out.categories.automation_anomaly + (tonumber(b.categories.automation_anomaly) or 0)
            out.categories.unknown = out.categories.unknown + (tonumber(b.categories.unknown) or 0)
        end
        if type(b.whoScans) == "table" then
            out.whoRuns = out.whoRuns + (tonumber(b.whoScans.runs) or 0)
            out.whoCapped = out.whoCapped + (tonumber(b.whoScans.cappedQueries) or 0)
            out.whoUnresolved = out.whoUnresolved + (tonumber(b.whoScans.unresolvedPartitions) or 0)
            out.whoTimeouts = out.whoTimeouts + (tonumber(b.whoScans.timeoutQueries) or 0)
        end

        tinsert(out.buckets, {
            hourIndex = h,
            observations = obs,
            uniqueCount = u,
        })
    end

    if out.hoursObserved > 0 then
        out.avgHourlyUnique = out.sumHourlyUnique / out.hoursObserved
    end
    out.trendAvailable = (out.hoursObserved >= History.MIN_HOURS_FOR_TRENDS)

    -- Qualitative data-quality label (never a fake reliability %)
    if out.hoursObserved == 0 then
        out.dataQuality = "none"
    elseif out.hoursObserved < History.MIN_HOURS_FOR_TRENDS then
        out.dataQuality = "sparse_local_sample"
    elseif out.whoTimeouts > 0 or out.whoCapped > 0 then
        out.dataQuality = "multi_hour_with_truncation_or_timeouts"
    else
        out.dataQuality = "multi_hour_local_sample"
    end

    return out
end

-- Escape string for JSON export
local function jsonEscape(s)
    s = tostring(s or "")
    s = s:gsub("\\", "\\\\"):gsub('"', '\\"'):gsub("\n", "\\n"):gsub("\r", "\\r")
    return '"' .. s .. '"'
end

-- Privacy-safe aggregate JSON export (guaranteed ZERO raw character names or chat text)
function History.ExportAggregateJSON(db, realmKey, nowEpoch)
    local realmBucket = (type(db) == "table" and type(db.realms) == "table") and db.realms[realmKey] or nil
    local summary = History.SummarizeRealm(realmBucket, nowEpoch, nil)
    local bucketParts = {}
    for _, b in ipairs(summary.buckets) do
        tinsert(bucketParts, format('{"hourIndex":%d,"observations":%d,"uniqueCount":%d}',
            b.hourIndex, b.observations, b.uniqueCount))
    end
    local srcKeys = {}
    for k in pairs(summary.bySource) do
        tinsert(srcKeys, k)
    end
    tsort(srcKeys)
    local srcParts = {}
    for _, k in ipairs(srcKeys) do
        tinsert(srcParts, format("%s:%d", jsonEscape(k), summary.bySource[k]))
    end

    return format(
        '{"schemaVersion":%d,"addonVersion":%s,"realmKey":%s,"exportedAt":%d,"privacyNotice":"aggregate_only_no_character_names","disclaimer":%s,"hoursObserved":%d,"dataQuality":%s,"totalObservations":%d,"categoryCharacterHours":{"human_corroborated":%d,"automation_anomaly":%d,"unknown":%d},"whoScans":{"runs":%d,"capped":%d,"unresolvedPartitions":%d,"timeouts":%d},"bySource":{%s},"hourly":[%s]}',
        (db and db.schemaVersion) or ns.Constants.SCHEMA_VERSION,
        jsonEscape((db and db.addonVersion) or ns.Constants.ADDON_VERSION),
        jsonEscape(realmKey or "Unknown"),
        tonumber(nowEpoch) or 0,
        jsonEscape(ns.L and ns.L.NON_IDENTIFIABLE_NOTICE or "Insufficient evidence to estimate the human-controlled population reliably."),
        summary.hoursObserved,
        jsonEscape(summary.dataQuality),
        summary.totalObservations,
        summary.categories.human_corroborated,
        summary.categories.automation_anomaly,
        summary.categories.unknown,
        summary.whoRuns,
        summary.whoCapped,
        summary.whoUnresolved,
        summary.whoTimeouts,
        tconcat(srcParts, ","),
        tconcat(bucketParts, ",")
    )
end
