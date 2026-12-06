local _, ns = ...

local Theme = ns.Theme
local Format = ns.Format

local XPBar = {
    initialized = false,
    hookedManager = false,
    hookedContainers = {},
    applyingMode = false,
    customFrame = nil,
    repFrame = nil,
    hiddenObjects = {},
    lastEffectiveWidth = 560,
}
ns.XPBar = XPBar

-- Fallback faction reaction colors (1=Hated .. 8=Exalted)
local FALLBACK_STANDING_COLORS = {
    [1] = { r = 0.80, g = 0.13, b = 0.13 }, -- Hated
    [2] = { r = 0.90, g = 0.25, b = 0.18 }, -- Hostile
    [3] = { r = 0.93, g = 0.45, b = 0.18 }, -- Unfriendly
    [4] = { r = 0.90, g = 0.78, b = 0.18 }, -- Neutral
    [5] = { r = 0.25, g = 0.78, b = 0.28 }, -- Friendly
    [6] = { r = 0.18, g = 0.85, b = 0.48 }, -- Honored
    [7] = { r = 0.18, g = 0.82, b = 0.75 }, -- Revered
    [8] = { r = 0.22, g = 0.88, b = 0.96 }, -- Exalted
}

-- =============================================================================
-- Helpers: Blizzard XP & Reputation Bar discovery (Forever / Classic / Retail)
-- =============================================================================

local function IsAtMaxLevel()
    if type(IsXPUserDisabled) == "function" and IsXPUserDisabled() then
        return true
    end
    local maxXP = (type(UnitXPMax) == "function" and UnitXPMax("player")) or 0
    if maxXP <= 0 then
        return true
    end
    if type(GetMaxPlayerLevel) == "function" and type(UnitLevel) == "function" then
        local lvl = UnitLevel("player") or 0
        local cap = GetMaxPlayerLevel() or 0
        if cap > 0 and lvl >= cap then
            return true
        end
    end
    return false
end

local function IsExperienceBarObject(bar)
    if type(bar) ~= "table" then
        return false
    end
    if bar.ExhaustionTick ~= nil or bar.ExhaustionLevelFillBar ~= nil then
        return true
    end
    if type(bar.GetName) == "function" then
        local name = bar:GetName()
        if type(name) == "string" and name:find("Exp", 1, true) then
            return true
        end
    end
    return false
end

local function IsReputationBarObject(bar)
    if type(bar) ~= "table" then
        return false
    end
    if IsExperienceBarObject(bar) then
        return false
    end
    if bar.factionID ~= nil or bar.UpdateCurrentText ~= nil or bar.ShowMajorFactionRenownTooltip ~= nil then
        return true
    end
    if type(bar.GetName) == "function" then
        local name = bar:GetName()
        if type(name) == "string" and (name:find("Reputation", 1, true) or name:find("Rep", 1, true)) then
            return true
        end
    end
    return false
end

local function GetModernContainers()
    local list = {}
    if type(MainStatusTrackingBarContainer) == "table" then
        table.insert(list, MainStatusTrackingBarContainer)
    end
    if type(SecondaryStatusTrackingBarContainer) == "table" then
        table.insert(list, SecondaryStatusTrackingBarContainer)
    end
    return list
end

-- Returns: statusBar, outerBar, container
local function FindBlizzardBarByMatcher(matcherFn, classicGlobal)
    if classicGlobal and type(classicGlobal.GetWidth) == "function" then
        return classicGlobal.StatusBar or classicGlobal, classicGlobal, nil
    end

    local containers = GetModernContainers()
    -- Pass 1: currently shown bar
    for _, container in ipairs(containers) do
        if type(container.bars) == "table" then
            for _, bar in ipairs(container.bars) do
                if matcherFn(bar) and type(bar.IsShown) == "function" and bar:IsShown() then
                    return bar.StatusBar or bar, bar, container
                end
            end
        end
    end

    -- Pass 2: legacy StatusTrackingBarManager.bars
    if StatusTrackingBarManager and type(StatusTrackingBarManager.bars) == "table" then
        for _, bar in ipairs(StatusTrackingBarManager.bars) do
            if matcherFn(bar) and type(bar.IsShown) == "function" and bar:IsShown() then
                local parent = (type(bar.GetParent) == "function" and bar:GetParent()) or nil
                return bar.StatusBar or bar, bar, parent
            end
        end
    end

    -- Pass 3: matching bar even if momentarily hidden during layout
    for _, container in ipairs(containers) do
        if type(container.bars) == "table" then
            for _, bar in ipairs(container.bars) do
                if matcherFn(bar) then
                    return bar.StatusBar or bar, bar, container
                end
            end
        end
    end

    return nil, nil, nil
end

local function FindBlizzardXPBar()
    return FindBlizzardBarByMatcher(IsExperienceBarObject, MainMenuExpBar)
end

local function FindBlizzardRepBar()
    return FindBlizzardBarByMatcher(IsReputationBarObject, ReputationWatchBar)
end

