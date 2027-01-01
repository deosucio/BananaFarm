local _, ns = ...

local Theme = ns.Theme
local Format = ns.Format

local ProgressWindow = {
    frame = nil,
    activeMainTab = "overview", -- "overview", "economy", "loot", "daily", "dailySummary", or "levels"
    selectedDailyChar = nil, -- nil = current character
    dailyScrollOffset = 0,
    cachedDailyDays = {},
    selectedLevelChar = nil, -- nil = current character
    levelScrollOffset = 0,
    cachedLevelHistory = {},
    linePool = {},
    dotPool = {},
    legendPool = {},
}
ns.ProgressWindow = ProgressWindow

local WINDOW_WIDTH = 772
local WINDOW_HEIGHT = 445
local HEADER_H = 28
local MAIN_TABS_H = 28
local CONTROLS_H = 30
local PLOT_LEFT = 76
local PLOT_RIGHT = 20
local PLOT_TOP = 16
local PLOT_BOTTOM = 30
local LEGEND_H = 24
local FOOTER_H = 22

local LEVEL_ROW_H = 22
local LEVEL_VISIBLE_ROWS = 8

local RANGE_OPTIONS = {
    { days = 7, labelKey = "PROG_RANGE_7D" },
    { days = 14, labelKey = "PROG_RANGE_14D" },
    { days = 30, labelKey = "PROG_RANGE_30D" },
    { days = 0, labelKey = "PROG_RANGE_ALL" },
}

local LEVEL_COLUMNS = {
    { key = "level", labelKey = "LVL_SUM_COL_LEVEL", width = 62, align = "CENTER" },
    { key = "time", labelKey = "LVL_SUM_COL_TIME", width = 64, align = "RIGHT" },
    { key = "xph", labelKey = "LVL_SUM_COL_XPH", width = 66, align = "RIGHT" },
    { key = "kills", labelKey = "LVL_SUM_COL_KILLS", width = 64, align = "RIGHT" },
    { key = "quests", labelKey = "LVL_SUM_COL_QUESTS", width = 60, align = "RIGHT" },
    { key = "looted", labelKey = "LVL_SUM_COL_LOOTED", width = 102, align = "RIGHT" },
    { key = "vendor", labelKey = "LVL_SUM_COL_VENDOR", width = 102, align = "RIGHT" },
    { key = "questGold", labelKey = "LVL_SUM_COL_QUEST_GOLD", width = 102, align = "RIGHT" },
    { key = "total", labelKey = "LVL_SUM_COL_TOTAL", width = 114, align = "RIGHT" },
}

local DAILY_SUMMARY_COLUMNS = {
    { key = "date", labelKey = "DAY_SUM_COL_DATE", width = 88, align = "CENTER" },
    { key = "kills", labelKey = "DAY_SUM_COL_KILLS", width = 56, align = "RIGHT" },
    { key = "pvpKills", labelKey = "DAY_SUM_COL_PVP", width = 46, align = "RIGHT" },
    { key = "deaths", labelKey = "DAY_SUM_COL_DEATHS", width = 54, align = "RIGHT" },
    { key = "looted", labelKey = "LVL_SUM_COL_LOOTED", width = 94, align = "RIGHT" },
    { key = "vendor", labelKey = "LVL_SUM_COL_VENDOR", width = 94, align = "RIGHT" },
    { key = "questGold", labelKey = "LVL_SUM_COL_QUEST_GOLD", width = 92, align = "RIGHT" },
    { key = "auctionGold", labelKey = "DAY_SUM_COL_AH", width = 96, align = "RIGHT" },
    { key = "total", labelKey = "LVL_SUM_COL_TOTAL", width = 110, align = "RIGHT" },
}

local function IsTableColumnVisible(tableKey, colKey)
    if ns.DB and ns.DB.IsProgressColumnVisible then
        return ns.DB:IsProgressColumnVisible(tableKey, colKey)
    end
    return true
end

local function CountVisibleTableColumns(tableKey, columns)
    local count = 0
    for _, col in ipairs(columns) do
        if IsTableColumnVisible(tableKey, col.key) then
            count = count + 1
        end
    end
    return count
end

local function ApplyTableColumnLayout(tableKey, columns, headerFrame, colLabelsByKey, rows)
    if not headerFrame or not colLabelsByKey or not rows then
        return
    end

    local visibleCols = {}
    local totalBaseW = 0
    for _, col in ipairs(columns) do
        if IsTableColumnVisible(tableKey, col.key) then
            table.insert(visibleCols, col)
            totalBaseW = totalBaseW + (col.width or 60)
        else
            local lbl = colLabelsByKey[col.key]
            if lbl then
                lbl:Hide()
            end
            for _, row in ipairs(rows) do
                local cell = row.cells and row.cells[col.key]
                if cell then
                    cell:Hide()
                end
            end
        end
    end

    -- Fallback: ensure at least the first column is visible
    if #visibleCols == 0 and columns[1] then
        table.insert(visibleCols, columns[1])
        totalBaseW = columns[1].width or 60
    end

    local headerW = headerFrame:GetWidth()
    if not headerW or headerW <= 100 then
        headerW = WINDOW_WIDTH - 24
    end
    local availW = math.max(100, headerW - 8)
    local x = 4
    local usedW = 0

    for idx, col in ipairs(visibleCols) do
        local colW
        if idx == #visibleCols then
            colW = math.max(24, availW - usedW)
        else
            colW = math.max(24, math.floor(((col.width or 60) / math.max(1, totalBaseW)) * availW + 0.5))
        end
        usedW = usedW + colW

        local lbl = colLabelsByKey[col.key]
        if lbl then
            lbl:ClearAllPoints()
            lbl:SetPoint("LEFT", headerFrame, "LEFT", x + 2, 0)
            lbl:SetWidth(math.max(12, colW - 4))
            lbl:Show()
        end

        for _, row in ipairs(rows) do
            local cell = row.cells and row.cells[col.key]
            if cell then
                cell:ClearAllPoints()
                cell:SetPoint("LEFT", row, "LEFT", x + 2, 0)
                cell:SetWidth(math.max(12, colW - 4))
                cell:Show()
            end
        end

        x = x + colW
    end
end

local function OpenTableColumnsMenu(anchorFrame, tableKey, columns, themeId, onChanged)
    if not ns.Menu then
        return
    end
    local L = ns.L
    local items = {
        { type = "title", text = L["PROG_COL_MENU_TITLE"] },
    }
    for _, col in ipairs(columns) do
        local colKey = col.key
        table.insert(items, {
            type = "checkbox",
            text = L[col.labelKey] or colKey,
            isChecked = function()
                return IsTableColumnVisible(tableKey, colKey)
            end,
            func = function()
                local visible = IsTableColumnVisible(tableKey, colKey)
                if visible and CountVisibleTableColumns(tableKey, columns) <= 1 then
                    return
                end
                if ns.DB and ns.DB.SetProgressColumnVisible then
                    ns.DB:SetProgressColumnVisible(tableKey, colKey, not visible)
                end
                if type(onChanged) == "function" then
                    onChanged()
                end
            end,
        })
    end
    table.insert(items, { type = "divider" })
    table.insert(items, {
        type = "button",
        text = L["PROG_COL_SHOW_ALL"],
        func = function()
            if ns.DB and ns.DB.ResetProgressTableColumns then
                ns.DB:ResetProgressTableColumns(tableKey)
            end
            if type(onChanged) == "function" then
                onChanged()
            end
        end,
    })
    ns.Menu:Open(anchorFrame, items, false, themeId)
end

local function CreateFlatButton(parent, width, height, accentColor, onClick)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(width, height)
    local accent = accentColor or Theme.COLORS.HEADER_BLUE
    Theme:ApplyCardStyle(btn, 0.85, 0.35, accent, { 0.07, 0.08, 0.09 })

    local hover = Theme:CreateSolidTexture(btn, "HIGHLIGHT", accent[1], accent[2], accent[3], 0.16)
    hover:SetAllPoints(btn)

    local activeBg = Theme:CreateSolidTexture(btn, "BACKGROUND", accent[1], accent[2], accent[3], 0.24)
    activeBg:SetAllPoints(btn)
    activeBg:Hide()
    btn.activeBg = activeBg

    local label = btn:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(label, accent[1], accent[2], accent[3], 12)
    Theme:SetSingleLine(label)
    label:SetPoint("LEFT", btn, "LEFT", 4, 0)
    label:SetPoint("RIGHT", btn, "RIGHT", -4, 0)
    label:SetJustifyH("CENTER")
    btn.label = label
    btn.accentColor = accent

    btn:SetScript("OnClick", function(self, mouseBtn)
        if type(onClick) == "function" then
            onClick(self, mouseBtn)
        end
    end)

    return btn
end

local function SetButtonSelected(btn, isSelected)
    if not btn then
        return
    end
    if isSelected then
        btn.activeBg:Show()
        btn.label:SetTextColor(1, 1, 1)
    else
        btn.activeBg:Hide()
        local c = btn.accentColor or Theme.COLORS.HEADER_BLUE
        btn.label:SetTextColor(c[1], c[2], c[3])
    end
end

local function FormatCompactGold(val)
    val = math.max(0, math.floor((val or 0) + 0.5))
    local gold = val / 10000
    local goldIcon = Format.GetCoinIcon("gold")
    if gold >= 1000 then
        return string.format("%.1fk%s", gold / 1000, goldIcon)
    elseif gold >= 10 then
        return string.format("%.0f%s", gold, goldIcon)
    elseif gold >= 1 then
        return string.format("%.1f%s", gold, goldIcon)
    end
    local silver = math.floor((val % 10000) / 100)
    if silver > 0 then
        return string.format("%d%s", silver, Format.GetCoinIcon("silver"))
    end
    return string.format("%d%s", val % 100, Format.GetCoinIcon("copper"))
end

local function FormatAxisY(metric, val)
    if metric == "level" then
        return string.format("Lv. %.0f", val)
    end
    return FormatCompactGold(val)
