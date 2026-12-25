-- tests/integration/test_census_edge_cases.lua
-- Integration tests for Milestone 2 /who census edge cases under WoW 5.4.8 mock (Lua 5.1):
-- empty results, exact cap (49/50), truncation, duplicates, delayed/missing/timeout,
-- contradictory/malformed responses, pause/resume/stop, disconnects/reloads, and player turnover.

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

local function makeRows(prefix, count, level)
    local rows = {}
    for i = 1, count do
        table.insert(rows, {
            name = prefix .. tostring(i),
            guild = "TestGuild",
            level = level or 90,
            race = "Human",
            class = "Warrior",
            zone = "Shrine of Seven Stars",
            classFileName = "WARRIOR",
        })
    end
    return rows
end

local function setupApp()
    local ctrl = Mock.CreateEnv({ epoch = 1798220000, realm = "Stormstout", faction = "Alliance" })
    Mock.InstallGlobals(ctrl.env)
    _G.AmIPlayingWithBotsDB = nil
    local ns = AIPWB_LOAD_ADDON()
    ctrl.FireEvent("ADDON_LOADED", "AmIPlayingWithBots")
    ctrl.FireEvent("PLAYER_LOGIN")
    ns.instance.census:ConfirmOptIn()
    ns.instance.census:SetIntervalSec(5)
    return ctrl, ns, ns.instance
end

test("1. Empty results complete cleanly with W=0 and FriendsFrame restored", function()
    local ctrl, _, app = setupApp()
    ctrl.SetWhoResponder(function()
        return { numWhos = 0, totalCount = 0, rows = {} }
    end)

    local ok = app.census:Start({ { minLevel = 1, maxLevel = 90 } })
    assert(ok == true)
    local s = app.census:GetSummary()
    assert(s.state == "idle")
    assert(s.run.completeness == "complete")
    assert(s.run.uniqueCount == 0)
    assert(s.run.okQueries == 1)
    assert(ctrl.whoState.friendsWhoRegistered == true, "FriendsFrame WHO_LIST_UPDATE must be restored")
    assert(ctrl.whoState.toUI == 0, "ADV-003: SetWhoToUI must be restored to 0")
end)

test("2. Exactly capped (49) and truncated (totalCount > numWhos) trigger subdivision and track unresolved leaf", function()
    local ctrl, _, app = setupApp()
    -- Atomic leaf (90-90 c-"Warrior" r-"Human") returns 49/120 -> cannot subdivide further -> unresolved!
    ctrl.SetWhoResponder(function()
        return { numWhos = 49, totalCount = 120, rows = makeRows("Capped", 49, 90) }
    end)

    app.census:Start({ { minLevel = 90, maxLevel = 90, className = "Warrior", raceName = "Human" } })
    local s = app.census:GetSummary()
    assert(s.state == "idle")
    assert(s.run.cappedQueries == 1)
    assert(s.run.unresolvedPartitions == 1)
    assert(s.run.completeness == "incomplete_truncated", "Must NEVER claim complete when unresolved > 0")
    assert(s.run.uniqueCount == 49)
end)

test("3. Level range cap subdivides and deduplicates overlapping players", function()
    local ctrl, _, app = setupApp()
    ctrl.SetWhoResponder(function(query)
        if query == "1-2" then
            return { numWhos = 49, totalCount = 60, rows = makeRows("Overlap", 49, 1) }
        elseif query == "1-1" then
            return { numWhos = 2, totalCount = 2, rows = { { name = "Overlap1", level = 1 }, { name = "OnlyLvl1", level = 1 } } }
        elseif query == "2-2" then
            return { numWhos = 2, totalCount = 2, rows = { { name = "Overlap2", level = 2 }, { name = "OnlyLvl2", level = 2 } } }
        end
        return { numWhos = 0, totalCount = 0, rows = {} }
    end)

    app.census:Start({ { minLevel = 1, maxLevel = 2 } })
    -- First query ("1-2") fired immediately; advance 5s for "1-1", then 5s for "2-2"
    ctrl.AdvanceTime(5)
    ctrl.AdvanceTime(5)

    local s = app.census:GetSummary()
    assert(s.state == "idle")
    assert(s.run.completeness == "complete")
    assert(s.run.queriesSent == 3)
    assert(s.run.uniqueCount == 51, "49 + 2 new = 51 unique characters")
    assert(s.run.duplicateHits == 2, "Overlap1 and Overlap2 must count as duplicates")
end)

