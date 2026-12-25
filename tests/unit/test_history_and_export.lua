-- tests/unit/test_history_and_export.lua
-- Unit tests for Analysis/History trends, data-quality indicators, and privacy-safe export (Lua 5.1)

assert(_VERSION == "Lua 5.1", "Unit tests must run under Lua 5.1")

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

test("History.SummarizeRealm gates trends until >= 6 hourly buckets exist", function()
    local now = 1798220000
    local db = ns.Database.CreateDefault(now, "Stormstout")
    local rb = ns.Database.GetOrCreateRealm(db, "Stormstout-Alliance", "Stormstout", "Alliance", now)

    for i = 0, 3 do
        local hb = ns.Database.GetOrCreateHourBucket(rb, ns.Utils.HourBucket(now - i * 3600))
        hb.observations = 10
        hb.uniqueCount = 5
        hb.categories.unknown = 5
    end
    local sSparse = ns.History.SummarizeRealm(rb, now, nil)
    assert(sSparse.hoursObserved == 4)
    assert(sSparse.trendAvailable == false, "Must not claim trends with < 6 hours")
    assert(sSparse.dataQuality == "sparse_local_sample")

    for i = 4, 7 do
        local hb = ns.Database.GetOrCreateHourBucket(rb, ns.Utils.HourBucket(now - i * 3600))
        hb.observations = 20
        hb.uniqueCount = 15
        hb.categories.unknown = 15
    end
    local sRich = ns.History.SummarizeRealm(rb, now, nil)
    assert(sRich.hoursObserved == 8)
    assert(sRich.trendAvailable == true)
    assert(sRich.minHourlyUnique == 5 and sRich.maxHourlyUnique == 15)
    assert(sRich.dataQuality == "multi_hour_local_sample")
end)

test("History.ExportAggregateJSON excludes raw character names and includes disclaimer", function()
    local now = 1798220000
    local db = ns.Database.CreateDefault(now, "Stormstout")
    local pipe = ns.Pipeline.New({
        db = db,
        realmKey = "Stormstout-Alliance",
        realmName = "Stormstout",
        faction = "Alliance",
        startedAt = now,
    })
    pipe:Ingest({ source = "public_chat", rawId = "VerySecretCharacterName", timestamp = now, category = "unknown" })

    local exported = ns.History.ExportAggregateJSON(db, "Stormstout-Alliance", now)
    assert(type(exported) == "string" and #exported > 20)
    assert(not exported:find("VerySecretCharacterName", 1, true), "Raw character name MUST NEVER appear in export")
    assert(exported:find('"realmKey":"Stormstout"', 1, true), "Unified cross-faction realmKey expected")
    assert(exported:find('"privacyNotice":"aggregate_only_no_character_names"', 1, true))
    assert(exported:find("Experimental client-side signal projection", 1, true))
    assert(exported:find('"evidenceTiers":', 1, true))
    assert(exported:find('"evidenceStrength":', 1, true))
end)

test("PassiveCollectors.IsPlayerCombatFlag identifies 0x00000400 player bit accurately", function()
    assert(ns.PassiveCollectors.IsPlayerCombatFlag(0x00000511) == true)  -- player + friendly + controller
    assert(ns.PassiveCollectors.IsPlayerCombatFlag(0x00000400) == true)  -- exact player bit
    assert(ns.PassiveCollectors.IsPlayerCombatFlag(0x00000800) == false) -- NPC bit (0x0800)
    assert(ns.PassiveCollectors.IsPlayerCombatFlag(0x00001000) == false) -- Pet bit
    assert(ns.PassiveCollectors.IsPlayerCombatFlag(0) == false)
    assert(ns.PassiveCollectors.IsPlayerCombatFlag(nil) == false)
end)

return { passed = passed, failed = failed, errors = errors }
