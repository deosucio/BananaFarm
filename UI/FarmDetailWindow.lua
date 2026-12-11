local _, ns = ...

local Theme = ns.Theme
local Format = ns.Format
local Compat = ns.Compat

local FarmDetailWindow = {
    frame = nil,
    viewingRunId = nil,
    pendingDungeon = nil,
    lootScrollOffset = 0,
}
ns.FarmDetailWindow = FarmDetailWindow

local OVERWRITE_POPUP_KEY = "XPTRACKERFOREVER_DUNGEON_OVERWRITE_FARM"

local HEADER_H = 28
local STATUS_H = 18
local METRIC_ROW_H = 30
local SECTION_HEADER_H = 20
local LOOT_ROW_H = 19
local MAX_LOOT_ROWS = 6
local FOOTER_H = 30
local PAD_X = 10

local QUALITY_COLORS = {
    [0] = { 0.62, 0.62, 0.62 },
    [1] = { 1.00, 1.00, 1.00 },
    [2] = { 0.12, 1.00, 0.00 },
    [3] = { 0.00, 0.44, 0.87 },
    [4] = { 0.64, 0.21, 0.93 },
    [5] = { 1.00, 0.50, 0.00 },
}

local function IsRunMaxLevel(run, isPending)
    local maxLvl = (Compat and Compat.GetMaxPlayerLevel and Compat.GetMaxPlayerLevel()) or 60
    if isPending or not run then
        local curLvl = (type(UnitLevel) == "function" and tonumber(Compat and Compat.Readable and Compat.Readable(UnitLevel("player")) or UnitLevel("player"))) or 1
        return curLvl >= maxLvl
    end
    local runLvl = tonumber(run.levelEnd) or tonumber(run.levelStart) or 1
    if run.status == "running" or run.status == "paused" then
        local curLvl = (type(UnitLevel) == "function" and tonumber(Compat and Compat.Readable and Compat.Readable(UnitLevel("player")) or UnitLevel("player"))) or runLvl
        runLvl = math.max(runLvl, curLvl)
    end
    -- If the run actually gained XP, show XP even if level hit cap during the run
    if (run.xpGained or 0) > 0 then
        return false
    end
    return runLvl >= maxLvl
end

local function StartPendingDungeonNow(pending)
    if not pending or not ns.FarmSessions then
        return
    end
    local run = ns.FarmSessions:CreateAndStart(pending.name, pending.zone, "", true, pending.instanceID)
    FarmDetailWindow.pendingDungeon = nil
    if run then
        FarmDetailWindow.viewingRunId = run.id
    end
    FarmDetailWindow.lootScrollOffset = 0
    FarmDetailWindow:Refresh()
end

local function EnsureOverwritePopup()
    if not StaticPopupDialogs or StaticPopupDialogs[OVERWRITE_POPUP_KEY] then
        return
    end
    StaticPopupDialogs[OVERWRITE_POPUP_KEY] = {
        text = "",
        button1 = YES or "Yes",
        button2 = NO or "No",
        OnAccept = function(_, data)
            if data and data.pending then
                StartPendingDungeonNow(data.pending)
            end
        end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        preferredIndex = 3,
    }
end