end

local function FormatOptionalMoney(val)
    if val == nil then
        return "|cff777777-|r"
    end
    return Format.Money(val)
end

local function ShowPointTooltip(anchor, series, pt)
    if not GameTooltip or not series or not pt then
        return
    end
    local L = ns.L
    local c = series.color or Theme.COLORS.ACCENT_GREEN

    GameTooltip:SetOwner(anchor, "ANCHOR_RIGHT")
    GameTooltip:ClearLines()
    GameTooltip:AddLine(series.charKey or series.name or "--", c[1], c[2], c[3])
    GameTooltip:AddDoubleLine(L["PROG_TT_DATE"], pt.date or "--", 0.72, 0.72, 0.72, 0.95, 0.95, 0.95)

    local pct = 0
    if pt.maxXP and pt.maxXP > 0 then
        pct = (pt.xp / pt.maxXP) * 100
    end
    local lvStr = string.format("Lv. %d (%.1f%%)", pt.level or 1, pct)
    if pt.prevLevelFrac then
        local dLv = (pt.levelFrac or 0) - pt.prevLevelFrac
        if dLv > 0.005 then
            lvStr = lvStr .. string.format("  |cff26f226+%.2f|r", dLv)
        end
    end
    GameTooltip:AddDoubleLine(L["PROG_TT_LEVEL"], lvStr, 0.72, 0.72, 0.72, 0.55, 0.95, 0.45)

    if pt.xpGained and pt.xpGained > 0 then
        GameTooltip:AddDoubleLine(L["PROG_TT_XP_GAINED"], Format.Number(pt.xpGained), 0.72, 0.72, 0.72, 0.78, 0.98, 0.75)
    end

    local goldStr = Format.Money(pt.gold or 0)
    if pt.prevGold ~= nil then
        local dGold = (pt.gold or 0) - pt.prevGold
        if dGold > 0 then
            goldStr = goldStr .. "  |cff26f226(" .. Format.Money(dGold, true) .. ")|r"
        elseif dGold < 0 then
            goldStr = goldStr .. "  |cffff6666(" .. Format.Money(dGold, true) .. ")|r"
        end
    end
    GameTooltip:AddDoubleLine(L["PROG_TT_GOLD"], goldStr, 0.72, 0.72, 0.72, 1.00, 0.88, 0.35)

    GameTooltip:Show()
end

local function ShowLevelEntryTooltip(anchor, entry)
    if not GameTooltip or not entry then
        return
    end
    local L = ns.L
    GameTooltip:SetOwner(anchor, "ANCHOR_RIGHT")
    GameTooltip:ClearLines()
    local titleLine = string.format(L["LVL_SUM_TT_TITLE_FMT"], entry.completedLevel or 0, entry.newLevel or 0)
    if entry.isCurrent then
        titleLine = titleLine .. "  |cff26f226" .. L["LVL_SUM_LIVE_TAG"] .. "|r"
    end
    GameTooltip:AddLine(titleLine, 0.55, 0.95, 0.45)

    if entry.completedAt and entry.completedAt > 0 and type(date) == "function" then
        GameTooltip:AddDoubleLine(L["LVL_SUM_TT_DATE"], date("%Y-%m-%d %H:%M", entry.completedAt), 0.72, 0.72, 0.72, 0.85, 0.85, 0.85)
    end
    GameTooltip:AddDoubleLine(L["LVL_SUM_TT_TIME"], Format.Duration(entry.timePlayed or 0), 0.72, 0.72, 0.72, 1, 1, 1)
    GameTooltip:AddDoubleLine(L["LVL_SUM_TT_XP"], Format.Number(entry.totalXP or 0), 0.72, 0.72, 0.72, 0.95, 0.95, 0.95)
    GameTooltip:AddDoubleLine(L["LVL_SUM_TT_XPH"], Format.Number(entry.xpPerHour or 0), 0.72, 0.72, 0.72, 0.55, 0.95, 0.45)

    GameTooltip:AddLine(" ")
    local killsStr = (entry.mobsKilled ~= nil) and Format.Number(entry.mobsKilled) or "-"
    local questsStr = (entry.questsCompleted ~= nil) and Format.Number(entry.questsCompleted) or "-"
    GameTooltip:AddDoubleLine(L["LVL_SUM_TT_KILLS"], killsStr, 0.72, 0.72, 0.72, 1.00, 0.85, 0.28)
    GameTooltip:AddDoubleLine(L["LVL_SUM_TT_QUESTS"], questsStr, 0.72, 0.72, 0.72, 0.55, 0.95, 0.45)

    GameTooltip:AddLine(" ")
    GameTooltip:AddDoubleLine(L["LVL_SUM_TT_LOOTED"], FormatOptionalMoney(entry.lootedGold), 0.72, 0.72, 0.72, 1, 0.88, 0.35)
    GameTooltip:AddDoubleLine(L["LVL_SUM_TT_VENDOR"], FormatOptionalMoney(entry.vendorGold), 0.72, 0.72, 0.72, 0.90, 0.90, 0.90)
    GameTooltip:AddDoubleLine(L["LVL_SUM_TT_QUEST_GOLD"], FormatOptionalMoney(entry.questGold), 0.72, 0.72, 0.72, 0.75, 0.95, 0.75)
    GameTooltip:AddDoubleLine(L["LVL_SUM_TT_MAIL_GOLD"], FormatOptionalMoney(entry.mailGold), 0.72, 0.72, 0.72, 0.55, 0.85, 1.00)
    if entry.otherGold and entry.otherGold > 0 then
        GameTooltip:AddDoubleLine(L["LVL_SUM_TT_OTHER_GOLD"], Format.Money(entry.otherGold), 0.72, 0.72, 0.72, 0.85, 0.85, 0.85)
    end
    GameTooltip:AddDoubleLine(L["LVL_SUM_TT_TOTAL_GOLD"], FormatOptionalMoney(entry.totalGold), 0.72, 0.72, 0.72, 1.00, 0.92, 0.45)

    GameTooltip:Show()
end

local function ShowDailySummaryTooltip(anchor, entry)
    if not GameTooltip or not entry then
        return
    end
    local L = ns.L
    GameTooltip:SetOwner(anchor, "ANCHOR_RIGHT")
    GameTooltip:ClearLines()

    local titleLine = string.format(L["DAY_SUM_TT_TITLE_FMT"], entry.date or "--")
    if entry.isToday then
        titleLine = titleLine .. "  |cff26f226" .. L["DAY_SUM_TODAY_TAG"] .. "|r"
    end
    GameTooltip:AddLine(titleLine, 1.00, 0.85, 0.28)
    GameTooltip:AddDoubleLine(L["PROG_TT_LEVEL"], "Lv. " .. tostring(entry.level or 1), 0.72, 0.72, 0.72, 0.55, 0.95, 0.45)

    GameTooltip:AddLine(" ")
    local killsStr = (entry.kills ~= nil) and Format.Number(entry.kills) or "-"
    local pvpStr = (entry.pvpKills ~= nil) and Format.Number(entry.pvpKills) or "-"
    local deathsStr = (entry.deaths ~= nil) and Format.Number(entry.deaths) or "-"
    GameTooltip:AddDoubleLine(L["LVL_SUM_TT_KILLS"], killsStr, 0.72, 0.72, 0.72, 1.00, 0.85, 0.28)
    GameTooltip:AddDoubleLine(L["DAY_SUM_TT_PVP_KILLS"], pvpStr, 0.72, 0.72, 0.72, 0.40, 0.80, 1.00)
    GameTooltip:AddDoubleLine(L["DAY_SUM_TT_DEATHS"], deathsStr, 0.72, 0.72, 0.72, 1.00, 0.45, 0.45)

    GameTooltip:AddLine(" ")
    GameTooltip:AddDoubleLine(L["LVL_SUM_TT_LOOTED"], FormatOptionalMoney(entry.lootedGold), 0.72, 0.72, 0.72, 1, 0.88, 0.35)
    GameTooltip:AddDoubleLine(L["LVL_SUM_TT_VENDOR"], FormatOptionalMoney(entry.vendorGold), 0.72, 0.72, 0.72, 0.90, 0.90, 0.90)
    GameTooltip:AddDoubleLine(L["LVL_SUM_TT_QUEST_GOLD"], FormatOptionalMoney(entry.questGold), 0.72, 0.72, 0.72, 0.75, 0.95, 0.75)
    GameTooltip:AddDoubleLine(L["LVL_SUM_TT_MAIL_GOLD"], FormatOptionalMoney(entry.mailGold), 0.72, 0.72, 0.72, 0.55, 0.85, 1.00)
    if entry.otherGold and entry.otherGold > 0 then
        GameTooltip:AddDoubleLine(L["LVL_SUM_TT_OTHER_GOLD"], Format.Money(entry.otherGold), 0.72, 0.72, 0.72, 0.85, 0.85, 0.85)
    end
    GameTooltip:AddDoubleLine(L["LVL_SUM_TT_TOTAL_GOLD"], FormatOptionalMoney(entry.totalGoldEarned), 0.72, 0.72, 0.72, 1.00, 0.92, 0.45)
    GameTooltip:AddDoubleLine(L["DAY_SUM_TT_END_GOLD"], Format.Money(entry.gold or 0), 0.72, 0.72, 0.72, 0.85, 0.85, 0.85)

    GameTooltip:Show()
end

local function AcquireLine(chartArea, idx)
    local line = ProgressWindow.linePool[idx]
    if not line then
        if type(chartArea.CreateLine) == "function" then
            line = chartArea:CreateLine(nil, "ARTWORK")
        else
            return nil
        end
        ProgressWindow.linePool[idx] = line
    end
    return line
end