local function ContainerHasOtherVisibleBars(container, excludeSet)
    if type(container) ~= "table" or type(container.bars) ~= "table" then
        return false
    end
    for _, bar in ipairs(container.bars) do
        if not excludeSet[bar] and type(bar.IsShown) == "function" and bar:IsShown() then
            return true
        end
    end
    return false
end

local function MeasureFrameGeometry(frame)
    if not frame or type(frame.GetCenter) ~= "function" or type(frame.GetWidth) ~= "function" then
        return nil
    end
    local cx, cy = frame:GetCenter()
    local ux, uy = UIParent:GetCenter()
    local w = frame:GetWidth()
    local h = (type(frame.GetHeight) == "function" and frame:GetHeight()) or 16
    if not cx or not cy or not ux or not uy or not w or w < 100 then
        return nil
    end
    local uiScale = (UIParent.GetEffectiveScale and UIParent:GetEffectiveScale()) or 1
    local frameScale = (frame.GetEffectiveScale and frame:GetEffectiveScale()) or uiScale
    local ratio = (uiScale > 0) and (frameScale / uiScale) or 1
    cx = cx * ratio
    cy = cy * ratio
    w = w * ratio
    h = (h or 16) * ratio
    return {
        xOfs = math.floor((cx - ux) + 0.5),
        yOfs = math.floor((cy - uy) + 0.5),
        width = math.min(2000, math.max(220, math.floor(w + 0.5))),
        height = math.max(16, math.min(28, math.floor(h + 0.5))),
    }
end

-- =============================================================================
-- State Readers: XP & Watched Reputation
-- =============================================================================

local function GetXPState()
    local level = (type(UnitLevel) == "function" and UnitLevel("player")) or 1
    local curXP = (type(UnitXP) == "function" and UnitXP("player")) or 0
    local maxXP = (type(UnitXPMax) == "function" and UnitXPMax("player")) or 0
    local restedXP = (type(GetXPExhaustion) == "function" and GetXPExhaustion()) or 0
    local completedXP, completedCount = 0, 0
    local incompleteXP, incompleteCount = 0, 0
    local completedQuests = {}

    if ns.QuestXP then
        completedXP, completedCount = ns.QuestXP:GetCompletedXP()
        incompleteXP, incompleteCount = ns.QuestXP:GetIncompleteXP()
        completedQuests = ns.QuestXP:GetCompletedQuests()
    end

    return {
        level = level,
        curXP = curXP,
        maxXP = maxXP,
        restedXP = restedXP,
        completedXP = completedXP,
        completedCount = completedCount,
        incompleteXP = incompleteXP,
        incompleteCount = incompleteCount,
        completedQuests = completedQuests,
        isMax = IsAtMaxLevel(),
    }
end

local function GetStandingColor(standingID)
    if type(FACTION_BAR_COLORS) == "table" and FACTION_BAR_COLORS[standingID] then
        local c = FACTION_BAR_COLORS[standingID]
        return c.r or 0.25, c.g or 0.78, c.b or 0.28
    end
    local fb = FALLBACK_STANDING_COLORS[standingID] or FALLBACK_STANDING_COLORS[5]
    return fb.r, fb.g, fb.b
end

local function GetStandingLabel(standingID)
    local globalKey = "FACTION_STANDING_LABEL" .. tostring(standingID or 4)
    local label = _G[globalKey]
    if type(label) == "string" and label ~= "" then
        return label
    end
    return ""
end

local function GetReputationState()
    local name, standingID, barMin, barMax, barValue, factionID

    if C_Reputation and type(C_Reputation.GetWatchedFactionData) == "function" then
        local ok, data = pcall(C_Reputation.GetWatchedFactionData)
        if ok and type(data) == "table" and type(data.name) == "string" and data.name ~= "" then
            name = data.name
            standingID = data.reaction or 4
            barMin = data.currentReactionThreshold or 0
            barMax = data.nextReactionThreshold or 0
            barValue = data.currentStanding or 0
            factionID = data.factionID
        end
    elseif type(GetWatchedFactionInfo) == "function" then
        local ok, n, s, mn, mx, val, fid = pcall(GetWatchedFactionInfo)
        if ok and type(n) == "string" and n ~= "" then
            name = n
            standingID = s or 4
            barMin = mn or 0
            barMax = mx or 0
            barValue = val or 0
            factionID = fid
        end
    end

    if not name then
        return nil
    end

    local isExalted = (standingID and standingID >= 8)
    local span = (barMax or 0) - (barMin or 0)
    local cur = (barValue or 0) - (barMin or 0)
    if span <= 0 then
        if isExalted then
            span = 1
            cur = 1
        else
            span = math.max(1, barMax or 1)
            cur = math.max(0, barValue or 0)
        end
    end
    cur = math.max(0, math.min(span, cur))

    local r, g, b = GetStandingColor(standingID)
    return {
        name = name,
        standingID = standingID,
        standingLabel = GetStandingLabel(standingID),
        cur = cur,
        max = span,
        isExalted = isExalted,
        factionID = factionID,
        r = r,
        g = g,
        b = b,
    }
end

-- =============================================================================
-- Blizzard Bar & 20-Segment Grid Visibility Helpers
-- =============================================================================