local function CreateHeaderIconButton(parent, size, text, tooltipKey, color, onClick)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(size, size)
    btn:RegisterForClicks("LeftButtonUp")

    local hover = Theme:CreateSolidTexture(btn, "BACKGROUND", color[1], color[2], color[3], 0.24)
    hover:SetAllPoints(btn)
    hover:Hide()

    local label = btn:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(label, color[1], color[2], color[3], 12)
    label:SetPoint("CENTER", btn, "CENTER", 0, 0)
    label:SetText(text)
    btn._label = label
    btn._tooltipKey = tooltipKey

    btn:SetScript("OnEnter", function(self)
        hover:Show()
        if self._tooltipKey and GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(ns.L[self._tooltipKey] or self._tooltipKey, 1, 1, 1)
            GameTooltip:Show()
        end
    end)
    btn:SetScript("OnLeave", function()
        hover:Hide()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    btn:SetScript("OnClick", function()
        if onClick then
            onClick()
        end
    end)

    return btn
end

local function CreateActionButton(parent, width, height, color, onClick)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(width, height)
    btn:RegisterForClicks("LeftButtonUp")

    local c = color or Theme.COLORS.ACCENT_GREEN
    local bg = Theme:CreateSolidTexture(btn, "BACKGROUND", c[1], c[2], c[3], 0.16)
    bg:SetAllPoints(btn)
    local hover = Theme:CreateSolidTexture(btn, "HIGHLIGHT", c[1], c[2], c[3], 0.22)
    hover:SetAllPoints(btn)

    local top = Theme:CreateSolidTexture(btn, "BORDER", c[1], c[2], c[3], 0.50)
    top:SetHeight(1)
    top:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)
    top:SetPoint("TOPRIGHT", btn, "TOPRIGHT", 0, 0)
    local bot = Theme:CreateSolidTexture(btn, "BORDER", c[1], c[2], c[3], 0.50)
    bot:SetHeight(1)
    bot:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 0, 0)
    bot:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 0, 0)

    local txt = btn:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(txt, c[1], c[2], c[3], 11)
    Theme:SetSingleLine(txt)
    txt:SetPoint("CENTER", btn, "CENTER", 0, 0)

    btn._bg = bg
    btn._hover = hover
    btn._top = top
    btn._bot = bot
    btn._text = txt

    function btn:SetAccent(nc)
        Theme:SetSolidColor(self._bg, nc[1], nc[2], nc[3], 0.16)
        Theme:SetSolidColor(self._hover, nc[1], nc[2], nc[3], 0.22)
        Theme:SetSolidColor(self._top, nc[1], nc[2], nc[3], 0.50)
        Theme:SetSolidColor(self._bot, nc[1], nc[2], nc[3], 0.50)
        self._text:SetTextColor(nc[1], nc[2], nc[3])
    end

    btn:SetScript("OnClick", function()
        if onClick then
            onClick()
        end
    end)

    return btn
end

local function CreateMetricCell(parent)
    local cell = CreateFrame("Frame", nil, parent)
    cell:SetHeight(METRIC_ROW_H)

    local lbl = cell:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(lbl, 0.58, 0.65, 0.72, 9)
    Theme:SetSingleLine(lbl)
    lbl:SetPoint("TOPLEFT", cell, "TOPLEFT", 0, -1)
    lbl:SetPoint("TOPRIGHT", cell, "TOPRIGHT", 0, -1)
    lbl:SetJustifyH("LEFT")

    local val = cell:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(val, 0.95, 0.95, 0.95, 12)
    Theme:SetSingleLine(val)
    val:SetPoint("TOPLEFT", lbl, "BOTTOMLEFT", 0, -1)
    val:SetPoint("TOPRIGHT", cell, "TOPRIGHT", 0, -12)
    val:SetJustifyH("LEFT")

    cell.label = lbl
    cell.value = val
    return cell
end

