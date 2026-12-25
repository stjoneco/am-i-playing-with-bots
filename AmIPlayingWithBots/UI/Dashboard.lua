-- UI/Dashboard.lua
-- WoW 5.4.8 native dashboard-first UI (plain Frame + SetBackdrop; NO BackdropTemplate).
-- Exposes Start/Stop /who (with in-UI opt-in modal), Pause/Resume Passive, Export JSON,
-- Wipe Data (with confirm modal), Announced Online (C) on-demand projection, 5-tier breakdown,
-- and capped Evidence Strength meter.

local _, ns = ...

local Dashboard = {}
ns.Dashboard = Dashboard

local format = string.format
local tinsert = table.insert
local tostring = tostring
local tonumber = tonumber

local BACKDROP_SPEC = {
    bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
    tile = true,
    tileSize = 32,
    edgeSize = 32,
    insets = { left = 11, right = 12, top = 12, bottom = 11 },
}

-- Reusable in-UI confirmation modal (avoids StaticPopupDialogs taint in 5.4.8)
local confirmModal = nil
local function ShowConfirmModal(titleText, bodyText, onConfirm)
    if type(CreateFrame) ~= "function" then
        return nil
    end
    local L = ns.L
    if not confirmModal then
        local m = CreateFrame("Frame", "AmIPlayingWithBotsConfirmModal", UIParent)
        m:SetSize(380, 175)
        m:SetPoint("CENTER")
        m:SetFrameStrata("DIALOG")
        m:SetBackdrop(BACKDROP_SPEC)
        m:SetBackdropColor(0, 0, 0, 0.96)
        m:EnableMouse(true)
        m:SetClampedToScreen(true)

        if type(UISpecialFrames) == "table" then
            tinsert(UISpecialFrames, "AmIPlayingWithBotsConfirmModal")
        end

        local title = m:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 18, -16)
        title:SetWidth(344)
        title:SetJustifyH("LEFT")
        m.title = title

        local body = m:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        body:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -10)
        body:SetWidth(344)
        body:SetJustifyH("LEFT")
        m.body = body

        local okBtn = CreateFrame("Button", "AmIPlayingWithBotsModalOkBtn", m, "UIPanelButtonTemplate")
        okBtn:SetSize(110, 24)
        okBtn:SetPoint("BOTTOMLEFT", 50, 16)
        okBtn:SetText(L.BTN_CONFIRM)
        m.okBtn = okBtn

        local cancelBtn = CreateFrame("Button", "AmIPlayingWithBotsModalCancelBtn", m, "UIPanelButtonTemplate")
        cancelBtn:SetSize(110, 24)
        cancelBtn:SetPoint("BOTTOMRIGHT", -50, 16)
        cancelBtn:SetText(L.BTN_CANCEL)
        cancelBtn:SetScript("OnClick", function() m:Hide() end)

        confirmModal = m
    end

    confirmModal.title:SetText(tostring(titleText or "Confirm"))
    confirmModal.body:SetText(tostring(bodyText or ""))
    confirmModal.okBtn:SetScript("OnClick", function()
        confirmModal:Hide()
        if type(onConfirm) == "function" then
            onConfirm()
        end
    end)
    confirmModal:Show()
    return confirmModal
end

Dashboard.ShowConfirmModal = ShowConfirmModal

