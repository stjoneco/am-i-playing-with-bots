-- tests/integration/test_passive_and_resilience.lua
-- Integration tests for Milestone 3:
-- all 6 passive collectors, zero raw chat storage, large datasets (15k obs), clock changes,
-- corrupted SavedVariables / migrations, and unsupported/missing WoW APIs (Lua 5.1).

assert(_VERSION == "Lua 5.1", "Integration tests must run under Lua 5.1")

local Mock = AIPWB_LOAD_FILE("tests/mocks/wow_548_mock.lua")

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

test("1. All 6 passive collectors ingest safely without storing raw chat text or whispers", function()
    local ctrl = Mock.CreateEnv({ epoch = 1798220000, realm = "Stormstout", faction = "Alliance" })
    -- Enhance mock with unit, guild, group, BG, and AH responses
    ctrl.env.UnitIsPlayer = function(u) return u == "target" or u == "mouseover" end
    ctrl.env.UnitName = function(u)
        if u == "target" then return "TargetPlayer", nil end
        if u == "party1" then return "PartyPlayer", "Stormstout" end
        return nil
    end
    ctrl.env.GetNumGuildMembers = function() return 2, 1, 1 end
    ctrl.env.GetGuildRosterInfo = function(i)
        if i == 1 then return "GuildieOne-Stormstout", "Member", 3, 90, "Mage", "Shrine", "", "", true end
        return "OfflineTwo-Stormstout", "Member", 3, 90, "Mage", "Shrine", "", "", false
    end
    ctrl.env.GetNumGroupMembers = function() return 2 end
    ctrl.env.IsInRaid = function() return false end
    ctrl.env.GetNumBattlefieldScores = function() return 1 end
    ctrl.env.GetBattlefieldScore = function() return "BgPlayer-Stormstout" end
    ctrl.env.GetNumAuctionItems = function() return 1, 1 end
    ctrl.env.GetAuctionItemInfo = function()
        return "Ghost Iron Ore", nil, 20, 1, true, 1, nil, 100, 10, 200, 0, nil, nil, "AhSeller-Stormstout"
    end

    Mock.InstallGlobals(ctrl.env)
    _G.AmIPlayingWithBotsDB = nil
    local ns = AIPWB_LOAD_ADDON()
    ctrl.FireEvent("ADDON_LOADED", "AmIPlayingWithBots")
    ctrl.FireEvent("PLAYER_LOGIN")

    -- Fire all 6 passive signal families
    ctrl.FireEvent("PLAYER_TARGET_CHANGED") -- 1. World encounter
    ctrl.FireEvent("COMBAT_LOG_EVENT_UNFILTERED", 1798220001, "SPELL_CAST_SUCCESS", false,
        "0x0000000000000102", "CombatPlayer", 0x00000511, 0,
        "0xF130000000000999", "Training Dummy", 0x00000A28, 0) -- 2. CLEU (player src, NPC dest)
    ctrl.FireEvent("CHAT_MSG_CHANNEL", "Secret private message text should never be stored!", "ChatterOne-Stormstout") -- 3. Public chat
    ctrl.FireEvent("CHAT_MSG_WHISPER", "Private whisper must be ignored!", "Whisperer-Stormstout") -- Ignored!
    ctrl.FireEvent("GUILD_ROSTER_UPDATE") -- 4. Guild
    ctrl.FireEvent("GROUP_ROSTER_UPDATE") -- 5a. Group
    ctrl.FireEvent("UPDATE_BATTLEFIELD_SCORE") -- 5b. BG
    ctrl.FireEvent("AUCTION_ITEM_LIST_UPDATE") -- 6. AH on-browse

    local sum = ns.instance.pipeline:Analyze()
    assert(sum.uniqueObserved == 7, "Expected 7 unique passive entities (excluding NPC, offline guildie, whisper), got " .. tostring(sum.uniqueObserved))
    assert(sum.corroboratedInWorld == 7, "All 7 passive sightings must be counted as corroboratedInWorld")
    assert(sum.tiers.likely_human == 7, "Single-source passive sightings with zero anomalies score as likely_human under ADR-008")

    local chatStats = ns.instance.passiveCollectors:GetChatStats()
    assert(chatStats.messages == 1)
    assert(chatStats.mediumMsgs == 1)

    local exported = ns.instance:ExportAggregate()
    assert(not exported:find("Secret private message", 1, true), "Raw chat text MUST NOT exist in export")
    assert(not exported:find("Whisperer", 1, true), "Whisperer MUST NOT exist in export")
    assert(not exported:find("AhSeller", 1, true), "Raw AH seller name MUST NOT exist in export")
end)

