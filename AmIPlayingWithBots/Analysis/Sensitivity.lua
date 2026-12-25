-- Analysis/Sensitivity.lua
-- Manski (1990) partial-identification sensitivity bounds, Chao (1987) observable lower bound,
-- and time-window-validated W vs C contextual comparison (Pure Lua 5.1).
-- Hard constraints:
--   * NEVER drop Unknown/Insufficiently Observed from denominators.
--   * NEVER emit calibrated human-% point estimates or realm-wide confidence intervals.
--   * Always emit the explicit non-identifiability notice when human population cannot be isolated.

local _, ns = ...

local Sensitivity = {}
ns.Sensitivity = Sensitivity

local abs = math.abs
local min = math.min
local max = math.max
local floor = math.floor

-- Manski bounds + explicit misclassification sensitivity (fpRate on B, fnRate on H)
function Sensitivity.ComputeBounds(hCount, bCount, uCount, opts)
    opts = opts or {}
    local base = ns.Summary.ComputeManskiBounds(hCount, bCount, uCount)
    local fpRate = ns.Utils.Clamp(tonumber(opts.fpRate) or 0.0, 0.0, 1.0)
    local fnRate = ns.Utils.Clamp(tonumber(opts.fnRate) or 0.0, 0.0, 1.0)

    if base.n <= 0 then
        base.fpRate = fpRate
        base.fnRate = fnRate
        base.adjustedHumanLower = nil
        base.adjustedHumanUpper = nil
        return base
    end

    -- Under fnRate (bots misclassified into H) and fpRate (humans misclassified into B):
    -- Worst-case minimum humans = H * (1 - fnRate)
    -- Worst-case maximum humans = H + U + B * fpRate
    local adjLower = max(0, (base.h * (1 - fnRate)) / base.n)
    local adjUpper = min(1, (base.h + base.u + base.b * fpRate) / base.n)

    base.fpRate = fpRate
    base.fnRate = fnRate
    base.adjustedHumanLower = adjLower
    base.adjustedHumanUpper = adjUpper
    base.width = adjUpper - adjLower
    base.identifiable = false
    base.notice = ns.L and ns.L.NON_IDENTIFIABLE_NOTICE
        or "Insufficient evidence to estimate the human-controlled population reliably."
    return base
end

-- Chao (1987) nonparametric lower bound on OBSERVABLE unique characters in sampled niche ONLY
-- Never estimates total realm population or human/bot split.
function Sensitivity.ChaoLowerBound(sObs, f1, f2)
    local s = tonumber(sObs) or 0
    local ones = tonumber(f1) or 0
    local twos = tonumber(f2) or 0
    if s <= 0 or ones < 0 or twos < 0 then
        return {
            valid = false,
            lowerBound = nil,
            scope = "observable_niche_only_not_realm_total",
        }
    end
    local extra
    if twos > 0 then
        extra = (ones * ones) / (2 * twos)
    else
        extra = (ones * (ones - 1)) / 2
    end
    return {
        valid = true,
        sObs = s,
        lowerBound = floor(s + extra + 0.5),
        scope = "observable_niche_only_not_realm_total",
    }
end

-- Time-window-checked contextual comparison of W (/who unique) vs C (manual claimed count)
-- Never reports W/C as a "human %" or "legitimacy rating".
function Sensitivity.CompareWhoToClaimed(wCount, cCount, opts)
    opts = opts or {}
    local w = tonumber(wCount)
    local c = tonumber(cCount)
    local wTime = tonumber(opts.wTimestamp)
    local cTime = tonumber(opts.cTimestamp)
    local maxDrift = tonumber(opts.maxWindowDriftSec) or 900 -- 15 min default

    if not w or not c or w < 0 or c <= 0 then
        return {
            comparable = false,
            reason = "invalid_counts",
            ratio = nil,
            caveats = { "Both W (>= 0) and C (> 0) are required." },
        }
    end

    if not wTime or not cTime or abs(wTime - cTime) > maxDrift then
        return {
            comparable = false,
            reason = "incomparable_time_windows",
            ratio = nil,
            caveats = { "Time windows for W and C do not overlap within allowed drift; comparison refused." },
        }
    end

    local caveats = {
        "W/C is NOT a human or bot percentage.",
        "Server counters (C) are inside the server's trust boundary and may cache or sum both factions.",
    }
    if opts.wFactionScope ~= "Both" then
        table.insert(caveats, "Single-faction /who (W) compared against potentially dual-faction C.")
    end
    if (tonumber(opts.unresolvedPartitions) or 0) > 0 then
        table.insert(caveats, "Census W is incomplete/truncated due to unresolved capped partitions.")
    end
    if (tonumber(opts.timeoutQueries) or 0) > 0 then
        table.insert(caveats, "Census W is incomplete due to timed-out queries.")
    end

    return {
        comparable = true,
        reason = nil,
        w = w,
        c = c,
        ratio = w / c,
        caveats = caveats,
        notice = ns.L and ns.L.NON_IDENTIFIABLE_NOTICE
            or "Insufficient evidence to estimate the human-controlled population reliably.",
    }
end
