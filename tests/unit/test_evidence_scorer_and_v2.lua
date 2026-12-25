-- tests/unit/test_evidence_scorer_and_v2.lua
-- Unit tests for ADR-008: 5-tier transparent behavioral evidence scorer, cross-faction
-- unified realm storage + v1->v2 migration, on-demand C projection + Manski bounds,
-- capped Evidence Strength meter, and Dashboard-first UI controls (Lua 5.1).

assert(_VERSION == "Lua 5.1", "Unit tests must run under Lua 5.1")

local ns = AIPWB_LOAD_ADDON()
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

test("EvidenceScorer.ClassifyEntity distinguishes all 5 tiers transparently", function()
    local C = ns.Constants

    -- 1. Human-Like: 2+ passive sources across 2+ hours (zero anomalies)
    local t1, corr1, whoOnly1 = ns.EvidenceScorer.ClassifyEntity({
        passiveSourceCount = 2, whoScans = 1, distinctHourCount = 2, anomalyFlags = 0,
    })
    assert(t1 == C.TIER_HUMAN_LIKE and corr1 == true and whoOnly1 == false)

    -- 1b. Human-Like: 3+ passive sources even in 1 hour (zero anomalies)
    local t1b = ns.EvidenceScorer.ClassifyEntity({
        passiveSourceCount = 3, whoScans = 0, distinctHourCount = 1, anomalyFlags = 0,
    })
    assert(t1b == C.TIER_HUMAN_LIKE)

    -- 2. Likely Human: 1 passive source, zero anomalies
    local t2, corr2, whoOnly2 = ns.EvidenceScorer.ClassifyEntity({
        passiveSourceCount = 1, whoScans = 2, distinctHourCount = 1, anomalyFlags = 0,
    })
    assert(t2 == C.TIER_LIKELY_HUMAN and corr2 == true and whoOnly2 == false)

    -- 3. Unknown / Insufficient: /who-only with < 5 scans or < 3 hours
    local t3, corr3, whoOnly3 = ns.EvidenceScorer.ClassifyEntity({
        passiveSourceCount = 0, whoScans = 3, distinctHourCount = 1, anomalyFlags = 0,
    })
    assert(t3 == C.TIER_UNKNOWN and corr3 == false and whoOnly3 == true)

    -- 4. Likely Bot-Like: repeated /who-only (>=5 scans, >=3 hours, 0 passive)
    local t4, corr4, whoOnly4 = ns.EvidenceScorer.ClassifyEntity({
        passiveSourceCount = 0, whoScans = 5, distinctHourCount = 3, anomalyFlags = 0,
    })
    assert(t4 == C.TIER_LIKELY_BOT_LIKE and corr4 == false and whoOnly4 == true)

    -- 4b. Likely Bot-Like: 1 anomaly flag + <=1 passive source
    local t4b = ns.EvidenceScorer.ClassifyEntity({
        passiveSourceCount = 1, whoScans = 0, distinctHourCount = 1, anomalyFlags = 1,
    })
    assert(t4b == C.TIER_LIKELY_BOT_LIKE)

    -- 5. Bot-Like: near-continuous multi-hour /who-only (>=18h, >=10 scans, 0 passive)
    local t5 = ns.EvidenceScorer.ClassifyEntity({
        passiveSourceCount = 0, whoScans = 12, distinctHourCount = 18, anomalyFlags = 0,
    })
    assert(t5 == C.TIER_BOT_LIKE)
end)