local function RestoreBlizzardBars()
    for obj, saved in pairs(XPBar.hiddenObjects) do
        if obj and type(obj.SetAlpha) == "function" then
            pcall(obj.SetAlpha, obj, saved.alpha ~= nil and saved.alpha or 1)
        end
        if saved.mouse ~= nil and obj and type(obj.EnableMouse) == "function" then
            pcall(obj.EnableMouse, obj, saved.mouse)
        end
    end
    XPBar.hiddenObjects = {}
end

local function HideObjectSoft(obj, disableMouse)
    if not obj or type(obj.SetAlpha) ~= "function" then
        return
    end
    if XPBar.hiddenObjects[obj] == nil then
        local prevAlpha = 1
        if type(obj.GetAlpha) == "function" then
            local okA, a = pcall(obj.GetAlpha, obj)
            if okA and type(a) == "number" then
                prevAlpha = a
            end
        end
        local prevMouse = nil
        if disableMouse and type(obj.IsMouseEnabled) == "function" then
            local okM, enabled = pcall(obj.IsMouseEnabled, obj)
            if okM then
                prevMouse = enabled
            end
        end
        XPBar.hiddenObjects[obj] = { alpha = prevAlpha, mouse = prevMouse }
    end
    pcall(obj.SetAlpha, obj, 0)
    if disableMouse and type(obj.EnableMouse) == "function" then
        pcall(obj.EnableMouse, obj, false)
    end
end

local function HideFrameAndGridRegions(frame, disableMouse)
    if not frame then
        return
    end
    HideObjectSoft(frame, disableMouse)
    if frame.BarFrameTexture then
        HideObjectSoft(frame.BarFrameTexture, false)
    end
    if frame.BarFrame then
        HideObjectSoft(frame.BarFrame, false)
    end
    if frame.OverlayFrame then
        HideObjectSoft(frame.OverlayFrame, false)
    end
    if type(frame.GetRegions) == "function" then
        local regions = { frame:GetRegions() }
        for _, region in ipairs(regions) do
            HideObjectSoft(region, false)
        end
    end
end

local function SetBlizzardBarsHidden(hideXP, hideRep)
    RestoreBlizzardBars()
    if not hideXP and not hideRep then
        return
    end

    local replacedBars = {}
    local candidateContainers = {}

    if hideXP then
        local xpStatus, xpOuter, xpContainer = FindBlizzardXPBar()
        if xpOuter then
            replacedBars[xpOuter] = true
            HideFrameAndGridRegions(xpOuter, true)
            if xpStatus and xpStatus ~= xpOuter then
                HideFrameAndGridRegions(xpStatus, true)
            end
            if xpOuter.ExhaustionTick then
                HideObjectSoft(xpOuter.ExhaustionTick, true)
            end
            if xpOuter.ExhaustionLevelFillBar then
                HideObjectSoft(xpOuter.ExhaustionLevelFillBar, false)
            end
            if xpContainer and xpContainer ~= UIParent then
                candidateContainers[xpContainer] = true
            end
        end
        -- Classic 20-segment XP grid textures & text
        for i = 0, 3 do
            local tex = _G["MainMenuXPBarTexture" .. i]
            if tex then
                HideObjectSoft(tex, false)
            end
        end
        if ExhaustionTick then
            HideObjectSoft(ExhaustionTick, true)
        end
        if ExhaustionLevelFillBar then
            HideObjectSoft(ExhaustionLevelFillBar, false)
        end
        if MainMenuBarExpText then
            HideObjectSoft(MainMenuBarExpText, false)
        end
    end

    if hideRep then
        local repStatus, repOuter, repContainer = FindBlizzardRepBar()
        if repOuter then
            replacedBars[repOuter] = true
            HideFrameAndGridRegions(repOuter, true)
            if repStatus and repStatus ~= repOuter then
                HideFrameAndGridRegions(repStatus, true)
            end
            if repContainer and repContainer ~= UIParent then
                candidateContainers[repContainer] = true
            end
        end
        -- Classic Reputation bar 20-segment textures
        for i = 0, 3 do
            local tex1 = _G["ReputationWatchBarTexture" .. i]
            if tex1 then
                HideObjectSoft(tex1, false)
            end
            local tex2 = _G["ReputationXPBarTexture" .. i]
            if tex2 then
                HideObjectSoft(tex2, false)
            end
        end
    end

    -- Hide modern containers (and their 20-segment BarFrameTexture grid) when no unreplaced bar shares them
    for container in pairs(candidateContainers) do
        if not ContainerHasOtherVisibleBars(container, replacedBars) then
            HideFrameAndGridRegions(container, true)
        end
    end
end

-- =============================================================================
-- Tooltips: XP Bar & Reputation Bar
-- =============================================================================

