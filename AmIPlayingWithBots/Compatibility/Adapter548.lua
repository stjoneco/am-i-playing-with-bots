-- Compatibility/Adapter548.lua
-- Thin WoW 5.4.8 (Interface 50400, Lua 5.1) client adapter.
-- Isolates all WoW global API calls so Core/Storage/Analysis stay 100% testable outside WoW.

local _, ns = ...

local Adapter548 = {}
ns.Adapter548 = Adapter548

local tinsert = table.insert
local tremove = table.remove

function Adapter548.New(env)
    env = env or _G
    local self = {
        env = env,
        timers = {},
        timerFrame = nil,
    }

    function self:GetClientInfo()
        local version, build, buildDate, tocVersion
        if type(self.env.GetBuildInfo) == "function" then
            version, build, buildDate, tocVersion = self.env.GetBuildInfo()
        end
        return {
            version = version or "unknown",
            build = build or "unknown",
            buildDate = buildDate or "unknown",
            tocVersion = tonumber(tocVersion) or 0,
            isTarget548 = (tonumber(tocVersion) == 50400),
            luaVersion = _VERSION or "unknown",
        }
    end

    function self:DetectCapabilities()
        local e = self.env
        return {
            hasSendWho = type(e.SendWho) == "function",
            hasSetWhoToUI = type(e.SetWhoToUI) == "function",
            hasGetNumWhoResults = type(e.GetNumWhoResults) == "function",
            hasGetWhoInfo = type(e.GetWhoInfo) == "function",
            hasGuildRoster = type(e.GetNumGuildMembers) == "function" and type(e.GetGuildRosterInfo) == "function",
            hasAuctionLegacy = type(e.GetNumAuctionItems) == "function" and type(e.GetAuctionItemInfo) == "function",
            hasGroupApi = type(e.IsInGroup) == "function" and type(e.GetNumGroupMembers) == "function",
            hasCreateFrame = type(e.CreateFrame) == "function",
            hasCTimer = type(e.C_Timer) == "table",
        }
    end

    function self:GetEpochTime()
        if type(self.env.time) == "function" then
            return self.env.time()
        end
        return 0
    end

    function self:GetMonotonicTime()
        if type(self.env.GetTime) == "function" then
            return self.env.GetTime()
        end
        return self:GetEpochTime()
    end

    function self:GetRealmKey()
        local realm = "UnknownRealm"
        if type(self.env.GetRealmName) == "function" then
            realm = self.env.GetRealmName() or realm
        end
        local faction = "UnknownFaction"
        if type(self.env.UnitFactionGroup) == "function" then
            local fg = self.env.UnitFactionGroup("player")
            if fg and fg ~= "" then
                faction = fg
            end
        end
        return realm .. "-" .. faction, realm, faction
    end

    function self:GetZoneName()
        if type(self.env.GetRealZoneText) == "function" then
            local z = self.env.GetRealZoneText()
            if z and z ~= "" then
                return z
            end
        end
        if type(self.env.GetZoneText) == "function" then
            return self.env.GetZoneText() or "Unknown"
        end
        return "Unknown"
    end

    function self:Print(text)
        local chat = self.env.DEFAULT_CHAT_FRAME
        if chat and type(chat.AddMessage) == "function" then
            chat:AddMessage(tostring(text))
        elseif type(self.env.print) == "function" then
            self.env.print(tostring(text))
        end
    end

    -- 5.4.8 OnUpdate timer scheduler (NO C_Timer in stock 5.4.8)
    function self:EnsureTimerFrame()
        if self.timerFrame or type(self.env.CreateFrame) ~= "function" then
            return self.timerFrame
        end
        local frame = self.env.CreateFrame("Frame")
        frame:SetScript("OnUpdate", function(_, elapsed)
            self:TickTimers(elapsed or 0)
        end)
        self.timerFrame = frame
        return frame
    end

    function self:TickTimers(elapsed)
        if #self.timers == 0 then
            return
        end
        local i = 1
        while i <= #self.timers do
            local t = self.timers[i]
            if t.cancelled then
                tremove(self.timers, i)
            else
                t.remaining = t.remaining - elapsed
                if t.remaining <= 0 then
                    if t.repeating then
                        t.remaining = t.interval
                        i = i + 1
                    else
                        tremove(self.timers, i)
                    end
                    t.callback()
                else
                    i = i + 1
                end
            end
        end
    end

    function self:ScheduleAfter(delaySeconds, callback)
        self:EnsureTimerFrame()
        local handle = {
            remaining = tonumber(delaySeconds) or 0,
            interval = tonumber(delaySeconds) or 0,
            repeating = false,
            cancelled = false,
            callback = callback,
        }
        tinsert(self.timers, handle)
        return handle
    end

    function self:ScheduleRepeating(intervalSeconds, callback)
        self:EnsureTimerFrame()
        local interval = tonumber(intervalSeconds) or 1
        if interval <= 0 then
            interval = 1
        end
        local handle = {
            remaining = interval,
            interval = interval,
            repeating = true,
            cancelled = false,
            callback = callback,
        }
        tinsert(self.timers, handle)
        return handle
    end

    function self:CancelTimer(handle)
        if type(handle) == "table" then
            handle.cancelled = true
        end
    end

    return self
end