function Dashboard.Create(app)
    if type(CreateFrame) ~= "function" then
        return nil
    end

    local L = ns.L
    local frame = CreateFrame("Frame", "AmIPlayingWithBotsDashboard", UIParent)
    frame:SetSize(530, 445)
    frame:SetPoint("CENTER")
    frame:SetBackdrop(BACKDROP_SPEC)
    frame:SetBackdropColor(0, 0, 0, 0.92)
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
    banner:SetWidth(490)
    banner:SetJustifyH("LEFT")
    banner:SetText(L.DISCLAIMER_BANNER)

    local statusText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    statusText:SetPoint("TOPLEFT", banner, "BOTTOMLEFT", 0, -10)
    statusText:SetWidth(490)
    statusText:SetJustifyH("LEFT")

    local tiersText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    tiersText:SetPoint("TOPLEFT", statusText, "BOTTOMLEFT", 0, -12)
    tiersText:SetWidth(490)
    tiersText:SetJustifyH("LEFT")

    -- On-Demand Announced Online (C) Input Row
    local announcedLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    announcedLabel:SetPoint("TOPLEFT", tiersText, "BOTTOMLEFT", 0, -14)
    announcedLabel:SetText("Announced Online (C, Cross-Faction):")

    local announcedBox = CreateFrame("EditBox", "AmIPlayingWithBotsAnnouncedBox", frame, "InputBoxTemplate")
    announcedBox:SetSize(80, 22)
    announcedBox:SetPoint("LEFT", announcedLabel, "RIGHT", 10, 0)
    announcedBox:SetAutoFocus(false)
    announcedBox:SetNumeric(true)
    announcedBox:SetMaxLetters(7)
    frame.announcedBox = announcedBox

    local compareBtn = CreateFrame("Button", "AmIPlayingWithBotsCompareBtn", frame, "UIPanelButtonTemplate")
    compareBtn:SetSize(76, 22)
    compareBtn:SetPoint("LEFT", announcedBox, "RIGHT", 6, 0)
    compareBtn:SetText(L.BTN_COMPARE)
    compareBtn:SetScript("OnClick", function()
        announcedBox:ClearFocus()
        local val = tonumber(announcedBox:GetText())
        if val and val > 0 then
            app:SetAnnouncedOnline(val)
        else
            app:SetAnnouncedOnline(0)
        end
        frame:Refresh()
    end)

    announcedBox:SetScript("OnEnterPressed", function()
        announcedBox:ClearFocus()
        local val = tonumber(announcedBox:GetText())
        app:SetAnnouncedOnline(val or 0)
        frame:Refresh()
    end)
    announcedBox:SetScript("OnEscapePressed", function()
        announcedBox:ClearFocus()
    end)

    local clearBtn = CreateFrame("Button", "AmIPlayingWithBotsClearBtn", frame, "UIPanelButtonTemplate")
    clearBtn:SetSize(56, 22)
    clearBtn:SetPoint("LEFT", compareBtn, "RIGHT", 4, 0)
    clearBtn:SetText(L.BTN_CLEAR)
    clearBtn:SetScript("OnClick", function()
        announcedBox:SetText("")
        announcedBox:ClearFocus()
        app:SetAnnouncedOnline(0)
        frame:Refresh()
    end)

    local projectionText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    projectionText:SetPoint("TOPLEFT", announcedLabel, "BOTTOMLEFT", 0, -10)
    projectionText:SetWidth(490)
    projectionText:SetJustifyH("LEFT")

    local footerText = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    footerText:SetPoint("BOTTOMLEFT", 18, 52)
    footerText:SetWidth(490)
    footerText:SetJustifyH("LEFT")
    footerText:SetText(L.PROJECTION_DISCLAIMER)

    -- Plain-English hover tooltip explaining 5-tier rules, Manski bounds, and Strength cap
    frame:SetScript("OnEnter", function(self)
        if GameTooltip and type(GameTooltip.SetOwner) == "function" then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine("How These Numbers Work", 1, 0.82, 0)
            GameTooltip:AddLine("5-Tier Behavioral Evidence: Scores pseudonymized entities locally from observable signals (never accusations; no per-player lists).", 1, 1, 1, true)
            GameTooltip:AddLine("Unknown / Insufficient is NEVER dropped from denominators. Manski [Min, Max] shows the honest worst-case range.", 1, 1, 1, true)
            GameTooltip:AddLine("Evidence Strength is capped at Moderate (Client-Side Limit) because server-side bots and server counters are outside the client's trust boundary.", 0.9, 0.85, 0.6, true)
            GameTooltip:Show()
        end
    end)
    frame:SetScript("OnLeave", function()
        if GameTooltip and type(GameTooltip.Hide) == "function" then
            GameTooltip:Hide()
        end
    end)

    -- Dashboard-First Action Bar (all primary actions without slash commands)
    local startWhoBtn = CreateFrame("Button", "AmIPlayingWithBotsStartWhoBtn", frame, "UIPanelButtonTemplate")
    startWhoBtn:SetSize(88, 24)
    startWhoBtn:SetPoint("BOTTOMLEFT", 18, 16)
    startWhoBtn:SetText(L.BTN_START_WHO)
    startWhoBtn:SetScript("OnClick", function()
        if app.census and not app.census:IsEnabled() then
            ShowConfirmModal(L.OPTIN_MODAL_TITLE, L.OPTIN_MODAL_TEXT, function()
                app.census:ConfirmOptIn()
                app:StartCensusFromUI()
                frame:Refresh()
            end)
        else
            app:StartCensusFromUI()
            frame:Refresh()
        end
    end)

    local stopWhoBtn = CreateFrame("Button", "AmIPlayingWithBotsStopWhoBtn", frame, "UIPanelButtonTemplate")
    stopWhoBtn:SetSize(84, 24)
    stopWhoBtn:SetPoint("LEFT", startWhoBtn, "RIGHT", 6, 0)
    stopWhoBtn:SetText(L.BTN_STOP_WHO)
    stopWhoBtn:SetScript("OnClick", function()
        if app.census then
            app.census:Stop("stopped_from_ui")
        end
        frame:Refresh()
    end)

    local toggleBtn = CreateFrame("Button", "AmIPlayingWithBotsToggleBtn", frame, "UIPanelButtonTemplate")
    toggleBtn:SetSize(112, 24)
    toggleBtn:SetPoint("LEFT", stopWhoBtn, "RIGHT", 6, 0)
    toggleBtn:SetText(L.BTN_TOGGLE_PASSIVE)
    toggleBtn:SetScript("OnClick", function()
        app:TogglePassive()
        frame:Refresh()
    end)

    local exportBtn = CreateFrame("Button", "AmIPlayingWithBotsExportBtn", frame, "UIPanelButtonTemplate")
    exportBtn:SetSize(96, 24)
    exportBtn:SetPoint("LEFT", toggleBtn, "RIGHT", 6, 0)
    exportBtn:SetText(L.BTN_EXPORT)
    exportBtn:SetScript("OnClick", function()
        app:ExportAggregate()
    end)

    local wipeBtn = CreateFrame("Button", "AmIPlayingWithBotsWipeBtn", frame, "UIPanelButtonTemplate")
    wipeBtn:SetSize(86, 24)
    wipeBtn:SetPoint("BOTTOMRIGHT", -18, 16)
    wipeBtn:SetText(L.BTN_WIPE)
    wipeBtn:SetScript("OnClick", function()
        ShowConfirmModal(L.WIPE_MODAL_TITLE, L.WIPE_MODAL_TEXT, function()
            app:ConfirmWipe()
            announcedBox:SetText("")
            frame:Refresh()
        end)
    end)

    function frame:Refresh()
        local client = app.adapter:GetClientInfo()
        local passiveEnabled = app.passive:IsEnabled()
        local passiveStatus = passiveEnabled and L.STATUS_PASSIVE_RUNNING or L.STATUS_PASSIVE_PAUSED
        toggleBtn:SetText(passiveEnabled and L.BTN_TOGGLE_PASSIVE or L.BTN_RESUME_PASSIVE)

        local whoStatus = app.census:GetStatusText()
        local eff = app:GetEffectiveTiersAndCounts()
        local realmBucket = app.db and app.db.realms and app.db.realms[app.realmKey] or nil
        local hist = eff.hist
        local strength = ns.EvidenceScorer and ns.EvidenceScorer.ComputeEvidenceStrength(hist, eff.session) or {
            label = "Very Low",
            points = 0,
        }

        statusText:SetText(format(
            "%s  |  %s\nRealm: %s (Unified Cross-Faction)  |  Client: %s (TOC %d)\nEvidence Strength: %s (%d/100, capped)  |  History: %d hr(s)",
            passiveStatus,
            whoStatus,
            tostring(app.realmKey),
            tostring(client.version),
            tonumber(client.tocVersion) or 0,
            tostring(strength.label),
            tonumber(strength.points) or 0,
            hist and hist.hoursObserved or 0
        ))

        local n = eff.uniqueObserved or 0
        local obs = eff.totalObservations or 0
        local sessionObs = eff.sessionObservations or 0
        local corr = eff.corroboratedInWorld or 0
        local whoOnly = eff.whoOnly or 0
        local t = eff.tiers or {
            human_like = 0, likely_human = 0, unknown = 0, likely_bot_like = 0, bot_like = 0,
        }

        tiersText:SetText(format(
            "Realm Sample (Unified): %d obs (+%d session) | %d unique (In-World: %d | /who-Only: %d)\n" ..
            "  Human-Like: %d (%s)   |   Likely Human: %d (%s)\n" ..
            "  Unknown / Insufficient: %d (%s)\n" ..
            "  Likely Bot-Like: %d (%s)   |   Bot-Like: %d (%s)",
            obs, sessionObs, n, corr, whoOnly,
            t.human_like, ns.Utils.FormatPercent(t.human_like, n),
            t.likely_human, ns.Utils.FormatPercent(t.likely_human, n),
            t.unknown, ns.Utils.FormatPercent(t.unknown, n),
            t.likely_bot_like, ns.Utils.FormatPercent(t.likely_bot_like, n),
            t.bot_like, ns.Utils.FormatPercent(t.bot_like, n)
        ))

        local savedC = realmBucket and tonumber(realmBucket.announcedOnline) or nil
        if savedC and savedC > 0 then
            if announcedBox:GetText() == "" then
                announcedBox:SetText(format("%.0f", savedC))
            end
            local proj = ns.EvidenceScorer and ns.EvidenceScorer.ProjectAnnounced(t, savedC, {
                scope = "unified_realm_cross_faction",
            }) or nil
            if proj and proj.valid then
                projectionText:SetText(format(
                    "On-Demand Projection vs. C = %.0f (Unified Realm; Gap C-N = %.0f):\n" ..
                    "  Projected Split: Human-Like %.0f | Likely Human %.0f | Unknown %.0f | Likely Bot %.0f | Bot-Like %.0f\n" ..
                    "  Projected Real Players (excl. Unknown): ~%.0f   |   Manski Range: [%.0f .. %.0f]",
                    proj.announcedC,
                    proj.unobservedGap,
                    proj.projected.human_like,
                    proj.projected.likely_human,
                    proj.projected.unknown,
                    proj.projected.likely_bot_like,
                    proj.projected.bot_like,
                    proj.projectedRealPlayers,
                    proj.manski.lowerCount,
                    proj.manski.upperCount
                ))
            else
                projectionText:SetText("Collect local observations first, then click Compare to project against C.")
            end
        else
            projectionText:SetText("Enter Announced Online (C) and click Compare for on-demand cross-faction projection (no auto-extrapolation).")
        end

        footerText:SetText(L.PROJECTION_DISCLAIMER)
    end

    frame:SetScript("OnShow", function(self)
        self:Refresh()
    end)

    return frame
