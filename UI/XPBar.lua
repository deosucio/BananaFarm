local _, ns = ...

local Theme = ns.Theme
local Format = ns.Format

local XPBar = {
    initialized = false,
    overlayFrame = nil,
    overlayHost = nil,
    hookedBlizzBars = {},
    hookedManager = false,
    customFrame = nil,
    hiddenFrames = {},
}
ns.XPBar = XPBar

-- =============================================================================
-- Helpers: Blizzard XP Bar discovery (strictly XP bar, never Reputation!)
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

-- Strictly identifies Blizzard's Experience Bar (never Reputation/Honor/Artifact)
local function IsExperienceBarObject(bar)
    if type(bar) ~= "table" then
        return false
    end
    -- Only ExpBarMixin has ExhaustionTick / ExhaustionLevelFillBar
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

-- Returns: statusBar (inner fill bar for sizing), outerBar (full bar widget), container (optional parent frame with 20-segment border)
local function FindBlizzardXPBar()
    -- 1) Classic Era / TBC / Cata / MoP standard bar
    if MainMenuExpBar and type(MainMenuExpBar.GetWidth) == "function" then
        return MainMenuExpBar, MainMenuExpBar, nil
    end

    -- 2) Modern Edit Mode containers (Forever 16001 / Retail 10.x-12.x)
    -- Check BOTH Main and Secondary containers because Reputation can occupy one while XP occupies the other!
    local containers = {
        MainStatusTrackingBarContainer,
        SecondaryStatusTrackingBarContainer,
    }
    for _, container in ipairs(containers) do
        if type(container) == "table" and type(container.bars) == "table" then
            for _, bar in ipairs(container.bars) do
                if IsExperienceBarObject(bar) and type(bar.IsShown) == "function" and bar:IsShown() then
                    return bar.StatusBar or bar, bar, container
                end
            end
        end
    end

    -- 3) Legacy StatusTrackingBarManager.bars fallback
    if StatusTrackingBarManager and type(StatusTrackingBarManager.bars) == "table" then
        for _, bar in ipairs(StatusTrackingBarManager.bars) do
            if IsExperienceBarObject(bar) and type(bar.IsShown) == "function" and bar:IsShown() then
                local parent = (type(bar.GetParent) == "function" and bar:GetParent()) or nil
                return bar.StatusBar or bar, bar, parent
            end
        end
    end

    -- 4) Second pass if the XP bar exists in a container even while momentarily hidden during layout
    for _, container in ipairs(containers) do
        if type(container) == "table" and type(container.bars) == "table" then
            for _, bar in ipairs(container.bars) do
                if IsExperienceBarObject(bar) then
                    return bar.StatusBar or bar, bar, container
                end
            end
        end
    end

    return nil, nil, nil
end

local function ContainerHasOtherVisibleBars(container, excludeBar)
    if type(container) ~= "table" or type(container.bars) ~= "table" then
        return false
    end
    for _, bar in ipairs(container.bars) do
        if bar ~= excludeBar and type(bar.IsShown) == "function" and bar:IsShown() then
            return true
        end
    end
    return false
end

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

local function AppendQuestXPToTooltip(tooltip, state, includeHeaderStats, showDragHint)
    if not tooltip or not state or state.isMax or state.maxXP <= 0 then
        return
    end

    local L = ns.L
    local curPct = (state.curXP / state.maxXP) * 100
    local remXP = math.max(0, state.maxXP - state.curXP)

    if includeHeaderStats then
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
    else
        if state.completedXP <= 0 and state.incompleteXP <= 0 then
            return
        end
        tooltip:AddLine(" ")
        tooltip:AddLine(L["XPBAR_TT_QUEST_HEADER"], 1.0, 0.85, 0.28)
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

        local maxList = includeHeaderStats and 8 or 5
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
    elseif includeHeaderStats then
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

    if includeHeaderStats then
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
        if showDragHint and not ns.DB:GetXPBarConfig().locked then
            tooltip:AddLine(" ")
            tooltip:AddLine(L["XPBAR_TT_DRAG_HINT"], 0.55, 0.70, 0.85)
        end
    end
end

-- =============================================================================
-- Blizzard Bar Visibility Helper (hides fill + 20-segment frame, leaves Rep intact)
-- =============================================================================