test("2. Large dataset (15,000 observations across 12,000 entities) respects memory caps", function()
    local ctrl = Mock.CreateEnv({ epoch = 1798220000 })
    Mock.InstallGlobals(ctrl.env)
    -- Explicitly remove from _G as well (since Mock.InstallGlobals only copies non-nil keys)
    _G.UnitIsPlayer = nil
    _G.UnitName = nil
    _G.UnitGUID = nil
    _G.GetNumGuildMembers = nil
    _G.GetGuildRosterInfo = nil
    _G.GetNumGroupMembers = nil
    _G.GetNumBattlefieldScores = nil
    _G.GetBattlefieldScore = nil
    _G.GetNumAuctionItems = nil
    _G.GetAuctionItemInfo = nil
    _G.AmIPlayingWithBotsDB = nil
    local ns = AIPWB_LOAD_ADDON()
    ctrl.FireEvent("ADDON_LOADED", "AmIPlayingWithBots")

    local pipe = ns.instance.pipeline
    for i = 1, 15000 do
        local id = "0x" .. string.format("%016x", (i % 12000) + 1)
        pipe:Ingest({
            source = "combat_log",
            rawId = id,
            timestamp = 1798220000 + (i % 300),
            category = "unknown",
        })
    end

    assert(pipe.session.totalObservations == 15000)
    assert(pipe.session.entityCount == ns.Constants.MAX_SESSION_ENTITIES,
        "In-memory session entity map must be strictly bounded by MAX_SESSION_ENTITIES (10000)")
end)

test("3. Clock changes (backwards jump, zero epoch, future jump) do not crash or break buckets", function()
    local ctrl = Mock.CreateEnv({ epoch = 1798220000 })
    Mock.InstallGlobals(ctrl.env)
    -- Explicitly remove from _G as well (since Mock.InstallGlobals only copies non-nil keys)
    _G.UnitIsPlayer = nil
    _G.UnitName = nil
    _G.UnitGUID = nil
    _G.GetNumGuildMembers = nil
    _G.GetGuildRosterInfo = nil
    _G.GetNumGroupMembers = nil
    _G.GetNumBattlefieldScores = nil
    _G.GetBattlefieldScore = nil
    _G.GetNumAuctionItems = nil
    _G.GetAuctionItemInfo = nil
    _G.AmIPlayingWithBotsDB = nil
    local ns = AIPWB_LOAD_ADDON()
    ctrl.FireEvent("ADDON_LOADED", "AmIPlayingWithBots")

    local pipe = ns.instance.pipeline
    assert(pipe:Ingest({ source = "world_encounter", rawId = "A", timestamp = 1798220000, category = "unknown" }) == true)
    assert(pipe:Ingest({ source = "world_encounter", rawId = "B", timestamp = 0, category = "unknown" }) == true)
    assert(pipe:Ingest({ source = "world_encounter", rawId = "C", timestamp = 1798220000 - 7200, category = "unknown" }) == true)
    assert(pipe:Ingest({ source = "world_encounter", rawId = "D", timestamp = 1798220000 + 86400, category = "unknown" }) == true)
    assert(pipe:Ingest({ source = "world_encounter", rawId = "E", timestamp = -100, category = "unknown" }) == false)

    local pruned = ns.Database.PruneExpired(ns.instance.db, 1798220000 + 86400)
    assert(pruned >= 1, "Epoch-0 bucket must be pruned cleanly")
end)

test("4. Unsupported / missing WoW APIs degrade gracefully without Lua errors", function()
    local ctrl = Mock.CreateEnv({ epoch = 1798220000 })
    -- Strip optional APIs to simulate missing/unsupported client functions
    ctrl.env.UnitIsPlayer = nil
    ctrl.env.UnitName = nil
    ctrl.env.UnitGUID = nil
    ctrl.env.GetNumGuildMembers = nil
    ctrl.env.GetGuildRosterInfo = nil
    ctrl.env.GetNumGroupMembers = nil
    ctrl.env.GetNumBattlefieldScores = nil
    ctrl.env.GetNumAuctionItems = nil
    Mock.InstallGlobals(ctrl.env)
    -- Explicitly remove from _G as well (since Mock.InstallGlobals only copies non-nil keys)
    _G.UnitIsPlayer = nil
    _G.UnitName = nil
    _G.UnitGUID = nil
    _G.GetNumGuildMembers = nil
    _G.GetGuildRosterInfo = nil
    _G.GetNumGroupMembers = nil
    _G.GetNumBattlefieldScores = nil
    _G.GetBattlefieldScore = nil
    _G.GetNumAuctionItems = nil
    _G.GetAuctionItemInfo = nil
    _G.AmIPlayingWithBotsDB = nil
    local ns = AIPWB_LOAD_ADDON()
    ctrl.FireEvent("ADDON_LOADED", "AmIPlayingWithBots")

    -- Firing every event must return cleanly with zero errors
    ctrl.FireEvent("UPDATE_MOUSEOVER_UNIT")
    ctrl.FireEvent("PLAYER_TARGET_CHANGED")
    ctrl.FireEvent("GUILD_ROSTER_UPDATE")
    ctrl.FireEvent("GROUP_ROSTER_UPDATE")
    ctrl.FireEvent("UPDATE_BATTLEFIELD_SCORE")
    ctrl.FireEvent("AUCTION_ITEM_LIST_UPDATE")
    assert(ns.instance.pipeline:Analyze().totalObservations == 0)
end)