local function AcquireDot(chartArea, idx)
    local dot = ProgressWindow.dotPool[idx]
    if not dot then
        dot = CreateFrame("Button", nil, chartArea)
        dot:SetSize(9, 9)
        dot:SetFrameLevel(chartArea:GetFrameLevel() + 3)

        local outer = Theme:CreateSolidTexture(dot, "ARTWORK", 1, 1, 1, 1)
        outer:SetAllPoints(dot)
        dot.outer = outer

        local inner = Theme:CreateSolidTexture(dot, "OVERLAY", 0.05, 0.06, 0.07, 0.85)
        inner:SetPoint("TOPLEFT", dot, "TOPLEFT", 2, -2)
        inner:SetPoint("BOTTOMRIGHT", dot, "BOTTOMRIGHT", -2, 2)
        dot.inner = inner

        local hl = Theme:CreateSolidTexture(dot, "HIGHLIGHT", 1, 1, 1, 0.45)
        hl:SetPoint("TOPLEFT", dot, "TOPLEFT", -2, 2)
        hl:SetPoint("BOTTOMRIGHT", dot, "BOTTOMRIGHT", 2, -2)

        local levelLabel = dot:CreateFontString(nil, "OVERLAY")
        Theme:ApplyFont(levelLabel, 0.95, 0.98, 0.92, 10)
        Theme:SetSingleLine(levelLabel)
        levelLabel:SetJustifyH("CENTER")
        levelLabel:Hide()
        dot.levelLabel = levelLabel

        dot:SetScript("OnEnter", function(self)
            if self.seriesData and self.pointData then
                ShowPointTooltip(self, self.seriesData, self.pointData)
            end
        end)
        dot:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)

        ProgressWindow.dotPool[idx] = dot
    end
    return dot
end

local function AcquireLegendItem(legendBar, idx)
    local item = ProgressWindow.legendPool[idx]
    if not item then
        item = CreateFrame("Frame", nil, legendBar)
        item:SetHeight(18)

        local swatch = Theme:CreateSolidTexture(item, "ARTWORK", 1, 1, 1, 1)
        swatch:SetSize(10, 10)
        swatch:SetPoint("LEFT", item, "LEFT", 0, 0)
        item.swatch = swatch

        local text = item:CreateFontString(nil, "OVERLAY")
        Theme:ApplyFont(text, 0.90, 0.90, 0.90, 11)
        Theme:SetSingleLine(text)
        text:SetPoint("LEFT", swatch, "RIGHT", 4, 0)
        item.text = text

        ProgressWindow.legendPool[idx] = item
    end
    return item
end