end

-- Copyable ScrollFrame + EditBox popup for privacy-safe aggregate JSON export (Ctrl+C in WoW 5.4.8)
local EXPORT_INSET_BACKDROP = {
    bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true,
    tileSize = 16,
    edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

local exportFrame = nil
function Dashboard.ShowExport(jsonStr)
    if type(CreateFrame) ~= "function" then
        return nil
    end
    if not exportFrame then
        local f = CreateFrame("Frame", "AmIPlayingWithBotsExportFrame", UIParent)
        f:SetSize(540, 290)
        f:SetPoint("CENTER")
        f:SetFrameStrata("DIALOG")
        f:SetBackdrop(BACKDROP_SPEC)
        f:SetBackdropColor(0, 0, 0, 0.96)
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
        header:SetWidth(480)
        header:SetJustifyH("LEFT")
        header:SetText("Privacy-Safe Aggregate Export (Press Ctrl+C to copy; zero character names)")

        local inset = CreateFrame("Frame", "AmIPlayingWithBotsExportInset", f)
        inset:SetPoint("TOPLEFT", 16, -40)
        inset:SetPoint("BOTTOMRIGHT", -16, 16)
        inset:SetBackdrop(EXPORT_INSET_BACKDROP)
        inset:SetBackdropColor(0.05, 0.05, 0.07, 0.95)
        inset:SetBackdropBorderColor(0.45, 0.45, 0.5, 0.9)

        local scroll = CreateFrame("ScrollFrame", "AmIPlayingWithBotsExportScroll", inset, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 8, -8)
        scroll:SetPoint("BOTTOMRIGHT", -28, 8)
        f.scroll = scroll

        local eb = CreateFrame("EditBox", "AmIPlayingWithBotsExportEditBox", scroll)
        eb:SetWidth(468)
        eb:SetHeight(210)
        eb:SetMultiLine(true)
        eb:SetMaxLetters(0)
        eb:SetAutoFocus(true)
        eb:SetFontObject("GameFontHighlightSmall")
        eb:SetScript("OnEscapePressed", function() f:Hide() end)
        eb:SetScript("OnTextChanged", function()
            scroll:UpdateScrollChildRect()
        end)
        scroll:SetScrollChild(eb)
        f.editBox = eb

        exportFrame = f
    end
    exportFrame.editBox:SetText(tostring(jsonStr or ""))
    exportFrame.scroll:SetVerticalScroll(0)
    exportFrame.editBox:HighlightText()
    exportFrame:Show()
    return exportFrame
end