local function EnsureFrame()
    if FarmDetailWindow.frame then
        return FarmDetailWindow.frame
    end

    local cfg = ns.DB:GetFarmDetailConfig()
    local pal = Theme:GetModulePalette("blue")

    local frame = CreateFrame("Frame", "BananaFarmFarmDetailFrame", UIParent)
    frame:SetSize(math.max(cfg.width or 320, 320), 260)
    frame:SetPoint(cfg.point or "CENTER", UIParent, cfg.relativePoint or "CENTER", cfg.xOfs or 280, cfg.yOfs or 80)
    frame:SetFrameStrata("HIGH")
    frame:SetToplevel(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:Hide()
    Theme:ApplyCardStyle(frame, 0.92, 0.42, pal.accent, pal.cardBg)

    frame:SetScript("OnDragStart", function(self)
        if not ns.DB:GetFarmDetailConfig().locked then
            self:StartMoving()
        end
    end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relativePoint, xOfs, yOfs = self:GetPoint()
        if point then
            ns.DB:SaveFarmDetailWindowPosition(point, relativePoint, xOfs, yOfs)
        end
    end)

    -- =========================================================================
    -- Header Bar
    -- =========================================================================
    local icon = frame:CreateTexture(nil, "ARTWORK")
    icon:SetSize(16, 16)
    icon:SetPoint("LEFT", frame, "TOPLEFT", PAD_X, -math.floor(HEADER_H / 2))
    icon:SetTexture("Interface\\Icons\\INV_Misc_Map_01")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    frame.icon = icon

    local closeBtn = CreateHeaderIconButton(frame, 18, "x", "FARM_DETAIL_TIP_CLOSE", { 0.90, 0.45, 0.45 }, function()
        FarmDetailWindow:Close()
    end)
    closeBtn:SetPoint("RIGHT", frame, "TOPRIGHT", -6, -math.floor(HEADER_H / 2))
    frame.closeBtn = closeBtn

    local minBtn = CreateHeaderIconButton(frame, 18, "_", "FARM_DETAIL_TIP_MINIMIZE", pal.accentBright, function()
        FarmDetailWindow:MinimizeToMainPanel()
    end)
    minBtn:SetPoint("RIGHT", closeBtn, "LEFT", -2, 0)
    frame.minBtn = minBtn

    local lockBtn = CreateHeaderIconButton(frame, 18, "U", "FARM_DETAIL_TIP_LOCK", { 0.75, 0.80, 0.85 }, function()
        local c = ns.DB:GetFarmDetailConfig()
        c.locked = not c.locked
        FarmDetailWindow:Refresh()
    end)
    lockBtn:SetPoint("RIGHT", minBtn, "LEFT", -2, 0)
    frame.lockBtn = lockBtn

    local timerText = frame:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(timerText, 1.00, 0.84, 0.30, 12)
    Theme:SetSingleLine(timerText)
    timerText:SetPoint("RIGHT", lockBtn, "LEFT", -6, 0)
    timerText:SetText("00:00")
    frame.timerText = timerText

    local titleText = frame:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(titleText, pal.accentBright[1], pal.accentBright[2], pal.accentBright[3], 12)
    Theme:SetSingleLine(titleText)
    titleText:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    titleText:SetPoint("RIGHT", timerText, "LEFT", -6, 0)
    titleText:SetJustifyH("LEFT")
    frame.titleText = titleText

    local headerDiv = Theme:CreateSolidTexture(frame, "ARTWORK", pal.accent[1], pal.accent[2], pal.accent[3], 0.30)
    headerDiv:SetHeight(1)
    headerDiv:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD_X, -HEADER_H)
    headerDiv:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -PAD_X, -HEADER_H)

    -- =========================================================================
    -- Status Bar
    -- =========================================================================
    local statusText = frame:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(statusText, 0.72, 0.78, 0.84, 10)
    Theme:SetSingleLine(statusText)
    statusText:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD_X, -(HEADER_H + 4))
    statusText:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -PAD_X, -(HEADER_H + 4))
    statusText:SetJustifyH("LEFT")
    frame.statusText = statusText

    -- =========================================================================
    -- Metrics Grid (XP row dynamically hidden at max level)
    -- =========================================================================
    local metricsBox = CreateFrame("Frame", nil, frame)
    metricsBox:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD_X, -(HEADER_H + STATUS_H + 4))
    metricsBox:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -PAD_X, -(HEADER_H + STATUS_H + 4))
    metricsBox:SetHeight(METRIC_ROW_H * 3)
    frame.metricsBox = metricsBox

    frame.cellXP = CreateMetricCell(metricsBox)
    frame.cellXPH = CreateMetricCell(metricsBox)
    frame.cellGold = CreateMetricCell(metricsBox)
    frame.cellGPH = CreateMetricCell(metricsBox)
    frame.cellMobs = CreateMetricCell(metricsBox)
    frame.cellLootCount = CreateMetricCell(metricsBox)

    -- =========================================================================
    -- Loot Section
    -- =========================================================================
    local lootHeader = CreateFrame("Frame", nil, frame)
    lootHeader:SetHeight(SECTION_HEADER_H)
    frame.lootHeader = lootHeader

    local lootDiv = Theme:CreateSolidTexture(lootHeader, "ARTWORK", pal.accent[1], pal.accent[2], pal.accent[3], 0.25)
    lootDiv:SetHeight(1)
    lootDiv:SetPoint("TOPLEFT", lootHeader, "TOPLEFT", 0, 0)
    lootDiv:SetPoint("TOPRIGHT", lootHeader, "TOPRIGHT", 0, 0)

    local lootTitle = lootHeader:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(lootTitle, pal.accentBright[1], pal.accentBright[2], pal.accentBright[3], 10)
    Theme:SetSingleLine(lootTitle)
    lootTitle:SetPoint("LEFT", lootHeader, "LEFT", 0, -2)
    frame.lootTitle = lootTitle

    local priceToggleBtn = CreateFrame("Button", nil, lootHeader)
    priceToggleBtn:SetSize(64, 15)
    priceToggleBtn:SetPoint("RIGHT", lootHeader, "RIGHT", 0, -2)
    priceToggleBtn:RegisterForClicks("LeftButtonUp")
    local ptBg = Theme:CreateSolidTexture(priceToggleBtn, "BACKGROUND", pal.accent[1], pal.accent[2], pal.accent[3], 0.16)
    ptBg:SetAllPoints(priceToggleBtn)
    local ptTxt = priceToggleBtn:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(ptTxt, 1.00, 0.84, 0.30, 9)
    Theme:SetSingleLine(ptTxt)
    ptTxt:SetPoint("CENTER", priceToggleBtn, "CENTER", 0, 0)
    priceToggleBtn._text = ptTxt
    priceToggleBtn:SetScript("OnClick", function()
        if ns.FarmSessions then
            ns.FarmSessions:TogglePriceMode()
        end
    end)
    frame.priceToggleBtn = priceToggleBtn

    local lootBox = CreateFrame("Frame", nil, frame)
    lootBox:EnableMouseWheel(true)
    lootBox:SetScript("OnMouseWheel", function(_, delta)
        if delta > 0 then
            FarmDetailWindow.lootScrollOffset = math.max(0, FarmDetailWindow.lootScrollOffset - 1)
        else
            FarmDetailWindow.lootScrollOffset = FarmDetailWindow.lootScrollOffset + 1
        end
        FarmDetailWindow:Refresh()
    end)
    frame.lootBox = lootBox

    local emptyLoot = lootBox:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(emptyLoot, 0.52, 0.56, 0.62, 10)
    emptyLoot:SetPoint("TOPLEFT", lootBox, "TOPLEFT", 2, -4)
    emptyLoot:SetPoint("TOPRIGHT", lootBox, "TOPRIGHT", -2, -4)
    emptyLoot:SetJustifyH("LEFT")
    frame.emptyLoot = emptyLoot

    frame.lootRows = {}
    for i = 1, MAX_LOOT_ROWS do
        local row = CreateFrame("Frame", nil, lootBox)
        row:SetHeight(LOOT_ROW_H)
        row:SetPoint("TOPLEFT", lootBox, "TOPLEFT", 0, -((i - 1) * LOOT_ROW_H))
        row:SetPoint("TOPRIGHT", lootBox, "TOPRIGHT", 0, -((i - 1) * LOOT_ROW_H))
        row:EnableMouse(true)

        local rBg = Theme:CreateSolidTexture(row, "BACKGROUND", 1, 1, 1, (i % 2 == 0) and 0.03 or 0.0)
        rBg:SetAllPoints(row)
        local rHover = Theme:CreateSolidTexture(row, "BACKGROUND", pal.accent[1], pal.accent[2], pal.accent[3], 0.14)
        rHover:SetAllPoints(row)
        rHover:Hide()

        local itemIcon = row:CreateTexture(nil, "ARTWORK")
        itemIcon:SetSize(14, 14)
        itemIcon:SetPoint("LEFT", row, "LEFT", 2, 0)
        itemIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

        local valText = row:CreateFontString(nil, "OVERLAY")
        Theme:ApplyFont(valText, 1.00, 0.84, 0.30, 10)
        Theme:SetSingleLine(valText)
        valText:SetPoint("RIGHT", row, "RIGHT", -2, 0)
        valText:SetJustifyH("RIGHT")

        local qtyText = row:CreateFontString(nil, "OVERLAY")
        Theme:ApplyFont(qtyText, 0.72, 0.76, 0.80, 10)
        Theme:SetSingleLine(qtyText)
        qtyText:SetPoint("RIGHT", valText, "LEFT", -6, 0)
        qtyText:SetJustifyH("RIGHT")

        local nameText = row:CreateFontString(nil, "OVERLAY")
        Theme:ApplyFont(nameText, 0.95, 0.95, 0.95, 10)
        Theme:SetSingleLine(nameText)
        nameText:SetPoint("LEFT", itemIcon, "RIGHT", 5, 0)
        nameText:SetPoint("RIGHT", qtyText, "LEFT", -6, 0)
        nameText:SetJustifyH("LEFT")

        row.icon = itemIcon
        row.nameText = nameText
        row.qtyText = qtyText
        row.valText = valText
        row.itemLink = nil

        row:SetScript("OnEnter", function(self)
            rHover:Show()
            if self.itemLink and GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_LEFT")
                pcall(GameTooltip.SetHyperlink, GameTooltip, self.itemLink)
                GameTooltip:Show()
            end
        end)
        row:SetScript("OnLeave", function()
            rHover:Hide()
            if GameTooltip then
                GameTooltip:Hide()
            end
        end)

        row:Hide()
        frame.lootRows[i] = row
    end

    -- =========================================================================
    -- Footer Action Buttons
    -- =========================================================================
    local footer = CreateFrame("Frame", nil, frame)
    footer:SetHeight(FOOTER_H)
    footer:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", PAD_X, 6)
    footer:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -PAD_X, 6)
    frame.footer = footer

    local footerDiv = Theme:CreateSolidTexture(footer, "ARTWORK", pal.accent[1], pal.accent[2], pal.accent[3], 0.25)
    footerDiv:SetHeight(1)
    footerDiv:SetPoint("TOPLEFT", footer, "TOPLEFT", 0, 2)
    footerDiv:SetPoint("TOPRIGHT", footer, "TOPRIGHT", 0, 2)

    local primaryBtn = CreateActionButton(footer, 138, 22, Theme.COLORS.ACCENT_GREEN, function()
        FarmDetailWindow:OnPrimaryAction()
    end)
    primaryBtn:SetPoint("LEFT", footer, "LEFT", 0, -2)
    frame.primaryBtn = primaryBtn

    local secondaryBtn = CreateActionButton(footer, 138, 22, Theme.COLORS.GOLD_YELLOW, function()
        FarmDetailWindow:OnSecondaryAction()
    end)
    secondaryBtn:SetPoint("RIGHT", footer, "RIGHT", 0, -2)
    frame.secondaryBtn = secondaryBtn

    FarmDetailWindow.frame = frame
    return frame
