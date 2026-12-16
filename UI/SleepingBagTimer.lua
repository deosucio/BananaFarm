local _, ns = ...

local Theme = ns.Theme
local Compat = ns.Compat

local SleepingBagTimer = {
    initialized = false,
    frame = nil,
    isResting = false,
    restStartTime = nil,
    stackStartTime = nil,
    lastStacks = 0,
    completedNotified = false,
    previewEndTime = nil,
    previewStartTime = nil,
    activeIcon = nil,
}
ns.SleepingBagTimer = SleepingBagTimer

-- Verified Spell IDs:
-- 1331671 = "Descanso" (WoW Forever active aura while lying in the Cozy Sleeping Bag)
-- 429960  = "Well-Rested Tracking Aura" (Classic SoD)
-- 429959  = "Bien descansado" / "Well-Rested" (XP buff, 1 stack/min up to 3 stacks)
local RESTING_SPELL_IDS = {
    [1331671] = true,
    [429960] = true,
}
local WELL_RESTED_SPELL_ID = 429959

local MAX_STACKS = 3
local SECONDS_PER_STACK = 60
local DEFAULT_ICON = "Interface\\Icons\\INV_Misc_Bag_08"

local BAR_WIDTH = 264
local BAR_HEIGHT = 44
local ICON_SIZE = 28
local PAD_X = 8
local SEG_GAP = 3
local SEG_HEIGHT = 8
local UPDATE_INTERVAL = 0.10

local function Readable(val)
    if Compat and Compat.Readable then
        return Compat.Readable(val)
    end
    if val == nil or (type(issecretvalue) == "function" and issecretvalue(val) == true) then
        return nil
    end
    return val
end

local function IsSecretTable(val)
    if Compat and Compat.IsSecretTable then
        return Compat.IsSecretTable(val)
    end
    return type(issecrettable) == "function" and issecrettable(val) == true
end

local function FormatClock(sec)
    sec = math.max(0, math.ceil(sec or 0))
    local m = math.floor(sec / 60)
    local s = sec % 60
    return string.format("%d:%02d", m, s)
end

local function PlayCompleteSound()
    if type(PlaySound) ~= "function" then
        return
    end
    local soundId = (SOUNDKIT and (SOUNDKIT.READY_CHECK or SOUNDKIT.MAP_PING)) or 8959
    pcall(PlaySound, soundId, "Master")
end

-- Cross-flavor safe scan of player helpful auras for resting & well-rested buffs
local function ScanSleepingBagAuras()
    local isResting = false
    local stacks = 0
    local foundIcon = nil

    if C_UnitAuras and type(C_UnitAuras.GetAuraDataByIndex) == "function" then
        for i = 1, 40 do
            local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
            if not ok or not aura or IsSecretTable(aura) then
                if not ok or not aura then
                    break
                end
            else
                local spellId = Readable(aura.spellId)
                if spellId then
                    if RESTING_SPELL_IDS[spellId] then
                        isResting = true
                        local icon = Readable(aura.icon)
                        if icon and not foundIcon then
                            foundIcon = icon
                        end
                    elseif spellId == WELL_RESTED_SPELL_ID then
                        local apps = tonumber(Readable(aura.applications)) or 0
                        stacks = math.max(stacks, math.max(1, apps))
                        local icon = Readable(aura.icon)
                        if icon then
                            foundIcon = icon
                        end
                    end
                end
            end
        end
        return isResting, stacks, foundIcon
    end

    if type(UnitBuff) == "function" then
        for i = 1, 40 do
            local ok, name, icon, count, _, _, _, _, _, _, spellId = pcall(UnitBuff, "player", i)
            if not ok or not name then
                break
            end
            spellId = Readable(spellId)
            if spellId then
                if RESTING_SPELL_IDS[spellId] then
                    isResting = true
                    local ic = Readable(icon)
                    if ic and not foundIcon then
                        foundIcon = ic
                    end
                elseif spellId == WELL_RESTED_SPELL_ID then
                    local apps = tonumber(Readable(count)) or 0
                    stacks = math.max(stacks, math.max(1, apps))
                    local ic = Readable(icon)
                    if ic then
                        foundIcon = ic
                    end
                end
            end
        end
    end

    return isResting, stacks, foundIcon