local function EnsureFrame()
    if ProgressWindow.frame then
        return ProgressWindow.frame
    end

    local frame = CreateFrame("Frame", "BananaFarmProgressFrame", UIParent)
    frame:SetSize(WINDOW_WIDTH, WINDOW_HEIGHT)
    frame:SetPoint("CENTER", UIParent, "CENTER", 20, -10)
    frame:SetFrameStrata("MEDIUM")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:Hide()
    Theme:ApplyCardStyle(frame, 0.92, 0.40, Theme.COLORS.HEADER_BLUE, { 0.04, 0.055, 0.07 })

    if UISpecialFrames then
        table.insert(UISpecialFrames, "BananaFarmProgressFrame")
    end

    frame:SetScript("OnDragStart", function(self)
        self:StartMoving()
    end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
    end)

    -- 1. Header
    local title = frame:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(title, Theme.COLORS.HEADER_BLUE_TEXT[1], Theme.COLORS.HEADER_BLUE_TEXT[2], Theme.COLORS.HEADER_BLUE_TEXT[3], 14)
    Theme:SetSingleLine(title)
    title:SetPoint("LEFT", frame, "TOPLEFT", 12, -math.floor(HEADER_H / 2))
    frame.titleText = title

    local closeBtn = CreateFrame("Button", nil, frame)
    closeBtn:SetSize(20, 20)
    closeBtn:SetPoint("RIGHT", frame, "TOPRIGHT", -6, -math.floor(HEADER_H / 2))
    local closeHover = Theme:CreateSolidTexture(closeBtn, "HIGHLIGHT", 1, 0.35, 0.35, 0.25)
    closeHover:SetAllPoints(closeBtn)
    local closeTxt = closeBtn:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(closeTxt, 0.95, 0.55, 0.55, 13)
    closeTxt:SetPoint("CENTER", closeBtn, "CENTER", 0, 0)
    closeTxt:SetText("X")
    closeBtn:SetScript("OnClick", function()
        frame:Hide()
    end)

    local div1 = Theme:CreateSolidTexture(frame, "ARTWORK", Theme.COLORS.HEADER_BLUE[1], Theme.COLORS.HEADER_BLUE[2], Theme.COLORS.HEADER_BLUE[3], 0.30)
    div1:SetHeight(1)
    div1:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, -HEADER_H)
    div1:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -10, -HEADER_H)

    -- 2. Main Top Tabs: Overview | Economy | Loot & AH | Daily Progress | Daily Summary | Levels
    local mainTabY = -HEADER_H - math.floor(MAIN_TABS_H / 2) - 2
    local tabW = 120
    local tabGap = 5

    local mainTabOverview = CreateFlatButton(frame, tabW, 22, Theme.COLORS.GOLD_YELLOW, function()
        ProgressWindow:SetMainTab("overview")
    end)
    mainTabOverview:SetPoint("LEFT", frame, "TOPLEFT", 12, mainTabY)
    frame.mainTabOverview = mainTabOverview

    local mainTabEconomy = CreateFlatButton(frame, tabW, 22, Theme.COLORS.GOLD_YELLOW, function()
        ProgressWindow:SetMainTab("economy")
    end)
    mainTabEconomy:SetPoint("LEFT", mainTabOverview, "RIGHT", tabGap, 0)
    frame.mainTabEconomy = mainTabEconomy

    local mainTabLoot = CreateFlatButton(frame, tabW, 22, Theme.COLORS.ACCENT_GREEN, function()
        ProgressWindow:SetMainTab("loot")
    end)
    mainTabLoot:SetPoint("LEFT", mainTabEconomy, "RIGHT", tabGap, 0)
    frame.mainTabLoot = mainTabLoot

    local mainTabDaily = CreateFlatButton(frame, tabW, 22, Theme.COLORS.HEADER_BLUE, function()
        ProgressWindow:SetMainTab("daily")
    end)
    mainTabDaily:SetPoint("LEFT", mainTabLoot, "RIGHT", tabGap, 0)
    frame.mainTabDaily = mainTabDaily

    local mainTabDailySum = CreateFlatButton(frame, tabW, 22, Theme.COLORS.HEADER_BLUE, function()
        ProgressWindow:SetMainTab("dailySummary")
    end)
    mainTabDailySum:SetPoint("LEFT", mainTabDaily, "RIGHT", tabGap, 0)
    frame.mainTabDailySum = mainTabDailySum

    local mainTabLevels = CreateFlatButton(frame, tabW, 22, Theme.COLORS.ACCENT_GREEN, function()
        ProgressWindow:SetMainTab("levels")
    end)
    mainTabLevels:SetPoint("LEFT", mainTabDailySum, "RIGHT", tabGap, 0)
    frame.mainTabLevels = mainTabLevels

    local contentTopY = -HEADER_H - MAIN_TABS_H - 4

    -- Hub Pages Host (Overview, Economy, Loot & AH)
    local hubHost = CreateFrame("Frame", nil, frame)
    hubHost:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, contentTopY)
    hubHost:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, FOOTER_H + 2)
    frame.hubHost = hubHost

    if ns.HubPages then
        frame.overviewPage = ns.HubPages:BuildOverviewPage(hubHost)
        frame.overviewPage:Hide()
        frame.economyPage = ns.HubPages:BuildEconomyPage(hubHost)
        frame.economyPage:Hide()
        frame.lootPage = ns.HubPages:BuildLootPage(hubHost)
        frame.lootPage:Hide()
    end

    -- =========================================================================
    -- PAGE 1: DAILY PROGRESS (Existing Multi-Alt Charts)
    -- =========================================================================
    local dailyPage = CreateFrame("Frame", nil, frame)
    dailyPage:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, contentTopY)
    dailyPage:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, FOOTER_H + 2)
    frame.dailyPage = dailyPage

    local ctrlY = -math.floor(CONTROLS_H / 2)

    local levelTabBtn = CreateFlatButton(dailyPage, 88, 22, Theme.COLORS.ACCENT_GREEN, function()
        if ns.DailyProgress then
            ns.DailyProgress:SetMetric("level")
        end
    end)
    levelTabBtn:SetPoint("LEFT", dailyPage, "TOPLEFT", 12, ctrlY)
    frame.levelTabBtn = levelTabBtn

    local goldTabBtn = CreateFlatButton(dailyPage, 80, 22, Theme.COLORS.GOLD_YELLOW, function()
        if ns.DailyProgress then
            ns.DailyProgress:SetMetric("gold")
        end
    end)
    goldTabBtn:SetPoint("LEFT", levelTabBtn, "RIGHT", 6, 0)
    frame.goldTabBtn = goldTabBtn

    local charBtn = CreateFlatButton(dailyPage, 194, 22, Theme.COLORS.HEADER_BLUE, function(btn)
        if not ns.DailyProgress or not ns.Menu then
            return
        end
        local L = ns.L
        local chars = ns.DailyProgress:GetCharacterList()
        local items = {
            {
                type = "radio",
                text = L["PROG_ALL_ALTS"],
                isChecked = function()
                    return ns.DailyProgress:GetSelectedChar() == "ALL"
                end,
                func = function()
                    ns.DailyProgress:SetSelectedChar("ALL")
                end,
            },
        }
        if #chars > 0 then
            table.insert(items, { type = "divider" })
            for _, c in ipairs(chars) do
                local ck = c.charKey
                table.insert(items, {
                    type = "radio",
                    text = string.format("%s (Lv.%d)", c.name, c.lastLevel or 1),
                    isChecked = function()
                        return ns.DailyProgress:GetSelectedChar() == ck
                    end,
                    func = function()
                        ns.DailyProgress:SetSelectedChar(ck)
                    end,
                })
            end
        end
        ns.Menu:Open(btn, items, false)
    end)
    charBtn:SetPoint("LEFT", goldTabBtn, "RIGHT", 12, 0)
    frame.charBtn = charBtn

    frame.rangeButtons = {}
    local prevAnchor = nil
    for i = #RANGE_OPTIONS, 1, -1 do
        local opt = RANGE_OPTIONS[i]
        local days = opt.days
        local rBtn = CreateFlatButton(dailyPage, 42, 22, Theme.COLORS.HEADER_BLUE, function()
            if ns.DailyProgress then
                ns.DailyProgress:SetRange(days)
            end
        end)
        if not prevAnchor then
            rBtn:SetPoint("RIGHT", dailyPage, "TOPRIGHT", -12, ctrlY)
        else
            rBtn:SetPoint("RIGHT", prevAnchor, "LEFT", -4, 0)
        end
        rBtn.days = days
        rBtn.labelKey = opt.labelKey
        frame.rangeButtons[i] = rBtn
        prevAnchor = rBtn
    end

    local chartBox = CreateFrame("Frame", nil, dailyPage)
    chartBox:SetPoint("TOPLEFT", dailyPage, "TOPLEFT", 12, -CONTROLS_H - 4)
    chartBox:SetPoint("BOTTOMRIGHT", dailyPage, "BOTTOMRIGHT", -12, LEGEND_H + 6)
    Theme:ApplyCardStyle(chartBox, 0.72, 0.25, Theme.COLORS.HEADER_BLUE, { 0.03, 0.04, 0.055 })
    frame.chartBox = chartBox

    local plotArea = CreateFrame("Frame", nil, chartBox)
    plotArea:SetPoint("TOPLEFT", chartBox, "TOPLEFT", PLOT_LEFT, -PLOT_TOP)
    plotArea:SetPoint("BOTTOMRIGHT", chartBox, "BOTTOMRIGHT", -PLOT_RIGHT, PLOT_BOTTOM)
    frame.plotArea = plotArea

    local yAxisLine = Theme:CreateSolidTexture(plotArea, "BORDER", 0.45, 0.55, 0.65, 0.50)
    yAxisLine:SetWidth(1)
    yAxisLine:SetPoint("TOPLEFT", plotArea, "TOPLEFT", 0, 0)
    yAxisLine:SetPoint("BOTTOMLEFT", plotArea, "BOTTOMLEFT", 0, 0)

    local xAxisLine = Theme:CreateSolidTexture(plotArea, "BORDER", 0.45, 0.55, 0.65, 0.50)
    xAxisLine:SetHeight(1)
    xAxisLine:SetPoint("BOTTOMLEFT", plotArea, "BOTTOMLEFT", 0, 0)
    xAxisLine:SetPoint("BOTTOMRIGHT", plotArea, "BOTTOMRIGHT", 0, 0)

    frame.yGridLines = {}
    frame.yLabels = {}
    for i = 0, 4 do
        local frac = i / 4
        local grid = Theme:CreateSolidTexture(plotArea, "BACKGROUND", 0.40, 0.50, 0.60, 0.16)
        grid:SetHeight(1)
        frame.yGridLines[i] = grid

        local lbl = chartBox:CreateFontString(nil, "OVERLAY")
        Theme:ApplyFont(lbl, 0.70, 0.75, 0.80, 11)
        Theme:SetSingleLine(lbl)
        lbl:SetWidth(PLOT_LEFT - 10)
        lbl:SetJustifyH("RIGHT")
        frame.yLabels[i] = lbl
        lbl.frac = frac
    end

    frame.xLabels = {}
    for i = 0, 5 do
        local lbl = chartBox:CreateFontString(nil, "OVERLAY")
        Theme:ApplyFont(lbl, 0.70, 0.75, 0.80, 11)
        Theme:SetSingleLine(lbl)
        lbl:SetJustifyH("CENTER")
        frame.xLabels[i] = lbl
    end

    local emptyText = chartBox:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(emptyText, 0.65, 0.65, 0.65, 13)
    emptyText:SetPoint("CENTER", plotArea, "CENTER", 0, 0)
    emptyText:SetJustifyH("CENTER")
    frame.emptyText = emptyText

    local legendBar = CreateFrame("Frame", nil, dailyPage)
    legendBar:SetHeight(LEGEND_H)
    legendBar:SetPoint("BOTTOMLEFT", dailyPage, "BOTTOMLEFT", 14, 2)
    legendBar:SetPoint("BOTTOMRIGHT", dailyPage, "BOTTOMRIGHT", -14, 2)
    frame.legendBar = legendBar

    -- =========================================================================
    -- PAGE 2: DAILY SUMMARY (Single-Character Filter + Today Card + Daily Table)
    -- =========================================================================
    local dailySumPage = CreateFrame("Frame", nil, frame)
    dailySumPage:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, contentTopY)
    dailySumPage:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, FOOTER_H + 2)
    dailySumPage:EnableMouseWheel(true)
    dailySumPage:Hide()
    frame.dailySumPage = dailySumPage

    local dayCharBtn = CreateFlatButton(dailySumPage, 220, 22, Theme.COLORS.HEADER_BLUE, function(btn)
        if not ns.DailyProgress or not ns.Menu then
            return
        end
        local chars = ns.DailyProgress:GetCharacterList()
        local curSum = ns.DailyProgress:GetCharacterDailySummary(ProgressWindow.selectedDailyChar)
        if not ProgressWindow.selectedDailyChar and curSum then
            ProgressWindow.selectedDailyChar = curSum.charKey
        end
        local items = {}
        for _, c in ipairs(chars) do
            local ck = c.charKey
            table.insert(items, {
                type = "radio",
                text = string.format("%s (Lv.%d)", c.name, c.lastLevel or 1),
                isChecked = function()
                    return ProgressWindow.selectedDailyChar == ck
                end,
                func = function()
                    ProgressWindow.selectedDailyChar = ck
                    ProgressWindow.dailyScrollOffset = 0
                    ProgressWindow:RefreshDailySummary()
                end,
            })
        end
        if #items > 0 then
            ns.Menu:Open(btn, items, false)
        end
    end)
    dayCharBtn:SetPoint("LEFT", dailySumPage, "TOPLEFT", 12, -15)
    frame.dayCharBtn = dayCharBtn

    local dayScrollInfo = dailySumPage:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(dayScrollInfo, 0.65, 0.78, 0.90, 11)
    Theme:SetSingleLine(dayScrollInfo)
    dayScrollInfo:SetPoint("RIGHT", dailySumPage, "TOPRIGHT", -14, -15)
    dayScrollInfo:SetJustifyH("RIGHT")
    frame.dayScrollInfo = dayScrollInfo

    -- Today Summary Card
    local dayCurCard = CreateFrame("Frame", nil, dailySumPage)
    dayCurCard:SetHeight(64)
    dayCurCard:SetPoint("TOPLEFT", dailySumPage, "TOPLEFT", 12, -32)
    dayCurCard:SetPoint("TOPRIGHT", dailySumPage, "TOPRIGHT", -12, -32)
    Theme:ApplyCardStyle(dayCurCard, 0.78, 0.35, Theme.COLORS.GOLD_YELLOW, { 0.08, 0.065, 0.035 })
    frame.dayCurCard = dayCurCard

    local dayCurTitle = dayCurCard:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(dayCurTitle, Theme.COLORS.GOLD_YELLOW[1], Theme.COLORS.GOLD_YELLOW[2], Theme.COLORS.GOLD_YELLOW[3], 13)
    Theme:SetSingleLine(dayCurTitle)
    dayCurTitle:SetPoint("TOPLEFT", dayCurCard, "TOPLEFT", 10, -7)
    dayCurTitle:SetPoint("TOPRIGHT", dayCurCard, "TOPRIGHT", -10, -7)
    dayCurTitle:SetJustifyH("LEFT")
    dayCurCard.titleText = dayCurTitle

    local dayCurLine1 = dayCurCard:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(dayCurLine1, 0.92, 0.92, 0.92, 12)
    Theme:SetSingleLine(dayCurLine1)
    dayCurLine1:SetPoint("TOPLEFT", dayCurCard, "TOPLEFT", 10, -26)
    dayCurLine1:SetPoint("TOPRIGHT", dayCurCard, "TOPRIGHT", -10, -26)
    dayCurLine1:SetJustifyH("LEFT")
    dayCurCard.line1 = dayCurLine1

    local dayCurLine2 = dayCurCard:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(dayCurLine2, 0.92, 0.92, 0.92, 12)
    Theme:SetSingleLine(dayCurLine2)
    dayCurLine2:SetPoint("TOPLEFT", dayCurCard, "TOPLEFT", 10, -44)
    dayCurLine2:SetPoint("TOPRIGHT", dayCurCard, "TOPRIGHT", -10, -44)
    dayCurLine2:SetJustifyH("LEFT")
    dayCurCard.line2 = dayCurLine2

    -- Daily Summary Table Header (clickable to toggle visible columns)
    local dayHeader = CreateFrame("Button", nil, dailySumPage)
    dayHeader:SetHeight(22)
    dayHeader:SetPoint("TOPLEFT", dayCurCard, "BOTTOMLEFT", 0, -8)
    dayHeader:SetPoint("TOPRIGHT", dayCurCard, "BOTTOMRIGHT", 0, -8)
    dayHeader:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local dayHeaderBg = Theme:CreateSolidTexture(dayHeader, "BACKGROUND", 0.08, 0.11, 0.14, 0.85)
    dayHeaderBg:SetAllPoints(dayHeader)
    local dayHeaderHover = Theme:CreateSolidTexture(dayHeader, "HIGHLIGHT", Theme.COLORS.GOLD_YELLOW[1], Theme.COLORS.GOLD_YELLOW[2], Theme.COLORS.GOLD_YELLOW[3], 0.14)
    dayHeaderHover:SetAllPoints(dayHeader)
    dayHeader:SetScript("OnClick", function(self)
        OpenTableColumnsMenu(self, "dailySummary", DAILY_SUMMARY_COLUMNS, "gold", function()
            ProgressWindow:ApplyDailySummaryColumnLayout()
        end)
    end)
    dayHeader:SetScript("OnEnter", function(self)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(ns.L["PROG_COL_HEADER_TIP"], 0.85, 0.92, 1.00)
            GameTooltip:Show()
        end
    end)
    dayHeader:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    frame.dayHeader = dayHeader

    frame.dayColLabels = {}
    frame.dayColLabelsByKey = {}
    local dColX = 4
    for _, col in ipairs(DAILY_SUMMARY_COLUMNS) do
        local lbl = dayHeader:CreateFontString(nil, "OVERLAY")
        Theme:ApplyFont(lbl, Theme.COLORS.HEADER_BLUE_TEXT[1], Theme.COLORS.HEADER_BLUE_TEXT[2], Theme.COLORS.HEADER_BLUE_TEXT[3], 11)
        Theme:SetSingleLine(lbl)
        lbl:SetPoint("LEFT", dayHeader, "LEFT", dColX + 2, 0)
        lbl:SetWidth(col.width - 4)
        lbl:SetJustifyH(col.align)
        lbl.labelKey = col.labelKey
        table.insert(frame.dayColLabels, lbl)
        frame.dayColLabelsByKey[col.key] = lbl
        dColX = dColX + col.width
    end

    local dayEmptyText = dailySumPage:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(dayEmptyText, 0.62, 0.62, 0.62, 13)
    dayEmptyText:SetPoint("CENTER", dailySumPage, "TOP", 0, -126 - math.floor((LEVEL_VISIBLE_ROWS * LEVEL_ROW_H) / 2))
    dayEmptyText:SetJustifyH("CENTER")
    frame.dayEmptyText = dayEmptyText

    frame.dayRows = {}
    for i = 1, LEVEL_VISIBLE_ROWS do
        local row = CreateFrame("Button", nil, dailySumPage)
        row:SetHeight(LEVEL_ROW_H)
        local rowY = -((i - 1) * LEVEL_ROW_H) - 2
        row:SetPoint("TOPLEFT", dayHeader, "BOTTOMLEFT", 0, rowY)
        row:SetPoint("TOPRIGHT", dayHeader, "BOTTOMRIGHT", 0, rowY)

        local bg = Theme:CreateSolidTexture(row, "BACKGROUND", 0.07, 0.08, 0.10, (i % 2 == 0) and 0.42 or 0.22)
        bg:SetAllPoints(row)
        row.bgTex = bg
        local hover = Theme:CreateSolidTexture(row, "HIGHLIGHT", Theme.COLORS.GOLD_YELLOW[1], Theme.COLORS.GOLD_YELLOW[2], Theme.COLORS.GOLD_YELLOW[3], 0.14)
        hover:SetAllPoints(row)

        row.cells = {}
        local cx = 4
        for _, col in ipairs(DAILY_SUMMARY_COLUMNS) do
            local cell = row:CreateFontString(nil, "OVERLAY")
            Theme:ApplyFont(cell, 0.92, 0.92, 0.92, 11)
            Theme:SetSingleLine(cell)
            cell:SetPoint("LEFT", row, "LEFT", cx + 2, 0)
            cell:SetWidth(col.width - 4)
            cell:SetJustifyH(col.align)
            row.cells[col.key] = cell
            cx = cx + col.width
        end

        row:SetScript("OnEnter", function(self)
            if self.entryData then
                ShowDailySummaryTooltip(self, self.entryData)
            end
        end)
        row:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)

        row:Hide()
        frame.dayRows[i] = row
    end

    dailySumPage:SetScript("OnMouseWheel", function(_, delta)
        local maxOffset = math.max(0, #ProgressWindow.cachedDailyDays - LEVEL_VISIBLE_ROWS)
        if maxOffset <= 0 then
            ProgressWindow.dailyScrollOffset = 0
            return
        end
        ProgressWindow.dailyScrollOffset = math.max(0, math.min(maxOffset, ProgressWindow.dailyScrollOffset - delta))
        ProgressWindow:RenderDailySummaryRows()
    end)

    -- =========================================================================
    -- PAGE 3: LEVEL SUMMARY (Single-Character Filter + Current Level + History)
    -- =========================================================================
    local levelsPage = CreateFrame("Frame", nil, frame)
    levelsPage:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, contentTopY)
    levelsPage:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, FOOTER_H + 2)
    levelsPage:EnableMouseWheel(true)
    levelsPage:Hide()
    frame.levelsPage = levelsPage

    -- Single-character selector bar
    local lvlCharBtn = CreateFlatButton(levelsPage, 220, 22, Theme.COLORS.HEADER_BLUE, function(btn)
        local xpMod = ns:GetModule("xp")
        if not xpMod or not xpMod.GetLevelSummaryCharacters or not ns.Menu then
            return
        end
        local chars = xpMod:GetLevelSummaryCharacters()
        local curSummary = xpMod:GetCharacterLevelSummary(ProgressWindow.selectedLevelChar)
        if not ProgressWindow.selectedLevelChar and curSummary then
            ProgressWindow.selectedLevelChar = curSummary.charKey
        end
        local items = {}
        for _, c in ipairs(chars) do
            local ck = c.charKey
            table.insert(items, {
                type = "radio",
                text = string.format("%s (Lv.%d)", c.name, c.level or 1),
                isChecked = function()
                    return ProgressWindow.selectedLevelChar == ck
                end,
                func = function()
                    ProgressWindow.selectedLevelChar = ck
                    ProgressWindow.levelScrollOffset = 0
                    ProgressWindow:RefreshLevelSummary()
                end,
            })
        end
        if #items > 0 then
            ns.Menu:Open(btn, items, false)
        end
    end)
    lvlCharBtn:SetPoint("LEFT", levelsPage, "TOPLEFT", 12, -15)
    frame.lvlCharBtn = lvlCharBtn

    local lvlScrollInfo = levelsPage:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(lvlScrollInfo, 0.65, 0.78, 0.90, 11)
    Theme:SetSingleLine(lvlScrollInfo)
    lvlScrollInfo:SetPoint("RIGHT", levelsPage, "TOPRIGHT", -14, -15)
    lvlScrollInfo:SetJustifyH("RIGHT")
    frame.lvlScrollInfo = lvlScrollInfo

    -- Current Level Summary Card
    local curCard = CreateFrame("Frame", nil, levelsPage)
    curCard:SetHeight(64)
    curCard:SetPoint("TOPLEFT", levelsPage, "TOPLEFT", 12, -32)
    curCard:SetPoint("TOPRIGHT", levelsPage, "TOPRIGHT", -12, -32)
    Theme:ApplyCardStyle(curCard, 0.78, 0.35, Theme.COLORS.ACCENT_GREEN, { 0.04, 0.07, 0.05 })
    frame.curCard = curCard

    local curTitle = curCard:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(curTitle, Theme.COLORS.ACCENT_GREEN[1], Theme.COLORS.ACCENT_GREEN[2], Theme.COLORS.ACCENT_GREEN[3], 13)
    Theme:SetSingleLine(curTitle)
    curTitle:SetPoint("TOPLEFT", curCard, "TOPLEFT", 10, -7)
    curTitle:SetPoint("TOPRIGHT", curCard, "TOPRIGHT", -10, -7)
    curTitle:SetJustifyH("LEFT")
    curCard.titleText = curTitle

    local curLine1 = curCard:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(curLine1, 0.92, 0.92, 0.92, 12)
    Theme:SetSingleLine(curLine1)
    curLine1:SetPoint("TOPLEFT", curCard, "TOPLEFT", 10, -26)
    curLine1:SetPoint("TOPRIGHT", curCard, "TOPRIGHT", -10, -26)
    curLine1:SetJustifyH("LEFT")
    curCard.line1 = curLine1

    local curLine2 = curCard:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(curLine2, 0.92, 0.92, 0.92, 12)
    Theme:SetSingleLine(curLine2)
    curLine2:SetPoint("TOPLEFT", curCard, "TOPLEFT", 10, -44)
    curLine2:SetPoint("TOPRIGHT", curCard, "TOPRIGHT", -10, -44)
    curLine2:SetJustifyH("LEFT")
    curCard.line2 = curLine2

    -- Completed Levels Table Header (clickable to toggle visible columns)
    local lvlHeader = CreateFrame("Button", nil, levelsPage)
    lvlHeader:SetHeight(22)
    lvlHeader:SetPoint("TOPLEFT", curCard, "BOTTOMLEFT", 0, -8)
    lvlHeader:SetPoint("TOPRIGHT", curCard, "BOTTOMRIGHT", 0, -8)
    lvlHeader:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local lvlHeaderBg = Theme:CreateSolidTexture(lvlHeader, "BACKGROUND", 0.08, 0.11, 0.14, 0.85)
    lvlHeaderBg:SetAllPoints(lvlHeader)
    local lvlHeaderHover = Theme:CreateSolidTexture(lvlHeader, "HIGHLIGHT", Theme.COLORS.ACCENT_GREEN[1], Theme.COLORS.ACCENT_GREEN[2], Theme.COLORS.ACCENT_GREEN[3], 0.14)
    lvlHeaderHover:SetAllPoints(lvlHeader)
    lvlHeader:SetScript("OnClick", function(self)
        OpenTableColumnsMenu(self, "levels", LEVEL_COLUMNS, "xp", function()
            ProgressWindow:ApplyLevelSummaryColumnLayout()
        end)
    end)
    lvlHeader:SetScript("OnEnter", function(self)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(ns.L["PROG_COL_HEADER_TIP"], 0.85, 0.92, 1.00)
            GameTooltip:Show()
        end
    end)
    lvlHeader:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    frame.lvlHeader = lvlHeader

    frame.lvlColLabels = {}
    frame.lvlColLabelsByKey = {}
    local colX = 4
    for _, col in ipairs(LEVEL_COLUMNS) do
        local lbl = lvlHeader:CreateFontString(nil, "OVERLAY")
        Theme:ApplyFont(lbl, Theme.COLORS.HEADER_BLUE_TEXT[1], Theme.COLORS.HEADER_BLUE_TEXT[2], Theme.COLORS.HEADER_BLUE_TEXT[3], 11)
        Theme:SetSingleLine(lbl)
        lbl:SetPoint("LEFT", lvlHeader, "LEFT", colX + 2, 0)
        lbl:SetWidth(col.width - 4)
        lbl:SetJustifyH(col.align)
        lbl.labelKey = col.labelKey
        table.insert(frame.lvlColLabels, lbl)
        frame.lvlColLabelsByKey[col.key] = lbl
        colX = colX + col.width
    end

    local lvlEmptyText = levelsPage:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(lvlEmptyText, 0.62, 0.62, 0.62, 13)
    lvlEmptyText:SetPoint("CENTER", levelsPage, "TOP", 0, -126 - math.floor((LEVEL_VISIBLE_ROWS * LEVEL_ROW_H) / 2))
    lvlEmptyText:SetJustifyH("CENTER")
    frame.lvlEmptyText = lvlEmptyText

    -- Completed Levels Rows Pool
    frame.lvlRows = {}
    for i = 1, LEVEL_VISIBLE_ROWS do
        local row = CreateFrame("Button", nil, levelsPage)
        row:SetHeight(LEVEL_ROW_H)
        local rowY = -((i - 1) * LEVEL_ROW_H) - 2
        row:SetPoint("TOPLEFT", lvlHeader, "BOTTOMLEFT", 0, rowY)
        row:SetPoint("TOPRIGHT", lvlHeader, "BOTTOMRIGHT", 0, rowY)

        local bg = Theme:CreateSolidTexture(row, "BACKGROUND", 0.07, 0.08, 0.10, (i % 2 == 0) and 0.42 or 0.22)
        bg:SetAllPoints(row)
        row.bgTex = bg
        local hover = Theme:CreateSolidTexture(row, "HIGHLIGHT", Theme.COLORS.HEADER_BLUE[1], Theme.COLORS.HEADER_BLUE[2], Theme.COLORS.HEADER_BLUE[3], 0.14)
        hover:SetAllPoints(row)

        row.cells = {}
        local cx = 4
        for _, col in ipairs(LEVEL_COLUMNS) do
            local cell = row:CreateFontString(nil, "OVERLAY")
            Theme:ApplyFont(cell, 0.92, 0.92, 0.92, 11)
            Theme:SetSingleLine(cell)
            cell:SetPoint("LEFT", row, "LEFT", cx + 2, 0)
            cell:SetWidth(col.width - 4)
            cell:SetJustifyH(col.align)
            row.cells[col.key] = cell
            cx = cx + col.width
        end

        row:SetScript("OnEnter", function(self)
            if self.entryData then
                ShowLevelEntryTooltip(self, self.entryData)
            end
        end)
        row:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)

        row:Hide()
        frame.lvlRows[i] = row
    end

    levelsPage:SetScript("OnMouseWheel", function(_, delta)
        local maxOffset = math.max(0, #ProgressWindow.cachedLevelHistory - LEVEL_VISIBLE_ROWS)
        if maxOffset <= 0 then
            ProgressWindow.levelScrollOffset = 0
            return
        end
        ProgressWindow.levelScrollOffset = math.max(0, math.min(maxOffset, ProgressWindow.levelScrollOffset - delta))
        ProgressWindow:RenderLevelRows()
    end)

    -- 3. Shared Footer Hint
    local footerDiv = Theme:CreateSolidTexture(frame, "ARTWORK", Theme.COLORS.HEADER_BLUE[1], Theme.COLORS.HEADER_BLUE[2], Theme.COLORS.HEADER_BLUE[3], 0.22)
    footerDiv:SetHeight(1)
    footerDiv:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 10, FOOTER_H)
    footerDiv:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -10, FOOTER_H)

    local footerHint = frame:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(footerHint, 0.60, 0.60, 0.60, 11)
    Theme:SetSingleLine(footerHint)
    footerHint:SetPoint("LEFT", frame, "BOTTOMLEFT", 12, math.floor(FOOTER_H / 2))
    frame.footerHint = footerHint

    ProgressWindow.frame = frame
    if ns.Ledger and ns.Ledger.RegisterCallback then
        ns.Ledger:RegisterCallback(function()
            if ProgressWindow:IsShown() then
                ProgressWindow:Refresh()
            end
        end)
    end
    if ns.LootLedger and ns.LootLedger.RegisterCallback then
        ns.LootLedger:RegisterCallback(function()
            if ProgressWindow:IsShown() then
                ProgressWindow:Refresh()
            end
        end)
    end
    ProgressWindow:RefreshLabels()
    return frame