end

function FarmDetailWindow:GetCurrentContext()
    if self.pendingDungeon then
        return "pending", nil, self.pendingDungeon
    end
    if not ns.FarmSessions then
        return "empty", nil, nil
    end
    local run = nil
    if self.viewingRunId then
        run = ns.FarmSessions:FindRunById(self.viewingRunId)
    end
    if not run then
        run = ns.FarmSessions:GetActiveRun()
        if run then
            self.viewingRunId = run.id
        end
    end
    if not run then
        return "empty", nil, nil
    end
    local state, activeRun = ns.FarmSessions:GetActiveState()
    if activeRun and activeRun.id == run.id then
        if state == "running" then
            return "running", run, nil
        elseif state == "paused" then
            return "paused", run, nil
        end
    end
    return "finished", run, nil
end

function FarmDetailWindow:OnPrimaryAction()
    local mode, run, pending = self:GetCurrentContext()
    if mode == "pending" and pending then
        local hasActive, activeRun = ns.FarmSessions:HasActiveOrPausedRun()
        if hasActive and activeRun then
            EnsureOverwritePopup()
            StaticPopupDialogs[OVERWRITE_POPUP_KEY].text = string.format(
                ns.L["FARM_DUNGEON_OVERWRITE_CONFIRM_FMT"] or "Starting '%s' will finish your current active farm session ('%s'). Continue?",
                pending.name or "",
                activeRun.name or ""
            )
            StaticPopup_Show(OVERWRITE_POPUP_KEY, nil, nil, { pending = pending })
        else
            StartPendingDungeonNow(pending)
        end
    elseif mode == "running" and run then
        ns.FarmSessions:PauseActive()
    elseif mode == "paused" and run then
        ns.FarmSessions:ResumeRun(run.id)
    elseif mode == "finished" and run then
        local hasActive, activeRun = ns.FarmSessions:HasActiveOrPausedRun()
        if hasActive and activeRun and activeRun.id ~= run.id then
            ns.FarmSessions:ResumeRun(run.id)
        else
            ns.FarmSessions:ResumeRun(run.id)
        end
        self.viewingRunId = run.id
        self:Refresh()
    end