test("4. Delayed / missing server response triggers timeout and marks run incomplete_timeout", function()
    local ctrl, _, app = setupApp()
    ctrl.SetWhoResponder(function()
        -- Server never replies (fireImmediately = false)
        return { numWhos = 0, totalCount = 0, rows = {}, fireImmediately = false }
    end)

    app.census:Start({ { minLevel = 1, maxLevel = 10 }, { minLevel = 11, maxLevel = 20 } })
    assert(app.census:IsRunning() == true)

    -- Advance past 15s timeout for query 1 -> schedules query 2 after 5s
    ctrl.AdvanceTime(16)
    assert(app.census.currentRun.timeoutQueries == 1)
    assert(ctrl.whoState.friendsWhoRegistered == true, "Timeout must restore FriendsFrame")

    -- Advance 5s to send query 2, then 16s to time out query 2 -> finalizes
    ctrl.AdvanceTime(5)
    ctrl.AdvanceTime(16)

    local s = app.census:GetSummary()
    assert(s.state == "idle")
    assert(s.run.timeoutQueries == 2)
    assert(s.run.completeness == "incomplete_timeout", "Must mark incomplete_timeout when queries time out")
end)

test("5. Contradictory metadata & malformed rows are counted without crashing", function()
    local ctrl, _, app = setupApp()
    ctrl.SetWhoResponder(function()
        return {
            numWhos = 5,
            totalCount = 2, -- contradictory: numWhos > totalCount and numWhos > #rows
            rows = {
                { name = "ValidPlayer", level = 85 },
                { name = "", level = 85 },           -- malformed empty name
                { name = nil, level = 85 },          -- malformed nil name
                { name = "BadLevel", level = 255 },  -- malformed out-of-range MoP level
            },
        }
    end)

    app.census:Start({ { minLevel = 80, maxLevel = 89 } })
    local s = app.census:GetSummary()
    assert(s.run.uniqueCount == 1, "Only ValidPlayer should be accepted")
    assert(s.run.malformedRows == 4, "Expected 4 malformed rows (3 invalid + 1 missing 5th row), got " .. tostring(s.run.malformedRows))
    assert(s.run.contradictoryResponses >= 1, "Must detect contradictory numWhos > totalCount")

    -- Unsolicited WHO_LIST_UPDATE when idle must be ignored WITHOUT mutating lastRun (ADV-003)
    local beforeContradict = app.census.lastRun.contradictoryResponses
    local ok, reason = app.census:OnWhoListUpdate()
    assert(ok == false and reason == "no_query_in_flight")
    assert(app.census.lastRun.contradictoryResponses == beforeContradict, "Idle WHO_LIST_UPDATE must not retroactively corrupt lastRun")
end)

test("6. Pause/resume and disconnect/reload (PLAYER_LOGOUT) handle mid-scan state honestly", function()
    local ctrl, _, app = setupApp()
    ctrl.SetWhoResponder(function()
        return { numWhos = 1, totalCount = 1, rows = { { name = "P1", level = 10 } }, fireImmediately = false }
    end)

    app.census:Start({ { minLevel = 1, maxLevel = 10 }, { minLevel = 11, maxLevel = 20 } })
    assert(app.census:Pause() == true)
    assert(app.census:IsPaused() == true)
    assert(ctrl.whoState.friendsWhoRegistered == true)

    assert(app.census:Resume() == true)
    assert(app.census:IsRunning() == true)

    -- Simulate disconnect / UI reload mid-scan
    ctrl.FireEvent("PLAYER_LOGOUT")
    local s = app.census:GetSummary()
    assert(s.state == "idle")
    assert(s.run.completeness == "aborted")
    assert(s.run.abortedReason == "logout_or_reload")
    assert(ctrl.whoState.friendsWhoRegistered == true)
end)

test("7. Turnover during multi-step scan records time window [startedAt, endedAt] and feeds pipeline as UNKNOWN", function()
    local ctrl, _, app = setupApp()
    local step = 0
    ctrl.SetWhoResponder(function()
        step = step + 1
        if step == 1 then
            return { numWhos = 2, totalCount = 2, rows = { { name = "EarlyPlayer", level = 10 }, { name = "Mover", level = 10 } } }
        else
            -- EarlyPlayer logged out, LatePlayer logged in, Mover leveled up into bracket 2
            return { numWhos = 2, totalCount = 2, rows = { { name = "LatePlayer", level = 11 }, { name = "Mover", level = 11 } } }
        end
    end)

    app.census:Start({ { minLevel = 1, maxLevel = 10 }, { minLevel = 11, maxLevel = 20 } })
    ctrl.AdvanceTime(5)

    local s = app.census:GetSummary()
    assert(s.run.completeness == "complete")
    assert(s.run.uniqueCount == 3, "3 unique characters observed across scan window")
    assert(s.run.duplicateHits == 1, "Mover seen in both brackets deduplicated")
    assert(s.run.endedAt > s.run.startedAt, "Scan window duration must be recorded")

    local pSum = app.pipeline:Analyze()
    assert(pSum.unknownObserved == 3, "All /who-only characters must remain UNKNOWN (never labeled human/bot)")
    assert(pSum.humanCorroborated == 0 and pSum.automationAnomaly == 0)
end)

return { passed = passed, failed = failed, errors = errors }