end

local function ApplyFramePosition(frame)
    if not frame or not ns.DB or not ns.DB.GetSleepingBagConfig then
        return
    end
    local cfg = ns.DB:GetSleepingBagConfig()
    frame:ClearAllPoints()
    frame:SetPoint(cfg.point or "BOTTOM", UIParent, cfg.relativePoint or "BOTTOM", cfg.xOfs or 0, cfg.yOfs or 145)
end

local function EnsureFrame()
    if SleepingBagTimer.frame then
        return SleepingBagTimer.frame
    end

    local pal = Theme:GetModulePalette("xp")
    local frame = CreateFrame("Frame", "BananaFarmSleepingBagFrame", UIParent)
    frame:SetSize(BAR_WIDTH, BAR_HEIGHT)
    ApplyFramePosition(frame)
    frame:SetFrameStrata("HIGH")
    frame:SetToplevel(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:Hide()
    Theme:ApplyCardStyle(frame, 0.92, 0.48, pal.accent, pal.cardBg)

    frame:SetScript("OnDragStart", function(self)
        self:StartMoving()
    end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relativePoint, xOfs, yOfs = self:GetPoint()
        if point and ns.DB and ns.DB.SaveSleepingBagPosition then
            ns.DB:SaveSleepingBagPosition(point, relativePoint, xOfs, yOfs)
        end
    end)

    -- Left icon
    local iconFrame = CreateFrame("Frame", nil, frame)
    iconFrame:SetSize(ICON_SIZE, ICON_SIZE)
    iconFrame:SetPoint("LEFT", frame, "LEFT", PAD_X, 0)
    Theme:ApplyCardStyle(iconFrame, 0.95, 0.55, pal.accent, { 0.04, 0.06, 0.05 })

    local icon = iconFrame:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", iconFrame, "TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", iconFrame, "BOTTOMRIGHT", -1, 1)
    icon:SetTexture(DEFAULT_ICON)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    frame.icon = icon

    local contentLeft = PAD_X + ICON_SIZE + 8
    local contentRight = -PAD_X

    -- Top-left: Title + stacks badge
    local titleText = frame:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(titleText, pal.accentBright[1], pal.accentBright[2], pal.accentBright[3], 11)
    Theme:SetSingleLine(titleText)
    titleText:SetPoint("TOPLEFT", frame, "TOPLEFT", contentLeft, -7)
    titleText:SetJustifyH("LEFT")
    frame.titleText = titleText

    -- Top-right: Countdown / Complete status
    local statusText = frame:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(statusText, 1.00, 0.86, 0.35, 11)
    Theme:SetSingleLine(statusText)
    statusText:SetPoint("TOPRIGHT", frame, "TOPRIGHT", contentRight, -7)
    statusText:SetPoint("LEFT", titleText, "RIGHT", 6, 0)
    statusText:SetJustifyH("RIGHT")
    frame.statusText = statusText

    -- Bottom: 3-segment progress bar
    local barAreaW = BAR_WIDTH - contentLeft - PAD_X
    local segW = math.floor((barAreaW - (SEG_GAP * (MAX_STACKS - 1))) / MAX_STACKS)
    frame.segments = {}

    for i = 1, MAX_STACKS do
        local xOff = contentLeft + (i - 1) * (segW + SEG_GAP)
        local track = CreateFrame("Frame", nil, frame)
        track:SetSize(segW, SEG_HEIGHT)
        track:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", xOff, 8)

        local bg = Theme:CreateSolidTexture(track, "BACKGROUND", 0.08, 0.12, 0.10, 0.90)
        bg:SetAllPoints(track)

        local border = Theme:CreateSolidTexture(track, "BORDER", pal.accent[1], pal.accent[2], pal.accent[3], 0.28)
        border:SetPoint("TOPLEFT", track, "TOPLEFT", 0, 0)
        border:SetPoint("TOPRIGHT", track, "TOPRIGHT", 0, 0)
        border:SetHeight(1)

        local fill = Theme:CreateSolidTexture(track, "ARTWORK", pal.accent[1], pal.accent[2], pal.accent[3], 0.95)
        fill:SetPoint("TOPLEFT", track, "TOPLEFT", 0, 0)
        fill:SetPoint("BOTTOMLEFT", track, "BOTTOMLEFT", 0, 0)
        fill:SetWidth(0.001)
        fill:Hide()

        track.fill = fill
        track.segW = segW
        frame.segments[i] = track
    end

    frame:SetScript("OnEnter", function(self)
        SleepingBagTimer._hovered = true
        SleepingBagTimer:UpdateTooltip()
    end)
    frame:SetScript("OnLeave", function()
        SleepingBagTimer._hovered = false
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    SleepingBagTimer.frame = frame
    return frame
end

function SleepingBagTimer:GetDisplayMetrics(now)
    now = now or GetTime()

    if self.previewEndTime and not self.isResting then
        local elapsedPreview = math.max(0, now - (self.previewStartTime or now))
        -- Animate smoothly from 1 stack + 20s through completion over 15s preview
        local simTotal = math.min(MAX_STACKS * SECONDS_PER_STACK, 80 + elapsedPreview * 8)
        local stacks = math.min(MAX_STACKS, math.floor(simTotal / SECONDS_PER_STACK))
        local inStack = (stacks < MAX_STACKS) and (simTotal - (stacks * SECONDS_PER_STACK)) or 0
        local remaining = math.max(0, (MAX_STACKS * SECONDS_PER_STACK) - simTotal)
        return stacks, inStack, elapsedPreview, remaining, true
    end

    local stacks = math.min(MAX_STACKS, self.lastStacks or 0)
    local elapsedTotal = self.restStartTime and math.max(0, now - self.restStartTime) or 0
    if stacks >= MAX_STACKS then
        return MAX_STACKS, 0, elapsedTotal, 0, false
    end

    local inStack = self.stackStartTime and math.max(0, now - self.stackStartTime) or 0
    -- Clamp visual in-stack progress slightly below full until server confirms the next stack
    local clampedInStack = math.min(SECONDS_PER_STACK - 0.5, inStack)
    local remaining = math.max(0, ((MAX_STACKS - stacks) * SECONDS_PER_STACK) - clampedInStack)
    return stacks, clampedInStack, elapsedTotal, remaining, false
end

function SleepingBagTimer:UpdateTooltip()
    if not self._hovered or not self.frame or not self.frame:IsShown() or not GameTooltip then
        return
    end
    local L = ns.L
    local stacks, inStack, elapsedTotal, remaining = self:GetDisplayMetrics(GetTime())

    GameTooltip:SetOwner(self.frame, "ANCHOR_TOP")
    GameTooltip:ClearLines()
    GameTooltip:AddLine(L["SLEEPBAG_TT_TITLE"] or "Cozy Sleeping Bag", 0.42, 0.95, 0.55)
    GameTooltip:AddLine(
        string.format(L["SLEEPBAG_TT_STACKS_FMT"] or "Well-Rested: %d / %d (+%d%% XP)", stacks, MAX_STACKS, stacks),
        1.0, 0.92, 0.65
    )
    GameTooltip:AddLine(
        string.format(L["SLEEPBAG_TT_ELAPSED_FMT"] or "Resting: %s", FormatClock(elapsedTotal)),
        0.85, 0.90, 0.95
    )
    if stacks >= MAX_STACKS then
        GameTooltip:AddLine(L["SLEEPBAG_TT_COMPLETE"] or "Maximum stacks reached! You can stand up now.", 0.35, 0.95, 0.50)
    else
        local nextStackIn = math.max(0, SECONDS_PER_STACK - inStack)
        GameTooltip:AddLine(
            string.format(L["SLEEPBAG_TT_NEXT_STACK_FMT"] or "Next stack in: %s", FormatClock(nextStackIn)),
            0.78, 0.88, 1.00
        )
        GameTooltip:AddLine(
            string.format(L["SLEEPBAG_TT_REMAINING_FMT"] or "Full buff in: %s", FormatClock(remaining)),
            1.00, 0.84, 0.30
        )
    end
    GameTooltip:AddLine(L["SLEEPBAG_TT_DRAG_HINT"] or "Drag to move", 0.58, 0.62, 0.68)
    GameTooltip:Show()
end

function SleepingBagTimer:RefreshVisuals()
    local frame = self.frame
    if not frame or not frame:IsShown() then
        return
    end

    local L = ns.L
    local pal = Theme:GetModulePalette("xp")
    local now = GetTime()
    local stacks, inStack, _, remaining, isPreview = self:GetDisplayMetrics(now)
    local isComplete = (stacks >= MAX_STACKS)

    frame.icon:SetTexture(self.activeIcon or DEFAULT_ICON)

    local baseTitle = L["SLEEPBAG_TITLE"] or "Sleeping Bag"
    if isPreview then
        frame.titleText:SetText(string.format("%s (%d/%d)", baseTitle, stacks, MAX_STACKS))
    else
        frame.titleText:SetText(string.format("%s (%d/%d)", baseTitle, stacks, MAX_STACKS))
    end

    if isComplete then
        frame.statusText:SetText(L["SLEEPBAG_COMPLETE"] or "Full buff! (+3% XP)")
        frame.statusText:SetTextColor(0.35, 0.98, 0.52)
        Theme:ApplyCardStyle(frame, 0.92, 0.72, Theme.COLORS.ACCENT_GREEN, pal.cardBg)
    else
        frame.statusText:SetText(string.format(L["SLEEPBAG_REMAINING_FMT"] or "%s left", FormatClock(remaining)))
        frame.statusText:SetTextColor(1.00, 0.86, 0.35)
        Theme:ApplyCardStyle(frame, 0.92, 0.48, pal.accent, pal.cardBg)
    end

    for i = 1, MAX_STACKS do
        local seg = frame.segments[i]
        if seg then
            if i <= stacks then
                Theme:SetSolidColor(seg.fill, 0.32, 0.92, 0.48, 0.95)
                seg.fill:SetWidth(seg.segW)
                seg.fill:Show()
            elseif i == stacks + 1 and not isComplete then
                local frac = math.max(0, math.min(1, inStack / SECONDS_PER_STACK))
                if frac > 0.01 then
                    Theme:SetSolidColor(seg.fill, 1.00, 0.82, 0.28, 0.92)
                    seg.fill:SetWidth(math.max(1, seg.segW * frac))
                    seg.fill:Show()
                else
                    seg.fill:Hide()
                end
            else
                seg.fill:Hide()
            end
        end
    end

    if self._hovered then
        self:UpdateTooltip()
    end
end

function SleepingBagTimer:SetTickerActive(active)
    local frame = self.frame
    if not frame then
        return
    end
    if active then
        local accum = 0
        frame:SetScript("OnUpdate", function(_, elapsed)
            accum = accum + elapsed
            if accum < UPDATE_INTERVAL then
                return
            end
            accum = 0
            local now = GetTime()
            if SleepingBagTimer.previewEndTime and not SleepingBagTimer.isResting and now >= SleepingBagTimer.previewEndTime then
                SleepingBagTimer.previewEndTime = nil
                SleepingBagTimer.previewStartTime = nil
                SleepingBagTimer:HideBar()
                return
            end
            SleepingBagTimer:RefreshVisuals()
        end)
    else
        frame:SetScript("OnUpdate", nil)
    end
end

function SleepingBagTimer:ShowBar()
    local frame = EnsureFrame()
    ApplyFramePosition(frame)
    frame:Show()
    self:SetTickerActive(true)
    self:RefreshVisuals()
end

function SleepingBagTimer:HideBar()
    if self.frame then
        self:SetTickerActive(false)
        self.frame:Hide()
    end
    if self._hovered and GameTooltip then
        self._hovered = false
        GameTooltip:Hide()
    end
end

function SleepingBagTimer:SyncAuraState()
    if not self.initialized or not ns:IsFeatureSupported("sleepingBagTimer") then
        return
    end
    local cfg = ns.DB and ns.DB.GetSleepingBagConfig and ns.DB:GetSleepingBagConfig()
    if not cfg or not cfg.enabled then
        self.isResting = false
        self.restStartTime = nil
        self.stackStartTime = nil
        if not self.previewEndTime then
            self:HideBar()
        end
        return
    end

    local resting, stacks, icon = ScanSleepingBagAuras()
    local now = GetTime()

    if resting then
        self.previewEndTime = nil
        self.previewStartTime = nil
        if icon then
            self.activeIcon = icon
        end

        if not self.isResting then
            -- Just lay down in the sleeping bag
            self.isResting = true
            self.restStartTime = now
            self.stackStartTime = now
            self.lastStacks = stacks
            -- Do not play completion sound if already at max stacks when lying down
            self.completedNotified = (stacks >= MAX_STACKS)
        else
            -- Already resting: resync stack timer whenever server increments stacks
            if stacks > self.lastStacks then
                self.lastStacks = stacks
                self.stackStartTime = now
                if stacks >= MAX_STACKS and not self.completedNotified then
                    self.completedNotified = true
                    if cfg.sound then
                        PlayCompleteSound()
                    end
                end
            elseif stacks < self.lastStacks then
                self.lastStacks = stacks
                self.stackStartTime = now
                self.completedNotified = false
            end
        end

        self:ShowBar()
    else
        if self.isResting then
            self.isResting = false
            self.restStartTime = nil
            self.stackStartTime = nil
            self.completedNotified = false
            if not self.previewEndTime then
                self:HideBar()
            end
        end
    end
end

function SleepingBagTimer:TogglePreview()
    if not ns:IsFeatureSupported("sleepingBagTimer") then
        return
    end
    if self.previewEndTime then
        self.previewEndTime = nil
        self.previewStartTime = nil
        if not self.isResting then
            self:HideBar()
        else
            self:RefreshVisuals()
        end
        return
    end

    local now = GetTime()
    self.previewStartTime = now
    self.previewEndTime = now + 15
    self:ShowBar()
end

function SleepingBagTimer:ResetPosition()
    if ns.DB and ns.DB.ResetSleepingBagPosition then
        ns.DB:ResetSleepingBagPosition()
    end
    if self.frame then
        ApplyFramePosition(self.frame)
    end
end

function SleepingBagTimer:RefreshLabels()
    if self.frame and self.frame:IsShown() then
        self:RefreshVisuals()
    end
end

function SleepingBagTimer:OnEnteringWorld()
    self:SyncAuraState()
end

function SleepingBagTimer:Init()
    if self.initialized then
        return
    end
    if not ns:IsFeatureSupported("sleepingBagTimer") then
        return
    end
    self.initialized = true

    if ns.DB and ns.DB.GetSleepingBagConfig then
        ns.DB:GetSleepingBagConfig()
    end

    ns:RegisterEvent("UNIT_AURA", function(_, unit)
        unit = Readable(unit)
        if unit == "player" then
            SleepingBagTimer:SyncAuraState()
        end
    end)
end