end

function FarmDetailWindow:OnSecondaryAction()
    local mode, run = self:GetCurrentContext()
    if mode == "pending" then
        self.pendingDungeon = nil
        if self.frame then
            self.frame:Hide()
        end
    elseif (mode == "running" or mode == "paused") and run then
        ns.FarmSessions:FinishRun(run.id)
        self.viewingRunId = run.id
        self:Refresh()
    elseif mode == "finished" then
        if ns.FarmWindow then
            ns.FarmWindow:Open()
        end
    end
end

function FarmDetailWindow:OpenPendingDungeon(instanceName, instanceID)
    local frame = EnsureFrame()
    if not frame then
        return
    end
    self.pendingDungeon = {
        name = instanceName,
        zone = instanceName,
        instanceID = instanceID,
    }
    self.viewingRunId = nil
    self.lootScrollOffset = 0
    frame:Show()
    frame:Raise()
    self:Refresh()
end

function FarmDetailWindow:OpenRun(runId)
    local frame = EnsureFrame()
    if not frame then
        return
    end
    self.pendingDungeon = nil
    self.viewingRunId = runId
    self.lootScrollOffset = 0
    frame:Show()
    frame:Raise()
    self:Refresh()
end

function FarmDetailWindow:MinimizeToMainPanel()
    if self.pendingDungeon then
        return
    end
    if self.frame then
        self.frame:Hide()
    end
    -- Ensure the main tracker (and its docked compact farm bar) is visible
    if ns.StackManager then
        if ns.StackManager.Show and ns.DB and ns.DB.GetWindowConfig and not ns.DB:GetWindowConfig().shown then
            ns.StackManager:Show()
        end
        if ns.StackManager.RefreshFarmStatusBar then
            ns.StackManager:RefreshFarmStatusBar()
        end
    end
