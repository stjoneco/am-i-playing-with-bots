-- Analysis/EvidenceScorer.lua
-- Transparent, deterministic 5-tier behavioral evidence scorer, on-demand projection against
-- Announced Online (C) with Manski bounds, and honestly capped Evidence Strength meter.
-- Pure Lua 5.1; zero per-player accusation lists; Unknown/Insufficient is NEVER dropped.

local _, ns = ...

local EvidenceScorer = {}
ns.EvidenceScorer = EvidenceScorer

local floor = math.floor
local max = math.max
local pairs = pairs
local tonumber = tonumber

-- Transparent, inspectable rule thresholds (documented in docs/METHODOLOGY.md & ADR-008)
EvidenceScorer.THRESHOLDS = {
    -- Tier 5: Bot-Like (strong compounding anomalies, zero passive corroboration)
    BOT_LIKE_MIN_HOURS = 18,
    BOT_LIKE_MIN_WHO_SCANS = 10,
    BOT_LIKE_MIN_ANOMALIES = 2,

    -- Tier 4: Likely Bot-Like (moderate anomaly signals)
    LIKELY_BOT_MIN_WHO_SCANS = 5,
    LIKELY_BOT_MIN_HOURS = 3,
    LIKELY_BOT_MIN_ANOMALIES = 1,

    -- Tier 1: Human-Like (strong multi-source passive corroboration, zero anomalies)
    HUMAN_LIKE_MIN_PASSIVE_SOURCES_MULTI_HR = 2,
    HUMAN_LIKE_MIN_HOURS = 2,
    HUMAN_LIKE_MIN_PASSIVE_SOURCES_SINGLE_HR = 3,

    -- Tier 2: Likely Human (moderate passive corroboration, zero anomalies)
    LIKELY_HUMAN_MIN_PASSIVE_SOURCES = 1,
}

EvidenceScorer.PROJECTION_DISCLAIMER = "Experimental client-side signal projection—not server ground truth."
EvidenceScorer.STRENGTH_CAP_LABEL = "Moderate (Client-Side Limit)"
EvidenceScorer.STRENGTH_CAP_REASON = "Client-side observation can never reach High/Certain because server-side bots and server-controlled counters remain outside the client's trust boundary."

-- Classify a single ephemeral in-memory pseudonymized entity into one of 5 transparent tiers.
-- Returns: tier, corroboratedInWorld (bool), whoOnly (bool)
function EvidenceScorer.ClassifyEntity(ent)
    local C = ns.Constants
    local T = EvidenceScorer.THRESHOLDS
    if type(ent) ~= "table" then
        return C.TIER_UNKNOWN, false, false
    end

    local passiveSources = tonumber(ent.passiveSourceCount) or 0
    local whoScans = tonumber(ent.whoScans) or 0
    local distinctHours = tonumber(ent.distinctHourCount) or 1
    local anomalies = tonumber(ent.anomalyFlags) or 0

    local corroborated = passiveSources >= 1
    local whoOnly = (passiveSources == 0) and (whoScans >= 1)

    -- 1. Bot-Like (strong compounding anomalies)
    if (distinctHours >= T.BOT_LIKE_MIN_HOURS and passiveSources == 0 and whoScans >= T.BOT_LIKE_MIN_WHO_SCANS)
        or (anomalies >= T.BOT_LIKE_MIN_ANOMALIES and passiveSources == 0) then
        return C.TIER_BOT_LIKE, corroborated, whoOnly
    end

    -- 2. Likely Bot-Like (moderate anomaly signals)
    if (whoScans >= T.LIKELY_BOT_MIN_WHO_SCANS and distinctHours >= T.LIKELY_BOT_MIN_HOURS and passiveSources == 0)
        or (anomalies >= T.LIKELY_BOT_MIN_ANOMALIES and passiveSources <= 1) then
        return C.TIER_LIKELY_BOT_LIKE, corroborated, whoOnly
    end

    -- 3. Human-Like (strong multi-source corroboration, zero anomalies)
    if anomalies == 0 and (
        (passiveSources >= T.HUMAN_LIKE_MIN_PASSIVE_SOURCES_MULTI_HR and distinctHours >= T.HUMAN_LIKE_MIN_HOURS)
        or (passiveSources >= T.HUMAN_LIKE_MIN_PASSIVE_SOURCES_SINGLE_HR)
    ) then
        return C.TIER_HUMAN_LIKE, corroborated, whoOnly
    end

    -- 4. Likely Human (moderate passive corroboration, zero anomalies)
    if anomalies == 0 and passiveSources >= T.LIKELY_HUMAN_MIN_PASSIVE_SOURCES then
        return C.TIER_LIKELY_HUMAN, corroborated, whoOnly
    end

    -- 5. Unknown / Insufficient (default fallback; never forced into a side)
    return C.TIER_UNKNOWN, corroborated, whoOnly
