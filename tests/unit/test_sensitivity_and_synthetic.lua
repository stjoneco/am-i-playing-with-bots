-- tests/unit/test_sensitivity_and_synthetic.lua
-- Milestone 4 Statistical & Sensitivity-Analysis Suite across all 8 SYNTHETIC scenarios (Lua 5.1).
-- IMPORTANT: These are clearly labeled SYNTHETIC datasets testing mathematical invariants;
-- they NEVER represent real-world detection accuracy.

assert(_VERSION == "Lua 5.1", "Statistical tests must run under Lua 5.1")

local ns = AIPWB_LOAD_ADDON()

local passed, failed = 0, 0
local errors = {}

local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then
        passed = passed + 1
    else
        failed = failed + 1
        table.insert(errors, name .. ": " .. tostring(err))
    end
end

local function approx(a, b)
    return math.abs(a - b) < 1e-9
end

test("[SYNTHETIC 1/8] 100% human realm with realistic high Unknown share", function()
    -- Even on a 100% human realm, 75% are quiet/unobserved -> bounds remain wide & honest
    local res = ns.Sensitivity.ComputeBounds(25, 0, 75, { fpRate = 0.0, fnRate = 0.0 })
    assert(res.n == 100)
    assert(approx(res.humanLower, 0.25))
    assert(approx(res.humanUpper, 1.00))
    assert(approx(res.unknownShare, 0.75))
    assert(res.identifiable == false)
end)

test("[SYNTHETIC 2/8] 100% automated realm (bots in B and U)", function()
    local res = ns.Sensitivity.ComputeBounds(0, 30, 70, { fpRate = 0.0, fnRate = 0.0 })
    assert(res.n == 100)
    assert(approx(res.humanLower, 0.00))
    assert(approx(res.humanUpper, 0.70))
    assert(approx(res.anomalyLower, 0.30))
    assert(approx(res.anomalyUpper, 1.00))
    assert(res.identifiable == false)
end)

test("[SYNTHETIC 3/8] Mixed realm (20 H, 10 B, 70 U) NEVER excludes U to report 67% human", function()
    local res = ns.Sensitivity.ComputeBounds(20, 10, 70, { fpRate = 0.0, fnRate = 0.0 })
    assert(res.n == 100)
    assert(approx(res.humanLower, 0.20), "Must be 20%, NEVER 20/30 = 66.7%")
    assert(approx(res.humanUpper, 0.90))
    assert(approx(res.unknownShare, 0.70))
    assert(res.identifiable == false)
end)

test("[SYNTHETIC 4/8] Human-like bots (Playerbots entering H) widen lower bound under fnRate", function()
    local res = ns.Sensitivity.ComputeBounds(40, 10, 50, { fpRate = 0.0, fnRate = 0.50 })
    assert(approx(res.humanLower, 0.40))
    assert(approx(res.adjustedHumanLower, 0.20), "50% false-negative bots in H must drop lower bound to 0.20")
    assert(approx(res.adjustedHumanUpper, 0.90))
end)

test("[SYNTHETIC 5/8] Bot-like humans (farmers/AH goblins/accessibility in B) widen upper bound under fpRate", function()
    local res = ns.Sensitivity.ComputeBounds(20, 40, 40, { fpRate = 0.50, fnRate = 0.0 })
    assert(approx(res.humanUpper, 0.60))
    assert(approx(res.adjustedHumanUpper, 0.80), "50% false-positive humans in B must raise upper bound to 0.80")
end)

test("[SYNTHETIC 6/8] Fabricated /who (high W, zero corroboration) remains 100% Unknown & non-identifiable", function()
    local res = ns.Sensitivity.ComputeBounds(0, 0, 1500, { fpRate = 0.2, fnRate = 0.2 })
    assert(res.n == 1500)
    assert(approx(res.humanLower, 0.0))
    assert(approx(res.humanUpper, 1.0))
    assert(approx(res.unknownShare, 1.0))
    assert(res.identifiable == false)
    assert(res.notice == ns.L.NON_IDENTIFIABLE_NOTICE)
end)

test("[SYNTHETIC 7/8] Manipulated claimed count C vs W rejects mismatched windows and attaches caveats", function()
    -- Mismatched time windows (> 15 min apart) MUST be refused
    local badWin = ns.Sensitivity.CompareWhoToClaimed(500, 2000, {
        wTimestamp = 1798220000,
        cTimestamp = 1798225000,
    })
    assert(badWin.comparable == false and badWin.reason == "incomparable_time_windows")

    -- Matched time windows produce ratio + mandatory caveats (never "bot %")
    local okWin = ns.Sensitivity.CompareWhoToClaimed(500, 2000, {
        wTimestamp = 1798220000,
        cTimestamp = 1798220120,
        wFactionScope = "Alliance",
        unresolvedPartitions = 3,
    })
    assert(okWin.comparable == true)
    assert(approx(okWin.ratio, 0.25))
    assert(#okWin.caveats >= 4, "Must attach faction, truncation, and trust-boundary caveats")
end)

test("[SYNTHETIC 8/8] Inconclusive / empty sample and Chao lower bound handle edge cases safely", function()
    local empty = ns.Sensitivity.ComputeBounds(0, 0, 0, { fpRate = 0.2, fnRate = 0.2 })
    assert(empty.n == 0 and empty.humanLower == nil and empty.identifiable == false)
    assert(empty.notice == ns.L.NON_IDENTIFIABLE_NOTICE)

    local chao = ns.Sensitivity.ChaoLowerBound(100, 20, 10)
    assert(chao.valid == true and chao.lowerBound == 120)
    assert(chao.scope == "observable_niche_only_not_realm_total")

    local chaoZeroF2 = ns.Sensitivity.ChaoLowerBound(50, 10, 0)
    assert(chaoZeroF2.valid == true and chaoZeroF2.lowerBound == 95)
end)

return { passed = passed, failed = failed, errors = errors }
