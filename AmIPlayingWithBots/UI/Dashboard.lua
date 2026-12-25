-- UI/Dashboard.lua
-- Basic WoW 5.4.8 native dashboard window (plain Frame + SetBackdrop; NO BackdropTemplate).

local _, ns = ...

local Dashboard = {}
ns.Dashboard = Dashboard

local format = string.format
local tinsert = table.insert

local BACKDROP_SPEC = {
    bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
    tile = true,
    tileSize = 32,
    edgeSize = 32,
    insets = { left = 11, right = 12, top = 12, bottom = 11 },
}

function Dashboard.Create(app)
    if type(CreateFrame) ~= "function" then
        return nil
    end

    local L = ns.L
    local frame = CreateFrame("Frame", "AmIPlayingWithBotsDashboard", UIParent)
    frame:SetSize(460, 310)
    frame:SetPoint("CENTER")
    frame:SetBackdrop(BACKDROP_SPEC)
    frame:SetBackdropColor(0, 0, 0, 0.9)
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetClampedToScreen(true)
    frame:Hide()

    if type(UISpecialFrames) == "table" then
        tinsert(UISpecialFrames, "AmIPlayingWithBotsDashboard")
    end

    local closeBtn = CreateFrame("Button", "AmIPlayingWithBotsDashboardClose", frame, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", -5, -5)

    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 18, -16)
    title:SetText(L.ADDON_TITLE .. "  (" .. ns.Constants.ADDON_VERSION .. ")")

    local banner = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    banner:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    banner:SetWidth(420)
    banner:SetJustifyH("LEFT")
    banner:SetText(L.DISCLAIMER_BANNER)

    local statusText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    statusText:SetPoint("TOPLEFT", banner, "BOTTOMLEFT", 0, -14)
    statusText:SetWidth(420)
    statusText:SetJustifyH("LEFT")

    local statsText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    statsText:SetPoint("TOPLEFT", statusText, "BOTTOMLEFT", 0, -14)
    statsText:SetWidth(420)
    statsText:SetJustifyH("LEFT")

    local noticeText = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    noticeText:SetPoint("TOPLEFT", statsText, "BOTTOMLEFT", 0, -14)
    noticeText:SetWidth(420)
    noticeText:SetJustifyH("LEFT")
    noticeText:SetText(L.NON_IDENTIFIABLE_NOTICE)

    -- Plain-English hover tooltip explaining calculations & why Unknown is never excluded
    frame:SetScript("OnEnter", function(self)
        if GameTooltip and type(GameTooltip.SetOwner) == "function" then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine("How These Numbers Work", 1, 0.82, 0)
            GameTooltip:AddLine("Unique entities are deduplicated locally using a salted pseudonym. Raw character names are never saved in history or exports.", 1, 1, 1, true)
            GameTooltip:AddLine("Unknown / Insufficiently Observed is NEVER excluded from denominators. Dropping unknowns would artificially inflate percentages.", 1, 1, 1, true)
            GameTooltip:AddLine("Passive observations reflect your local convenience sample, not the entire realm.", 0.8, 0.8, 0.8, true)
            GameTooltip:Show()
        end
    end)
    frame:SetScript("OnLeave", function()
        if GameTooltip and type(GameTooltip.Hide) == "function" then
            GameTooltip:Hide()
        end
    end)

    local toggleBtn = CreateFrame("Button", "AmIPlayingWithBotsToggleBtn", frame, "UIPanelButtonTemplate")
    toggleBtn:SetSize(120, 24)
    toggleBtn:SetPoint("BOTTOMLEFT", 18, 16)
    toggleBtn:SetText(L.BTN_TOGGLE_PASSIVE)
    toggleBtn:SetScript("OnClick", function()
        app:TogglePassive()
        frame:Refresh()
    end)

    local refreshBtn = CreateFrame("Button", "AmIPlayingWithBotsRefreshBtn", frame, "UIPanelButtonTemplate")
    refreshBtn:SetSize(80, 24)
    refreshBtn:SetPoint("LEFT", toggleBtn, "RIGHT", 6, 0)
    refreshBtn:SetText(L.BTN_REFRESH)
    refreshBtn:SetScript("OnClick", function()
        frame:Refresh()
    end)

    local stopWhoBtn = CreateFrame("Button", "AmIPlayingWithBotsStopWhoBtn", frame, "UIPanelButtonTemplate")
    stopWhoBtn:SetSize(90, 24)
    stopWhoBtn:SetPoint("LEFT", refreshBtn, "RIGHT", 6, 0)
    stopWhoBtn:SetText(L.BTN_STOP_WHO)
    stopWhoBtn:SetScript("OnClick", function()
        if app.census then
            app.census:Stop("stopped_from_ui")
        end
        frame:Refresh()
    end)

    local wipeBtn = CreateFrame("Button", "AmIPlayingWithBotsWipeBtn", frame, "UIPanelButtonTemplate")
    wipeBtn:SetSize(95, 24)
    wipeBtn:SetPoint("BOTTOMRIGHT", -18, 16)
    wipeBtn:SetText(L.BTN_WIPE)
    wipeBtn:SetScript("OnClick", function()
        app.adapter:Print(L.MSG_WIPE_PROMPT)
    end)

    function frame:Refresh()
        local client = app.adapter:GetClientInfo()
        local passiveStatus = app.passive:IsEnabled() and L.STATUS_PASSIVE_RUNNING or L.STATUS_PASSIVE_PAUSED
        local whoStatus = app.census:GetStatusText()
        statusText:SetText(format(
            "%s\n%s\nClient: %s (Interface %d, %s) | Realm: %s",
            passiveStatus,
            whoStatus,
            tostring(client.version),
            tonumber(client.tocVersion) or 0,
            tostring(client.luaVersion),
            tostring(app.realmKey)
        ))

        local summary = app.pipeline:Analyze()
        local realmBucket = app.db and app.db.realms and app.db.realms[app.realmKey] or nil
        local hist = ns.History and ns.History.SummarizeRealm(realmBucket, app.adapter:GetEpochTime(), nil) or nil
        local n = summary and summary.uniqueObserved or 0
        local u = summary and summary.unknownObserved or 0
        local obs = summary and summary.totalObservations or 0
        statsText:SetText(format(
            "Session Observations: %d | Unique Pseudonymized Entities: %d\nUnknown / Insufficiently Observed: %d (%s)\nHuman-Corroborated: %d | Automation-Anomaly: %d (no auto-classifier in v0.1)\nHistory: %d hr(s) | Data Quality: %s",
            obs,
            n,
            u,
            ns.Utils.FormatPercent(u, n),
            summary and summary.humanCorroborated or 0,
            summary and summary.automationAnomaly or 0,
            hist and hist.hoursObserved or 0,
            hist and hist.dataQuality or "none"
        ))

        noticeText:SetText((summary and summary.bounds and summary.bounds.notice) or L.NON_IDENTIFIABLE_NOTICE)
    end

    frame:SetScript("OnShow", function(self)
        self:Refresh()
    end)

    return frame