end

function ProgressWindow:SetMainTab(tabId)
    if tabId ~= "overview" and tabId ~= "economy" and tabId ~= "loot" and tabId ~= "daily" and tabId ~= "dailySummary" and tabId ~= "levels" then
        tabId = "overview"
    end
    self.activeMainTab = tabId
    self:Refresh()
end

function ProgressWindow:RefreshLabels()
    local frame = self.frame
    if not frame then
        return
    end
    local L = ns.L
    frame.titleText:SetText(L["HUB_WINDOW_TITLE"] or L["PROG_WINDOW_TITLE"])
    if frame.mainTabOverview then frame.mainTabOverview.label:SetText(L["HUB_TAB_OVERVIEW"] or "Overview") end
    if frame.mainTabEconomy then frame.mainTabEconomy.label:SetText(L["HUB_TAB_ECONOMY"] or "Economy") end
    if frame.mainTabLoot then frame.mainTabLoot.label:SetText(L["HUB_TAB_LOOT"] or "Loot & AH") end
    frame.mainTabDaily.label:SetText(L["PROG_MAIN_TAB_DAILY"])
    frame.mainTabDailySum.label:SetText(L["PROG_MAIN_TAB_DAILY_SUM"])
    frame.mainTabLevels.label:SetText(L["PROG_MAIN_TAB_LEVELS"])
    frame.levelTabBtn.label:SetText(L["PROG_TAB_LEVEL"])
    frame.goldTabBtn.label:SetText(L["PROG_TAB_GOLD"])
    frame.emptyText:SetText(L["PROG_EMPTY"])
    frame.dayEmptyText:SetText(L["DAY_SUM_EMPTY"])
    frame.lvlEmptyText:SetText(L["LVL_SUM_EMPTY"])
    for _, btn in ipairs(frame.rangeButtons) do
        btn.label:SetText(L[btn.labelKey] or tostring(btn.days))
    end
    for _, lbl in ipairs(frame.dayColLabels) do
        lbl:SetText(L[lbl.labelKey] or "")
    end
    for _, lbl in ipairs(frame.lvlColLabels) do
        lbl:SetText(L[lbl.labelKey] or "")
    end
    self:Refresh()
