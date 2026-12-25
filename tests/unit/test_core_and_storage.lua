-- tests/unit/test_core_and_storage.lua
-- Unit tests for Core/Utils, Core/Logger, Storage/Database, and Analysis/Summary (Lua 5.1)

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

test("Utils.Trim strips whitespace", function()
    assert(ns.Utils.Trim("  hello world \t\n") == "hello world")
    assert(ns.Utils.Trim(nil) == "")
end)

test("Utils.Pseudonymize is deterministic with salt, 53-bit safe, and hides raw ID", function()
    local p1 = ns.Utils.Pseudonymize("SecretPlayerName", "saltA")
    local p2 = ns.Utils.Pseudonymize("SecretPlayerName", "saltA")
    local p3 = ns.Utils.Pseudonymize("SecretPlayerName", "saltB")
    assert(p1 == p2, "Same input + salt must match")
    assert(p1 ~= p3, "Different salt must produce different pseudonym")
    assert(p1:match("^p_%x%x%x%x%x%x%x%x$"), "Expected p_<8hex>, got " .. tostring(p1))
    assert(not p1:find("Secret", 1, true), "Raw name must not appear in pseudonym")

    -- ADV-002 & WoW 5.4.8 32-bit string.format regression:
    -- verify low collision rate over 5,000 distinct IDs and ensure hashes >= 2^31 (leading hex 8-f)
    -- format cleanly without triggering 32-bit signed integer overflow.
    local seen = {}
    local unique = 0
    local highBitCount = 0
    for i = 1, 5000 do
        local h = ns.Utils.Pseudonymize("player" .. tostring(i) .. "-stormstout", "saltA")
        assert(h:match("^p_%x%x%x%x%x%x%x%x$"), "Expected p_<8hex>, got " .. tostring(h))
        if h:match("^p_[89abcdef]") then
            highBitCount = highBitCount + 1
        end
        if not seen[h] then
            seen[h] = true
            unique = unique + 1
        end
    end
    assert(unique >= 4995, "Expected >= 4995 unique hashes out of 5000, got " .. tostring(unique))
    assert(highBitCount > 2000, "Expected ~50% of hashes to exercise >= 2^31 range, got " .. tostring(highBitCount))

    -- Also verify GenerateSalt handles epochs > 2^31 without int32 overflow
    local saltLarge = ns.Utils.GenerateSalt(3543408594, "Stormstout")
    assert(saltLarge:match("^p_%x%x%x%x%x%x%x%x$"), "GenerateSalt failed for large epoch: " .. tostring(saltLarge))
end)

test("Utils.NormalizePlayerId canonicalizes name/realm and skips Unknown", function()
    assert(ns.Utils.NormalizePlayerId("Thrall", "Stormstout") == "thrall-stormstout")
    assert(ns.Utils.NormalizePlayerId("Thrall-Stormstout", "Stormstout") == "thrall-stormstout")
    assert(ns.Utils.NormalizePlayerId("  THRALL ", "Stormstout") == "thrall-stormstout")
    assert(ns.Utils.NormalizePlayerId("Unknown", "Stormstout") == nil)
    assert(ns.Utils.NormalizePlayerId("", "Stormstout") == nil)
end)

test("Utils.FormatPercent handles zero denominator safely", function()
    assert(ns.Utils.FormatPercent(0, 0) == "N/A")
    assert(ns.Utils.FormatPercent(1, 4) == "25.0%")
end)