test("EvidenceScorer.ProjectAnnounced preserves Unknown and pairs projection with Manski range", function()
    -- 100 local: 10 human_like, 20 likely_human, 50 unknown, 15 likely_bot_like, 5 bot_like
    local tiers = {
        human_like = 10,
        likely_human = 20,
        unknown = 50,
        likely_bot_like = 15,
        bot_like = 5,
    }
    local proj = ns.EvidenceScorer.ProjectAnnounced(tiers, 5000, { scope = "unified_realm_cross_faction" })
    assert(proj.valid == true)
    assert(proj.announcedC == 5000)
    assert(proj.localObservedN == 100)
    assert(proj.unobservedGap == 4900)
    assert(proj.projected.human_like == 500)
    assert(proj.projected.likely_human == 1000)
    assert(proj.projected.unknown == 2500)
    assert(proj.projected.likely_bot_like == 750)
    assert(proj.projected.bot_like == 250)
    -- Projected real players strictly excludes Unknown (500 + 1000 = 1500, NOT inflated to 3000!)
    assert(proj.projectedRealPlayers == 1500)
    -- Manski range preserves Unknown as [30%, 80%] of 5000 = [1500, 4000]
    assert(proj.manski.lowerCount == 1500)
    assert(proj.manski.upperCount == 4000)
end)

test("EvidenceScorer.ComputeEvidenceStrength caps honestly at Moderate (Client-Side Limit)", function()
    local low = ns.EvidenceScorer.ComputeEvidenceStrength({
        hoursObserved = 1,
        bySource = { public_chat = 10 },
        whoRuns = 0,
        whoTimeouts = 0,
        whoUnresolved = 0,
    }, { uniqueObserved = 25 })
    assert(low.label == "Very Low")
    assert(low.capped == false)

    local maxObserved = ns.EvidenceScorer.ComputeEvidenceStrength({
        hoursObserved = 500,
        bySource = {
            public_chat = 1000,
            combat_log = 1000,
            world_encounter = 1000,
            guild_roster = 1000,
            auction_house = 1000,
            group_activity = 1000,
            who_census = 5000,
        },
        whoRuns = 20,
        whoTimeouts = 0,
        whoUnresolved = 0,
        maxHourlyUnique = 2000,
    }, { uniqueObserved = 2000 })
    assert(maxObserved.label == "Moderate (Client-Side Limit)")
    assert(maxObserved.capped == true)
    assert(maxObserved.maxPossibleLabel == "Moderate (Client-Side Limit)")
end)

test("Database.MigrateV1ToV2 merges Stormstout-Alliance and Stormstout-Horde into unified Stormstout", function()
    local now = 1798220000
    local hIdx = ns.Utils.HourBucket(now)
    local v1Db = {
        schemaVersion = 1,
        addonVersion = "0.1.0-alpha.1",
        createdAt = now - 7200,
        updatedAt = now,
        salt = "p_12345678",
        settings = {
            passiveEnabled = true,
            activeWhoEnabled = false,
            activeWhoOptInConfirmed = false,
            whoIntervalSec = 10,
            retentionDays = 30,
            debugEnabled = false,
        },
        realms = {
            ["Stormstout-Alliance"] = {
                realm = "Stormstout",
                faction = "Alliance",
                createdAt = now - 7200,
                sessions = { totalSessions = 2, lastSessionStart = now - 3600, lastSessionEnd = now },
                hourly = {
                    [hIdx] = {
                        hourIndex = hIdx,
                        observations = 100,
                        uniqueCount = 40,
                        bySource = { who_census = 80, public_chat = 20 },
                        categories = { human_corroborated = 0, automation_anomaly = 0, unknown = 40 },
                        whoScans = { runs = 1, cappedQueries = 2, unresolvedPartitions = 0, timeoutQueries = 0, okQueries = 5 },
                    },
                },
            },
            ["Stormstout-Horde"] = {
                realm = "Stormstout",
                faction = "Horde",
                createdAt = now - 3600,
                sessions = { totalSessions = 1, lastSessionStart = now - 1800, lastSessionEnd = now },
                hourly = {
                    [hIdx] = {
                        hourIndex = hIdx,
                        observations = 60,
                        uniqueCount = 25,
                        bySource = { who_census = 50, combat_log = 10 },
                        categories = { human_corroborated = 5, automation_anomaly = 0, unknown = 20 },
                        whoScans = { runs = 1, cappedQueries = 1, unresolvedPartitions = 0, timeoutQueries = 0, okQueries = 4 },
                    },
                },
            },
        },
        recoveryCount = 0,
    }

    local migrated, recovered = ns.Database.LoadOrRecover(v1Db, now, "Stormstout")
    assert(recovered == false)
    assert(migrated.schemaVersion == 2)
    assert(migrated.realms["Stormstout-Alliance"] == nil, "Legacy Alliance key must be unified")
    assert(migrated.realms["Stormstout-Horde"] == nil, "Legacy Horde key must be unified")
    local unified = migrated.realms["Stormstout"]
    assert(unified ~= nil and unified.faction == "Unified")
    assert(unified.sessions.totalSessions == 3)
    local hb = unified.hourly[hIdx]
    assert(hb.observations == 160)
    assert(hb.uniqueCount == 65)
    assert(hb.bySource.who_census == 130)
    assert(hb.bySource.public_chat == 20)
    assert(hb.bySource.combat_log == 10)
    assert(hb.tiers.unknown == 60)
    assert(hb.tiers.likely_human == 5)
    assert(hb.whoScans.runs == 2)
end)