end

-- Map 5-tier label to legacy 3-bucket category for Manski bounds compatibility
function EvidenceScorer.TierToLegacyCategory(tier)
    local C = ns.Constants
    if tier == C.TIER_HUMAN_LIKE or tier == C.TIER_LIKELY_HUMAN then
        return C.CATEGORY_HUMAN_CORROBORATED
    elseif tier == C.TIER_BOT_LIKE or tier == C.TIER_LIKELY_BOT_LIKE then
        return C.CATEGORY_AUTOMATION_ANOMALY
    end
    return C.CATEGORY_UNKNOWN
end

-- On-demand micro-to-macro projection of local 5-tier signal shares onto Announced Online (C).
-- Hard constraints:
--   * Never drops Unknown/Insufficient from denominators.
--   * Always pairs projection with honest Manski [Min, Max] range and Unobserved Gap (C - N).
--   * Default scope is Unified Realm (Cross-Faction).
function EvidenceScorer.ProjectAnnounced(tierCounts, announcedC, opts)
    local C = ns.Constants
    opts = opts or {}
    local cVal = floor(tonumber(announcedC) or 0)
    if cVal <= 0 then
        return {
            valid = false,
            reason = "invalid_announced_count",
            disclaimer = EvidenceScorer.PROJECTION_DISCLAIMER,
        }
    end

    local tc = type(tierCounts) == "table" and tierCounts or {}
    local hLike = max(0, floor(tonumber(tc[C.TIER_HUMAN_LIKE]) or 0))
    local lHuman = max(0, floor(tonumber(tc[C.TIER_LIKELY_HUMAN]) or 0))
    local unk = max(0, floor(tonumber(tc[C.TIER_UNKNOWN]) or 0))
    local lBot = max(0, floor(tonumber(tc[C.TIER_LIKELY_BOT_LIKE]) or 0))
    local bLike = max(0, floor(tonumber(tc[C.TIER_BOT_LIKE]) or 0))

    local n = hLike + lHuman + unk + lBot + bLike
    if n <= 0 then
        return {
            valid = false,
            reason = "no_local_observations",
            announcedC = cVal,
            disclaimer = EvidenceScorer.PROJECTION_DISCLAIMER,
        }
    end

    local shares = {
        human_like = hLike / n,
        likely_human = lHuman / n,
        unknown = unk / n,
        likely_bot_like = lBot / n,
        bot_like = bLike / n,
    }

    local projected = {
        human_like = floor(cVal * shares.human_like + 0.5),
        likely_human = floor(cVal * shares.likely_human + 0.5),
        unknown = floor(cVal * shares.unknown + 0.5),
        likely_bot_like = floor(cVal * shares.likely_bot_like + 0.5),
        bot_like = floor(cVal * shares.bot_like + 0.5),
    }

    -- Projected real-player estimate strictly excludes Unknown (never inflates by dropping Unknown)
    local projectedRealPlayers = projected.human_like + projected.likely_human
    local projectedBotLike = projected.likely_bot_like + projected.bot_like
    local unobservedGap = max(0, cVal - n)

    -- Honest Manski worst-case bounds over C (treating Unknown as [0% .. 100%] human)
    local manskiLowerShare = (hLike + lHuman) / n
    local manskiUpperShare = (hLike + lHuman + unk) / n
    local manskiLowerCount = floor(cVal * manskiLowerShare + 0.5)
    local manskiUpperCount = floor(cVal * manskiUpperShare + 0.5)

    return {
        valid = true,
        scope = opts.scope or "unified_realm_cross_faction",
        announcedC = cVal,
        localObservedN = n,
        observedCoverageShare = n / cVal,
        unobservedGap = unobservedGap,
        shares = shares,
        projected = projected,
        projectedRealPlayers = projectedRealPlayers,
        projectedBotLike = projectedBotLike,
        manski = {
            lowerShare = manskiLowerShare,
            upperShare = manskiUpperShare,
            lowerCount = manskiLowerCount,
            upperCount = manskiUpperCount,
        },
        disclaimer = EvidenceScorer.PROJECTION_DISCLAIMER,
    }