test("Logger enforces bounded ring buffer", function()
    local printed = {}
    local log = ns.Logger.New({
        maxEntries = 3,
        debugEnabled = false,
        printer = function(m) table.insert(printed, m) end,
    })
    log:Info("one")
    log:Info("two")
    log:Info("three")
    log:Info("four")
    assert(#log:GetEntries() == 3, "Ring buffer must cap at 3")
    assert(log:GetEntries()[1].msg == "two")
    assert(#printed == 0, "INFO must not spam chat when debug=false")
    log:Warn("careful")
    assert(#printed == 1, "WARN must print to chat")
end)

test("Database.CreateDefault enforces Gate B passive-by-default invariant", function()
    local db = ns.Database.CreateDefault(1798220000, "Stormstout")
    assert(db.schemaVersion == 2)
    assert(db.settings.passiveEnabled == true)
    assert(db.settings.activeWhoEnabled == false)
    assert(db.settings.activeWhoOptInConfirmed == false)
    assert(db.settings.whoIntervalSec >= 5)
    assert(db.settings.retentionDays == 30)
end)

test("Database.SanitizeSettings prevents active /who without opt-in", function()
    local db = ns.Database.CreateDefault(1798220000, "Stormstout")
    db.settings.activeWhoEnabled = true
    db.settings.activeWhoOptInConfirmed = false
    db.settings.whoIntervalSec = 1 -- below minimum floor
    ns.Database.SanitizeSettings(db.settings)
    assert(db.settings.activeWhoEnabled == false, "Must force activeWhoEnabled=false without opt-in")
    assert(db.settings.whoIntervalSec == 5, "Must clamp interval to minimum 5s")
end)

test("Database.LoadOrRecover recovers from corrupted or future schema", function()
    local db1, rec1, reason1 = ns.Database.LoadOrRecover("corrupted-string", 1798220000, "Stormstout")
    assert(rec1 == true and reason1 == "root_not_table")
    assert(db1.schemaVersion == 2 and db1.recoveryCount == 1)

    local db2, rec2, reason2 = ns.Database.LoadOrRecover({ schemaVersion = 999, settings = {}, realms = {}, salt = "x" }, 1798220000, "Stormstout")
    assert(rec2 == true and reason2 == "unsupported_future_schema")
    assert(db2.schemaVersion == 2)
end)

test("Database.PruneExpired removes buckets older than retentionDays", function()
    local now = 1798220000
    local db = ns.Database.CreateDefault(now, "Stormstout")
    db.settings.retentionDays = 7
    local realm = ns.Database.GetOrCreateRealm(db, "Stormstout-Alliance", "Stormstout", "Alliance", now)
    local oldHour = ns.Utils.HourBucket(now - 10 * 86400)
    local freshHour = ns.Utils.HourBucket(now - 2 * 86400)
    ns.Database.GetOrCreateHourBucket(realm, oldHour)
    ns.Database.GetOrCreateHourBucket(realm, freshHour)

    local pruned = ns.Database.PruneExpired(db, now)
    assert(pruned == 1, "Expected 1 expired bucket pruned, got " .. tostring(pruned))
    assert(realm.hourly[oldHour] == nil)
    assert(realm.hourly[freshHour] ~= nil)
end)

test("Database.Wipe resets data and rotates salt", function()
    local db1 = ns.Database.CreateDefault(1798220000, "Stormstout")
    local db2 = ns.Database.Wipe(1798220100, "Stormstout")
    assert(db2.salt ~= db1.salt, "Wipe must rotate local salt")
    assert(ns.Utils.CountKeys(db2.realms) == 0)
end)

test("Summary.ComputeManskiBounds NEVER excludes Unknown to inflate human %", function()
    -- Prompt hard constraint example: 20 human-like, 10 automation-like, 70 unknown != 67% human!
    local b = ns.Summary.ComputeManskiBounds(20, 10, 70)
    assert(b.n == 100)
    assert(math.abs(b.humanLower - 0.20) < 1e-9, "Lower bound must be 0.20, not 0.67")
    assert(math.abs(b.humanUpper - 0.90) < 1e-9, "Upper bound must be 0.90")
    assert(math.abs(b.unknownShare - 0.70) < 1e-9)
    assert(b.identifiable == false)
    assert(b.notice == ns.L.NON_IDENTIFIABLE_NOTICE)
end)

return { passed = passed, failed = failed, errors = errors }
