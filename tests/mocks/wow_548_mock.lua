-- tests/mocks/wow_548_mock.lua
-- Minimal, faithful WoW 5.4.8 (build 18414, Interface 50400, Lua 5.1) API mock.
-- Explicitly OMITS post-5.4.8 APIs (no C_Timer, no C_FriendList, no CombatLogGetCurrentEventInfo).

local Mock = {}

function Mock.CreateEnv(opts)
    opts = opts or {}
    local nowEpoch = opts.epoch or 1798220000
    local monotonic = opts.monotonic or 100.0
    local realm = opts.realm or "Stormstout"
    local faction = opts.faction or "Alliance"
    local zone = opts.zone or "Shrine of Seven Stars"

    local printed = {}
    local frames = {}
    local slashCmds = {}
    local specialFrames = {}
    local whoState = {
        toUI = 0,
        queries = {},
        responder = nil,
        currentNum = 0,
        currentTotal = 0,
        currentRows = {},
        friendsWhoRegistered = true,
    }

    local friendsFrame = {
        RegisterEvent = function(_, ev)
            if ev == "WHO_LIST_UPDATE" then
                whoState.friendsWhoRegistered = true
            end
        end,
        UnregisterEvent = function(_, ev)
            if ev == "WHO_LIST_UPDATE" then
                whoState.friendsWhoRegistered = false
            end
        end,
    }

    local function createFontString()
        local fs = { text = "", width = 0, justifyH = "LEFT" }
        function fs:SetPoint() end
        function fs:SetWidth(w) self.width = w end
        function fs:SetJustifyH(j) self.justifyH = j end
        function fs:SetText(t) self.text = tostring(t or "") end
        function fs:GetText() return self.text end
        return fs
    end

    local function createFrame(frameType, name, parent, template)
        local f = {
            frameType = frameType,
            name = name,
            parent = parent,
            template = template,
            shown = true,
            scripts = {},
            events = {},
            backdrop = nil,
            fontStrings = {},
            text = "",
        }
        function f:SetSize(w, h) self.w = w; self.h = h end
        function f:SetWidth(w) self.w = w end
        function f:SetHeight(h) self.h = h end
        function f:SetPoint() end
        function f:SetFrameStrata(s) self.strata = s end
        function f:SetBackdrop(b) self.backdrop = b end
        function f:SetBackdropColor() end
        function f:SetBackdropBorderColor() end
        function f:EnableMouse() end
        function f:SetMovable() end
        function f:RegisterForDrag() end
        function f:SetClampedToScreen() end
        function f:StartMoving() end
        function f:StopMovingOrSizing() end
        function f:SetText(t) self.text = tostring(t or "") end
        function f:GetText() return self.text end
        function f:SetMultiLine() end
        function f:SetAutoFocus() end
        function f:SetNumeric() end
        function f:SetMaxLetters() end
        function f:ClearFocus() end
        function f:SetFontObject() end
        function f:HighlightText() end
        function f:SetScrollChild(child) self.scrollChild = child end
        function f:SetVerticalScroll(v) self.verticalScroll = v end
        function f:UpdateScrollChildRect() end
        function f:RegisterEvent(ev) self.events[ev] = true end
        function f:UnregisterEvent(ev) self.events[ev] = nil end
        function f:SetScript(kind, fn) self.scripts[kind] = fn end
        function f:GetScript(kind) return self.scripts[kind] end
        function f:Show()
            self.shown = true
            if self.scripts.OnShow then self.scripts.OnShow(self) end
        end
        function f:Hide()
            self.shown = false
            if self.scripts.OnHide then self.scripts.OnHide(self) end
        end
        function f:IsShown() return self.shown end
        function f:CreateFontString()
            local fs = createFontString()
            table.insert(self.fontStrings, fs)
            return fs
        end
        table.insert(frames, f)
        return f
    end

    local env = {
        UIParent = { name = "UIParent" },
        UISpecialFrames = specialFrames,
        SlashCmdList = slashCmds,
        DEFAULT_CHAT_FRAME = {
            AddMessage = function(_, msg)
                table.insert(printed, tostring(msg))
            end,
        },
        CreateFrame = createFrame,
        GetBuildInfo = function()
            return "5.4.8", "18414", "Jun 13 2014", 50400
        end,
        GetRealmName = function() return realm end,
        UnitFactionGroup = function() return faction, faction end,
        GetRealZoneText = function() return zone end,
        GetZoneText = function() return zone end,
        GetTime = function() return monotonic end,
        time = function() return nowEpoch end,
        SendWho = function(query)
            table.insert(whoState.queries, tostring(query or ""))
            if type(whoState.responder) == "function" then
                local resp = whoState.responder(tostring(query or ""), #whoState.queries)
                if resp then
                    whoState.currentNum = resp.numWhos or #(resp.rows or {})
                    whoState.currentTotal = resp.totalCount or whoState.currentNum
                    whoState.currentRows = resp.rows or {}
                    if resp.fireImmediately ~= false then
                        for _, f in ipairs(frames) do
                            if f.events["WHO_LIST_UPDATE"] and f.scripts.OnEvent then
                                f.scripts.OnEvent(f, "WHO_LIST_UPDATE")
                            end
                        end
                    end
                end
            end
        end,
        SetWhoToUI = function(flag)
            whoState.toUI = flag
        end,
        GetNumWhoResults = function()
            return whoState.currentNum, whoState.currentTotal
        end,
        GetWhoInfo = function(idx)
            local r = whoState.currentRows[idx]
            if not r then
                return nil
            end
            return r.name, r.guild, r.level, r.race, r.class, r.zone, r.classFileName
        end,
        FriendsFrame = friendsFrame,
        GetNumGuildMembers = function() return 0, 0, 0 end,
        GetGuildRosterInfo = function() return nil end,
        GetNumAuctionItems = function() return 0, 0 end,
        GetAuctionItemInfo = function() return nil end,
        IsInGroup = function() return false end,
        IsInRaid = function() return false end,
        GetNumGroupMembers = function() return 0 end,
    }

    local controller = {
        env = env,
        printed = printed,
        frames = frames,
        whoState = whoState,
        SetWhoResponder = function(fn)
            whoState.responder = fn
        end,
        SetWhoResults = function(numWhos, totalCount, rows)
            whoState.currentNum = numWhos
            whoState.currentTotal = totalCount
            whoState.currentRows = rows or {}
        end,
        AdvanceTime = function(sec)
            nowEpoch = nowEpoch + sec
            monotonic = monotonic + sec
            for _, f in ipairs(frames) do
                if f.scripts.OnUpdate then
                    f.scripts.OnUpdate(f, sec)
                end
            end
        end,
        FireEvent = function(ev, ...)
            for _, f in ipairs(frames) do
                if f.events[ev] and f.scripts.OnEvent then
                    f.scripts.OnEvent(f, ev, ...)
                end
            end
        end,
    }

    return controller
end

function Mock.InstallGlobals(env)
    for k, v in pairs(env) do
        _G[k] = v
    end
end

return Mock
