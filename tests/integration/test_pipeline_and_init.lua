-- tests/integration/test_pipeline_and_init.lua
-- Integration tests for 8-stage Pipeline, Adapter548, and App lifecycle under WoW 5.4.8 mock (Lua 5.1)

assert(_VERSION == "Lua 5.1", "Integration tests must run under Lua 5.1")

local Mock = AIPWB_LOAD_FILE("tests/mocks/wow_548_mock.lua")
local Fixtures = AIPWB_LOAD_FILE("tests/fixtures/sample_observations.lua")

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

test("Adapter548 detects 5.4.8 build, capabilities, and runs OnUpdate timers without C_Timer", function()
    local ctrl = Mock.CreateEnv({ epoch = Fixtures.baseEpoch })
    Mock.InstallGlobals(ctrl.env)
    local ns = AIPWB_LOAD_ADDON()

    local adapter = ns.Adapter548.New(ctrl.env)
    local info = adapter:GetClientInfo()
    assert(info.version == "5.4.8")
    assert(info.tocVersion == 50400)
    assert(info.isTarget548 == true)
    assert(info.luaVersion == "Lua 5.1")

    local caps = adapter:DetectCapabilities()
    assert(caps.hasSendWho == true)
    assert(caps.hasCTimer == false, "Stock 5.4.8 must NOT expose C_Timer")

    local fired = 0
    adapter:ScheduleAfter(2.0, function() fired = fired + 1 end)
    ctrl.AdvanceTime(1.0)
    assert(fired == 0)
    ctrl.AdvanceTime(1.5)
    assert(fired == 1, "OnUpdate timer must fire after elapsed >= delay")
end)

test("Pipeline ingests, validates, pseudonymizes, deduplicates, stores, and aggregates", function()
    local ctrl = Mock.CreateEnv({ epoch = Fixtures.baseEpoch })
    Mock.InstallGlobals(ctrl.env)
    local ns = AIPWB_LOAD_ADDON()

    local db = ns.Database.CreateDefault(Fixtures.baseEpoch, "Stormstout")
    local updates = 0
    local pipe = ns.Pipeline.New({
        db = db,
        realmKey = "Stormstout-Alliance",
        realmName = "Stormstout",
        faction = "Alliance",
        startedAt = Fixtures.baseEpoch,
        onPresentationUpdate = function() updates = updates + 1 end,
    })

    for _, obs in ipairs(Fixtures.validPassive) do
        local ok = pipe:Ingest(obs)
        assert(ok == true)
    end
    for _, bad in ipairs(Fixtures.invalidObs) do
        local ok = pipe:Ingest(bad)
        assert(ok == false)
    end

    local summary = pipe:Analyze()
    assert(summary.totalObservations == 4)
    assert(summary.rejectedObservations == 4)
    assert(summary.uniqueObserved == 3, "Duplicate rawId must deduplicate to 3 unique entities")
    -- Under ADR-008 5-tier scorer: playerA (2 passive sources) = likely_human, playerB (explicit anomaly) = likely_bot_like,
    -- playerC (single passive world encounter) = likely_human; total corroboratedInWorld = 3
    assert(summary.humanCorroborated == 2)
    assert(summary.automationAnomaly == 1)
    assert(summary.unknownObserved == 0)
    assert(updates == 4)

    -- Verify NO raw character names leaked into SavedVariables & unified cross-faction key used
    local realmBucket = db.realms["Stormstout"]
    assert(realmBucket ~= nil, "Expected unified cross-faction realm bucket 'Stormstout'")
    local hourBucket = realmBucket.hourly[ns.Utils.HourBucket(Fixtures.baseEpoch)]
    assert(hourBucket.observations == 4)
    assert(hourBucket.uniqueCount == 3)
    assert(hourBucket.entities == nil, "Persistent hour buckets must remain aggregate-only")
end)

test("App lifecycle, slash commands, dashboard refresh, and confirmed wipe work end-to-end", function()
    local ctrl = Mock.CreateEnv({ epoch = Fixtures.baseEpoch })
    Mock.InstallGlobals(ctrl.env)
    _G.AmIPlayingWithBotsDB = nil

    local ns = AIPWB_LOAD_ADDON()
    ctrl.FireEvent("ADDON_LOADED", "AmIPlayingWithBots")
    ctrl.FireEvent("PLAYER_LOGIN")

    assert(ns.instance ~= nil and ns.instance.initialized == true)
    assert(_G.AmIPlayingWithBotsDB ~= nil)
    assert(ns.instance.passive:IsEnabled() == true)
    assert(ns.instance.census:IsEnabled() == false)

    -- Slash commands
    _G.SlashCmdList["AMIPLAYINGWITHBOTS"]("stop")
    assert(ns.instance.passive:IsEnabled() == false)

    _G.SlashCmdList["AMIPLAYINGWITHBOTS"]("start")
    assert(ns.instance.passive:IsEnabled() == true)

    _G.SlashCmdList["AMIPLAYINGWITHBOTS"]("debug")
    assert(ns.instance.logger:IsDebug() == true)

    -- Toggle dashboard open and verify backdrop + refresh
    _G.SlashCmdList["AMIPLAYINGWITHBOTS"]("")
    assert(ns.instance.dashboard ~= nil and ns.instance.dashboard:IsShown() == true)
    assert(ns.instance.dashboard.backdrop ~= nil, "5.4.8 frame must use SetBackdrop")

    -- Wipe requires explicit confirm
    local oldSalt = ns.instance.db.salt
    _G.SlashCmdList["AMIPLAYINGWITHBOTS"]("wipe")
    assert(ns.instance.db.salt == oldSalt, "Unconfirmed wipe must not delete data")

    _G.SlashCmdList["AMIPLAYINGWITHBOTS"]("wipe confirm")
    assert(ns.instance.db.salt ~= oldSalt, "Confirmed wipe must rotate salt")

    ctrl.FireEvent("PLAYER_LOGOUT")
    assert(ns.instance.db.realms["Stormstout"].sessions.lastSessionEnd >= Fixtures.baseEpoch)
end)

return { passed = passed, failed = failed, errors = errors }
