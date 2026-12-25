-- tests/unit/test_who_census.lua
-- Unit tests for WhoCensus query building, recursive subdivision, and Gate B policy enforcement (Lua 5.1)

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

test("BuildQueryString formats level, class, race, and zone filters for 5.4.8", function()
    assert(ns.WhoCensus.BuildQueryString({ minLevel = 1, maxLevel = 29 }) == "1-29")
    assert(ns.WhoCensus.BuildQueryString({ minLevel = 90, maxLevel = 90, className = "Monk" }) == '90-90 c-"Monk"')
    assert(ns.WhoCensus.BuildQueryString({ minLevel = 90, maxLevel = 90, className = "Paladin", raceName = "Human" }) == '90-90 c-"Paladin" r-"Human"')
end)

test("SubdividePartition splits level range -> single level -> class -> race -> nil leaf", function()
    local s1 = ns.WhoCensus.SubdividePartition({ minLevel = 1, maxLevel = 10 }, "Alliance")
    assert(#s1 == 2 and s1[1].minLevel == 1 and s1[1].maxLevel == 5 and s1[2].minLevel == 6 and s1[2].maxLevel == 10)

    local s2 = ns.WhoCensus.SubdividePartition({ minLevel = 90, maxLevel = 90 }, "Alliance")
    assert(#s2 == 11, "MoP 5.4.8 must subdivide single level into 11 classes")

    local s3 = ns.WhoCensus.SubdividePartition({ minLevel = 90, maxLevel = 90, className = "Monk" }, "Alliance")
    assert(#s3 == 7, "Alliance MoP 5.4.8 has 7 races including Pandaren")

    local s4 = ns.WhoCensus.SubdividePartition({ minLevel = 90, maxLevel = 90, className = "Monk", raceName = "Pandaren" }, "Alliance")
    assert(s4 == nil, "Atomic leaf (level + class + race) must return nil so it is recorded unresolved")
end)

test("WhoCensus refuses to start without explicit Gate B opt-in confirmation", function()
    local db = ns.Database.CreateDefault(1798220000, "Stormstout")
    local census = ns.WhoCensus.New({ db = db })
    assert(census:IsEnabled() == false)
    local ok, err = census:Start()
    assert(ok == false and err == "opt_in_required")
end)

test("WhoCensus enforces minimum 5s interval floor", function()
    local db = ns.Database.CreateDefault(1798220000, "Stormstout")
    local census = ns.WhoCensus.New({ db = db })
    assert(census:SetIntervalSec(1) == 5)
    assert(census:GetIntervalSec() == 5)
    assert(census:SetIntervalSec(15) == 15)
end)

return { passed = passed, failed = failed, errors = errors }