end

-- Dynamic Evidence Strength / Confidence Meter — explicitly capped at "Moderate (Client-Side Limit)".
function EvidenceScorer.ComputeEvidenceStrength(histSummary, sessionSummary)
    local C = ns.Constants
    local hours = (histSummary and tonumber(histSummary.hoursObserved)) or 0
    local bySource = (histSummary and type(histSummary.bySource) == "table" and histSummary.bySource)
        or (sessionSummary and type(sessionSummary.bySource) == "table" and sessionSummary.bySource)
        or {}
    local whoRuns = (histSummary and tonumber(histSummary.whoRuns)) or 0
    local whoTimeouts = (histSummary and tonumber(histSummary.whoTimeouts)) or 0
    local whoUnresolved = (histSummary and tonumber(histSummary.whoUnresolved)) or 0
    local uniqueObs = (sessionSummary and tonumber(sessionSummary.uniqueObserved)) or 0
    if histSummary and tonumber(histSummary.maxHourlyUnique) and histSummary.maxHourlyUnique > uniqueObs then
        uniqueObs = histSummary.maxHourlyUnique
    end

    local passiveSourcesActive = 0
    for src, cnt in pairs(bySource) do
        if src ~= C.SOURCE_WHO_CENSUS and (tonumber(cnt) or 0) > 0 then
            passiveSourcesActive = passiveSourcesActive + 1
        end
    end

    local pts = 0
    -- 1. Temporal / circadian coverage (up to 35 pts)
    if hours >= 72 then
        pts = pts + 35
    elseif hours >= 24 then
        pts = pts + 25
    elseif hours >= 6 then
        pts = pts + 15
    elseif hours >= 1 then
        pts = pts + 5
    end

    -- 2. Passive source overlap (up to 25 pts)
    if passiveSourcesActive >= 5 then
        pts = pts + 25
    elseif passiveSourcesActive >= 3 then
        pts = pts + 15
    elseif passiveSourcesActive >= 1 then
        pts = pts + 5
    end

    -- 3. Clean /who coverage (up to 25 pts)
    if whoRuns >= 3 and whoTimeouts == 0 and whoUnresolved == 0 then
        pts = pts + 25
    elseif whoRuns >= 1 and whoTimeouts == 0 and whoUnresolved == 0 then
        pts = pts + 15
    elseif whoRuns >= 1 then
        pts = pts + 5
    end

    -- 4. Multi-day sample depth (up to 15 pts)
    if uniqueObs >= 500 and hours >= 24 then
        pts = pts + 15
    elseif uniqueObs >= 200 and hours >= 6 then
        pts = pts + 8
    end

    local label
    if pts >= 75 then
        label = EvidenceScorer.STRENGTH_CAP_LABEL
    elseif pts >= 50 then
        label = "Low-Moderate"
    elseif pts >= 25 then
        label = "Low"
    else
        label = "Very Low"
    end

    return {
        points = pts,
        label = label,
        maxPossibleLabel = EvidenceScorer.STRENGTH_CAP_LABEL,
        capped = (pts >= 75),
        hoursObserved = hours,
        passiveSourcesActive = passiveSourcesActive,
        whoRuns = whoRuns,
        reason = EvidenceScorer.STRENGTH_CAP_REASON,
    }
end