local function PopulateXPTooltip(tooltip, state)
    if not tooltip or not state or state.isMax or state.maxXP <= 0 then
        return
    end

    local L = ns.L
    local curPct = (state.curXP / state.maxXP) * 100
    local remXP = math.max(0, state.maxXP - state.curXP)

    tooltip:AddLine(string.format(L["XPBAR_TT_TITLE_FMT"], state.level), 0.55, 0.95, 0.45)
    tooltip:AddDoubleLine(
        L["XPBAR_TT_CURRENT"],
        string.format("%s / %s (%.1f%%)", Format.Number(state.curXP), Format.Number(state.maxXP), curPct),
        0.85, 0.85, 0.85,
        1, 1, 1
    )
    tooltip:AddDoubleLine(
        L["XPBAR_TT_REMAINING"],
        string.format("%s (%.1f%%)", Format.Number(remXP), 100 - curPct),
        0.85, 0.85, 0.85,
        1, 0.85, 0.35
    )
    if state.restedXP > 0 then
        local restedPct = (state.restedXP / state.maxXP) * 100
        tooltip:AddDoubleLine(
            L["XPBAR_TT_RESTED"],
            string.format("%s (%.1f%%)", Format.Number(state.restedXP), restedPct),
            0.85, 0.85, 0.85,
            0.35, 0.72, 1.0
        )
    end

    if state.completedXP > 0 then
        local qPct = (state.completedXP / state.maxXP) * 100
        local willDing = (state.curXP + state.completedXP) >= state.maxXP
        local rightText = willDing
            and string.format("+%s (%.1f%%) %s", Format.Number(state.completedXP), qPct, L["XP_METRIC_QUEST_XP_LEVELUP"] or "+LVL!")
            or string.format("+%s (%.1f%%)", Format.Number(state.completedXP), qPct)
        local r, g, b = 1.0, 0.85, 0.28
        if willDing then
            r, g, b = 0.25, 1.0, 0.35
        end
        tooltip:AddDoubleLine(
            string.format(L["XPBAR_TT_COMPLETED_FMT"], state.completedCount),
            rightText,
            0.90, 0.90, 0.90,
            r, g, b
        )

        local maxList = 8
        for i = 1, math.min(#state.completedQuests, maxList) do
            local q = state.completedQuests[i]
            tooltip:AddDoubleLine(
                "  - " .. (q.title or "?"),
                "+" .. Format.Number(q.xp or 0),
                0.72, 0.78, 0.84,
                1.0, 0.92, 0.55
            )
        end
        if #state.completedQuests > maxList then
            tooltip:AddLine(string.format(L["XPBAR_TT_MORE_QUESTS_FMT"], #state.completedQuests - maxList), 0.60, 0.60, 0.60)
        end
    else
        tooltip:AddDoubleLine(L["XPBAR_TT_COMPLETED_ZERO"], "0", 0.70, 0.70, 0.70, 0.65, 0.65, 0.65)
    end

    if state.incompleteXP > 0 then
        local incPct = (state.incompleteXP / state.maxXP) * 100
        tooltip:AddDoubleLine(
            string.format(L["XPBAR_TT_INCOMPLETE_FMT"], state.incompleteCount),
            string.format("+%s (%.1f%%)", Format.Number(state.incompleteXP), incPct),
            0.75, 0.75, 0.75,
            0.90, 0.65, 0.35
        )
    end

    local xpMod = ns:GetModule("xp")
    if xpMod and xpMod.displayedSessionXPPerHour and xpMod.displayedSessionXPPerHour > 0 then
        tooltip:AddLine(" ")
        tooltip:AddDoubleLine(
            L["XP_METRIC_SESSION_XPH_LABEL"],
            Format.Number(xpMod.displayedSessionXPPerHour) .. "/h",
            0.80, 0.80, 0.80,
            0.55, 0.95, 0.45
        )
        local ttlSec = (remXP / xpMod.displayedSessionXPPerHour) * 3600
        tooltip:AddDoubleLine(
            L["XP_METRIC_SESSION_TTL_LABEL"],
            Format.Duration(ttlSec),
            0.80, 0.80, 0.80,
            0.55, 0.95, 0.45
        )
    end

    if not ns.DB:GetXPBarConfig().locked then
        tooltip:AddLine(" ")
        tooltip:AddLine(L["XPBAR_TT_DRAG_HINT"], 0.55, 0.70, 0.85)
    end
end

local function PopulateRepTooltip(tooltip, rep)
    if not tooltip or not rep then
        return
    end
    local L = ns.L
    tooltip:AddLine(rep.name, rep.r, rep.g, rep.b)
    if rep.standingLabel ~= "" then
        tooltip:AddDoubleLine(L["REPBAR_TT_STANDING"] or "Standing:", rep.standingLabel, 0.85, 0.85, 0.85, rep.r, rep.g, rep.b)
    end
    if rep.isExalted and rep.cur >= rep.max then
        tooltip:AddDoubleLine(L["REPBAR_TT_PROGRESS"] or "Progress:", L["REPBAR_TT_MAXED"] or "Maxed", 0.85, 0.85, 0.85, 0.35, 0.95, 0.55)
    else
        local pct = (rep.max > 0) and ((rep.cur / rep.max) * 100) or 0
        local rem = math.max(0, rep.max - rep.cur)
        tooltip:AddDoubleLine(
            L["REPBAR_TT_PROGRESS"] or "Progress:",
            string.format("%s / %s (%.1f%%)", Format.Number(rep.cur), Format.Number(rep.max), pct),
            0.85, 0.85, 0.85,
            1, 1, 1
        )
        tooltip:AddDoubleLine(
            L["REPBAR_TT_REMAINING"] or "Remaining:",
            string.format("%s (%.1f%%)", Format.Number(rem), 100 - pct),
            0.85, 0.85, 0.85,
            1, 0.85, 0.35
        )
    end
    if not ns.DB:GetXPBarConfig().locked then
        tooltip:AddLine(" ")
        tooltip:AddLine(L["XPBAR_TT_DRAG_HINT"], 0.55, 0.70, 0.85)
    end
end

-- =============================================================================
-- Custom XP Bar (BananaFarm themed)
-- =============================================================================

local function EnsureCustomXPBar()
    if XPBar.customFrame then
        return XPBar.customFrame
    end

    local pal = Theme:GetModulePalette("xp")

    local frame = CreateFrame("Frame", "BananaFarmCustomXPBar", UIParent)
    frame:SetSize(560, 16)
    frame:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 58)
    frame:SetFrameStrata("MEDIUM")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:Hide()
    Theme:ApplyCardStyle(frame, 0.90, 0.45, pal.accent, { 0.03, 0.04, 0.05 })

    frame:SetScript("OnDragStart", function(self)
        if not ns.DB:GetXPBarConfig().locked then
            self:StartMoving()
        end
    end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relativePoint, xOfs, yOfs = self:GetPoint()
        if point then
            ns.DB:SaveXPBarPosition(point, relativePoint, xOfs, yOfs, true)
            XPBar:Refresh()
        end
    end)

    local inner = CreateFrame("Frame", nil, frame)
    inner:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
    inner:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
    frame.inner = inner

    local restedTex = inner:CreateTexture(nil, "ARTWORK", nil, 0)
    restedTex:SetTexture("Interface\\TargetingFrame\\UI-StatusBar")
    restedTex:SetVertexColor(0.25, 0.58, 0.95, 0.36)
    restedTex:Hide()
    frame.restedTex = restedTex

    local incompleteTex = inner:CreateTexture(nil, "ARTWORK", nil, 1)
    incompleteTex:SetTexture("Interface\\TargetingFrame\\UI-StatusBar")
    incompleteTex:SetVertexColor(0.90, 0.55, 0.18, 0.42)
    incompleteTex:Hide()
    frame.incompleteTex = incompleteTex

    local completedTex = inner:CreateTexture(nil, "ARTWORK", nil, 2)
    completedTex:SetTexture("Interface\\TargetingFrame\\UI-StatusBar")
    completedTex:SetVertexColor(1.00, 0.82, 0.18, 0.90)
    completedTex:Hide()
    frame.completedTex = completedTex

    local xpTex = inner:CreateTexture(nil, "ARTWORK", nil, 3)
    xpTex:SetTexture("Interface\\TargetingFrame\\UI-StatusBar")
    xpTex:SetVertexColor(0.46, 0.24, 0.82, 0.95)
    xpTex:Hide()
    frame.xpTex = xpTex

    frame.ticks = {}
    for i = 1, 9 do
        local tick = inner:CreateTexture(nil, "OVERLAY", nil, 1)
        tick:SetColorTexture(0, 0, 0, 0.35)
        tick:SetWidth(1)
        frame.ticks[i] = tick
    end

    local label = inner:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(label, 0.96, 0.98, 1.00, 11)
    Theme:SetSingleLine(label)
    label:SetPoint("CENTER", inner, "CENTER", 0, 0)
    label:SetJustifyH("CENTER")
    frame.label = label

    frame:SetScript("OnEnter", function(self)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:ClearLines()
            PopulateXPTooltip(GameTooltip, GetXPState())
            GameTooltip:Show()
        end
    end)
    frame:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    XPBar.customFrame = frame
    return frame
end

-- =============================================================================
-- Custom Reputation Bar (BananaFarm themed)
-- =============================================================================

local function EnsureCustomRepBar()
    if XPBar.repFrame then
        return XPBar.repFrame
    end

    local frame = CreateFrame("Frame", "BananaFarmCustomRepBar", UIParent)
    frame:SetSize(560, 16)
    frame:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 76)
    frame:SetFrameStrata("MEDIUM")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:Hide()
    Theme:ApplyCardStyle(frame, 0.90, 0.45, { 0.25, 0.78, 0.28 }, { 0.03, 0.04, 0.05 })

    frame:SetScript("OnDragStart", function(self)
        if not ns.DB:GetXPBarConfig().locked then
            if XPBar.customFrame and XPBar.customFrame:IsShown() then
                XPBar.customFrame:StartMoving()
                self._draggingXP = true
            else
                self:StartMoving()
                self._draggingXP = false
            end
        end
    end)
    frame:SetScript("OnDragStop", function(self)
        if self._draggingXP and XPBar.customFrame then
            XPBar.customFrame:StopMovingOrSizing()
            local point, _, relativePoint, xOfs, yOfs = XPBar.customFrame:GetPoint()
            if point then
                ns.DB:SaveXPBarPosition(point, relativePoint, xOfs, yOfs, true)
            end
            self._draggingXP = false
        else
            self:StopMovingOrSizing()
            local point, _, relativePoint, xOfs, yOfs = self:GetPoint()
            if point then
                ns.DB:SaveXPBarPosition(point, relativePoint, xOfs, yOfs, true)
            end
        end
        XPBar:Refresh()
    end)

    local inner = CreateFrame("Frame", nil, frame)
    inner:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
    inner:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
    frame.inner = inner

    local fillTex = inner:CreateTexture(nil, "ARTWORK", nil, 2)
    fillTex:SetTexture("Interface\\TargetingFrame\\UI-StatusBar")
    fillTex:SetVertexColor(0.25, 0.78, 0.28, 0.92)
    fillTex:Hide()
    frame.fillTex = fillTex

    frame.ticks = {}
    for i = 1, 9 do
        local tick = inner:CreateTexture(nil, "OVERLAY", nil, 1)
        tick:SetColorTexture(0, 0, 0, 0.35)
        tick:SetWidth(1)
        frame.ticks[i] = tick
    end

    local label = inner:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(label, 0.96, 0.98, 1.00, 11)
    Theme:SetSingleLine(label)
    label:SetPoint("CENTER", inner, "CENTER", 0, 0)
    label:SetJustifyH("CENTER")
    frame.label = label

    frame:SetScript("OnEnter", function(self)
        local rep = GetReputationState()
        if GameTooltip and rep then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:ClearLines()
            PopulateRepTooltip(GameTooltip, rep)
            GameTooltip:Show()
        end
    end)
    frame:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    XPBar.repFrame = frame
    return frame
end

-- =============================================================================
-- Refresh: Layout & Rendering
-- =============================================================================

function XPBar:GetEffectiveWidth()
    local cfg = ns.DB:GetXPBarConfig()
    if type(cfg.width) == "number" then
        return cfg.width
    end
    return self.lastEffectiveWidth or 560
end

function XPBar:RefreshCustomBars(xpState, repState)
    local cfg = ns.DB:GetXPBarConfig()
    local showXP = (xpState ~= nil and not xpState.isMax and xpState.maxXP > 0)
    local showRep = (repState ~= nil)

    local xpStatus, xpOuter, xpContainer = FindBlizzardXPBar()
    local repStatus, repOuter, repContainer = FindBlizzardRepBar()
    local xpGeom = MeasureFrameGeometry(xpOuter or xpContainer or xpStatus)
    local repGeom = MeasureFrameGeometry(repOuter or repContainer or repStatus)

    local autoWidth = (xpGeom and xpGeom.width) or (repGeom and repGeom.width) or self.lastEffectiveWidth or 560
    local barWidth = (type(cfg.width) == "number") and cfg.width or autoWidth
    self.lastEffectiveWidth = barWidth

    -- 1) Experience Bar
    local xpFrame = EnsureCustomXPBar()
    if showXP then
        local xpHeight = (xpGeom and xpGeom.height) or cfg.height or 16
        xpFrame:SetSize(barWidth, xpHeight)
        xpFrame:ClearAllPoints()
        if not cfg.customPos and xpGeom then
            xpFrame:SetPoint("CENTER", UIParent, "CENTER", xpGeom.xOfs, xpGeom.yOfs)
        else
            xpFrame:SetPoint(cfg.point or "BOTTOM", UIParent, cfg.relativePoint or "BOTTOM", cfg.xOfs or 0, cfg.yOfs or 58)
        end
        xpFrame:Show()

        local barW = math.max(1, barWidth - 2)
        for i = 1, 9 do
            local tick = xpFrame.ticks[i]
            tick:ClearAllPoints()
            tick:SetPoint("TOP", xpFrame.inner, "TOPLEFT", (barW * i) / 10, 0)
            tick:SetPoint("BOTTOM", xpFrame.inner, "BOTTOMLEFT", (barW * i) / 10, 0)
        end

        local curFrac = math.max(0, math.min(1, xpState.curXP / xpState.maxXP))
        local remFrac = math.max(0, 1 - curFrac)

        if curFrac > 0 then
            xpFrame.xpTex:ClearAllPoints()
            xpFrame.xpTex:SetPoint("TOPLEFT", xpFrame.inner, "TOPLEFT", 0, 0)
            xpFrame.xpTex:SetPoint("BOTTOMLEFT", xpFrame.inner, "BOTTOMLEFT", 0, 0)
            xpFrame.xpTex:SetWidth(math.max(1, curFrac * barW))
            if xpState.restedXP > 0 then
                xpFrame.xpTex:SetVertexColor(0.20, 0.52, 0.92, 0.95)
            else
                xpFrame.xpTex:SetVertexColor(0.48, 0.24, 0.82, 0.95)
            end
            xpFrame.xpTex:Show()
        else
            xpFrame.xpTex:Hide()
        end

        if xpState.restedXP > 0 and remFrac > 0 then
            local restedFrac = math.min(remFrac, xpState.restedXP / xpState.maxXP)
            xpFrame.restedTex:ClearAllPoints()
            xpFrame.restedTex:SetPoint("TOPLEFT", xpFrame.inner, "TOPLEFT", curFrac * barW, 0)
            xpFrame.restedTex:SetPoint("BOTTOMLEFT", xpFrame.inner, "BOTTOMLEFT", curFrac * barW, 0)
            xpFrame.restedTex:SetWidth(math.max(1, restedFrac * barW))
            xpFrame.restedTex:Show()
        else
            xpFrame.restedTex:Hide()
        end

        local compFrac = 0
        if xpState.completedXP > 0 and remFrac > 0 then
            compFrac = math.min(remFrac, xpState.completedXP / xpState.maxXP)
            xpFrame.completedTex:ClearAllPoints()
            xpFrame.completedTex:SetPoint("TOPLEFT", xpFrame.inner, "TOPLEFT", curFrac * barW, 0)
            xpFrame.completedTex:SetPoint("BOTTOMLEFT", xpFrame.inner, "BOTTOMLEFT", curFrac * barW, 0)
            xpFrame.completedTex:SetWidth(math.max(2, compFrac * barW))
            if (xpState.curXP + xpState.completedXP) >= xpState.maxXP then
                xpFrame.completedTex:SetVertexColor(0.25, 0.96, 0.40, 0.92)
            else
                xpFrame.completedTex:SetVertexColor(1.00, 0.82, 0.18, 0.90)
            end
            xpFrame.completedTex:Show()
        else
            xpFrame.completedTex:Hide()
        end

        local remAfterComp = math.max(0, remFrac - compFrac)
        if cfg.showIncomplete and xpState.incompleteXP > 0 and remAfterComp > 0 then
            local incFrac = math.min(remAfterComp, xpState.incompleteXP / xpState.maxXP)
            local startX = (curFrac + compFrac) * barW
            xpFrame.incompleteTex:ClearAllPoints()
            xpFrame.incompleteTex:SetPoint("TOPLEFT", xpFrame.inner, "TOPLEFT", startX, 0)
            xpFrame.incompleteTex:SetPoint("BOTTOMLEFT", xpFrame.inner, "BOTTOMLEFT", startX, 0)
            xpFrame.incompleteTex:SetWidth(math.max(2, incFrac * barW))
            xpFrame.incompleteTex:Show()
        else
            xpFrame.incompleteTex:Hide()
        end

        local L = ns.L
        local curPct = (xpState.curXP / xpState.maxXP) * 100
        local parts = {
            string.format("%s %d", L["XPBAR_LVL_SHORT"] or "Lvl", xpState.level),
            string.format("%s / %s (%.1f%%)", Format.Number(xpState.curXP), Format.Number(xpState.maxXP), curPct),
        }
        if xpState.completedXP > 0 then
            local qPct = (xpState.completedXP / xpState.maxXP) * 100
            if (xpState.curXP + xpState.completedXP) >= xpState.maxXP then
                table.insert(parts, string.format("|cff44ff66+%s %s (%s)|r", Format.Number(xpState.completedXP), L["XPBAR_QUESTS_SHORT"] or "Quests", L["XP_METRIC_QUEST_XP_LEVELUP"] or "+LVL!"))
            else
                table.insert(parts, string.format("|cffffd647+%s %s (%.1f%%)|r", Format.Number(xpState.completedXP), L["XPBAR_QUESTS_SHORT"] or "Quests", qPct))
            end
        end
        if xpState.restedXP > 0 then
            local rPct = (xpState.restedXP / xpState.maxXP) * 100
            table.insert(parts, string.format("|cff66bbff%s %.0f%%|r", L["XPBAR_RESTED_SHORT"] or "Rested", rPct))
        end
        xpFrame.label:SetText(table.concat(parts, "  |  "))
    else
        xpFrame:Hide()
    end

    -- 2) Reputation Bar
    local repFrame = EnsureCustomRepBar()
    if showRep then
        local repHeight = (repGeom and repGeom.height) or cfg.height or 16
        repFrame:SetSize(barWidth, repHeight)
        Theme:ApplyCardStyle(repFrame, 0.90, 0.45, { repState.r, repState.g, repState.b }, { 0.03, 0.04, 0.05 })

        repFrame:ClearAllPoints()
        if not cfg.customPos and repGeom then
            local xpHeight = (xpGeom and xpGeom.height) or cfg.height or 16
            if showXP and xpGeom and math.abs(repGeom.yOfs - xpGeom.yOfs) < ((xpHeight + repHeight) / 2 + 2) then
                -- Keep both bars cleanly stacked without overlapping when min height > Blizzard's thin bar
                if repGeom.yOfs >= xpGeom.yOfs then
                    repFrame:SetPoint("BOTTOM", xpFrame, "TOP", 0, 2)
                else
                    repFrame:SetPoint("TOP", xpFrame, "BOTTOM", 0, -2)
                end
            else
                repFrame:SetPoint("CENTER", UIParent, "CENTER", repGeom.xOfs, repGeom.yOfs)
            end
        elseif showXP then
            repFrame:SetPoint("BOTTOM", xpFrame, "TOP", 0, 2)
        else
            repFrame:SetPoint(cfg.point or "BOTTOM", UIParent, cfg.relativePoint or "BOTTOM", cfg.xOfs or 0, cfg.yOfs or 58)
        end
        repFrame:Show()

        local barW = math.max(1, barWidth - 2)
        for i = 1, 9 do
            local tick = repFrame.ticks[i]
            tick:ClearAllPoints()
            tick:SetPoint("TOP", repFrame.inner, "TOPLEFT", (barW * i) / 10, 0)
            tick:SetPoint("BOTTOM", repFrame.inner, "BOTTOMLEFT", (barW * i) / 10, 0)
        end

        local frac = (repState.max > 0) and math.max(0, math.min(1, repState.cur / repState.max)) or 0
        if frac > 0 then
            repFrame.fillTex:ClearAllPoints()
            repFrame.fillTex:SetPoint("TOPLEFT", repFrame.inner, "TOPLEFT", 0, 0)
            repFrame.fillTex:SetPoint("BOTTOMLEFT", repFrame.inner, "BOTTOMLEFT", 0, 0)
            repFrame.fillTex:SetWidth(math.max(1, frac * barW))
            repFrame.fillTex:SetVertexColor(repState.r, repState.g, repState.b, 0.90)
            repFrame.fillTex:Show()
        else
            repFrame.fillTex:Hide()
        end

        local pct = frac * 100
        local titlePart = repState.standingLabel ~= ""
            and string.format("%s (%s)", repState.name, repState.standingLabel)
            or repState.name
        local progressPart
        if repState.isExalted and repState.cur >= repState.max then
            progressPart = ns.L["REPBAR_TT_MAXED"] or "Maxed"
        else
            progressPart = string.format("%s / %s (%.1f%%)", Format.Number(repState.cur), Format.Number(repState.max), pct)
        end
        repFrame.label:SetText(titlePart .. "  |  " .. progressPart)
    else
        repFrame:Hide()
    end