end

function FarmDetailWindow:Close()
    if self.pendingDungeon then
        self.pendingDungeon = nil
    end
    if self.frame then
        self.frame:Hide()
    end
end

function FarmDetailWindow:IsShown()
    return self.frame ~= nil and self.frame:IsShown()
end

function FarmDetailWindow:RefreshLabels()
    if self:IsShown() then
        self:Refresh()
    end
end

function FarmDetailWindow:Refresh()
    local frame = self.frame
    if not frame or not frame:IsShown() then
        return
    end

    local L = ns.L
    local mode, run, pending = self:GetCurrentContext()
    local cfg = ns.DB:GetFarmDetailConfig()

    frame.lockBtn._label:SetText(cfg.locked and "L" or "U")
    frame.lockBtn._label:SetTextColor(cfg.locked and 1.0 or 0.72, cfg.locked and 0.78 or 0.78, cfg.locked and 0.30 or 0.85)

    local priceMode = (ns.FarmSessions and ns.FarmSessions:GetPriceMode()) or "auto"
    frame.priceToggleBtn._text:SetText(priceMode == "vendor" and L["FARM_PRICE_VENDOR_SHORT"] or L["FARM_PRICE_AH_SHORT"])

    if mode == "empty" then
        frame:Hide()
        return
    end

    local isPending = (mode == "pending")
    local hideXP = IsRunMaxLevel(run, isPending)

    -- Header & Status
    if frame.minBtn and frame.lockBtn and frame.closeBtn then
        frame.lockBtn:ClearAllPoints()
        if isPending then
            frame.minBtn:Hide()
            frame.lockBtn:SetPoint("RIGHT", frame.closeBtn, "LEFT", -2, 0)
        else
            frame.minBtn:Show()
            frame.lockBtn:SetPoint("RIGHT", frame.minBtn, "LEFT", -2, 0)
        end
    end

    if isPending then
        frame.titleText:SetText(pending.name or L["FARM_DUNGEON_DEFAULT_NAME"])
        frame.timerText:SetText("00:00")
        frame.statusText:SetText(L["FARM_DETAIL_STATUS_READY"])
        frame.statusText:SetTextColor(1.00, 0.82, 0.30)
    else
        frame.titleText:SetText(run.name or run.zone or L["FARM_UNKNOWN_ZONE"])
        local elapsed = ns.FarmSessions:GetRunElapsed(run)
        frame.timerText:SetText(Format.Duration(elapsed))
        if mode == "running" then
            frame.statusText:SetText(string.format(L["FARM_DETAIL_STATUS_RUNNING_FMT"], run.zone or ""))
            frame.statusText:SetTextColor(0.35, 0.92, 0.50)
        elseif mode == "paused" then
            frame.statusText:SetText(string.format(L["FARM_DETAIL_STATUS_PAUSED_FMT"], run.zone or ""))
            frame.statusText:SetTextColor(1.00, 0.78, 0.25)
        else
            local dateStr = (run.updatedAt and run.updatedAt > 0 and type(date) == "function") and date("%Y-%m-%d", run.updatedAt) or "--"
            frame.statusText:SetText(string.format(L["FARM_DETAIL_STATUS_SAVED_FMT"], run.character or "", dateStr))
            frame.statusText:SetTextColor(0.55, 0.82, 1.00)
        end
    end

    -- Metrics Layout (2 columns; omit XP row if max level)
    local halfW = math.floor((frame:GetWidth() - (PAD_X * 2) - 8) / 2)
    local rowIndex = 0

    local function PlacePair(leftCell, rightCell)
        local yOff = -(rowIndex * METRIC_ROW_H)
        leftCell:ClearAllPoints()
        leftCell:SetSize(halfW, METRIC_ROW_H)
        leftCell:SetPoint("TOPLEFT", frame.metricsBox, "TOPLEFT", 0, yOff)
        leftCell:Show()

        rightCell:ClearAllPoints()
        rightCell:SetSize(halfW, METRIC_ROW_H)
        rightCell:SetPoint("TOPRIGHT", frame.metricsBox, "TOPRIGHT", 0, yOff)
        rightCell:Show()
        rowIndex = rowIndex + 1
    end

    local xpGained = (run and run.xpGained) or 0
    local xph, gph = 0, 0
    local goldTotal = 0
    local mobsKilled = (run and run.mobsKilled) or 0
    local lootCount = (run and run.lootCount) or 0
    if run and ns.FarmSessions then
        xph, gph = ns.FarmSessions:GetRunRates(run, priceMode)
        goldTotal = ns.FarmSessions:GetRunGoldTotal(run, priceMode)
    end

    if hideXP then
        frame.cellXP:Hide()
        frame.cellXPH:Hide()
    else
        frame.cellXP.label:SetText(L["FARM_DETAIL_METRIC_XP"])
        frame.cellXP.value:SetText(Format.Number(xpGained))
        frame.cellXP.value:SetTextColor(0.42, 0.95, 0.55)

        frame.cellXPH.label:SetText(L["FARM_DETAIL_METRIC_XPH"])
        frame.cellXPH.value:SetText(Format.Number(math.floor(xph + 0.5)) .. "/h")
        frame.cellXPH.value:SetTextColor(0.70, 0.96, 0.78)
        PlacePair(frame.cellXP, frame.cellXPH)
    end

    frame.cellGold.label:SetText(L["FARM_DETAIL_METRIC_GOLD"])
    frame.cellGold.value:SetText(Format.Money(goldTotal))
    frame.cellGold.value:SetTextColor(1.00, 0.84, 0.30)

    frame.cellGPH.label:SetText(L["FARM_DETAIL_METRIC_GPH"])
    frame.cellGPH.value:SetText(Format.Money(math.floor(gph + 0.5)) .. "/h")
    frame.cellGPH.value:SetTextColor(1.00, 0.90, 0.52)
    PlacePair(frame.cellGold, frame.cellGPH)

    frame.cellMobs.label:SetText(L["FARM_DETAIL_METRIC_MOBS"])
    frame.cellMobs.value:SetText(Format.Number(mobsKilled))
    frame.cellMobs.value:SetTextColor(0.92, 0.72, 0.45)

    frame.cellLootCount.label:SetText(L["FARM_DETAIL_METRIC_ITEMS"])
    frame.cellLootCount.value:SetText(Format.Number(lootCount))
    frame.cellLootCount.value:SetTextColor(0.75, 0.85, 0.98)
    PlacePair(frame.cellMobs, frame.cellLootCount)

    local metricsH = rowIndex * METRIC_ROW_H
    frame.metricsBox:SetHeight(metricsH)

    -- Loot Items List
    local sortedLoot = {}
    if run and type(run.lootItems) == "table" then
        for _, item in pairs(run.lootItems) do
            table.insert(sortedLoot, item)
        end
        table.sort(sortedLoot, function(a, b)
            local va = (priceMode == "vendor") and (a.totalVendor or 0) or (a.totalAh or 0)
            local vb = (priceMode == "vendor") and (b.totalVendor or 0) or (b.totalAh or 0)
            if va == vb then
                return (a.name or "") < (b.name or "")
            end
            return va > vb
        end)
    end

    local lootTop = -(HEADER_H + STATUS_H + 6 + metricsH + 4)
    frame.lootHeader:ClearAllPoints()
    frame.lootHeader:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD_X, lootTop)
    frame.lootHeader:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -PAD_X, lootTop)
    frame.lootTitle:SetText(string.format("%s (%d)", L["FARM_DETAIL_SECTION_LOOT"], #sortedLoot))

    local visibleRows = math.max(1, math.min(MAX_LOOT_ROWS, #sortedLoot))
    local lootBoxH = (#sortedLoot == 0) and 26 or (visibleRows * LOOT_ROW_H + 4)

    frame.lootBox:ClearAllPoints()
    frame.lootBox:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD_X, lootTop - SECTION_HEADER_H)
    frame.lootBox:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -PAD_X, lootTop - SECTION_HEADER_H)
    frame.lootBox:SetHeight(lootBoxH)

    local maxScroll = math.max(0, #sortedLoot - MAX_LOOT_ROWS)
    if self.lootScrollOffset > maxScroll then
        self.lootScrollOffset = maxScroll
    end

    if #sortedLoot == 0 then
        frame.emptyLoot:SetText(L["FARM_DETAIL_NO_LOOT"])
        frame.emptyLoot:Show()
        for i = 1, MAX_LOOT_ROWS do
            frame.lootRows[i]:Hide()
        end
    else
        frame.emptyLoot:Hide()
        for i = 1, MAX_LOOT_ROWS do
            local row = frame.lootRows[i]
            local item = sortedLoot[i + self.lootScrollOffset]
            if item then
                local qCol = QUALITY_COLORS[item.quality or 1] or QUALITY_COLORS[1]
                row.icon:SetTexture(item.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
                row.nameText:SetText(item.name or "Item")
                row.nameText:SetTextColor(qCol[1], qCol[2], qCol[3])
                row.qtyText:SetText("x" .. tostring(item.qty or 1))
                local valCopper = (priceMode == "vendor") and (item.totalVendor or 0) or (item.totalAh or 0)
                row.valText:SetText(Format.Money(valCopper))
                row.itemLink = item.itemLink
                row:Show()
            else
                row.itemLink = nil
                row:Hide()
            end
        end
    end

    -- Footer Buttons
    local btnW = math.floor((frame:GetWidth() - (PAD_X * 2) - 8) / 2)
    frame.primaryBtn:SetWidth(btnW)
    frame.secondaryBtn:SetWidth(btnW)

    if mode == "pending" then
        frame.primaryBtn:SetAccent(Theme.COLORS.ACCENT_GREEN)
        frame.primaryBtn._text:SetText(L["FARM_DETAIL_BTN_PLAY"])
        frame.secondaryBtn:SetAccent({ 0.85, 0.45, 0.45 })
        frame.secondaryBtn._text:SetText(L["FARM_DETAIL_BTN_DISCARD"])
    elseif mode == "running" then
        frame.primaryBtn:SetAccent(Theme.COLORS.GOLD_YELLOW)
        frame.primaryBtn._text:SetText(L["FARM_BTN_PAUSE"])
        frame.secondaryBtn:SetAccent(Theme.COLORS.ACCENT_GREEN)
        frame.secondaryBtn._text:SetText(L["FARM_DETAIL_BTN_FINISH_SAVE"])
    elseif mode == "paused" then
        frame.primaryBtn:SetAccent(Theme.COLORS.ACCENT_GREEN)
        frame.primaryBtn._text:SetText(L["FARM_BTN_RESUME"])
        frame.secondaryBtn:SetAccent(Theme.COLORS.GOLD_YELLOW)
        frame.secondaryBtn._text:SetText(L["FARM_DETAIL_BTN_FINISH_SAVE"])
    else
        frame.primaryBtn:SetAccent(Theme.COLORS.ACCENT_GREEN)
        frame.primaryBtn._text:SetText(L["FARM_BTN_RESUME"])
        frame.secondaryBtn:SetAccent(Theme.COLORS.HEADER_BLUE)
        frame.secondaryBtn._text:SetText(L["FARM_DETAIL_BTN_ALL_FARMS"])
    end

    -- Auto-fit total frame height
    local totalH = HEADER_H + STATUS_H + 10 + metricsH + SECTION_HEADER_H + lootBoxH + FOOTER_H + 14
    frame:SetHeight(totalH)
end