test("5. Corrupted SavedVariables recover safely on ADDON_LOADED", function()
    local ctrl = Mock.CreateEnv({ epoch = 1798220000 })
    Mock.InstallGlobals(ctrl.env)
    _G.AmIPlayingWithBotsDB = { schemaVersion = 1, settings = "broken", realms = nil }
    local ns = AIPWB_LOAD_ADDON()
    ctrl.FireEvent("ADDON_LOADED", "AmIPlayingWithBots")

    assert(_G.AmIPlayingWithBotsDB.schemaVersion == 2)
    assert(_G.AmIPlayingWithBotsDB.recoveryCount == 1)
    assert(_G.AmIPlayingWithBotsDB.settings.activeWhoEnabled == false)
end)

test("6. ADV-001 regression: same player across CLEU, target, chat, guild, group, BG, AH, and /who deduplicates to 1", function()
    local ctrl = Mock.CreateEnv({ epoch = 1798220000, realm = "Stormstout", faction = "Alliance" })
    ctrl.env.UnitIsPlayer = function() return true end
    ctrl.env.UnitName = function() return "Thrall", nil end
    ctrl.env.GetNumGuildMembers = function() return 1, 1, 1 end
    ctrl.env.GetGuildRosterInfo = function() return "Thrall-Stormstout", "Member", 3, 90, "Shaman", "Shrine", "", "", true end
    ctrl.env.GetNumGroupMembers = function() return 2 end
    ctrl.env.IsInRaid = function() return false end
    ctrl.env.GetNumBattlefieldScores = function() return 1 end
    ctrl.env.GetBattlefieldScore = function() return "Thrall" end
    ctrl.env.GetNumAuctionItems = function() return 1, 1 end
    ctrl.env.GetAuctionItemInfo = function() return "Ore", nil, 1, 1, true, 1, nil, 1, 1, 2, 0, nil, nil, "Thrall" end
    ctrl.SetWhoResponder(function() return { numWhos = 1, totalCount = 1, rows = { { name = "Thrall", level = 90 } } } end)

    Mock.InstallGlobals(ctrl.env)
    _G.AmIPlayingWithBotsDB = nil
    local ns = AIPWB_LOAD_ADDON()
    ctrl.FireEvent("ADDON_LOADED", "AmIPlayingWithBots")
    ctrl.FireEvent("PLAYER_LOGIN")

    ctrl.FireEvent("PLAYER_TARGET_CHANGED")
    ctrl.FireEvent("COMBAT_LOG_EVENT_UNFILTERED", 1798220001, "SPELL_CAST_SUCCESS", false, "0x1", "Thrall", 0x511, 0, "0x2", "Dummy", 0xA28, 0)
    ctrl.FireEvent("CHAT_MSG_CHANNEL", "hello", "Thrall")
    ctrl.FireEvent("GUILD_ROSTER_UPDATE")
    ctrl.FireEvent("GROUP_ROSTER_UPDATE")
    ctrl.FireEvent("UPDATE_BATTLEFIELD_SCORE")
    ctrl.FireEvent("AUCTION_ITEM_LIST_UPDATE")
    ns.instance.census:ConfirmOptIn()
    ns.instance.census:Start({ { minLevel = 90, maxLevel = 90 } })

    local sum = ns.instance.pipeline:Analyze()
    assert(sum.uniqueObserved == 1, "Same character across all 7 sources must deduplicate to 1, got " .. tostring(sum.uniqueObserved))
end)

test("7. ADV-004 & ADV-008 regression: PLAYER_LOGIN refreshes faction & wipe confirm clears PassiveCollectors RAM", function()
    local ctrl = Mock.CreateEnv({ epoch = 1798220000, realm = "Stormstout", faction = "Horde" })
    local loginReady = false
    ctrl.env.UnitFactionGroup = function()
        if not loginReady then return nil end
        return "Horde", "Horde"
    end
    Mock.InstallGlobals(ctrl.env)
    _G.AmIPlayingWithBotsDB = nil
    local ns = AIPWB_LOAD_ADDON()

    ctrl.FireEvent("ADDON_LOADED", "AmIPlayingWithBots")
    assert(ns.instance.faction == "UnknownFaction")

    loginReady = true
    ctrl.FireEvent("PLAYER_LOGIN")
    assert(ns.instance.faction == "Horde", "PLAYER_LOGIN must refresh faction")
    assert(ns.instance.census.faction == "Horde", "PLAYER_LOGIN must update census faction")

    ctrl.FireEvent("CHAT_MSG_CHANNEL", "hi", "Someone")
    assert(ns.instance.passiveCollectors:GetChatStats().messages == 1)
    _G.SlashCmdList["AMIPLAYINGWITHBOTS"]("wipe confirm")
    assert(ns.instance.passiveCollectors:GetChatStats().messages == 0, "wipe confirm must reset chatStats")
    assert(ns.instance.passiveCollectors.cacheCount == 0, "wipe confirm must clear lastSeenCache")
end)

return { passed = passed, failed = failed, errors = errors }
