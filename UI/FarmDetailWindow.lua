local _, ns = ...

local Theme = ns.Theme
local Format = ns.Format
local Compat = ns.Compat

local function Readable(val)
    if Compat and Compat.Readable then
        return Compat.Readable(val)
    end
    if val == nil or (type(issecretvalue) == "function" and issecretvalue(val) == true) then
        return nil
    end
    return val
end

local FarmDetailWindow = {
    frame = nil,
    viewingRunId = nil,
    pendingDungeon = nil,
    lootScrollOffset = 0,
}
ns.FarmDetailWindow = FarmDetailWindow

local OVERWRITE_POPUP_KEY = "XPTRACKERFOREVER_DUNGEON_OVERWRITE_FARM"

local HEADER_H = 26
local STATUS_H = 17
local METRIC_ROW_H = 29
local SECTION_HEADER_H = 20
local LOOT_ROW_H = 19
local DEFAULT_MAX_LOOT_ROWS = 6
local MAX_LOOT_ROWS_POOL = 20
local FOOTER_H = 28
local FOOTER_BOTTOM_PAD = 12
local PAD_X = 8

local DEFAULT_WIDTH = 250
local MIN_WIDTH = 220
local MAX_WIDTH = 440
local MIN_HEIGHT = 210
local MAX_HEIGHT = 560

local QUALITY_COLORS = {
    [0] = { 0.62, 0.62, 0.62 },
    [1] = { 1.00, 1.00, 1.00 },
    [2] = { 0.12, 1.00, 0.00 },
    [3] = { 0.00, 0.44, 0.87 },
    [4] = { 0.64, 0.21, 0.93 },
    [5] = { 1.00, 0.50, 0.00 },
}

local MAX_DISPLAY_METRICS = 6

local METRIC_DEFS = {
    {
        key = "xp",
        labelKey = "FARM_DETAIL_METRIC_XP",
        color = { 0.42, 0.95, 0.55 },
        format = function(ctx) return Format.Number(ctx.xpGained) end,
    },
    {
        key = "xph",
        labelKey = "FARM_DETAIL_METRIC_XPH",
        color = { 0.70, 0.96, 0.78 },
        format = function(ctx) return Format.Number(math.floor(ctx.xph + 0.5)) .. "/h" end,
    },
    {
        key = "goldTotal",
        labelKey = "FARM_DETAIL_METRIC_GOLD",
        color = { 1.00, 0.84, 0.30 },
        format = function(ctx) return Format.Money(ctx.goldTotal) end,
    },
    {
        key = "gph",
        labelKey = "FARM_DETAIL_METRIC_GPH",
        color = { 1.00, 0.90, 0.52 },
        format = function(ctx) return Format.Money(math.floor(ctx.gph + 0.5)) .. "/h" end,
    },
    {
        key = "liquidGold",
        labelKey = "FARM_DETAIL_METRIC_LIQUID",
        color = { 0.98, 0.82, 0.25 },
        format = function(ctx) return Format.Money(ctx.liquidEarned) end,
    },
    {
        key = "lootValue",
        labelKey = "FARM_DETAIL_METRIC_LOOT_VAL",
        color = { 0.92, 0.78, 0.42 },
        format = function(ctx) return Format.Money(ctx.lootActiveCopper) end,
    },
    {
        key = "lootAh",
        labelKey = "FARM_DETAIL_METRIC_LOOT_AH",
        color = { 0.55, 0.86, 1.00 },
        format = function(ctx) return Format.Money(ctx.lootAhCopper) end,
    },
    {
        key = "lootVendor",
        labelKey = "FARM_DETAIL_METRIC_LOOT_VENDOR",
        color = { 0.90, 0.85, 0.72 },
        format = function(ctx) return Format.Money(ctx.lootVendorCopper) end,
    },
    {
        key = "mobs",
        labelKey = "FARM_DETAIL_METRIC_MOBS",
        color = { 0.92, 0.72, 0.45 },
        format = function(ctx) return Format.Number(ctx.mobsKilled) end,
    },
    {
        key = "mobsPerHour",
        labelKey = "FARM_DETAIL_METRIC_KPH",
        color = { 0.95, 0.65, 0.42 },
        format = function(ctx) return Format.Number(math.floor(ctx.mobsPerHour + 0.5)) .. "/h" end,
    },
    {
        key = "goldPerMob",
        labelKey = "FARM_DETAIL_METRIC_GPM",
        color = { 1.00, 0.86, 0.45 },
        format = function(ctx) return Format.Money(math.floor(ctx.goldPerMob + 0.5)) end,
    },
    {
        key = "xpPerMob",
        labelKey = "FARM_DETAIL_METRIC_XPM",
        color = { 0.55, 0.95, 0.68 },
        format = function(ctx) return Format.Number(math.floor(ctx.xpPerMob + 0.5)) end,
    },
    {
        key = "items",
        labelKey = "FARM_DETAIL_METRIC_ITEMS",
        color = { 0.75, 0.85, 0.98 },
        format = function(ctx) return Format.Number(ctx.lootCount) end,
    },
    {
        key = "uniqueItems",
        labelKey = "FARM_DETAIL_METRIC_UNIQUE",
        color = { 0.72, 0.80, 0.96 },
        format = function(ctx) return Format.Number(ctx.uniqueItems) end,
    },
    {
        key = "honor",
        labelKey = "FARM_DETAIL_METRIC_HONOR",
        color = { 1.00, 0.58, 0.60 },
        format = function(ctx) return Format.Number(ctx.honorGained) end,
    },
    {
        key = "hph",
        labelKey = "FARM_DETAIL_METRIC_HPH",
        color = { 1.00, 0.74, 0.74 },
        format = function(ctx) return Format.Number(math.floor(ctx.hph + 0.5)) .. "/h" end,
    },
}