end

function ProgressWindow:RenderChart()
    local frame = self.frame
    if not frame or not ns.DailyProgress then
        return
    end

    for _, line in ipairs(self.linePool) do
        line:Hide()
    end
    for _, dot in ipairs(self.dotPool) do
        dot:Hide()
        if dot.levelLabel then
            dot.levelLabel:Hide()
        end
    end
    for _, item in ipairs(self.legendPool) do
        item:Hide()
    end

    local dp = ns.DailyProgress
    local data = dp:GetSeriesForChart()
    local plotArea = frame.plotArea
    local plotW = plotArea:GetWidth()
    local plotH = plotArea:GetHeight()
    if not plotW or plotW <= 10 or not plotH or plotH <= 10 then
        plotW = WINDOW_WIDTH - 24 - PLOT_LEFT - PLOT_RIGHT
        plotH = WINDOW_HEIGHT - HEADER_H - MAIN_TABS_H - CONTROLS_H - FOOTER_H - LEGEND_H - PLOT_TOP - PLOT_BOTTOM - 18
    end

    local minVal = data.minVal or 0
    local maxVal = data.maxVal or 1
    local valSpan = math.max(0.0001, maxVal - minVal)

    for i = 0, 4 do
        local frac = i / 4
        local yPx = math.floor(frac * plotH + 0.5)
        local grid = frame.yGridLines[i]
        grid:ClearAllPoints()
        grid:SetPoint("BOTTOMLEFT", plotArea, "BOTTOMLEFT", 0, yPx)
        grid:SetPoint("BOTTOMRIGHT", plotArea, "BOTTOMRIGHT", 0, yPx)

        local lbl = frame.yLabels[i]
        lbl:ClearAllPoints()
        lbl:SetPoint("RIGHT", plotArea, "BOTTOMLEFT", -8, yPx)
        if #data.series > 0 then
            lbl:SetText(FormatAxisY(data.metric, minVal + (frac * valSpan)))
            lbl:Show()
        else
            lbl:Hide()
        end
    end

    for i = 0, 5 do
        frame.xLabels[i]:Hide()
    end

    if #data.series == 0 or not data.minDayNum or not data.maxDayNum then
        frame.emptyText:Show()
        return
    end
    frame.emptyText:Hide()

    local minDay = data.minDayNum
    local maxDay = data.maxDayNum
    local daySpan = maxDay - minDay

    local function DayToX(dayNum)
        if daySpan <= 0 then
            return plotW * 0.5
        end
        return ((dayNum - minDay) / daySpan) * plotW
    end

    local function ValToY(val)
        return math.max(0, math.min(plotH, ((val - minVal) / valSpan) * plotH))
    end

    if daySpan <= 0 then
        local lbl = frame.xLabels[0]
        lbl:ClearAllPoints()
        lbl:SetPoint("TOP", plotArea, "BOTTOMLEFT", plotW * 0.5, -6)
        lbl:SetText(dp:DayNumToShortDate(minDay))
        lbl:Show()
    else
        local tickCount = math.min(5, daySpan)
        for i = 0, tickCount do
            local frac = i / tickCount
            local dNum = math.floor(minDay + (frac * daySpan) + 0.5)
            local xPx = DayToX(dNum)
            local lbl = frame.xLabels[i]
            lbl:ClearAllPoints()
            lbl:SetPoint("TOP", plotArea, "BOTTOMLEFT", xPx, -6)
            lbl:SetText(dp:DayNumToShortDate(dNum))
            lbl:Show()
        end
    end

    local lineIdx = 0
    local dotIdx = 0
    local isSingleSeries = (#data.series == 1)
    local isLevelMetric = (data.metric == "level")
    local placedLabels = {}

    local labelMinDX = isLevelMetric and 18 or 34
    local function CanPlaceLabel(lx, ly)
        for _, pos in ipairs(placedLabels) do
            if math.abs(lx - pos.x) < labelMinDX and math.abs(ly - pos.y) < 12 then
                return false
            end
        end
        return true
    end

    for sIdx, series in ipairs(data.series) do
        local color = series.color
        if isSingleSeries and data.selectedChar ~= "ALL" then
            color = isLevelMetric and Theme.COLORS.ACCENT_GREEN or Theme.COLORS.GOLD_YELLOW
        end

        local prevX, prevY = nil, nil
        local numPts = #series.points
        for pIdx, pt in ipairs(series.points) do
            local x = DayToX(pt.dayNum)
            local y = ValToY(pt.value)

            if prevX ~= nil and prevY ~= nil then
                lineIdx = lineIdx + 1
                local line = AcquireLine(plotArea, lineIdx)
                if line then
                    line:SetColorTexture(color[1], color[2], color[3], 0.90)
                    line:SetThickness(2)
                    line:SetStartPoint("BOTTOMLEFT", plotArea, prevX, prevY)
                    line:SetEndPoint("BOTTOMLEFT", plotArea, x, y)
                    line:Show()
                end
            end

            dotIdx = dotIdx + 1
            local dot = AcquireDot(plotArea, dotIdx)
            dot:ClearAllPoints()
            dot:SetPoint("CENTER", plotArea, "BOTTOMLEFT", x, y)
            Theme:SetSolidColor(dot.outer, color[1], color[2], color[3], 1)
            dot.seriesData = {
                charKey = series.charKey,
                name = series.name,
                color = color,
            }
            dot.pointData = pt

            if dot.levelLabel then
                local labelText = nil
                local isKeyPoint = false
                if isLevelMetric then
                    local lv = pt.level or 1
                    local prevLv = (pIdx > 1) and series.points[pIdx - 1].level or nil
                    isKeyPoint = (pIdx == 1) or (pIdx == numPts) or (prevLv ~= nil and lv ~= prevLv)
                    labelText = tostring(lv)
                else
                    local gVal = pt.gold or 0
                    local prevG = (pIdx > 1) and (series.points[pIdx - 1].gold or 0) or nil
                    isKeyPoint = (pIdx == 1) or (pIdx == numPts) or (prevG ~= nil and math.abs(gVal - prevG) >= 10000)
                    labelText = FormatCompactGold(gVal)
                end

                local preferAbove = (y <= plotH - 14)
                local primaryY = preferAbove and (y + 10) or (y - 10)
                local altY = preferAbove and (y - 10) or (y + 10)
                local placeAbove = nil
                local chosenY = nil

                if CanPlaceLabel(x, primaryY) then
                    placeAbove = preferAbove
                    chosenY = primaryY
                elseif isKeyPoint and CanPlaceLabel(x, altY) then
                    placeAbove = not preferAbove
                    chosenY = altY
                end

                if chosenY ~= nil and labelText then
                    dot.levelLabel:ClearAllPoints()
                    if placeAbove then
                        dot.levelLabel:SetPoint("BOTTOM", dot, "TOP", 0, 2)
                    else
                        dot.levelLabel:SetPoint("TOP", dot, "BOTTOM", 0, -2)
                    end
                    dot.levelLabel:SetText(labelText)
                    dot.levelLabel:SetTextColor(
                        math.min(1, color[1] * 0.7 + 0.3),
                        math.min(1, color[2] * 0.7 + 0.3),
                        math.min(1, color[3] * 0.7 + 0.3)
                    )
                    dot.levelLabel:Show()
                    table.insert(placedLabels, { x = x, y = chosenY })
                else
                    dot.levelLabel:Hide()
                end
            end

            dot:Show()

            prevX, prevY = x, y
        end

        local leg = AcquireLegendItem(frame.legendBar, sIdx)
        Theme:SetSolidColor(leg.swatch, color[1], color[2], color[3], 1)
        leg.text:SetText(series.name or series.charKey)
        local textW = math.min(120, math.max(36, (leg.text:GetStringWidth() or 50) + 18))
        leg:SetWidth(textW)
        leg:Show()
    end

    local legX = 0
    local maxLegW = frame.legendBar:GetWidth() or (WINDOW_WIDTH - 28)
    for sIdx = 1, #data.series do
        local leg = self.legendPool[sIdx]
        if leg and leg:IsShown() then
            local w = leg:GetWidth()
            if legX + w > maxLegW then
                leg:Hide()
            else
                leg:ClearAllPoints()
                leg:SetPoint("LEFT", frame.legendBar, "LEFT", legX, 0)
                legX = legX + w + 10
            end
        end
    end
end

function ProgressWindow:ApplyDailySummaryColumnLayout()
    local frame = self.frame
    if not frame then
        return
    end
    ApplyTableColumnLayout("dailySummary", DAILY_SUMMARY_COLUMNS, frame.dayHeader, frame.dayColLabelsByKey, frame.dayRows)
end

function ProgressWindow:ApplyLevelSummaryColumnLayout()
    local frame = self.frame
    if not frame then
        return
    end
    ApplyTableColumnLayout("levels", LEVEL_COLUMNS, frame.lvlHeader, frame.lvlColLabelsByKey, frame.lvlRows)
end

function ProgressWindow:RenderLevelRows()
    local frame = self.frame
    if not frame then
        return
    end
    local rows = self.cachedLevelHistory or {}
    local maxOffset = math.max(0, #rows - LEVEL_VISIBLE_ROWS)
    if self.levelScrollOffset > maxOffset then
        self.levelScrollOffset = maxOffset
    end

    if #rows == 0 then
        frame.lvlEmptyText:Show()
    else
        frame.lvlEmptyText:Hide()
    end

    for i = 1, LEVEL_VISIBLE_ROWS do
        local row = frame.lvlRows[i]
        local entry = rows[self.levelScrollOffset + i]
        if entry then
            row.entryData = entry
            if entry.isCurrent then
                Theme:SetSolidColor(row.bgTex, 0.08, 0.22, 0.11, 0.55)
                row.cells.level:SetText(string.format("|cff26f226*|r %d -> %d", entry.completedLevel or 0, entry.newLevel or 0))
            else
                Theme:SetSolidColor(row.bgTex, 0.07, 0.08, 0.10, (i % 2 == 0) and 0.42 or 0.22)
                row.cells.level:SetText(string.format("%d -> %d", entry.completedLevel or 0, entry.newLevel or 0))
            end
            row.cells.time:SetText(Format.Duration(entry.timePlayed or 0))
            row.cells.xph:SetText("|cff8cf273" .. Format.Number(entry.xpPerHour or 0) .. "|r")
            row.cells.kills:SetText((entry.mobsKilled ~= nil) and ("|cffffd647" .. Format.Number(entry.mobsKilled) .. "|r") or "|cff777777-|r")
            row.cells.quests:SetText((entry.questsCompleted ~= nil) and Format.Number(entry.questsCompleted) or "|cff777777-|r")
            row.cells.looted:SetText(FormatOptionalMoney(entry.lootedGold))
            row.cells.vendor:SetText(FormatOptionalMoney(entry.vendorGold))
            row.cells.questGold:SetText(FormatOptionalMoney(entry.questGold))
            row.cells.total:SetText(FormatOptionalMoney(entry.totalGold))
            row:Show()
        else
            row.entryData = nil
            row:Hide()
        end
    end

    if #rows > LEVEL_VISIBLE_ROWS then
        frame.lvlScrollInfo:SetText(string.format("%d-%d / %d", self.levelScrollOffset + 1, math.min(#rows, self.levelScrollOffset + LEVEL_VISIBLE_ROWS), #rows))
    else
        frame.lvlScrollInfo:SetText("")
    end
end

function ProgressWindow:RefreshLevelSummary()
    local frame = self.frame
    if not frame then
        return
    end
    local L = ns.L
    local xpMod = ns:GetModule("xp")
    if not xpMod or not xpMod.GetCharacterLevelSummary then
        return
    end

    local summary = xpMod:GetCharacterLevelSummary(self.selectedLevelChar)
    if not summary then
        return
    end
    self.selectedLevelChar = summary.charKey
    frame.lvlCharBtn.label:SetText(L["PROG_CHAR_PREFIX"] .. (summary.charKey or "--"))

    local cur = summary.current
    if cur then
        local statusTag = summary.isCurrentChar and ("|cff26f226" .. L["LVL_SUM_LIVE_TAG"] .. "|r") or ("|cff999999" .. L["LVL_SUM_SAVED_TAG"] .. "|r")
        frame.curCard.titleText:SetText(string.format(L["LVL_SUM_CURRENT_TITLE_FMT"], cur.level or 1) .. "  " .. statusTag)

        local pct = (cur.lastMaxXP and cur.lastMaxXP > 0) and ((cur.lastXP or 0) / cur.lastMaxXP * 100) or 0
        frame.curCard.line1:SetText(string.format(
            L["LVL_SUM_CUR_LINE1_FMT"],
            Format.Duration(cur.lastTimePlayed or 0),
            Format.Number(cur.lastXP or 0),
            pct,
            Format.Number(cur.lastXPH or 0)
        ))
        frame.curCard.line2:SetText(string.format(
            L["LVL_SUM_CUR_LINE2_FMT"],
            Format.Number(cur.kills or 0),
            Format.Number(cur.quests or 0),
            Format.Money(cur.lootedGold or 0),
            Format.Money(cur.vendorGold or 0),
            Format.Money(cur.questGold or 0),
            Format.Money(cur.totalGold or 0)
        ))
    end

    -- Build newest-first list: current in-progress level at top, then completed levels
    local rev = {}
    if cur then
        table.insert(rev, {
            isCurrent = true,
            completedLevel = cur.level or 1,
            newLevel = (cur.level or 1) + 1,
            timePlayed = cur.lastTimePlayed or 0,
            totalXP = cur.lastXP or 0,
            xpPerHour = cur.lastXPH or 0,
            mobsKilled = cur.kills or 0,
            questsCompleted = cur.quests or 0,
            lootedGold = cur.lootedGold or 0,
            vendorGold = cur.vendorGold or 0,
            questGold = cur.questGold or 0,
            mailGold = cur.mailGold or 0,
            otherGold = cur.otherGold or 0,
            totalGold = cur.totalGold or 0,
        })
    end
    local hist = summary.history or {}
    for i = #hist, 1, -1 do
        table.insert(rev, hist[i])
    end
    self.cachedLevelHistory = rev
    self:ApplyLevelSummaryColumnLayout()
    self:RenderLevelRows()
end

function ProgressWindow:RenderDailySummaryRows()
    local frame = self.frame
    if not frame then
        return
    end
    local rows = self.cachedDailyDays or {}
    local maxOffset = math.max(0, #rows - LEVEL_VISIBLE_ROWS)
    if self.dailyScrollOffset > maxOffset then
        self.dailyScrollOffset = maxOffset
    end

    if #rows == 0 then
        frame.dayEmptyText:Show()
    else
        frame.dayEmptyText:Hide()
    end

    for i = 1, LEVEL_VISIBLE_ROWS do
        local row = frame.dayRows[i]
        local entry = rows[self.dailyScrollOffset + i]
        if entry then
            row.entryData = entry
            if entry.isToday then
                Theme:SetSolidColor(row.bgTex, 0.22, 0.18, 0.06, 0.55)
                row.cells.date:SetText("|cff26f226*|r " .. (entry.date or "--"))
            else
                Theme:SetSolidColor(row.bgTex, 0.07, 0.08, 0.10, (i % 2 == 0) and 0.42 or 0.22)
                row.cells.date:SetText(entry.date or "--")
            end
            row.cells.kills:SetText((entry.kills ~= nil) and ("|cffffd647" .. Format.Number(entry.kills) .. "|r") or "|cff777777-|r")
            row.cells.pvpKills:SetText((entry.pvpKills ~= nil) and ("|cff66ccff" .. Format.Number(entry.pvpKills) .. "|r") or "|cff777777-|r")
            row.cells.deaths:SetText((entry.deaths ~= nil) and ("|cffff6666" .. Format.Number(entry.deaths) .. "|r") or "|cff777777-|r")
            row.cells.looted:SetText(FormatOptionalMoney(entry.lootedGold))
            row.cells.vendor:SetText(FormatOptionalMoney(entry.vendorGold))
            row.cells.questGold:SetText(FormatOptionalMoney(entry.questGold))
            if row.cells.auctionGold then
                row.cells.auctionGold:SetText(FormatOptionalMoney(entry.auctionGold))
            end
            row.cells.total:SetText(FormatOptionalMoney(entry.totalGoldEarned))
            row:Show()
        else
            row.entryData = nil
            row:Hide()
        end
    end

    if #rows > LEVEL_VISIBLE_ROWS then
        frame.dayScrollInfo:SetText(string.format("%d-%d / %d", self.dailyScrollOffset + 1, math.min(#rows, self.dailyScrollOffset + LEVEL_VISIBLE_ROWS), #rows))
    else
        frame.dayScrollInfo:SetText("")
    end
end

function ProgressWindow:RefreshDailySummary()
    local frame = self.frame
    if not frame or not ns.DailyProgress then
        return
    end
    local L = ns.L
    local summary = ns.DailyProgress:GetCharacterDailySummary(self.selectedDailyChar)
    if not summary then
        return
    end
    self.selectedDailyChar = summary.charKey
    frame.dayCharBtn.label:SetText(L["PROG_CHAR_PREFIX"] .. (summary.charKey or "--"))

    local focusDay = summary.today or (summary.days and summary.days[1])
    if focusDay then
        if focusDay.isToday then
            frame.dayCurCard.titleText:SetText(string.format(L["DAY_SUM_TODAY_TITLE_FMT"], focusDay.date or "--"))
        else
            frame.dayCurCard.titleText:SetText(string.format(L["DAY_SUM_LATEST_TITLE_FMT"], focusDay.date or "--"))
        end
        frame.dayCurCard.line1:SetText(string.format(
            L["DAY_SUM_LINE1_FMT"],
            Format.Number(focusDay.kills or 0),
            Format.Number(focusDay.pvpKills or 0),
            Format.Number(focusDay.deaths or 0)
        ))
        local line2Base = string.format(
            L["DAY_SUM_LINE2_FMT"],
            Format.Money(focusDay.lootedGold or 0),
            Format.Money(focusDay.vendorGold or 0),
            Format.Money(focusDay.questGold or 0),
            Format.Money(focusDay.totalGoldEarned or 0)
        )
        if (focusDay.auctionGold or 0) > 0 then
            line2Base = line2Base .. "  |  " .. (L["DAY_SUM_COL_AH"] or "AH Sales") .. ": " .. Format.Money(focusDay.auctionGold)
        end
        frame.dayCurCard.line2:SetText(line2Base)
    else
        frame.dayCurCard.titleText:SetText("")
        frame.dayCurCard.line1:SetText("")
        frame.dayCurCard.line2:SetText("")
    end

    self.cachedDailyDays = summary.days or {}
    self:ApplyDailySummaryColumnLayout()
    self:RenderDailySummaryRows()
end

function ProgressWindow:Refresh()
    local frame = self.frame
    if not frame then
        return
    end
    local L = ns.L

    local isOverview = (self.activeMainTab == "overview")
    local isEconomy = (self.activeMainTab == "economy")
    local isLoot = (self.activeMainTab == "loot")
    local isDaily = (self.activeMainTab == "daily")
    local isDailySum = (self.activeMainTab == "dailySummary")
    local isLevels = (self.activeMainTab == "levels")

    if frame.mainTabOverview then SetButtonSelected(frame.mainTabOverview, isOverview) end
    if frame.mainTabEconomy then SetButtonSelected(frame.mainTabEconomy, isEconomy) end
    if frame.mainTabLoot then SetButtonSelected(frame.mainTabLoot, isLoot) end
    SetButtonSelected(frame.mainTabDaily, isDaily)
    SetButtonSelected(frame.mainTabDailySum, isDailySum)
    SetButtonSelected(frame.mainTabLevels, isLevels)

    if frame.overviewPage then frame.overviewPage:Hide() end
    if frame.economyPage then frame.economyPage:Hide() end
    if frame.lootPage then frame.lootPage:Hide() end
    frame.dailyPage:Hide()
    frame.dailySumPage:Hide()
    frame.levelsPage:Hide()

    if isOverview and frame.overviewPage and ns.HubPages then
        frame.overviewPage:Show()
        frame.footerHint:SetText(L["HUB_FOOTER_OVERVIEW"] or "Banana Farm Hub — Gold, Auction House, Active Farm & Daily Activity")
        ns.HubPages:RefreshOverview(frame.overviewPage)
    elseif isEconomy and frame.economyPage and ns.HubPages then
        frame.economyPage:Show()
        frame.footerHint:SetText(L["HUB_FOOTER_ECONOMY"] or "Scroll to browse · Automatic gold accounting across all characters")
        ns.HubPages:RefreshEconomy(frame.economyPage)
    elseif isLoot and frame.lootPage and ns.HubPages then
        frame.lootPage:Show()
        frame.footerHint:SetText(L["HUB_FOOTER_LOOT"] or "Click any item to set a custom price or exclude from AH · Shift+Click to link")
        ns.HubPages:RefreshLoot(frame.lootPage)
    elseif isDaily then
        frame.dailyPage:Show()
        frame.footerHint:SetText(L["PROG_FOOTER_HINT"])

        if ns.DailyProgress then
            local dp = ns.DailyProgress
            local metric = dp:GetMetric()
            SetButtonSelected(frame.levelTabBtn, metric == "level")
            SetButtonSelected(frame.goldTabBtn, metric == "gold")

            local selChar = dp:GetSelectedChar()
            if selChar == "ALL" then
                frame.charBtn.label:SetText(L["PROG_CHAR_PREFIX"] .. L["PROG_ALL_ALTS"])
            else
                frame.charBtn.label:SetText(L["PROG_CHAR_PREFIX"] .. selChar)
            end

            local range = dp:GetRange()
            for _, btn in ipairs(frame.rangeButtons) do
                SetButtonSelected(btn, btn.days == range)
            end

            self:RenderChart()
        end
    elseif isDailySum then
        frame.dailySumPage:Show()
        frame.footerHint:SetText(L["DAY_SUM_FOOTER_HINT"])
        self:RefreshDailySummary()
    else
        frame.levelsPage:Show()
        frame.footerHint:SetText(L["LVL_SUM_FOOTER_HINT"])
        self:RefreshLevelSummary()
    end
end

function ProgressWindow:IsShown()
    return self.frame ~= nil and self.frame:IsShown()
end

function ProgressWindow:Open()
    local frame = EnsureFrame()
    frame:Show()
    self:Refresh()
end

function ProgressWindow:Close()
    if self.frame then
        self.frame:Hide()
    end
end

function ProgressWindow:Toggle()
    local frame = EnsureFrame()
    if frame:IsShown() then
        frame:Hide()
    else
        self:Open()
    end
end
