-- Core/Init.lua
-- Addon bootstrap, WoW 5.4.8 event wiring, and /aipwb slash commands (Lua 5.1)

local ADDON_NAME, ns = ...

local App = {}
ns.App = App

local format = string.format
local lower = string.lower

function App.New(adapter)
    local self = {
        adapter = adapter or ns.Adapter548.New(_G),
        db = nil,
        logger = nil,
        pipeline = nil,
        passive = nil,
        census = nil,
        dashboard = nil,
        realmKey = "UnknownRealm-UnknownFaction",
        realmName = "UnknownRealm",
        faction = "UnknownFaction",
        initialized = false,
    }

    function self:Initialize(rawDb)
        local now = self.adapter:GetEpochTime()
        local realmKey, realmName, faction = self.adapter:GetRealmKey()
        self.realmKey = realmKey
        self.realmName = realmName
        self.faction = faction

        local db, recovered, reason = ns.Database.LoadOrRecover(rawDb, now, realmKey)
        self.db = db

        self.logger = ns.Logger.New({
            debugEnabled = db.settings.debugEnabled,
            clock = function() return self.adapter:GetEpochTime() end,
            printer = function(msg) self.adapter:Print(msg) end,
        })

        if recovered then
            self.logger:Warn(ns.L.MSG_DB_RECOVERED .. " (" .. tostring(reason) .. ")")
        end

        ns.Database.PruneExpired(self.db, now)

        local realmBucket = ns.Database.GetOrCreateRealm(self.db, realmKey, realmName, faction, now)
        realmBucket.sessions.totalSessions = (realmBucket.sessions.totalSessions or 0) + 1
        realmBucket.sessions.lastSessionStart = now

        self.pipeline = ns.Pipeline.New({
            db = self.db,
            realmKey = realmKey,
            realmName = realmName,
            faction = faction,
            startedAt = now,
            logger = self.logger,
            onPresentationUpdate = function()
                if self.dashboard and self.dashboard:IsShown() then
                    self.dashboard:Refresh()
                end
            end,
        })

        self.passive = ns.PassiveBase.New({
            enabled = self.db.settings.passiveEnabled,
            pipeline = self.pipeline,
            logger = self.logger,
        })

        self.passiveCollectors = ns.PassiveCollectors.New({
            adapter = self.adapter,
            pipeline = self.pipeline,
            logger = self.logger,
            enabled = self.db.settings.passiveEnabled,
        })
        self.passive:Register("passive_548", self.passiveCollectors)

        self.census = ns.WhoCensus.New({
            adapter = self.adapter,
            db = self.db,
            pipeline = self.pipeline,
            logger = self.logger,
            faction = faction,
            realmKey = realmKey,
            realmName = realmName,
            onStateChange = function()
                if self.dashboard and self.dashboard:IsShown() then
                    self.dashboard:Refresh()
                end
            end,
        })

        self.initialized = true
        self.logger:Debug("Initialized " .. ns.Constants.ADDON_NAME .. " v" .. ns.Constants.ADDON_VERSION)
        return self.db
    end

    function self:SetPassiveEnabled(enabled)
        if not self.initialized then
            return
        end
        self.db.settings.passiveEnabled = enabled == true
        self.passive:SetEnabled(self.db.settings.passiveEnabled)
        self.adapter:Print(self.db.settings.passiveEnabled and ns.L.MSG_STARTED or ns.L.MSG_STOPPED)
    end

    function self:TogglePassive()
        if not self.initialized then
            return
        end
        self:SetPassiveEnabled(not self.passive:IsEnabled())
    end

    function self:ToggleDashboard()
        if not self.dashboard and type(CreateFrame) == "function" then
            self.dashboard = ns.Dashboard.Create(self)
        end
        if not self.dashboard then
            self:PrintStatus()
            return
        end
        if self.dashboard:IsShown() then
            self.dashboard:Hide()
        else
            self.dashboard:Show()
        end
    end

    function self:GetEffectiveTiersAndCounts()
        local summary = self.pipeline and self.pipeline:Analyze() or nil
        local realmBucket = (self.db and self.db.realms) and self.db.realms[self.realmKey] or nil
        local hist = ns.History and ns.History.SummarizeRealm(realmBucket, self.adapter:GetEpochTime(), nil) or nil

        local sessionObs = (summary and tonumber(summary.totalObservations)) or 0
        local totalObs = math.max((hist and tonumber(hist.totalObservations)) or 0, sessionObs)

        local histTierTotal = 0
        if hist and type(hist.tiers) == "table" then
            histTierTotal = (hist.tiers.human_like or 0)
                + (hist.tiers.likely_human or 0)
                + (hist.tiers.unknown or 0)
                + (hist.tiers.likely_bot_like or 0)
                + (hist.tiers.bot_like or 0)
        end

        local sessionUnique = (summary and tonumber(summary.uniqueObserved)) or 0
        local useHydrated = (sessionUnique > 0) and (sessionUnique >= ((hist and hist.maxHourlyUnique) or 0) or histTierTotal == 0)

        if useHydrated then
            return {
                totalObservations = totalObs,
                sessionObservations = sessionObs,
                uniqueObserved = sessionUnique,
                corroboratedInWorld = tonumber(summary.corroboratedInWorld) or 0,
                whoOnly = tonumber(summary.whoOnly) or 0,
                tiers = summary.tiers,
                humanCorroborated = tonumber(summary.humanCorroborated) or 0,
                automationAnomaly = tonumber(summary.automationAnomaly) or 0,
                unknownObserved = tonumber(summary.unknownObserved) or 0,
                hist = hist,
                session = summary,
            }
        end

        local hTiers = (hist and hist.tiers) or {
            human_like = 0, likely_human = 0, unknown = 0, likely_bot_like = 0, bot_like = 0,
        }
        return {
            totalObservations = totalObs,
            sessionObservations = sessionObs,
            uniqueObserved = histTierTotal,
            corroboratedInWorld = (hist and tonumber(hist.corroboratedInWorld)) or 0,
            whoOnly = (hist and tonumber(hist.whoOnly)) or 0,
            tiers = hTiers,
            humanCorroborated = (hTiers.human_like or 0) + (hTiers.likely_human or 0),
            automationAnomaly = (hTiers.likely_bot_like or 0) + (hTiers.bot_like or 0),
            unknownObserved = hTiers.unknown or 0,
            hist = hist,
            session = summary,
        }
    end

    function self:PrintStatus()
        if not self.initialized then
            return
        end
        local client = self.adapter:GetClientInfo()
        local eff = self:GetEffectiveTiersAndCounts()
        self.adapter:Print(format(
            "[%s v%s] Client %s (TOC %d) | %s | %s | Realm (%s) Obs: %d (%d session) | Unique: %d | Unknown: %d",
            ns.L.ADDON_SHORT,
            ns.Constants.ADDON_VERSION,
            tostring(client.version),
            tonumber(client.tocVersion) or 0,
            self.passive:IsEnabled() and "Passive: ON" or "Passive: PAUSED",
            self.census:IsEnabled() and "Who: ON" or "Who: OFF (default)",
            tostring(self.realmKey),
            eff.totalObservations,
            eff.sessionObservations,
            eff.uniqueObserved,
            eff.unknownObserved
        ))
        self.adapter:Print("[" .. ns.L.ADDON_SHORT .. "] " .. ns.L.NON_IDENTIFIABLE_NOTICE)
    end

    function self:RefreshPlayerContext()
        if not self.initialized or not self.adapter then
            return
        end
        local prevRealmKey = self.realmKey
        local realmKey, realmName, faction = self.adapter:GetRealmKey()
        self.realmKey = realmKey
        self.realmName = realmName
        self.faction = faction
        if self.pipeline then
            self.pipeline.realmKey = realmKey
            self.pipeline.realmName = realmName
            self.pipeline.faction = faction
            if realmKey ~= prevRealmKey then
                self.pipeline:HydrateFromDB(self.adapter:GetEpochTime())
            end
        end
        if self.census then
            self.census.realmKey = realmKey
            self.census.realmName = realmName
            self.census.faction = faction
        end
        if self.dashboard and self.dashboard:IsShown() then
            self.dashboard:Refresh()
        end
    end

    function self:PrintHelp()
        local L = ns.L
        self.adapter:Print(L.CMD_HELP_HEADER)
        self.adapter:Print(L.CMD_HELP_OPEN)
        self.adapter:Print(L.CMD_HELP_START)
        self.adapter:Print(L.CMD_HELP_STOP)
        self.adapter:Print(L.CMD_HELP_STATUS)
        self.adapter:Print(L.CMD_HELP_HISTORY)
        self.adapter:Print(L.CMD_HELP_BOUNDS)
        self.adapter:Print(L.CMD_HELP_EXPORT)
        self.adapter:Print(L.CMD_HELP_CENSUS)
        self.adapter:Print(L.CMD_HELP_DEBUG)
        self.adapter:Print(L.CMD_HELP_WIPE)
        self.adapter:Print(L.CMD_HELP_HELP)
    end

    function self:HandleCensusCommand(sub)
        local L = ns.L
        local arg = lower(ns.Utils.Trim(sub or ""))
        if arg == "" or arg == "status" then
            self.adapter:Print("[" .. L.ADDON_SHORT .. "] " .. self.census:GetStatusText())
        elseif arg == "optin" then
            self.adapter:Print("[" .. L.ADDON_SHORT .. "] " .. L.STATUS_WHO_OPTIN_WARNING)
        elseif arg == "optin confirm" then
            self.census:ConfirmOptIn()
            self.adapter:Print("[" .. L.ADDON_SHORT .. "] " .. L.STATUS_WHO_OPTIN_DONE)
        elseif arg == "disable" then
            self.census:Disable()
            self.adapter:Print("[" .. L.ADDON_SHORT .. "] " .. L.STATUS_WHO_DISABLED_DONE)
        elseif arg == "start" then
            local ok, err = self.census:Start()
            if ok then
                self.adapter:Print("[" .. L.ADDON_SHORT .. "] " .. L.STATUS_WHO_STARTED)
            elseif err == "opt_in_required" then
                self.adapter:Print("[" .. L.ADDON_SHORT .. "] " .. L.STATUS_WHO_NEED_OPTIN)
            else
                self.adapter:Print("[" .. L.ADDON_SHORT .. "] Could not start /who census: " .. tostring(err))
            end
        elseif arg == "pause" then
            if self.census:Pause() then
                self.adapter:Print("[" .. L.ADDON_SHORT .. "] " .. L.STATUS_WHO_PAUSED)
            end
        elseif arg == "resume" then
            if self.census:Resume() then
                self.adapter:Print("[" .. L.ADDON_SHORT .. "] " .. L.STATUS_WHO_RESUMED)
            end
        elseif arg == "stop" then
            self.census:Stop("stopped_by_user")
            self.adapter:Print("[" .. L.ADDON_SHORT .. "] " .. L.STATUS_WHO_STOPPED)
        elseif arg:match("^interval%s+(%d+)$") then
            local sec = tonumber(arg:match("^interval%s+(%d+)$"))
            local applied = self.census:SetIntervalSec(sec)
            self.adapter:Print(format("[%s] /who query interval set to %d seconds (min %ds).",
                L.ADDON_SHORT, applied, ns.Constants.MIN_WHO_INTERVAL_SEC))
        else
            self.adapter:Print(L.CMD_HELP_CENSUS)
        end
    end

    function self:PrintHistory()
        if not self.initialized then
            return
        end
        local realmBucket = self.db.realms[self.realmKey]
        local hist = ns.History.SummarizeRealm(realmBucket, self.adapter:GetEpochTime(), nil)
        local trendMsg = hist.trendAvailable
            and format("Avg/hr: %.1f (min %d, max %d)", hist.avgHourlyUnique, hist.minHourlyUnique or 0, hist.maxHourlyUnique or 0)
            or format("Insufficient density for trends (need >= %d hours, have %d)", ns.History.MIN_HOURS_FOR_TRENDS, hist.hoursObserved)
        self.adapter:Print(format(
            "[%s History] Hours: %d | Quality: %s | Obs: %d | %s",
            ns.L.ADDON_SHORT, hist.hoursObserved, hist.dataQuality, hist.totalObservations, trendMsg
        ))
    end

    function self:ExportAggregate()
        if not self.initialized then
            return ""
        end
        local sessionSum = self.pipeline and self.pipeline:Analyze() or nil
        local jsonStr = ns.History.ExportAggregateJSON(self.db, self.realmKey, self.adapter:GetEpochTime(), sessionSum)
        if ns.Dashboard and type(ns.Dashboard.ShowExport) == "function" and type(CreateFrame) == "function" then
            ns.Dashboard.ShowExport(jsonStr)
        else
            self.adapter:Print("[" .. ns.L.ADDON_SHORT .. "] Privacy-safe aggregate export (zero character names):")
            self.adapter:Print(jsonStr)
        end
        return jsonStr
    end

    function self:SetAnnouncedOnline(cVal)
        if not self.initialized or not self.db then
            return nil
        end
        local now = self.adapter:GetEpochTime()
        local realmBucket = ns.Database.GetOrCreateRealm(self.db, self.realmKey, self.realmName, self.faction, now)
        local n = math.floor(tonumber(cVal) or 0)
        if n <= 0 then
            realmBucket.announcedOnline = nil
            realmBucket.announcedAt = 0
            if self.dashboard and self.dashboard:IsShown() then
                self.dashboard:Refresh()
            end
            return nil
        end
        realmBucket.announcedOnline = n
        realmBucket.announcedAt = now
        local eff = self:GetEffectiveTiersAndCounts()
        local proj = ns.EvidenceScorer and eff and ns.EvidenceScorer.ProjectAnnounced(eff.tiers, n, {
            scope = "unified_realm_cross_faction",
        }) or nil
        if self.dashboard and self.dashboard:IsShown() then
            self.dashboard:Refresh()
        end
        return proj
    end

    function self:ConfirmWipe()
        if not self.initialized then
            return
        end
        local now = self.adapter:GetEpochTime()
        self.db = ns.Database.Wipe(now, self.realmKey)
        if _G.AmIPlayingWithBotsDB ~= nil then
            _G.AmIPlayingWithBotsDB = self.db
        end
        self.pipeline.db = self.db
        self.pipeline:ResetSession(now)
        if self.passiveCollectors and type(self.passiveCollectors.Reset) == "function" then
            self.passiveCollectors:Reset()
        end
        self.census:Stop("wiped")
        self.census.db = self.db
        self.census.lastRun = nil
        self.adapter:Print(ns.L.MSG_WIPE_DONE)
        if self.dashboard and self.dashboard:IsShown() then
            self.dashboard:Refresh()
        end
    end

    function self:StartCensusFromUI()
        if not self.initialized or not self.census then
            return false, "not_initialized"
        end
        local ok, err = self.census:Start()
        if ok then
            self.adapter:Print("[" .. ns.L.ADDON_SHORT .. "] " .. ns.L.STATUS_WHO_STARTED)
        end
        if self.dashboard and self.dashboard:IsShown() then
            self.dashboard:Refresh()
        end
        return ok, err
    end

    function self:HandleSlashCommand(rawMsg)
        local cmd = lower(ns.Utils.Trim(rawMsg or ""))
        if cmd == "" then
            self:ToggleDashboard()
        elseif cmd == "start" then
            self:SetPassiveEnabled(true)
        elseif cmd == "stop" then
            self:SetPassiveEnabled(false)
            self.census:Stop("stopped_by_user")
        elseif cmd == "status" then
            self:PrintStatus()
        elseif cmd == "history" then
            self:PrintHistory()
        elseif cmd == "bounds" then
            local eff = self:GetEffectiveTiersAndCounts()
            local sens = ns.Sensitivity.ComputeBounds(
                eff.humanCorroborated, eff.automationAnomaly, eff.unknownObserved,
                { fpRate = 0.25, fnRate = 0.25 }
            )
            if sens.n == 0 then
                self.adapter:Print("[" .. ns.L.ADDON_SHORT .. "] No observations yet. " .. sens.notice)
            else
                self.adapter:Print(format(
                    "[%s Bounds] N=%d (H=%d, B=%d, U=%d [%.1f%% unknown]) | Manski=[%.1f%%, %.1f%%] | 25%%-error Sensitivity=[%.1f%%, %.1f%%]",
                    ns.L.ADDON_SHORT, sens.n, sens.h, sens.b, sens.u, sens.unknownShare * 100,
                    sens.humanLower * 100, sens.humanUpper * 100,
                    sens.adjustedHumanLower * 100, sens.adjustedHumanUpper * 100
                ))
                self.adapter:Print("[" .. ns.L.ADDON_SHORT .. "] " .. sens.notice)
            end
        elseif cmd == "export" then
            self:ExportAggregate()
        elseif cmd == "census" or cmd:sub(1, 7) == "census " then
            self:HandleCensusCommand(cmd:sub(8))
        elseif cmd == "debug" then
            local nextState = not self.logger:IsDebug()
            self.db.settings.debugEnabled = nextState
            self.logger:SetDebug(nextState)
            self.adapter:Print(nextState and ns.L.MSG_DEBUG_ON or ns.L.MSG_DEBUG_OFF)
        elseif cmd == "wipe confirm" then
            self:ConfirmWipe()
        elseif cmd == "wipe" then
            self.adapter:Print(ns.L.MSG_WIPE_PROMPT)
        elseif cmd == "help" then
            self:PrintHelp()
        else
            self.adapter:Print(ns.L.MSG_UNKNOWN_CMD)
        end
    end

    function self:OnLogout()
        if not self.initialized or not self.db then
            return
        end
        if self.census then
            self.census:OnLogout()
        end
        local now = self.adapter:GetEpochTime()
        local realmBucket = ns.Database.GetOrCreateRealm(self.db, self.realmKey, self.realmName, self.faction, now)
        realmBucket.sessions.lastSessionEnd = now
        self.db.updatedAt = now
    end

    return self