local function RestoreBlizzardBar()
    for frame, prevMouse in pairs(XPBar.hiddenFrames) do
        if frame and type(frame.SetAlpha) == "function" then
            pcall(frame.SetAlpha, frame, 1)
        end
        if prevMouse ~= nil and frame and type(frame.EnableMouse) == "function" then
            pcall(frame.EnableMouse, frame, prevMouse)
        end
    end
    XPBar.hiddenFrames = {}
end

local function HideFrameSoft(frame, disableMouse)
    if not frame or type(frame.SetAlpha) ~= "function" then
        return
    end
    if XPBar.hiddenFrames[frame] == nil then
        local wasMouse = nil
        if disableMouse and type(frame.IsMouseEnabled) == "function" then
            local ok, enabled = pcall(frame.IsMouseEnabled, frame)
            if ok then
                wasMouse = enabled
            end
        end
        XPBar.hiddenFrames[frame] = (wasMouse ~= nil) and wasMouse or false
    end
    pcall(frame.SetAlpha, frame, 0)
    if disableMouse and type(frame.EnableMouse) == "function" then
        pcall(frame.EnableMouse, frame, false)
    end
end

local function SetBlizzardBarHidden(hidden)
    RestoreBlizzardBar()
    if not hidden then
        return
    end

    local statusBar, outerBar, container = FindBlizzardXPBar()
    if not outerBar then
        return
    end

    -- Hide the XP bar itself (fill, text, exhaustion tick)
    HideFrameSoft(outerBar, true)
    if statusBar and statusBar ~= outerBar then
        HideFrameSoft(statusBar, true)
    end
    if outerBar.ExhaustionTick then
        HideFrameSoft(outerBar.ExhaustionTick, true)
    end
    if outerBar.OverlayFrame then
        HideFrameSoft(outerBar.OverlayFrame, false)
    end

    -- Hide the 20-segment container border ONLY if no other bar (like Reputation) shares this container
    if container and container ~= UIParent and not ContainerHasOtherVisibleBars(container, outerBar) then
        HideFrameSoft(container, true)
        if container.BarFrameTexture then
            HideFrameSoft(container.BarFrameTexture, false)
        end
    end
end

-- =============================================================================
-- MODE A: Non-destructive Overlay on Blizzard's XP Bar
-- =============================================================================

local function HookBlizzBarTooltip(targetFrame)
    if not targetFrame or XPBar.hookedBlizzBars[targetFrame] or type(targetFrame.HookScript) ~= "function" then
        return
    end
    XPBar.hookedBlizzBars[targetFrame] = true

    targetFrame:HookScript("OnEnter", function(self)
        if not ns.DB or ns.DB:GetXPBarMode() ~= "overlay" or not GameTooltip then
            return
        end
        local state = GetXPState()
        if state.isMax or state.maxXP <= 0 then
            return
        end

        if GameTooltip:IsShown() then
            -- Blizzard already opened a tooltip (e.g. ExhaustionTick): append our Quest XP section
            AppendQuestXPToTooltip(GameTooltip, state, false, false)
            GameTooltip:Show()
        else
            -- Blizzard only displays bar text without a tooltip: show a full XP + Quest XP tooltip
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:ClearLines()
            AppendQuestXPToTooltip(GameTooltip, state, true, false)
            GameTooltip:Show()
            self._bfOpenedTooltip = true
        end
    end)

    targetFrame:HookScript("OnLeave", function(self)
        if self._bfOpenedTooltip and GameTooltip then
            self._bfOpenedTooltip = nil
            GameTooltip:Hide()
        end
    end)
end