test("Dashboard-first controls: Start /who opt-in modal, Announced Online C projection, and Export JSON", function()
    local ctrl = Mock.CreateEnv({ epoch = 1798220000, realm = "Stormstout", faction = "Alliance" })
    Mock.InstallGlobals(ctrl.env)
    local liveNs = AIPWB_LOAD_ADDON()
    ctrl.FireEvent("ADDON_LOADED", "AmIPlayingWithBots")
    ctrl.FireEvent("PLAYER_LOGIN")

    assert(liveNs.instance.realmKey == "Stormstout", "Expected unified realmKey 'Stormstout'")

    -- Ingest 1 passive entity + 1 /who-only entity
    liveNs.instance.pipeline:Ingest({ source = "public_chat", rawId = "alice-stormstout", timestamp = 1798220000 })
    liveNs.instance.pipeline:Ingest({ source = "who_census", rawId = "bob-stormstout", timestamp = 1798220000 })

    -- Open Dashboard and run on-demand C projection
    liveNs.instance:ToggleDashboard()
    assert(liveNs.instance.dashboard ~= nil and liveNs.instance.dashboard:IsShown())

    local proj = liveNs.instance:SetAnnouncedOnline(5000)
    assert(proj ~= nil and proj.valid == true)
    assert(proj.projectedRealPlayers == 2500)
    assert(proj.manski.lowerCount == 2500 and proj.manski.upperCount == 5000)

    local exported = liveNs.instance:ExportAggregate()
    assert(exported:find('"realmKey":"Stormstout"', 1, true))
    assert(exported:find('"onDemandProjection":{"scope":"unified_realm_cross_faction"', 1, true))
    assert(exported:find('"announcedC":5000', 1, true))
    assert(exported:find('"corroboratedInWorld":1', 1, true))
    assert(exported:find('"whoOnly":1', 1, true))

    -- Verify export dialog wraps EditBox inside a ScrollFrame (prevents unclipped highlight overflow)
    local exportFrame = liveNs.Dashboard.ShowExport(exported)
    assert(exportFrame ~= nil and exportFrame.scroll ~= nil, "Export dialog must use a ScrollFrame")
    assert(exportFrame.scroll.template == "UIPanelScrollFrameTemplate")
    assert(exportFrame.scroll.scrollChild == exportFrame.editBox, "EditBox must be attached as scrollChild")
end)

