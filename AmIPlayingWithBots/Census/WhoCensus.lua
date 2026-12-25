-- Census/WhoCensus.lua
-- Policy-gated, conservative, rate-limited WoW 5.4.8 /who census scheduler (Lua 5.1).
-- Hard constraints:
--   1. Disabled by default (Gate B) until explicit user opt-in confirmation.
--   2. Conservative rate limit (default 10s, hard floor 5s).
--   3. Recursive subdivision: level range -> single level -> class -> race -> explicit unresolved cap.
--   4. Never claims completeness if any partition is unresolved, timed out, or aborted.
--   5. Pseudonymizes returned character names immediately via Pipeline (category = "unknown").

local _, ns = ...

local WhoCensus = {}
ns.WhoCensus = WhoCensus

local tinsert = table.insert
local tremove = table.remove
local floor = math.floor
local format = string.format

-- MoP 5.4.8 classes (11 classes including Monk)
WhoCensus.CLASSES_548 = {
    "Warrior", "Paladin", "Hunter", "Rogue", "Priest",
    "Death Knight", "Shaman", "Mage", "Warlock", "Monk", "Druid",
}

-- MoP 5.4.8 races by faction (including Pandaren)
WhoCensus.RACES_BY_FACTION_548 = {
    Alliance = { "Human", "Dwarf", "Night Elf", "Gnome", "Draenei", "Worgen", "Pandaren" },
    Horde = { "Orc", "Undead", "Tauren", "Troll", "Blood Elf", "Goblin", "Pandaren" },
}

-- Default coarse level brackets for MoP (1-90)
WhoCensus.DEFAULT_LEVEL_BRACKETS = {
    { minLevel = 1,  maxLevel = 29 },
    { minLevel = 30, maxLevel = 59 },
    { minLevel = 60, maxLevel = 79 },
    { minLevel = 80, maxLevel = 89 },
    { minLevel = 90, maxLevel = 90 },
}

function WhoCensus.BuildQueryString(part)
    local pieces = {}
    if part.minLevel and part.maxLevel then
        if part.minLevel == part.maxLevel then
            tinsert(pieces, format("%d-%d", part.minLevel, part.maxLevel))
        else
            tinsert(pieces, format("%d-%d", part.minLevel, part.maxLevel))
        end
    end
    if part.className then
        tinsert(pieces, 'c-"' .. part.className .. '"')
    end
    if part.raceName then
        tinsert(pieces, 'r-"' .. part.raceName .. '"')
    end
    if part.zoneName then
        tinsert(pieces, 'z-"' .. part.zoneName .. '"')
    end
    return table.concat(pieces, " ")
end

-- Subdivide a capped partition; returns list of child partitions, or nil if atomic leaf
function WhoCensus.SubdividePartition(part, faction)
    -- Step 1: split level range in half if minLevel < maxLevel
    if part.minLevel and part.maxLevel and part.minLevel < part.maxLevel then
        local mid = floor((part.minLevel + part.maxLevel) / 2)
        return {
            { minLevel = part.minLevel, maxLevel = mid, className = part.className, raceName = part.raceName },
            { minLevel = mid + 1, maxLevel = part.maxLevel, className = part.className, raceName = part.raceName },
        }
    end
    -- Step 2: split single level by class
    if not part.className then
        local children = {}
        for _, cls in ipairs(WhoCensus.CLASSES_548) do
            tinsert(children, {
                minLevel = part.minLevel,
                maxLevel = part.maxLevel,
                className = cls,
                raceName = part.raceName,
            })
        end
        return children
    end
    -- Step 3: split single level + class by faction race (skip if Neutral / unknown faction)
    if not part.raceName then
        local races = WhoCensus.RACES_BY_FACTION_548[faction]
        if not races then
            return nil
        end
        local children = {}
        for _, r in ipairs(races) do
            tinsert(children, {
                minLevel = part.minLevel,
                maxLevel = part.maxLevel,
                className = part.className,
                raceName = r,
            })
        end
        return children
    end
    -- Atomic leaf (single level + class + race) cannot be subdivided further without name-letter flooding
    return nil
end