local function EnsureOverlay(statusBar, outerBar)
    if not statusBar then
        return nil
    end
    if not XPBar.overlayFrame then
        local f = CreateFrame("Frame", "BananaFarmXPOverlay", statusBar)
        f:EnableMouse(false)

        -- Draw in ARTWORK so Blizzard's OverlayFrame text (current XP on hover) always stays on top!
        local completedTex = f:CreateTexture(nil, "ARTWORK", nil, 4)
        completedTex:SetTexture("Interface\\TargetingFrame\\UI-StatusBar")
        completedTex:SetVertexColor(1.00, 0.82, 0.15, 0.78)
        completedTex:Hide()
        f.completedTex = completedTex

        local incompleteTex = f:CreateTexture(nil, "ARTWORK", nil, 3)
        incompleteTex:SetTexture("Interface\\TargetingFrame\\UI-StatusBar")
        incompleteTex:SetVertexColor(0.90, 0.55, 0.15, 0.36)
        incompleteTex:Hide()
        f.incompleteTex = incompleteTex

        XPBar.overlayFrame = f
    end

    if XPBar.overlayHost ~= statusBar then
        XPBar.overlayHost = statusBar
        XPBar.overlayFrame:SetParent(statusBar)
        XPBar.overlayFrame:ClearAllPoints()
        XPBar.overlayFrame:SetAllPoints(statusBar)
        XPBar.overlayFrame:SetFrameLevel(statusBar:GetFrameLevel() or 1)
    end

    -- Hook both outerBar and statusBar so hovering anywhere on the XP bar shows XP + Quest XP
    HookBlizzBarTooltip(outerBar)
    if statusBar ~= outerBar then
        HookBlizzBarTooltip(statusBar)
    end

    return XPBar.overlayFrame
end

function XPBar:RefreshOverlay(state)
    local statusBar, outerBar = FindBlizzardXPBar()
    if not statusBar or state.isMax or state.maxXP <= 0 then
        if self.overlayFrame then
            self.overlayFrame:Hide()
        end
        return
    end

    local f = EnsureOverlay(statusBar, outerBar)
    if not f then
        return
    end

    local barW = statusBar:GetWidth() or 0
    local barH = statusBar:GetHeight() or 0
    if barW <= 1 or barH <= 1 then
        f:Hide()
        return
    end

    f:Show()
    local cfg = ns.DB:GetXPBarConfig()
    local curFrac = math.max(0, math.min(1, state.curXP / state.maxXP))
    local remFrac = math.max(0, 1 - curFrac)

    local compFrac = 0
    if state.completedXP > 0 and remFrac > 0 then
        compFrac = math.min(remFrac, state.completedXP / state.maxXP)
        local startX = curFrac * barW
        local segW = math.max(2, compFrac * barW)
        f.completedTex:ClearAllPoints()
        f.completedTex:SetPoint("TOPLEFT", f, "TOPLEFT", startX, 0)
        f.completedTex:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", startX, 0)
        f.completedTex:SetWidth(segW)
        if (state.curXP + state.completedXP) >= state.maxXP then
            f.completedTex:SetVertexColor(0.28, 0.98, 0.42, 0.82)
        else
            f.completedTex:SetVertexColor(1.00, 0.82, 0.15, 0.78)
        end
        f.completedTex:Show()
    else
        f.completedTex:Hide()
    end

    local remAfterComp = math.max(0, remFrac - compFrac)
    if cfg.showIncomplete and state.incompleteXP > 0 and remAfterComp > 0 then
        local incFrac = math.min(remAfterComp, state.incompleteXP / state.maxXP)
        local startX = (curFrac + compFrac) * barW
        local segW = math.max(2, incFrac * barW)
        f.incompleteTex:ClearAllPoints()
        f.incompleteTex:SetPoint("TOPLEFT", f, "TOPLEFT", startX, 0)
        f.incompleteTex:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", startX, 0)
        f.incompleteTex:SetWidth(segW)
        f.incompleteTex:Show()
    else
        f.incompleteTex:Hide()
    end
end

-- =============================================================================
-- MODE B: Standalone Custom XP Bar (BananaFarm themed)
-- =============================================================================

