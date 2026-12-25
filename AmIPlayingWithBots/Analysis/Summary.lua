-- Analysis/Summary.lua
-- Descriptive observable summary & Manski (1990) observed-sample partial-identification bounds.
-- Hard constraint: NEVER exclude Unknown/Insufficiently Observed to inflate a "human %".

local _, ns = ...

local Summary = {}
ns.Summary = Summary

local pairs = pairs

function Summary.ComputeManskiBounds(hCount, bCount, uCount)
    local h = tonumber(hCount) or 0
    local b = tonumber(bCount) or 0
    local u = tonumber(uCount) or 0
    local n = h + b + u
    if n <= 0 then
        return {
            n = 0,
            h = 0,
            b = 0,
            u = 0,
            humanLower = nil,
            humanUpper = nil,
            anomalyLower = nil,
            anomalyUpper = nil,
            unknownShare = nil,
            identifiable = false,
            notice = ns.L and ns.L.NON_IDENTIFIABLE_NOTICE
                or "Insufficient evidence to estimate the human-controlled population reliably.",
        }
    end
    return {
        n = n,
        h = h,
        b = b,
        u = u,
        humanLower = h / n,
        humanUpper = (h + u) / n,
        anomalyLower = b / n,
        anomalyUpper = (b + u) / n,
        unknownShare = u / n,
        -- Client-side observation alone cannot establish ground-truth human %
        identifiable = false,
        notice = ns.L and ns.L.NON_IDENTIFIABLE_NOTICE
            or "Insufficient evidence to estimate the human-controlled population reliably.",
    }
end

function Summary.BuildSessionSummary(session)
    local C = ns.Constants
    local h, b, u = 0, 0, 0
    if type(session) == "table" and type(session.categoryCounts) == "table" then
        -- O(1) incremental category read (avoids O(N) scan on every Ingest)
        h = tonumber(session.categoryCounts[C.CATEGORY_HUMAN_CORROBORATED]) or 0
        b = tonumber(session.categoryCounts[C.CATEGORY_AUTOMATION_ANOMALY]) or 0
        u = tonumber(session.categoryCounts[C.CATEGORY_UNKNOWN]) or 0
    elseif type(session) == "table" and type(session.entities) == "table" then
        for _, ent in pairs(session.entities) do
            if ent.category == C.CATEGORY_HUMAN_CORROBORATED then
                h = h + 1
            elseif ent.category == C.CATEGORY_AUTOMATION_ANOMALY then
                b = b + 1
            else
                u = u + 1
            end
        end
    end
    local tiers = {
        human_like = 0,
        likely_human = 0,
        unknown = 0,
        likely_bot_like = 0,
        bot_like = 0,
    }
    if type(session) == "table" and type(session.tierCounts) == "table" then
        tiers.human_like = tonumber(session.tierCounts[C.TIER_HUMAN_LIKE]) or 0
        tiers.likely_human = tonumber(session.tierCounts[C.TIER_LIKELY_HUMAN]) or 0
        tiers.unknown = tonumber(session.tierCounts[C.TIER_UNKNOWN]) or 0
        tiers.likely_bot_like = tonumber(session.tierCounts[C.TIER_LIKELY_BOT_LIKE]) or 0
        tiers.bot_like = tonumber(session.tierCounts[C.TIER_BOT_LIKE]) or 0
    else
        tiers.unknown = u
        tiers.likely_human = h
        tiers.likely_bot_like = b
    end
    local bounds = Summary.ComputeManskiBounds(h, b, u)
    return {
        totalObservations = (session and session.totalObservations) or 0,
        rejectedObservations = (session and session.rejectedObservations) or 0,
        uniqueObserved = bounds.n,
        corroboratedInWorld = (session and tonumber(session.corroboratedInWorld)) or 0,
        whoOnly = (session and tonumber(session.whoOnly)) or 0,
        humanCorroborated = h,
        automationAnomaly = b,
        unknownObserved = u,
        tiers = tiers,
        bounds = bounds,
        bySource = (session and session.bySource) or {},
    }
end