test("Persistence across /reload and cross-faction character switch (Alliance -> Horde)", function()
    -- Session 1: Alliance character on Stormstout
    local ctrlA = Mock.CreateEnv({ epoch = 1798220000, realm = "Stormstout", faction = "Alliance" })
    Mock.InstallGlobals(ctrlA.env)
    _G.AmIPlayingWithBotsDB = nil
    local nsA = AIPWB_LOAD_ADDON()
    ctrlA.FireEvent("ADDON_LOADED", "AmIPlayingWithBots")
    ctrlA.FireEvent("PLAYER_LOGIN")

    nsA.instance.pipeline:Ingest({ source = "public_chat", rawId = "sharedhero-stormstout", timestamp = 1798220000 })
    nsA.instance.pipeline:Ingest({ source = "combat_log", rawId = "sharedhero-stormstout", timestamp = 1798220010 })
    nsA.instance.pipeline:Ingest({ source = "who_census", rawId = "whoghost-stormstout", timestamp = 1798220020 })
    nsA.instance:SetAnnouncedOnline(5000)
    ctrlA.FireEvent("PLAYER_LOGOUT")

    local persistedDB = _G.AmIPlayingWithBotsDB
    assert(persistedDB ~= nil and persistedDB.realms["Stormstout"] ~= nil)
    -- Privacy check: zero raw character names in persisted entityState
    for pid, _ in pairs(persistedDB.realms["Stormstout"].entityState) do
        assert(pid:match("^p_[0-9a-f]+$") ~= nil, "entityState key must be salted pseudonym: " .. tostring(pid))
        assert(not pid:find("sharedhero", 1, true) and not pid:find("whoghost", 1, true))
    end

    -- Session 2: Horde character on Stormstout (same SavedVariables, simulates logout -> login alt or /reload)
    local ctrlB = Mock.CreateEnv({ epoch = 1798220100, realm = "Stormstout", faction = "Horde" })
    Mock.InstallGlobals(ctrlB.env)
    _G.AmIPlayingWithBotsDB = persistedDB
    local nsB = AIPWB_LOAD_ADDON()
    ctrlB.FireEvent("ADDON_LOADED", "AmIPlayingWithBots")
    ctrlB.FireEvent("PLAYER_LOGIN")

    -- Immediately after /reload or alt login (before any new observations), persisted data MUST be visible
    local eff = nsB.instance:GetEffectiveTiersAndCounts()
    assert(eff.totalObservations == 3, "Expected 3 persisted observations, got " .. tostring(eff.totalObservations))
    assert(eff.sessionObservations == 0, "Expected 0 new session observations")
    assert(eff.uniqueObserved == 2, "Expected 2 hydrated unique entities, got " .. tostring(eff.uniqueObserved))
    assert(eff.tiers.likely_human == 1, "Expected 1 likely_human hydrated")
    assert(eff.tiers.unknown == 1, "Expected 1 unknown hydrated")

    -- Re-observing the same entity in the SAME hour must NOT double-count hourBucket.uniqueCount
    nsB.instance.pipeline:Ingest({ source = "public_chat", rawId = "sharedhero-stormstout", timestamp = 1798220200 })
    local hIdx1 = nsB.Utils.HourBucket(1798220000)
    assert(persistedDB.realms["Stormstout"].hourly[hIdx1].uniqueCount == 2,
        "Same-hour re-observation after reload must not double-count uniqueCount")

    -- Observing the same entity in a 2nd distinct hour on Horde promotes it to human_like across characters!
    nsB.instance.pipeline:Ingest({ source = "public_chat", rawId = "sharedhero-stormstout", timestamp = 1798220000 + 3700 })
    local eff2 = nsB.instance:GetEffectiveTiersAndCounts()
    assert(eff2.tiers.human_like == 1, "Expected cross-character 2nd-hour promotion to human_like, got " .. tostring(eff2.tiers.human_like))
    assert(eff2.tiers.likely_human == 0)

    -- Dashboard opens and renders persisted realm data without error
    nsB.instance:ToggleDashboard()
    assert(nsB.instance.dashboard:IsShown())
end)

return { passed = passed, failed = failed, errors = errors }