local METRIC_DEFS_BY_KEY = {}
for _, def in ipairs(METRIC_DEFS) do
    METRIC_DEFS_BY_KEY[def.key] = def
end

local function OpenStatsMenu(anchorBtn)
    if not ns.Menu or not anchorBtn then
        return
    end
    local L = ns.L
    local pal = Theme:GetModulePalette("blue")
    local selected = ns.DB:GetFarmDetailMetrics()
    local items = {
        {
            type = "title",
            text = string.format(L["FARM_DETAIL_STATS_MENU_TITLE_FMT"] or "Stats (%d / %d)", #selected, MAX_DISPLAY_METRICS),
        },
    }

    for _, def in ipairs(METRIC_DEFS) do
        local key = def.key
        local label = L[def.labelKey] or key
        table.insert(items, {
            type = "checkbox",
            text = label,
            isChecked = function()
                return ns.DB:IsFarmDetailMetricSelected(key)
            end,
            func = function()
                local ok = ns.DB:ToggleFarmDetailMetric(key)
                if not ok then
                    ns:Print(L["FARM_DETAIL_STATS_MAX_MSG"] or "You can display up to 6 stats. Uncheck one first.")
                    return
                end
                FarmDetailWindow:Refresh()
                OpenStatsMenu(anchorBtn)
            end,
        })
    end

    table.insert(items, { type = "divider" })
    table.insert(items, {
        type = "button",
        text = L["MENU_RESTORE_DEFAULTS"] or "Restore Defaults",
        func = function()
            ns.DB:ResetFarmDetailMetrics()
            FarmDetailWindow:Refresh()
        end,
    })

    ns.Menu:Open(anchorBtn, items, true, pal)
end

local function IsRunMaxLevel(run, isPending)
    local maxLvl = (Compat and Compat.GetMaxPlayerLevel and Compat.GetMaxPlayerLevel()) or 60
    if isPending or not run then
        local curLvl = (type(UnitLevel) == "function" and tonumber(Readable(UnitLevel("player")))) or 1
        return curLvl >= maxLvl
    end
    local runLvl = tonumber(run.levelEnd) or tonumber(run.levelStart) or 1
    if run.status == "running" or run.status == "paused" then
        local curLvl = (type(UnitLevel) == "function" and tonumber(Readable(UnitLevel("player")))) or runLvl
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
    local isBG = pending.isBattleground and true or false
    local run = ns.FarmSessions:CreateAndStart(pending.name, pending.zone, "", not isBG, pending.instanceID, isBG)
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

local function PreserveTopLeftAnchor(frame)
    if not frame then
        return
    end
    local left = frame:GetLeft()
    local top = frame:GetTop()
    local parentTop = UIParent and UIParent:GetTop()
    if left and top and parentTop then
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", left, top - parentTop)
        ns.DB:SaveFarmDetailWindowPosition("TOPLEFT", "TOPLEFT", left, top - parentTop)
    end
end

local function EnsureFrame()
    if FarmDetailWindow.frame then
        return FarmDetailWindow.frame
    end

    local cfg = ns.DB:GetFarmDetailConfig()
    local pal = Theme:GetModulePalette("blue")

    local frame = CreateFrame("Frame", "BananaFarmFarmDetailFrame", UIParent)
    frame:SetSize(math.max(MIN_WIDTH, math.min(MAX_WIDTH, cfg.width or DEFAULT_WIDTH)), cfg.height or 250)
    frame:SetPoint(cfg.point or "CENTER", UIParent, cfg.relativePoint or "CENTER", cfg.xOfs or 280, cfg.yOfs or 80)
    frame:SetFrameStrata("HIGH")
    frame:SetToplevel(true)
    frame:SetMovable(true)
    frame:SetResizable(true)
    if type(frame.SetResizeBounds) == "function" then
        frame:SetResizeBounds(MIN_WIDTH, MIN_HEIGHT, MAX_WIDTH, MAX_HEIGHT)
    elseif type(frame.SetMinResize) == "function" then
        frame:SetMinResize(MIN_WIDTH, MIN_HEIGHT)
        if type(frame.SetMaxResize) == "function" then
            frame:SetMaxResize(MAX_WIDTH, MAX_HEIGHT)
        end
    end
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
        PreserveTopLeftAnchor(self)
    end)
    frame:SetScript("OnSizeChanged", function()
        if FarmDetailWindow._isResizing then
            FarmDetailWindow:Refresh()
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

    local minBtn = Theme:CreateMinimizeButton(
        frame,
        function()
            local isMin = ns.DB:GetFarmDetailConfig().minimized == true
            return isMin and (ns.L["FARM_DETAIL_TIP_MAXIMIZE"] or "Maximize Window")
                or (ns.L["FARM_DETAIL_TIP_MINIMIZE"] or "Minimize Window")
        end,
        function()
            FarmDetailWindow:ToggleMinimize()
        end,
        pal.accentBright,
        { 1.0, 1.0, 1.0 }
    )
    minBtn:SetPoint("RIGHT", closeBtn, "LEFT", -2, 0)
    frame.minBtn = minBtn

    local lockBtn = CreateHeaderIconButton(frame, 18, "U", "FARM_DETAIL_TIP_LOCK", { 0.75, 0.80, 0.85 }, function()
        local c = ns.DB:GetFarmDetailConfig()
        c.locked = not c.locked
        FarmDetailWindow:Refresh()
    end)
    lockBtn:SetPoint("RIGHT", minBtn, "LEFT", -2, 0)
    frame.lockBtn = lockBtn

    -- Compact 3-bar stats selector button (opens dropdown to choose up to 6 stats)
    local statsBtn = CreateHeaderIconButton(frame, 18, "", "FARM_DETAIL_TIP_STATS", pal.accentBright, nil)
    statsBtn:SetPoint("RIGHT", lockBtn, "LEFT", -2, 0)
    local barColor = pal.accentBright
    for _, yOff in ipairs({ 3, 0, -3 }) do
        local bar = Theme:CreateSolidTexture(statsBtn, "OVERLAY", barColor[1], barColor[2], barColor[3], 0.90)
        bar:SetSize(10, 1)
        bar:SetPoint("CENTER", statsBtn, "CENTER", 0, yOff)
    end
    statsBtn:SetScript("OnClick", function(self)
        OpenStatsMenu(self)
    end)
    frame.statsBtn = statsBtn

    local timerText = frame:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(timerText, 1.00, 0.84, 0.30, 12)
    Theme:SetSingleLine(timerText)
    timerText:SetPoint("RIGHT", statsBtn, "LEFT", -5, 0)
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
    frame.headerDiv = headerDiv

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

    frame.metricCells = {}
    for i = 1, MAX_DISPLAY_METRICS do
        frame.metricCells[i] = CreateMetricCell(metricsBox)
        frame.metricCells[i]:Hide()
    end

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
    priceToggleBtn:SetSize(58, 16)
    priceToggleBtn:SetPoint("RIGHT", lootHeader, "RIGHT", 0, -2)
    priceToggleBtn:RegisterForClicks("LeftButtonUp")
    Theme:ApplyCardStyle(priceToggleBtn, 0.78, 0.55, pal.accent, pal.cardBg)
    local ptHover = Theme:CreateSolidTexture(priceToggleBtn, "HIGHLIGHT", 1, 1, 1, 0.14)
    ptHover:SetAllPoints(priceToggleBtn)
    local ptTxt = priceToggleBtn:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(ptTxt, 1.00, 0.84, 0.30, 9)
    Theme:SetSingleLine(ptTxt)
    ptTxt:SetPoint("CENTER", priceToggleBtn, "CENTER", 0, 0)
    priceToggleBtn._text = ptTxt
    priceToggleBtn:SetScript("OnEnter", function(self)
        if GameTooltip then
            local pm = (ns.FarmSessions and ns.FarmSessions:GetPriceMode()) or "auto"
            local modeLabel = (pm == "vendor")
                and (ns.L["FARM_PRICE_VENDOR_SHORT"] or "Vendor")
                or (ns.L["FARM_PRICE_AH_SHORT"] or "AH")
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(
                string.format(
                    ns.L["FARM_DETAIL_TIP_PRICE_TOGGLE_FMT"] or "Price Mode: %s\nClick to switch between AH and Vendor prices.",
                    modeLabel
                ),
                1, 0.92, 0.65, 1, true
            )
            GameTooltip:Show()
        end
    end)
    priceToggleBtn:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    priceToggleBtn:SetScript("OnClick", function(self)
        if ns.FarmSessions then
            ns.FarmSessions:TogglePriceMode()
        end
        if GameTooltip and GameTooltip:IsOwned(self) then
            local pm = (ns.FarmSessions and ns.FarmSessions:GetPriceMode()) or "auto"
            local modeLabel = (pm == "vendor")
                and (ns.L["FARM_PRICE_VENDOR_SHORT"] or "Vendor")
                or (ns.L["FARM_PRICE_AH_SHORT"] or "AH")
            GameTooltip:SetText(
                string.format(
                    ns.L["FARM_DETAIL_TIP_PRICE_TOGGLE_FMT"] or "Price Mode: %s\nClick to switch between AH and Vendor prices.",
                    modeLabel
                ),
                1, 0.92, 0.65, 1, true
            )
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
    frame.lootScrollBar = Theme:CreateScrollBar(lootBox, pal.accent, function(newOffset)
        FarmDetailWindow.lootScrollOffset = newOffset
        FarmDetailWindow:Refresh()
    end)

    local emptyLoot = lootBox:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(emptyLoot, 0.52, 0.56, 0.62, 10)
    emptyLoot:SetPoint("TOPLEFT", lootBox, "TOPLEFT", 2, -4)
    emptyLoot:SetPoint("TOPRIGHT", lootBox, "TOPRIGHT", -2, -4)
    emptyLoot:SetJustifyH("LEFT")
    frame.emptyLoot = emptyLoot

    frame.lootRows = {}
    for i = 1, MAX_LOOT_ROWS_POOL do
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
    footer:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", PAD_X, FOOTER_BOTTOM_PAD)
    footer:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -PAD_X, FOOTER_BOTTOM_PAD)
    frame.footer = footer

    local footerDiv = Theme:CreateSolidTexture(footer, "ARTWORK", pal.accent[1], pal.accent[2], pal.accent[3], 0.25)
    footerDiv:SetHeight(1)
    footerDiv:SetPoint("TOPLEFT", footer, "TOPLEFT", 0, 2)
    footerDiv:SetPoint("TOPRIGHT", footer, "TOPRIGHT", 0, 2)

    local primaryBtn = CreateActionButton(footer, 110, 22, Theme.COLORS.ACCENT_GREEN, function()
        FarmDetailWindow:OnPrimaryAction()
    end)
    primaryBtn:SetPoint("LEFT", footer, "LEFT", 0, -2)
    frame.primaryBtn = primaryBtn

    local secondaryBtn = CreateActionButton(footer, 110, 22, Theme.COLORS.GOLD_YELLOW, function()
        FarmDetailWindow:OnSecondaryAction()
    end)
    secondaryBtn:SetPoint("RIGHT", footer, "RIGHT", 0, -2)
    frame.secondaryBtn = secondaryBtn

    -- =========================================================================
    -- Bottom-Right Resize Grip (drag to resize, double-click to reset)
    -- =========================================================================
    local grip = CreateFrame("Button", nil, frame)
    grip:SetSize(14, 14)
    grip:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -2, 2)
    grip:SetFrameLevel(frame:GetFrameLevel() + 6)
    grip:EnableMouse(true)

    local gripColor = pal.accentBright or Theme.COLORS.HEADER_BLUE_TEXT
    local dots = {
        { -2, 2 }, { -6, 2 }, { -10, 2 },
        { -2, 6 }, { -6, 6 },
        { -2, 10 },
    }
    grip.dots = {}
    for _, pos in ipairs(dots) do
        local px = Theme:CreateSolidTexture(grip, "OVERLAY", gripColor[1], gripColor[2], gripColor[3], 0.72)
        px:SetSize(2, 2)
        px:SetPoint("BOTTOMRIGHT", grip, "BOTTOMRIGHT", pos[1], pos[2])
        table.insert(grip.dots, px)
    end

    grip:SetScript("OnEnter", function(self)
        for _, px in ipairs(self.dots) do
            Theme:SetSolidColor(px, 1, 1, 1, 1)
        end
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
            GameTooltip:SetText(ns.L["FARM_TOOLTIP_RESIZE"] or "Drag to resize (double-click to reset)", 0.85, 0.92, 1.00)
            GameTooltip:Show()
        end
    end)
    grip:SetScript("OnLeave", function(self)
        for _, px in ipairs(self.dots) do
            Theme:SetSolidColor(px, gripColor[1], gripColor[2], gripColor[3], 0.72)
        end
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    grip:SetScript("OnMouseDown", function(_, mouseBtn)
        if mouseBtn == "LeftButton" and not ns.DB:GetFarmDetailConfig().locked then
            FarmDetailWindow._isResizing = true
            frame:StartSizing("BOTTOMRIGHT")
        end
    end)
    grip:SetScript("OnMouseUp", function(_, mouseBtn)
        if mouseBtn == "LeftButton" and FarmDetailWindow._isResizing then
            FarmDetailWindow._isResizing = false
            frame:StopMovingOrSizing()
            ns.DB:SaveFarmDetailWindowSize(frame:GetWidth(), frame:GetHeight())
            PreserveTopLeftAnchor(frame)
            FarmDetailWindow:Refresh()
        end
    end)
    grip:SetScript("OnDoubleClick", function(_, mouseBtn)
        if mouseBtn == "LeftButton" and not ns.DB:GetFarmDetailConfig().locked then
            FarmDetailWindow._isResizing = false
            ns.DB:ResetFarmDetailWindowSize()
            frame:SetWidth(DEFAULT_WIDTH)
            FarmDetailWindow:Refresh()
        end
    end)
    frame.resizeGrip = grip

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

function FarmDetailWindow:OpenPendingDungeon(instanceName, instanceID, isBattleground)
    local frame = EnsureFrame()
    if not frame then
        return
    end
    self.pendingDungeon = {
        name = instanceName,
        zone = instanceName,
        instanceID = instanceID,
        isBattleground = isBattleground and true or false,
    }
    self.viewingRunId = nil
    self.lootScrollOffset = 0
    if frame:IsShown() then
        PreserveTopLeftAnchor(frame)
    end
    ns.DB:GetFarmDetailConfig().minimized = false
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
    if frame:IsShown() then
        PreserveTopLeftAnchor(frame)
    end
    ns.DB:GetFarmDetailConfig().minimized = false
    frame:Show()
    frame:Raise()
    self:Refresh()
end

function FarmDetailWindow:SetMinimized(minimized)
    if self.pendingDungeon then
        return
    end
    local cfg = ns.DB:GetFarmDetailConfig()
    local nextState = minimized and true or false
    if cfg.minimized == nextState then
        return
    end
    if self.frame and self.frame:IsShown() then
        PreserveTopLeftAnchor(self.frame)
    end
    cfg.minimized = nextState
    self:Refresh()
end

function FarmDetailWindow:ToggleMinimize()
    if self.pendingDungeon then
        return
    end
    local cfg = ns.DB:GetFarmDetailConfig()
    self:SetMinimized(not (cfg.minimized == true))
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
    if frame.resizeGrip then
        if cfg.locked then
            frame.resizeGrip:Hide()
        else
            frame.resizeGrip:Show()
        end
    end

    local priceMode = (ns.FarmSessions and ns.FarmSessions:GetPriceMode()) or "auto"
    local isVendorMode = (priceMode == "vendor")
    frame.priceToggleBtn._text:SetText(isVendorMode and L["FARM_PRICE_VENDOR_SHORT"] or L["FARM_PRICE_AH_SHORT"])
    local ptPal = Theme:GetModulePalette("blue")
    if isVendorMode then
        Theme:ApplyCardStyle(frame.priceToggleBtn, 0.80, 0.65, Theme.COLORS.GOLD_YELLOW, ptPal.cardBg)
        frame.priceToggleBtn._text:SetTextColor(0.96, 0.84, 0.45)
    else
        Theme:ApplyCardStyle(frame.priceToggleBtn, 0.80, 0.65, ptPal.accent, ptPal.cardBg)
        frame.priceToggleBtn._text:SetTextColor(0.55, 0.86, 1.00)
    end

    if mode == "empty" then
        frame:Hide()
        return
    end

    local isPending = (mode == "pending")
    local isMinimized = (not isPending) and (cfg.minimized == true)
    local hideXP = IsRunMaxLevel(run, isPending)

    -- Header & Status
    if frame.minBtn and frame.lockBtn and frame.closeBtn then
        frame.lockBtn:ClearAllPoints()
        if isPending then
            frame.minBtn:Hide()
            frame.lockBtn:SetPoint("RIGHT", frame.closeBtn, "LEFT", -2, 0)
        else
            frame.minBtn:SetMinimized(isMinimized)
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

    if isMinimized then
        if frame.headerDiv then frame.headerDiv:Hide() end
        frame.statusText:Hide()
        frame.metricsBox:Hide()
        frame.lootHeader:Hide()
        frame.lootBox:Hide()
        frame.footer:Hide()
        if frame.resizeGrip then frame.resizeGrip:Hide() end
        frame:SetHeight(HEADER_H)
        return
    end

    if frame.headerDiv then frame.headerDiv:Show() end
    frame.statusText:Show()
    frame.metricsBox:Show()
    frame.lootHeader:Show()
    frame.lootBox:Show()
    frame.footer:Show()

    -- Metrics Layout (2 columns, user-customizable up to 6 stats)
    local halfW = math.floor((frame:GetWidth() - (PAD_X * 2) - 8) / 2)

    local elapsed = (run and ns.FarmSessions) and ns.FarmSessions:GetRunElapsed(run) or 0
    local hours = elapsed / 3600
    local xpGained = (run and run.xpGained) or 0
    local xph, gph = 0, 0
    local goldTotal = 0
    local liquidEarned = (run and run.liquidEarned) or 0
    local lootAhCopper = (run and run.lootAhCopper) or 0
    local lootVendorCopper = (run and run.lootVendorCopper) or 0
    local lootActiveCopper = isVendorMode and lootVendorCopper or lootAhCopper
    local mobsKilled = (run and run.mobsKilled) or 0
    local lootCount = (run and run.lootCount) or 0
    local uniqueItems = 0
    if run and type(run.lootItems) == "table" then
        for _ in pairs(run.lootItems) do
            uniqueItems = uniqueItems + 1
        end
    end
    if run and ns.FarmSessions then
        xph, gph = ns.FarmSessions:GetRunRates(run, priceMode)
        goldTotal = ns.FarmSessions:GetRunGoldTotal(run, priceMode)
    end

    local ctx = {
        xpGained = xpGained,
        xph = xph,
        goldTotal = goldTotal,
        gph = gph,
        liquidEarned = liquidEarned,
        lootActiveCopper = lootActiveCopper,
        lootAhCopper = lootAhCopper,
        lootVendorCopper = lootVendorCopper,
        mobsKilled = mobsKilled,
        mobsPerHour = (elapsed >= 1) and (mobsKilled / hours) or 0,
        goldPerMob = (mobsKilled > 0) and (goldTotal / mobsKilled) or 0,
        xpPerMob = (mobsKilled > 0) and (xpGained / mobsKilled) or 0,
        lootCount = lootCount,
        uniqueItems = uniqueItems,
        honorGained = (run and run.honorGained) or 0,
        hph = (elapsed >= 1 and run and (run.honorGained or 0) > 0) and ((run.honorGained or 0) / hours) or 0,
    }

    local isBattlegroundRun = (pending and pending.isBattleground == true)
        or (run and (run.isBattleground == true or (run.honorGained or 0) > 0))

    local selectedKeys = ns.DB:GetFarmDetailMetrics()
    local activeDefs = {}
    if isBattlegroundRun and not cfg.metricsCustomized then
        -- In Battlegrounds, show Honor & Honor/h first by default
        local bgDefaults = { "honor", "hph", "goldTotal", "gph", "mobs", "items" }
        for _, key in ipairs(bgDefaults) do
            local def = METRIC_DEFS_BY_KEY[key]
            if def then
                table.insert(activeDefs, def)
            end
        end
    else
        for _, key in ipairs(selectedKeys) do
            local def = METRIC_DEFS_BY_KEY[key]
            if def then
                -- Hide Honor metrics outside Battleground runs, and auto-hide default XP metrics at max level
                local skipHonor = (not isBattlegroundRun) and (key == "honor" or key == "hph")
                local skipXP = (not cfg.metricsCustomized and hideXP and (key == "xp" or key == "xph"))
                if not skipHonor and not skipXP then
                    table.insert(activeDefs, def)
                    if #activeDefs >= MAX_DISPLAY_METRICS then
                        break
                    end
                end
            end
        end
    end

    for i = 1, MAX_DISPLAY_METRICS do
        local cell = frame.metricCells[i]
        local def = activeDefs[i]
        if def then
            local col = (i - 1) % 2
            local rIdx = math.floor((i - 1) / 2)
            local yOff = -(rIdx * METRIC_ROW_H)
            cell:ClearAllPoints()
            cell:SetSize(halfW, METRIC_ROW_H)
            if col == 0 then
                cell:SetPoint("TOPLEFT", frame.metricsBox, "TOPLEFT", 0, yOff)
            else
                cell:SetPoint("TOPRIGHT", frame.metricsBox, "TOPRIGHT", 0, yOff)
            end
            cell.label:SetText(L[def.labelKey] or def.key)
            cell.value:SetText(def.format(ctx))
            cell.value:SetTextColor(def.color[1], def.color[2], def.color[3])
            cell:Show()
        else
            cell:Hide()
        end
    end

    local rowIndex = math.ceil(#activeDefs / 2)
    local metricsH = rowIndex * METRIC_ROW_H
    frame.metricsBox:SetHeight(math.max(1, metricsH))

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

    local fixedChromeH = HEADER_H + STATUS_H + 10 + metricsH + SECTION_HEADER_H + FOOTER_H + FOOTER_BOTTOM_PAD + 8
    local useCustomHeight = (self._isResizing or cfg.height ~= nil)
    local visibleRowCap = DEFAULT_MAX_LOOT_ROWS
    local lootBoxH
    if useCustomHeight then
        local currentH = self._isResizing and frame:GetHeight() or cfg.height
        local availLootH = math.max(26, currentH - fixedChromeH)
        visibleRowCap = math.max(1, math.min(MAX_LOOT_ROWS_POOL, math.floor((availLootH - 4) / LOOT_ROW_H)))
        lootBoxH = availLootH
    else
        local visibleRows = math.max(1, math.min(DEFAULT_MAX_LOOT_ROWS, #sortedLoot))
        lootBoxH = (#sortedLoot == 0) and 26 or (visibleRows * LOOT_ROW_H + 4)
    end

    frame.lootBox:ClearAllPoints()
    frame.lootBox:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD_X, lootTop - SECTION_HEADER_H)
    frame.lootBox:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -PAD_X, lootTop - SECTION_HEADER_H)
    frame.lootBox:SetHeight(lootBoxH)

    local maxScroll = math.max(0, #sortedLoot - visibleRowCap)
    if self.lootScrollOffset > maxScroll then
        self.lootScrollOffset = maxScroll
    end
    if frame.lootScrollBar then
        frame.lootScrollBar:Update(self.lootScrollOffset, visibleRowCap, #sortedLoot)
    end
    local rowRightPad = (maxScroll > 0) and -10 or 0

    if #sortedLoot == 0 then
        frame.emptyLoot:SetText(L["FARM_DETAIL_NO_LOOT"])
        frame.emptyLoot:Show()
        for i = 1, MAX_LOOT_ROWS_POOL do
            frame.lootRows[i]:Hide()
        end
    else
        frame.emptyLoot:Hide()
        for i = 1, MAX_LOOT_ROWS_POOL do
            local row = frame.lootRows[i]
            local item = (i <= visibleRowCap) and sortedLoot[i + self.lootScrollOffset] or nil
            if item then
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", frame.lootBox, "TOPLEFT", 0, -((i - 1) * LOOT_ROW_H))
                row:SetPoint("TOPRIGHT", frame.lootBox, "TOPRIGHT", rowRightPad, -((i - 1) * LOOT_ROW_H))
                local qCol = QUALITY_COLORS[item.quality or 1] or QUALITY_COLORS[1]
                row.icon:SetTexture(item.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
                row.nameText:SetText(item.name or "Item")
                row.nameText:SetTextColor(qCol[1], qCol[2], qCol[3])
                row.qtyText:SetText("x" .. tostring(item.qty or 1))
                local valCopper = isVendorMode and (item.totalVendor or 0) or (item.totalAh or 0)
                row.valText:SetText(Format.Money(valCopper))
                if isVendorMode then
                    row.valText:SetTextColor(0.90, 0.85, 0.72)
                else
                    row.valText:SetTextColor(1.00, 0.84, 0.30)
                end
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

    -- Auto-fit total frame height unless user manually resized
    if not useCustomHeight then
        local totalH = fixedChromeH + lootBoxH
        frame:SetHeight(totalH)
    elseif not self._isResizing and cfg.height then
        frame:SetHeight(cfg.height)
    end
end