local function EnsureCustomBar()
    if XPBar.customFrame then
        return XPBar.customFrame
    end

    local cfg = ns.DB:GetXPBarConfig()
    local pal = Theme:GetModulePalette("xp")

    local frame = CreateFrame("Frame", "BananaFarmCustomXPBar", UIParent)
    frame:SetSize(cfg.width or 560, cfg.height or 18)
    frame:SetPoint(cfg.point or "BOTTOM", UIParent, cfg.relativePoint or "BOTTOM", cfg.xOfs or 0, cfg.yOfs or 58)
    frame:SetFrameStrata("MEDIUM")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:Hide()
    Theme:ApplyCardStyle(frame, 0.88, 0.45, pal.accent, { 0.03, 0.04, 0.05 })

    frame:SetScript("OnDragStart", function(self)
        if not ns.DB:GetXPBarConfig().locked then
            self:StartMoving()
        end
    end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relativePoint, xOfs, yOfs = self:GetPoint()
        if point then
            ns.DB:SaveXPBarPosition(point, relativePoint, xOfs, yOfs)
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
            AppendQuestXPToTooltip(GameTooltip, GetXPState(), true, true)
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

function XPBar:RefreshCustomBar(state)
    local frame = EnsureCustomBar()
    local cfg = ns.DB:GetXPBarConfig()

    if state.isMax or state.maxXP <= 0 then
        frame:Hide()
        return
    end

    frame:SetSize(cfg.width or 560, cfg.height or 18)
    frame:Show()

    local barW = math.max(1, (cfg.width or 560) - 2)

    for i = 1, 9 do
        local tick = frame.ticks[i]
        tick:ClearAllPoints()
        tick:SetPoint("TOP", frame.inner, "TOPLEFT", (barW * i) / 10, 0)
        tick:SetPoint("BOTTOM", frame.inner, "BOTTOMLEFT", (barW * i) / 10, 0)
    end

    local curFrac = math.max(0, math.min(1, state.curXP / state.maxXP))
    local remFrac = math.max(0, 1 - curFrac)

    if curFrac > 0 then
        frame.xpTex:ClearAllPoints()
        frame.xpTex:SetPoint("TOPLEFT", frame.inner, "TOPLEFT", 0, 0)
        frame.xpTex:SetPoint("BOTTOMLEFT", frame.inner, "BOTTOMLEFT", 0, 0)
        frame.xpTex:SetWidth(math.max(1, curFrac * barW))
        if state.restedXP > 0 then
            frame.xpTex:SetVertexColor(0.20, 0.52, 0.92, 0.95)
        else
            frame.xpTex:SetVertexColor(0.48, 0.24, 0.82, 0.95)
        end
        frame.xpTex:Show()
    else
        frame.xpTex:Hide()
    end

    if state.restedXP > 0 and remFrac > 0 then
        local restedFrac = math.min(remFrac, state.restedXP / state.maxXP)
        frame.restedTex:ClearAllPoints()
        frame.restedTex:SetPoint("TOPLEFT", frame.inner, "TOPLEFT", curFrac * barW, 0)
        frame.restedTex:SetPoint("BOTTOMLEFT", frame.inner, "BOTTOMLEFT", curFrac * barW, 0)
        frame.restedTex:SetWidth(math.max(1, restedFrac * barW))
        frame.restedTex:Show()
    else
        frame.restedTex:Hide()
    end

    local compFrac = 0
    if state.completedXP > 0 and remFrac > 0 then
        compFrac = math.min(remFrac, state.completedXP / state.maxXP)
        frame.completedTex:ClearAllPoints()
        frame.completedTex:SetPoint("TOPLEFT", frame.inner, "TOPLEFT", curFrac * barW, 0)
        frame.completedTex:SetPoint("BOTTOMLEFT", frame.inner, "BOTTOMLEFT", curFrac * barW, 0)
        frame.completedTex:SetWidth(math.max(2, compFrac * barW))
        if (state.curXP + state.completedXP) >= state.maxXP then
            frame.completedTex:SetVertexColor(0.25, 0.96, 0.40, 0.92)
        else
            frame.completedTex:SetVertexColor(1.00, 0.82, 0.18, 0.90)
        end
        frame.completedTex:Show()
    else
        frame.completedTex:Hide()
    end

    local remAfterComp = math.max(0, remFrac - compFrac)
    if cfg.showIncomplete and state.incompleteXP > 0 and remAfterComp > 0 then
        local incFrac = math.min(remAfterComp, state.incompleteXP / state.maxXP)
        local startX = (curFrac + compFrac) * barW
        frame.incompleteTex:ClearAllPoints()
        frame.incompleteTex:SetPoint("TOPLEFT", frame.inner, "TOPLEFT", startX, 0)
        frame.incompleteTex:SetPoint("BOTTOMLEFT", frame.inner, "BOTTOMLEFT", startX, 0)
        frame.incompleteTex:SetWidth(math.max(2, incFrac * barW))
        frame.incompleteTex:Show()
    else
        frame.incompleteTex:Hide()
    end

    local L = ns.L
    local curPct = (state.curXP / state.maxXP) * 100
    local parts = {
        string.format("%s %d", L["XPBAR_LVL_SHORT"] or "Lvl", state.level),
        string.format("%s / %s (%.1f%%)", Format.Number(state.curXP), Format.Number(state.maxXP), curPct),
    }
    if state.completedXP > 0 then
        local qPct = (state.completedXP / state.maxXP) * 100
        if (state.curXP + state.completedXP) >= state.maxXP then
            table.insert(parts, string.format("|cff44ff66+%s %s (%s)|r", Format.Number(state.completedXP), L["XPBAR_QUESTS_SHORT"] or "Quests", L["XP_METRIC_QUEST_XP_LEVELUP"] or "+LVL!"))
        else
            table.insert(parts, string.format("|cffffd647+%s %s (%.1f%%)|r", Format.Number(state.completedXP), L["XPBAR_QUESTS_SHORT"] or "Quests", qPct))
        end
    end
    if state.restedXP > 0 then
        local rPct = (state.restedXP / state.maxXP) * 100
        table.insert(parts, string.format("|cff66bbff%s %.0f%%|r", L["XPBAR_RESTED_SHORT"] or "Rested", rPct))
    end
    frame.label:SetText(table.concat(parts, "  |  "))
end

-- =============================================================================
-- Public Controls & Mode Switching
-- =============================================================================

function XPBar:SnapCustomToBlizzard()
    local statusBar, outerBar, container = FindBlizzardXPBar()
    local target = container or outerBar or statusBar
    local frame = EnsureCustomBar()
    local cfg = ns.DB:GetXPBarConfig()

    if target and target.GetCenter and target.GetWidth then
        local cx, cy = target:GetCenter()
        local ux, uy = UIParent:GetCenter()
        local w = target:GetWidth()
        if cx and cy and ux and uy and w and w >= 220 then
            local xOfs = math.floor((cx - ux) + 0.5)
            local yOfs = math.floor((cy - uy) + 0.5)
            cfg.width = math.min(1200, math.max(220, math.floor(w + 0.5)))
            ns.DB:SaveXPBarPosition("CENTER", "CENTER", xOfs, yOfs)
            frame:ClearAllPoints()
            frame:SetPoint("CENTER", UIParent, "CENTER", xOfs, yOfs)
            self:Refresh()
            return true
        end
    end

    ns.DB:SaveXPBarPosition("BOTTOM", "BOTTOM", 0, 58)
    frame:ClearAllPoints()
    frame:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 58)
    self:Refresh()
    return false