end

-- =============================================================================
-- Public Controls & Mode Switching
-- =============================================================================

function XPBar:SnapCustomToBlizzard()
    local cfg = ns.DB:GetXPBarConfig()
    cfg.customPos = false
    cfg.width = nil
    self:Refresh()
    return true
end

function XPBar:ApplyMode()
    if not self.initialized or self.applyingMode then
        return
    end
    self.applyingMode = true

    local cfg = ns.DB:GetXPBarConfig()
    if cfg.mode == "custom" then
        local xpState = GetXPState()
        local repState = GetReputationState()
        SetBlizzardBarsHidden(not xpState.isMax, repState ~= nil)
        self:RefreshCustomBars(xpState, repState)
    else
        RestoreBlizzardBars()
        if self.customFrame then
            self.customFrame:Hide()
        end
        if self.repFrame then
            self.repFrame:Hide()
        end
    end

    self.applyingMode = false
end

function XPBar:Refresh()
    if not self.initialized then
        return
    end
    self:ApplyMode()
end

function XPBar:RefreshLabels()
    self:Refresh()
end

local function HookBlizzardTracking()
    if type(hooksecurefunc) ~= "function" then
        return
    end
    if not XPBar.hookedManager and StatusTrackingBarManager and type(StatusTrackingBarManager.UpdateBarsShown) == "function" then
        XPBar.hookedManager = true
        hooksecurefunc(StatusTrackingBarManager, "UpdateBarsShown", function()
            if XPBar.initialized and not XPBar.applyingMode then
                XPBar:ApplyMode()
            end
        end)
    end
    for _, container in ipairs(GetModernContainers()) do
        if not XPBar.hookedContainers[container] then
            XPBar.hookedContainers[container] = true
            if type(container.UpdateShownState) == "function" then
                hooksecurefunc(container, "UpdateShownState", function()
                    if XPBar.initialized and not XPBar.applyingMode then
                        XPBar:ApplyMode()
                    end
                end)
            end
            if type(container.Layout) == "function" then
                hooksecurefunc(container, "Layout", function()
                    if XPBar.initialized and not XPBar.applyingMode then
                        XPBar:ApplyMode()
                    end
                end)
            end
        end
    end
end

function XPBar:Init()
    if self.initialized then
        return
    end
    ns.DB:GetXPBarConfig()
    self.initialized = true

    if ns.QuestXP then
        ns.QuestXP:RegisterListener(function()
            self:Refresh()
        end)
    end

    HookBlizzardTracking()

    ns:RegisterEvent("PLAYER_XP_UPDATE", function()
        self:Refresh()
    end)
    ns:RegisterEvent("PLAYER_LEVEL_UP", function()
        self:ApplyMode()
    end)
    ns:RegisterEvent("UPDATE_EXHAUSTION", function()
        self:Refresh()
    end)
    ns:RegisterEvent("PLAYER_UPDATE_RESTING", function()
        self:Refresh()
    end)
    ns:RegisterEvent("UPDATE_FACTION", function()
        self:ApplyMode()
    end)
end

function XPBar:OnEnteringWorld()
    if not self.initialized then
        return
    end
    HookBlizzardTracking()
    self:ApplyMode()
    if C_Timer and type(C_Timer.After) == "function" then
        C_Timer.After(0.5, function()
            self:ApplyMode()
        end)
    end
end