end

-- Copyable EditBox popup for privacy-safe aggregate JSON export (Ctrl+C in WoW 5.4.8)
local exportFrame = nil
function Dashboard.ShowExport(jsonStr)
    if type(CreateFrame) ~= "function" then
        return nil
    end
    if not exportFrame then
        local f = CreateFrame("Frame", "AmIPlayingWithBotsExportFrame", UIParent)
        f:SetSize(480, 180)
        f:SetPoint("CENTER")
        f:SetBackdrop(BACKDROP_SPEC)
        f:SetBackdropColor(0, 0, 0, 0.95)
        f:EnableMouse(true)
        f:SetMovable(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        f:SetClampedToScreen(true)

        if type(UISpecialFrames) == "table" then
            tinsert(UISpecialFrames, "AmIPlayingWithBotsExportFrame")
        end

        local closeBtn = CreateFrame("Button", "AmIPlayingWithBotsExportClose", f, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", -5, -5)

        local header = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        header:SetPoint("TOPLEFT", 18, -16)
        header:SetText("Privacy-Safe Aggregate Export (Press Ctrl+C to copy; zero character names)")

        local eb = CreateFrame("EditBox", "AmIPlayingWithBotsExportEditBox", f)
        eb:SetSize(440, 110)
        eb:SetPoint("TOPLEFT", 18, -42)
        eb:SetMultiLine(true)
        eb:SetAutoFocus(true)
        eb:SetFontObject("GameFontHighlightSmall")
        eb:SetScript("OnEscapePressed", function() f:Hide() end)
        f.editBox = eb

        exportFrame = f
    end
    exportFrame.editBox:SetText(tostring(jsonStr or ""))
    exportFrame.editBox:HighlightText()
    exportFrame:Show()
    return exportFrame
end
