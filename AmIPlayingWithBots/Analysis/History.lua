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
local floor = math.floor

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

        out.corroboratedInWorld = out.corroboratedInWorld + (tonumber(b.corroboratedInWorld) or 0)
        out.whoOnly = out.whoOnly + (tonumber(b.whoOnly) or 0)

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
        if type(b.tiers) == "table" then
            out.tiers.human_like = out.tiers.human_like + (tonumber(b.tiers.human_like) or 0)
            out.tiers.likely_human = out.tiers.likely_human + (tonumber(b.tiers.likely_human) or 0)
            out.tiers.unknown = out.tiers.unknown + (tonumber(b.tiers.unknown) or 0)
            out.tiers.likely_bot_like = out.tiers.likely_bot_like + (tonumber(b.tiers.likely_bot_like) or 0)
            out.tiers.bot_like = out.tiers.bot_like + (tonumber(b.tiers.bot_like) or 0)
        elseif type(b.categories) == "table" then
            out.tiers.likely_human = out.tiers.likely_human + (tonumber(b.categories.human_corroborated) or 0)
            out.tiers.unknown = out.tiers.unknown + (tonumber(b.categories.unknown) or 0)
            out.tiers.likely_bot_like = out.tiers.likely_bot_like + (tonumber(b.categories.automation_anomaly) or 0)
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
function History.ExportAggregateJSON(db, realmKey, nowEpoch, sessionSummary)
    local unifiedKey = (ns.Database and ns.Database.NormalizeRealmKey)
        and ns.Database.NormalizeRealmKey(realmKey) or (realmKey or "Unknown")
    local realmBucket = (type(db) == "table" and type(db.realms) == "table")
        and (db.realms[unifiedKey] or db.realms[realmKey]) or nil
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

    local histTierTotal = (summary.tiers.human_like or 0)
        + (summary.tiers.likely_human or 0)
        + (summary.tiers.unknown or 0)
        + (summary.tiers.likely_bot_like or 0)
        + (summary.tiers.bot_like or 0)
    local hasHydratedState = (sessionSummary and type(sessionSummary.tiers) == "table" and (sessionSummary.uniqueObserved or 0) > 0)
    local useHydrated = hasHydratedState and ((sessionSummary.uniqueObserved or 0) >= (summary.maxHourlyUnique or 0) or histTierTotal == 0)

    local activeTiers = useHydrated and sessionSummary.tiers or summary.tiers
    local corrWorld = useHydrated and (tonumber(sessionSummary.corroboratedInWorld) or 0) or summary.corroboratedInWorld
    local whoOnly = useHydrated and (tonumber(sessionSummary.whoOnly) or 0) or summary.whoOnly

    local strength = ns.EvidenceScorer and ns.EvidenceScorer.ComputeEvidenceStrength(summary, sessionSummary) or {
        label = "Very Low",
        points = 0,
        capped = false,
        maxPossibleLabel = "Moderate (Client-Side Limit)",
    }

    local projJson = "null"
    local announcedC = realmBucket and tonumber(realmBucket.announcedOnline) or nil
    if announcedC and announcedC > 0 and ns.EvidenceScorer then
        local proj = ns.EvidenceScorer.ProjectAnnounced(activeTiers, announcedC, {
            scope = "unified_realm_cross_faction",
        })
        if proj and proj.valid then
            projJson = format(
                '{"scope":%s,"announcedC":%.0f,"localObservedN":%d,"unobservedGap":%.0f,"projected":{"human_like":%.0f,"likely_human":%.0f,"unknown":%.0f,"likely_bot_like":%.0f,"bot_like":%.0f},"projectedRealPlayers":%.0f,"manskiHumanRange":{"min":%.0f,"max":%.0f}}',
                jsonEscape(proj.scope),
                proj.announcedC,
                proj.localObservedN,
                proj.unobservedGap,
                proj.projected.human_like,
                proj.projected.likely_human,
                proj.projected.unknown,
                proj.projected.likely_bot_like,
                proj.projected.bot_like,
                proj.projectedRealPlayers,
                proj.manski.lowerCount,
                proj.manski.upperCount
            )
        end
    end

    return format(
        '{"schemaVersion":%d,"addonVersion":%s,"realmKey":%s,"realmScope":"unified_cross_faction","exportedAt":%.0f,"privacyNotice":"aggregate_only_no_character_names","disclaimer":%s,"hoursObserved":%d,"dataQuality":%s,"evidenceStrength":{"label":%s,"points":%d,"capped":%s,"maxPossible":%s},"totalObservations":%d,"corroboratedInWorld":%d,"whoOnly":%d,"evidenceTiers":{"human_like":%d,"likely_human":%d,"unknown":%d,"likely_bot_like":%d,"bot_like":%d},"categoryCharacterHours":{"human_corroborated":%d,"automation_anomaly":%d,"unknown":%d},"onDemandProjection":%s,"whoScans":{"runs":%d,"capped":%d,"unresolvedPartitions":%d,"timeouts":%d},"bySource":{%s},"hourly":[%s]}',
        (db and db.schemaVersion) or ns.Constants.SCHEMA_VERSION,
        jsonEscape((db and db.addonVersion) or ns.Constants.ADDON_VERSION),
        jsonEscape(unifiedKey),
        floor(tonumber(nowEpoch) or 0),
        jsonEscape(ns.L and ns.L.PROJECTION_DISCLAIMER or "Experimental client-side signal projection—not server ground truth."),
        summary.hoursObserved,
        jsonEscape(summary.dataQuality),
        jsonEscape(strength.label),
        strength.points,
        strength.capped and "true" or "false",
        jsonEscape(strength.maxPossibleLabel),
        summary.totalObservations,
        corrWorld,
        whoOnly,
        tonumber(activeTiers.human_like) or 0,
        tonumber(activeTiers.likely_human) or 0,
        tonumber(activeTiers.unknown) or 0,
        tonumber(activeTiers.likely_bot_like) or 0,
        tonumber(activeTiers.bot_like) or 0,
        summary.categories.human_corroborated,
        summary.categories.automation_anomaly,
        summary.categories.unknown,
        projJson,
        summary.whoRuns,
        summary.whoCapped,
        summary.whoUnresolved,
        summary.whoTimeouts,
        tconcat(srcParts, ","),
        tconcat(bucketParts, ",")
    )
end