end

function XPBar:ApplyMode()
    if not self.initialized then
        return
    end
    local cfg = ns.DB:GetXPBarConfig()
    local mode = cfg.mode

    if mode == "overlay" then
        RestoreBlizzardBar()
        if self.customFrame then
            self.customFrame:Hide()
        end
    elseif mode == "custom" then
        if self.overlayFrame then
            self.overlayFrame:Hide()
        end
        SetBlizzardBarHidden(cfg.hideBlizzardInCustom == true and not IsAtMaxLevel())
    else
        RestoreBlizzardBar()
        if self.overlayFrame then
            self.overlayFrame:Hide()
        end
        if self.customFrame then
            self.customFrame:Hide()
        end
    end

    self:Refresh()
end

function XPBar:Refresh()
    if not self.initialized then
        return
    end
    local cfg = ns.DB:GetXPBarConfig()
    local mode = cfg.mode
    if mode == "blizzard" then
        return
    end

    local state = GetXPState()
    if mode == "overlay" then
        self:RefreshOverlay(state)
    elseif mode == "custom" then
        SetBlizzardBarHidden(cfg.hideBlizzardInCustom == true and not state.isMax)
        self:RefreshCustomBar(state)
    end
end

function XPBar:RefreshLabels()
    self:Refresh()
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

    -- Re-sync whenever Blizzard shuffles XP/Reputation bars between Main & Secondary containers
    if not self.hookedManager and StatusTrackingBarManager and type(hooksecurefunc) == "function" then
        if type(StatusTrackingBarManager.UpdateBarsShown) == "function" then
            self.hookedManager = true
            hooksecurefunc(StatusTrackingBarManager, "UpdateBarsShown", function()
                if XPBar.initialized then
                    XPBar:ApplyMode()
                end
            end)
        end
    end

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
    self:ApplyMode()
    if C_Timer and type(C_Timer.After) == "function" then
        C_Timer.After(0.5, function()
            self:ApplyMode()
        end)
    end
end