end

-- Live WoW 5.4.8 bootstrap (skipped when loaded in standalone Lua 5.1 unit tests without CreateFrame)
if type(CreateFrame) == "function" then
    local instance = App.New(ns.Adapter548.New(_G))
    ns.instance = instance

    local PASSIVE_EVENTS = {
        "UPDATE_MOUSEOVER_UNIT",
        "PLAYER_TARGET_CHANGED",
        "COMBAT_LOG_EVENT_UNFILTERED",
        "CHAT_MSG_CHANNEL",
        "CHAT_MSG_SAY",
        "CHAT_MSG_YELL",
        "GUILD_ROSTER_UPDATE",
        "GROUP_ROSTER_UPDATE",
        "UPDATE_BATTLEFIELD_SCORE",
        "AUCTION_ITEM_LIST_UPDATE",
    }

    local eventFrame = CreateFrame("Frame")
    eventFrame:RegisterEvent("ADDON_LOADED")
    eventFrame:RegisterEvent("PLAYER_LOGIN")
    eventFrame:RegisterEvent("PLAYER_LOGOUT")
    eventFrame:RegisterEvent("WHO_LIST_UPDATE")
    for _, ev in ipairs(PASSIVE_EVENTS) do
        eventFrame:RegisterEvent(ev)
    end
    eventFrame:SetScript("OnEvent", function(_, event, arg1, ...)
        if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
            _G.AmIPlayingWithBotsDB = instance:Initialize(_G.AmIPlayingWithBotsDB)
        elseif event == "PLAYER_LOGIN" then
            if instance.initialized then
                instance:RefreshPlayerContext()
                instance.logger:Debug("PLAYER_LOGIN fired; build verified=" .. tostring(instance.adapter:GetClientInfo().isTarget548) .. ", realmKey=" .. tostring(instance.realmKey))
            end
        elseif event == "WHO_LIST_UPDATE" then
            if instance.initialized and instance.census then
                instance.census:OnWhoListUpdate()
            end
        elseif event == "PLAYER_LOGOUT" then
            instance:OnLogout()
        elseif instance.initialized and instance.passive then
            instance.passive:DispatchEvent(event, arg1, ...)
        end
    end)

    SLASH_AMIPLAYINGWITHBOTS1 = "/aipwb"
    SlashCmdList["AMIPLAYINGWITHBOTS"] = function(msg)
        instance:HandleSlashCommand(msg)
    end
end