function WhoCensus.New(opts)
    opts = opts or {}
    local C = ns.Constants
    local self = {
        adapter = opts.adapter,
        db = opts.db,
        pipeline = opts.pipeline,
        logger = opts.logger,
        faction = opts.faction or "Alliance",
        realmKey = opts.realmKey or "UnknownRealm-Alliance",
        realmName = opts.realmName or "UnknownRealm",
        capThreshold = opts.capThreshold or C.WHO_SERVER_CAP_STANDARD, -- 49 (conservative)
        timeoutSec = opts.timeoutSec or 15,
        onStateChange = opts.onStateChange,

        -- Runtime state
        state = "idle", -- "idle" | "running" | "paused"
        queue = {},
        inFlight = nil,
        timeoutHandle = nil,
        nextTimerHandle = nil,
        currentRun = nil,
        lastRun = nil,
    }

    local function notifyChange()
        if type(self.onStateChange) == "function" then
            self.onStateChange(self:GetSummary())
        end
    end

    local function cancelTimers()
        if self.adapter then
            if self.timeoutHandle then
                self.adapter:CancelTimer(self.timeoutHandle)
                self.timeoutHandle = nil
            end
            if self.nextTimerHandle then
                self.adapter:CancelTimer(self.nextTimerHandle)
                self.nextTimerHandle = nil
            end
        end
    end

    function self:IsEnabled()
        return self.db ~= nil
            and self.db.settings ~= nil
            and self.db.settings.activeWhoOptInConfirmed == true
            and self.db.settings.activeWhoEnabled == true
    end

    function self:IsRunning()
        return self.state == "running"
    end

    function self:IsPaused()
        return self.state == "paused"
    end

    function self:GetIntervalSec()
        local raw = (self.db and self.db.settings and self.db.settings.whoIntervalSec) or C.DEFAULT_WHO_INTERVAL_SEC
        return ns.Utils.Clamp(tonumber(raw) or C.DEFAULT_WHO_INTERVAL_SEC, C.MIN_WHO_INTERVAL_SEC, 300)
    end

    function self:SetIntervalSec(sec)
        local clamped = ns.Utils.Clamp(tonumber(sec) or C.DEFAULT_WHO_INTERVAL_SEC, C.MIN_WHO_INTERVAL_SEC, 300)
        if self.db and self.db.settings then
            self.db.settings.whoIntervalSec = clamped
        end
        return clamped
    end

    -- Gate B explicit opt-in confirmation
    function self:ConfirmOptIn()
        if self.db and self.db.settings then
            self.db.settings.activeWhoOptInConfirmed = true
            self.db.settings.activeWhoEnabled = true
        end
        if self.logger then
            self.logger:Info("Active /who census opt-in confirmed by user.")
        end
        notifyChange()
        return true
    end

    function self:Disable()
        self:Stop("disabled_by_user")
        if self.db and self.db.settings then
            self.db.settings.activeWhoEnabled = false
        end
        notifyChange()
    end

    function self:FinalizeRun(abortedReason)
        cancelTimers()
        if self.adapter then
            self.adapter:RestoreFriendsWhoUI()
        end
        self.inFlight = nil
        self.queue = {}
        self.state = "idle"

        local run = self.currentRun
        if not run then
            notifyChange()
            return nil
        end

        run.endedAt = self.adapter and self.adapter:GetEpochTime() or 0
        run.abortedReason = abortedReason

        -- Honest completeness status: NEVER mark complete if unresolved, timed out, or aborted
        if abortedReason then
            run.completeness = "aborted"
        elseif run.unresolvedPartitions > 0 then
            run.completeness = "incomplete_truncated"
        elseif run.timeoutQueries > 0 then
            run.completeness = "incomplete_timeout"
        else
            run.completeness = "complete"
        end

        -- Persist aggregate scan diagnostics into current hour bucket (no raw character names)
        if self.db then
            local realmBucket = ns.Database.GetOrCreateRealm(
                self.db, self.realmKey, self.realmName, self.faction, run.endedAt
            )
            local hourBucket = ns.Database.GetOrCreateHourBucket(realmBucket, ns.Utils.HourBucket(run.endedAt))
            hourBucket.whoScans.runs = (hourBucket.whoScans.runs or 0) + 1
            hourBucket.whoScans.okQueries = (hourBucket.whoScans.okQueries or 0) + run.okQueries
            hourBucket.whoScans.cappedQueries = (hourBucket.whoScans.cappedQueries or 0) + run.cappedQueries
            hourBucket.whoScans.unresolvedPartitions = (hourBucket.whoScans.unresolvedPartitions or 0) + run.unresolvedPartitions
            hourBucket.whoScans.timeoutQueries = (hourBucket.whoScans.timeoutQueries or 0) + run.timeoutQueries
        end

        self.lastRun = run
        self.currentRun = nil
        notifyChange()
        return run
    end

    function self:DispatchNext()
        if self.state ~= "running" then
            return false
        end
        if self.inFlight ~= nil then
            return false
        end
        if #self.queue == 0 then
            self:FinalizeRun(nil)
            return false
        end

        local part = tremove(self.queue, 1)
        local queryStr = WhoCensus.BuildQueryString(part)

        -- Set inFlight BEFORE SendWhoQuery in case the client fires WHO_LIST_UPDATE synchronously (cached /who)
        local pending = {
            part = part,
            query = queryStr,
            sentAt = self.adapter:GetEpochTime(),
        }
        self.inFlight = pending
        self.currentRun.queriesSent = self.currentRun.queriesSent + 1

        local ok, err = self.adapter:SendWhoQuery(queryStr)
        if not ok then
            self.inFlight = nil
            if self.logger then
                self.logger:Warn("SendWho failed: " .. tostring(err))
            end
            self:FinalizeRun("send_failed:" .. tostring(err))
            return false
        end

        -- Only arm timeout if WHO_LIST_UPDATE did not already resolve synchronously
        if self.inFlight == pending and self.state == "running" then
            self.timeoutHandle = self.adapter:ScheduleAfter(self.timeoutSec, function()
                self:OnQueryTimeout()
            end)
            notifyChange()
        end
        return true
    end

    function self:ScheduleNextDispatch()
        if self.state ~= "running" then
            return
        end
        if #self.queue == 0 then
            self:FinalizeRun(nil)
            return
        end
        self.nextTimerHandle = self.adapter:ScheduleAfter(self:GetIntervalSec(), function()
            self.nextTimerHandle = nil
            self:DispatchNext()
        end)
    end

    function self:OnQueryTimeout()
        if not self.inFlight or not self.currentRun then
            return
        end
        self.timeoutHandle = nil
        if self.adapter then
            self.adapter:RestoreFriendsWhoUI()
        end
        self.currentRun.timeoutQueries = self.currentRun.timeoutQueries + 1
        if self.logger then
            self.logger:Warn("Who query timed out: " .. tostring(self.inFlight.query))
        end
        self.inFlight = nil
        notifyChange()
        self:ScheduleNextDispatch()
    end

    -- Handle WHO_LIST_UPDATE event
    function self:OnWhoListUpdate()
        if not self.inFlight or not self.currentRun then
            -- Unsolicited WHO_LIST_UPDATE (e.g., user ran /who manually); never retroactively mutate lastRun
            if self.logger then
                self.logger:Debug("Ignored unsolicited WHO_LIST_UPDATE (no census query in flight).")
            end
            return false, "no_query_in_flight"
        end

        if self.timeoutHandle and self.adapter then
            self.adapter:CancelTimer(self.timeoutHandle)
            self.timeoutHandle = nil
        end

        local payload, err = self.adapter:ReadWhoResults()
        self.adapter:RestoreFriendsWhoUI()

        local current = self.inFlight
        self.inFlight = nil

        if not payload then
            self.currentRun.timeoutQueries = self.currentRun.timeoutQueries + 1
            if self.logger then
                self.logger:Warn("Failed reading who results: " .. tostring(err))
            end
            self:ScheduleNextDispatch()
            return false, err
        end

        local numWhos = tonumber(payload.numWhos) or 0
        local totalCount = tonumber(payload.totalCount) or 0
        local rows = type(payload.rows) == "table" and payload.rows or {}

        -- Detect contradictory server metadata (e.g., numWhos > totalCount or negative counts)
        if numWhos < 0 or totalCount < 0 or (totalCount > 0 and numWhos > totalCount) or (numWhos > #rows) then
            self.currentRun.contradictoryResponses = self.currentRun.contradictoryResponses + 1
        end

        local now = self.adapter:GetEpochTime()
        local salt = (self.db and self.db.salt) or "default-salt"

        for i = 1, #rows do
            local row = rows[i]
            if type(row) ~= "table" or type(row.name) ~= "string" or ns.Utils.Trim(row.name) == "" then
                self.currentRun.malformedRows = self.currentRun.malformedRows + 1
            else
                local lvl = tonumber(row.level)
                if lvl ~= nil and (lvl < 1 or lvl > 90) then
                    self.currentRun.malformedRows = self.currentRun.malformedRows + 1
                else
                    local canonicalId = ns.Utils.NormalizePlayerId(row.name, self.realmName)
                    if not canonicalId then
                        self.currentRun.malformedRows = self.currentRun.malformedRows + 1
                    else
                        local pid = ns.Utils.Pseudonymize(canonicalId, salt)
                        if pid then
                            if self.currentRun.seen[pid] then
                                self.currentRun.duplicateHits = self.currentRun.duplicateHits + 1
                            else
                                self.currentRun.seen[pid] = true
                                self.currentRun.uniqueCount = self.currentRun.uniqueCount + 1
                            end
                        end
                        -- Feed into pipeline as UNKNOWN (never infer human/bot from /who alone)
                        if self.pipeline then
                            self.pipeline:Ingest({
                                source = C.SOURCE_WHO_CENSUS,
                                rawId = canonicalId,
                                timestamp = now,
                                category = C.CATEGORY_UNKNOWN,
                                zone = type(row.zone) == "string" and row.zone or nil,
                            })
                        end
                    end
                end
            end
        end

        -- Check if result was capped or truncated
        local isCapped = (numWhos >= self.capThreshold) or (totalCount > numWhos)
        if isCapped then
            self.currentRun.cappedQueries = self.currentRun.cappedQueries + 1
            local children = WhoCensus.SubdividePartition(current.part, self.faction)
            if children then
                for idx = #children, 1, -1 do
                    tinsert(self.queue, 1, children[idx])
                end
            else
                self.currentRun.unresolvedPartitions = self.currentRun.unresolvedPartitions + 1
            end
        else
            self.currentRun.okQueries = self.currentRun.okQueries + 1
        end

        notifyChange()
        if self.state == "running" then
            self:ScheduleNextDispatch()
        end
        return true, nil
    end

    function self:Start(customBrackets)
        if not self:IsEnabled() then
            return false, "opt_in_required"
        end
        if self.state == "running" then
            return false, "already_running"
        end
        if not self.adapter then
            return false, "missing_adapter"
        end

        local brackets = customBrackets or WhoCensus.DEFAULT_LEVEL_BRACKETS
        self.queue = {}
        for _, b in ipairs(brackets) do
            tinsert(self.queue, {
                minLevel = b.minLevel,
                maxLevel = b.maxLevel,
                className = b.className,
                raceName = b.raceName,
                zoneName = b.zoneName,
            })
        end

        self.currentRun = {
            startedAt = self.adapter:GetEpochTime(),
            endedAt = nil,
            faction = self.faction,
            uniqueCount = 0,
            duplicateHits = 0,
            queriesSent = 0,
            okQueries = 0,
            cappedQueries = 0,
            unresolvedPartitions = 0,
            timeoutQueries = 0,
            malformedRows = 0,
            contradictoryResponses = 0,
            completeness = "in_progress",
            abortedReason = nil,
            seen = {},
        }
        self.state = "running"
        self:DispatchNext()
        return true, nil
    end

    function self:Pause()
        if self.state ~= "running" then
            return false
        end
        cancelTimers()
        if self.adapter then
            self.adapter:RestoreFriendsWhoUI()
        end
        if self.inFlight then
            -- Re-queue interrupted query at front so resume does not skip it
            tinsert(self.queue, 1, self.inFlight.part)
            self.inFlight = nil
        end
        self.state = "paused"
        notifyChange()
        return true
    end

    function self:Resume()
        if self.state ~= "paused" or not self.currentRun then
            return false
        end
        if not self:IsEnabled() then
            return false
        end
        self.state = "running"
        self:DispatchNext()
        return true
    end

    function self:Stop(reason)
        if self.state == "idle" and not self.currentRun then
            return false
        end
        self:FinalizeRun(reason or "stopped_by_user")
        return true
    end

    function self:OnLogout()
        if self.state ~= "idle" or self.currentRun ~= nil then
            self:FinalizeRun("logout_or_reload")
        end
    end

    function self:GetSummary()
        local run = self.currentRun or self.lastRun
        return {
            enabled = self:IsEnabled(),
            state = self.state,
            intervalSec = self:GetIntervalSec(),
            queueRemaining = #self.queue,
            run = run and {
                startedAt = run.startedAt,
                endedAt = run.endedAt,
                faction = run.faction,
                uniqueCount = run.uniqueCount,
                duplicateHits = run.duplicateHits,
                queriesSent = run.queriesSent,
                okQueries = run.okQueries,
                cappedQueries = run.cappedQueries,
                unresolvedPartitions = run.unresolvedPartitions,
                timeoutQueries = run.timeoutQueries,
                malformedRows = run.malformedRows,
                contradictoryResponses = run.contradictoryResponses,
                completeness = run.completeness,
                abortedReason = run.abortedReason,
            } or nil,
        }
    end

    function self:GetStatusText()
        if not self:IsEnabled() then
            return ns.L and ns.L.STATUS_WHO_DISABLED or "Active /who census: DISABLED (policy-gated default)"
        end
        local s = self:GetSummary()
        if s.state == "running" then
            return format("Active /who census: RUNNING (W=%d, queue=%d, capped=%d, timeouts=%d)",
                s.run.uniqueCount, s.queueRemaining, s.run.cappedQueries, s.run.timeoutQueries)
        elseif s.state == "paused" then
            return format("Active /who census: PAUSED (W=%d, queue=%d)", s.run.uniqueCount, s.queueRemaining)
        elseif s.run then
            return format("Active /who census: %s (W=%d, unresolved=%d, timeouts=%d)",
                tostring(s.run.completeness), s.run.uniqueCount, s.run.unresolvedPartitions, s.run.timeoutQueries)
        end
        return format("Active /who census: ENABLED (idle, interval=%ds)", s.intervalSec)
    end

    return self
end
