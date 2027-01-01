local _, ns = ...

local Theme = ns.Theme
local Format = ns.Format

local FarmWindow = {
    frame = nil,
    cachedRuns = {},
    activeView = "sessions", -- "sessions" | "zones"
    zonesSortBy = "avgGph",
    zonesScroll = 0,
    hScroll = 0,
    vScroll = 0,
    tableContentWidth = 828,
}
ns.FarmWindow = FarmWindow

local DEFAULT_WIDTH = 852
local DEFAULT_HEIGHT = 430
local MIN_WIDTH = 420
local MIN_HEIGHT = 260
local MAX_WIDTH = 1100
local MAX_HEIGHT = 700

local HEADER_H = 28
local NEW_BAR_H = 34
local ACTIVE_BAR_H = 38
local TOOLBAR_H = 28
local COL_HEADER_H = 22
local ROW_HEIGHT = 24
local FOOTER_H = 24
local SCROLLBAR_THICKNESS = 10

local DELETE_POPUP_KEY = "XPTRACKERFOREVER_DELETE_FARM_RUN"

StaticPopupDialogs[DELETE_POPUP_KEY] = {
    text = "",
    button1 = YES or "Yes",
    button2 = NO or "No",
    OnAccept = function(_, data)
        if data and data.runId and ns.FarmSessions then
            ns.FarmSessions:DeleteRun(data.runId)
        end
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

local COLUMNS = {
    { key = "name", labelKey = "FARM_COL_NAME", width = 204, minWidth = 110, maxWidth = 380, align = "LEFT", sortable = true },
    { key = "character", labelKey = "FARM_COL_CHAR", width = 94, minWidth = 58, maxWidth = 180, align = "LEFT", sortable = true },
    { key = "elapsed", labelKey = "FARM_COL_TIME", width = 66, minWidth = 58, maxWidth = 100, align = "RIGHT", sortable = true },
    { key = "xph", labelKey = "FARM_COL_XPH", width = 76, minWidth = 54, maxWidth = 120, align = "RIGHT", sortable = true },
    { key = "gph", labelKey = "FARM_COL_GPH", width = 104, minWidth = 68, maxWidth = 160, align = "RIGHT", sortable = true },
    { key = "gold", labelKey = "FARM_COL_GOLD", width = 104, minWidth = 64, maxWidth = 160, align = "RIGHT", sortable = true },
    { key = "updatedAt", labelKey = "FARM_COL_DATE", width = 50, minWidth = 46, maxWidth = 76, align = "CENTER", sortable = true },
    { key = "actions", labelKey = "FARM_COL_ACTIONS", width = 148, fixedWidth = 148, align = "CENTER", sortable = false },
}

local function MeasureFontStringWidth(fs)
    if not fs then
        return 0
    end
    if type(fs.GetUnboundedStringWidth) == "function" then
        return fs:GetUnboundedStringWidth() or 0
    end
    fs:SetWidth(0)
    return fs:GetStringWidth() or 0
end

local function ComputeTotalColumnsWidth()
    local total = 8
    for _, col in ipairs(COLUMNS) do
        total = total + (col.width or 60)
    end
    return total
end

FarmWindow.tableContentWidth = ComputeTotalColumnsWidth()

local function CreateFlatButton(parent, width, height, accentColor, onClick)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(width, height)
    local accent = accentColor or Theme.COLORS.ACCENT_GREEN
    Theme:ApplyCardStyle(btn, 0.85, 0.35, accent, { 0.08, 0.09, 0.08 })

    local hover = Theme:CreateSolidTexture(btn, "HIGHLIGHT", accent[1], accent[2], accent[3], 0.16)
    hover:SetAllPoints(btn)
    btn.hoverTex = hover

    local label = btn:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(label, accent[1], accent[2], accent[3], 12)
    Theme:SetSingleLine(label)
    label:SetPoint("LEFT", btn, "LEFT", 4, 0)
    label:SetPoint("RIGHT", btn, "RIGHT", -4, 0)
    label:SetJustifyH("CENTER")
    btn.label = label

    function btn:SetAccent(newAccent)
        local c = newAccent or Theme.COLORS.ACCENT_GREEN
        Theme:ApplyCardStyle(self, 0.85, 0.35, c, { 0.08, 0.09, 0.08 })
        Theme:SetSolidColor(self.hoverTex, c[1], c[2], c[3], 0.16)
        self.label:SetTextColor(c[1], c[2], c[3])
    end

    btn:SetScript("OnClick", function(self, mouseBtn)
        if type(onClick) == "function" then
            onClick(self, mouseBtn)
        end
    end)

    return btn
end

local function CreateFlatEditBox(parent, width, height, accentColor)
    local box = CreateFrame("EditBox", nil, parent)
    box:SetSize(width, height)
    box:SetAutoFocus(false)
    box:SetFont(Theme.FONT_PATH, 12, "")
    box:SetTextColor(0.95, 0.95, 0.95)
    box:SetTextInsets(6, 6, 0, 0)
    box:SetMaxLetters(64)

    local accent = accentColor or Theme.COLORS.HEADER_BLUE
    Theme:ApplyCardStyle(box, 0.92, 0.32, accent, { 0.03, 0.04, 0.05 })

    box:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)

    return box
end

local function FormatShortDate(epoch)
    if not epoch or epoch <= 0 or type(date) ~= "function" then
        return "--"
    end
    return date("%m/%d", epoch)
end

local function FormatFullDate(epoch)
    if not epoch or epoch <= 0 or type(date) ~= "function" then
        return "--"
    end
    return date("%Y-%m-%d %H:%M", epoch)
end

local function GetStatusTag(run)
    local L = ns.L
    if run.status == "running" then
        return "|cff26f226" .. L["FARM_STATUS_RUNNING"] .. "|r"
    elseif run.status == "paused" then
        return "|cffffd647" .. L["FARM_STATUS_PAUSED"] .. "|r"
    end
    return "|cff9e9e9e" .. L["FARM_STATUS_FINISHED"] .. "|r"
end

local function ShowRunTooltip(anchor, run)
    if not GameTooltip or not run or not ns.FarmSessions then
        return
    end
    local L = ns.L
    local fs = ns.FarmSessions
    local mode = fs:GetPriceMode()
    local elapsed = fs:GetRunElapsed(run)
    local xph, gph = fs:GetRunRates(run, mode)
    local totalGold = fs:GetRunGoldTotal(run, mode)

    GameTooltip:SetOwner(anchor, "ANCHOR_RIGHT")
    GameTooltip:ClearLines()
    GameTooltip:AddLine(run.name or "--", 0.55, 0.95, 0.45)

    local zoneText = run.zone or "--"
    if run.subzone and run.subzone ~= "" and run.subzone ~= run.zone then
        zoneText = zoneText .. " - " .. run.subzone
    end
    GameTooltip:AddDoubleLine(L["FARM_TT_ZONE"], zoneText, 0.72, 0.72, 0.72, 0.95, 0.95, 0.95)
    GameTooltip:AddDoubleLine(L["FARM_TT_STATUS"], GetStatusTag(run), 0.72, 0.72, 0.72, 1, 1, 1)

    local charText = run.charKey or run.character or "--"
    if run.levelStart then
        if run.levelEnd and run.levelEnd ~= run.levelStart then
            charText = string.format("%s (Lv. %d -> %d)", charText, run.levelStart, run.levelEnd)
        else
            charText = string.format("%s (Lv. %d)", charText, run.levelStart)
        end
    end
    GameTooltip:AddDoubleLine(L["FARM_TT_CHARACTER"], charText, 0.72, 0.72, 0.72, 0.80, 0.92, 1.00)
    GameTooltip:AddDoubleLine(L["FARM_TT_SEGMENTS"], tostring(run.segments or 1), 0.72, 0.72, 0.72, 0.95, 0.95, 0.95)
    GameTooltip:AddDoubleLine(L["FARM_TT_CREATED"], FormatFullDate(run.createdAt), 0.72, 0.72, 0.72, 0.85, 0.85, 0.85)
    GameTooltip:AddDoubleLine(L["FARM_TT_UPDATED"], FormatFullDate(run.updatedAt), 0.72, 0.72, 0.72, 0.85, 0.85, 0.85)

    GameTooltip:AddLine(" ")
    GameTooltip:AddDoubleLine(L["FARM_TT_DURATION"], Format.Time(elapsed), 0.72, 0.72, 0.72, 1, 1, 1)
    GameTooltip:AddDoubleLine(
        L["FARM_TT_XP"],
        string.format("%s (%s/h)", Format.Number(run.xpGained or 0), Format.Number(xph)),
        0.72, 0.72, 0.72,
        0.55, 0.95, 0.45
    )

    GameTooltip:AddLine(" ")
    GameTooltip:AddDoubleLine(L["FARM_TT_LIQUID_GOLD"], Format.Money(run.liquidEarned or 0), 0.72, 0.72, 0.72, 1, 0.88, 0.35)
    GameTooltip:AddDoubleLine(L["FARM_TT_LOOT_VENDOR"], Format.Money(run.lootVendorCopper or 0), 0.72, 0.72, 0.72, 0.85, 0.85, 0.85)
    GameTooltip:AddDoubleLine(L["FARM_TT_LOOT_AH"], Format.Money(run.lootAhCopper or 0), 0.72, 0.72, 0.72, 0.55, 0.85, 1.00)
    GameTooltip:AddDoubleLine(L["FARM_TT_LOOT_COUNT"], Format.Number(run.lootCount or 0), 0.72, 0.72, 0.72, 0.90, 0.90, 0.90)
    GameTooltip:AddDoubleLine(
        L["FARM_TT_TOTAL_GOLD"],
        string.format("%s (%s/h)", Format.Money(totalGold), Format.Money(gph)),
        0.72, 0.72, 0.72,
        1.00, 0.92, 0.45
    )

    GameTooltip:Show()
end

local function SaveWindowSize(w, h)
    if not ns.FarmSessions then
        return
    end
    local fdb = ns.FarmSessions:GetDB()
    fdb.windowWidth = math.floor((w or DEFAULT_WIDTH) + 0.5)
    fdb.windowHeight = math.floor((h or DEFAULT_HEIGHT) + 0.5)
end

local function GetSavedWindowSize()
    if not ns.FarmSessions then
        return DEFAULT_WIDTH, DEFAULT_HEIGHT
    end
    local fdb = ns.FarmSessions:GetDB()
    local w = tonumber(fdb.windowWidth) or DEFAULT_WIDTH
    local h = tonumber(fdb.windowHeight) or DEFAULT_HEIGHT
    w = math.max(MIN_WIDTH, math.min(MAX_WIDTH, w))
    h = math.max(MIN_HEIGHT, math.min(MAX_HEIGHT, h))
    return w, h
end

local function CreateRowWidget(parent, index)
    local row = CreateFrame("Button", nil, parent)
    row:SetSize(FarmWindow.tableContentWidth, ROW_HEIGHT)
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -((index - 1) * ROW_HEIGHT))

    local bg = Theme:CreateSolidTexture(row, "BACKGROUND", 0.07, 0.08, 0.10, (index % 2 == 0) and 0.42 or 0.22)
    bg:SetAllPoints(row)
    row.bgTex = bg

    local hover = Theme:CreateSolidTexture(row, "HIGHLIGHT", Theme.COLORS.HEADER_BLUE[1], Theme.COLORS.HEADER_BLUE[2], Theme.COLORS.HEADER_BLUE[3], 0.14)
    hover:SetAllPoints(row)

    row.cells = {}
    local cellX = 4
    for _, col in ipairs(COLUMNS) do
        if col.key ~= "actions" then
            local fsText = row:CreateFontString(nil, "OVERLAY")
            Theme:ApplyFont(fsText, 0.92, 0.92, 0.92, 12)
            Theme:SetSingleLine(fsText)
            fsText:SetPoint("LEFT", row, "LEFT", cellX + 3, 0)
            fsText:SetWidth(col.width - 6)
            fsText:SetJustifyH(col.align)
            row.cells[col.key] = fsText
        else
            local actionBtn = CreateFlatButton(row, 60, 18, Theme.COLORS.ACCENT_GREEN, function()
                if not row.runData or not ns.FarmSessions then
                    return
                end
                local r = row.runData
                local state, activeRun = ns.FarmSessions:GetActiveState()
                if state == "running" and activeRun and activeRun.id == r.id then
                    ns.FarmSessions:PauseActive()
                else
                    ns.FarmSessions:ResumeRun(r.id)
                    if ns.FarmDetailWindow then
                        ns.FarmDetailWindow:OpenRun(r.id)
                    end
                end
            end)
            actionBtn:SetPoint("LEFT", row, "LEFT", cellX + 2, 0)
            row.actionBtn = actionBtn

            local finBtn = CreateFlatButton(row, 28, 18, { 0.95, 0.55, 0.45 }, function()
                if not row.runData or not ns.FarmSessions then
                    return
                end
                ns.FarmSessions:FinishRun(row.runData.id)
            end)
            finBtn:SetPoint("LEFT", actionBtn, "RIGHT", 3, 0)
            row.finBtn = finBtn

            local delBtn = CreateFlatButton(row, 22, 18, { 0.95, 0.45, 0.45 }, function()
                if not row.runData then
                    return
                end
                local r = row.runData
                StaticPopupDialogs[DELETE_POPUP_KEY].text = string.format(ns.L["FARM_DELETE_CONFIRM_FMT"], r.name or "--")
                StaticPopup_Show(DELETE_POPUP_KEY, nil, nil, { runId = r.id })
            end)
            delBtn:SetPoint("RIGHT", row, "LEFT", cellX + col.width - 2, 0)
            delBtn.label:SetText("X")
            row.delBtn = delBtn

            local viewBtn = CreateFlatButton(row, 22, 18, Theme.COLORS.HEADER_BLUE, function()
                if not row.runData or not ns.FarmDetailWindow then
                    return
                end
                ns.FarmDetailWindow:OpenRun(row.runData.id)
            end)
            viewBtn:SetPoint("RIGHT", delBtn, "LEFT", -3, 0)
            viewBtn.label:SetText("")
            local viewIcon = viewBtn:CreateTexture(nil, "ARTWORK")
            viewIcon:SetSize(13, 13)
            viewIcon:SetPoint("CENTER", viewBtn, "CENTER", 0, 0)
            viewIcon:SetTexture("Interface\\Icons\\INV_Misc_Spyglass_03")
            viewIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            viewBtn:SetScript("OnEnter", function(self)
                if GameTooltip then
                    GameTooltip:SetOwner(self, "ANCHOR_TOP")
                    GameTooltip:SetText(ns.L["FARM_TIP_VIEW_DETAIL"] or "Open Farm Detail & Loot", 1, 1, 1)
                    GameTooltip:Show()
                end
            end)
            viewBtn:SetScript("OnLeave", function()
                if GameTooltip then
                    GameTooltip:Hide()
                end
            end)
            row.viewBtn = viewBtn
        end
        cellX = cellX + col.width
    end

    row:SetScript("OnEnter", function(self)
        if self.runData then
            ShowRunTooltip(self, self.runData)
        end
    end)
    row:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    row:Hide()
    return row
end

local function CreateCustomScrollbar(parent, isVertical, onScrollChange)
    local bar = CreateFrame("Frame", nil, parent)
    bar:EnableMouse(true)

    local track = Theme:CreateSolidTexture(bar, "BACKGROUND", 0.08, 0.11, 0.15, 0.78)
    track:SetAllPoints(bar)

    local thumb = CreateFrame("Button", nil, bar)
    thumb:EnableMouse(true)
    thumb:RegisterForClicks("LeftButtonDown")
    local thumbTex = Theme:CreateSolidTexture(thumb, "ARTWORK", Theme.COLORS.HEADER_BLUE[1], Theme.COLORS.HEADER_BLUE[2], Theme.COLORS.HEADER_BLUE[3], 0.55)
    thumbTex:SetAllPoints(thumb)
    local thumbHover = Theme:CreateSolidTexture(thumb, "HIGHLIGHT", Theme.COLORS.HEADER_BLUE_TEXT[1], Theme.COLORS.HEADER_BLUE_TEXT[2], Theme.COLORS.HEADER_BLUE_TEXT[3], 0.40)
    thumbHover:SetAllPoints(thumb)
    bar.thumb = thumb

    bar.maxScroll = 0
    bar.value = 0
    bar.viewSize = 1
    bar.contentSize = 1

    local isDragging = false
    local dragStartMouse = 0
    local dragStartVal = 0

    local function UpdateThumbVisual()
        local trackLen = isVertical and bar:GetHeight() or bar:GetWidth()
        if not trackLen or trackLen <= 4 or bar.maxScroll <= 0 then
            thumb:Hide()
            return
        end
        thumb:Show()
        local ratio = math.min(1, math.max(0.08, bar.viewSize / math.max(1, bar.contentSize)))
        local thumbLen = math.max(20, math.floor(trackLen * ratio + 0.5))
        local travel = math.max(1, trackLen - thumbLen)
        local frac = math.max(0, math.min(1, bar.value / bar.maxScroll))
        local offset = math.floor(frac * travel + 0.5)

        thumb:ClearAllPoints()
        if isVertical then
            thumb:SetSize(SCROLLBAR_THICKNESS - 2, thumbLen)
            thumb:SetPoint("TOP", bar, "TOP", 0, -offset)
        else
            thumb:SetSize(thumbLen, SCROLLBAR_THICKNESS - 2)
            thumb:SetPoint("LEFT", bar, "LEFT", offset, 0)
        end
    end

    function bar:SetMetrics(viewSize, contentSize, currentVal)
        self.viewSize = math.max(1, viewSize or 1)
        self.contentSize = math.max(1, contentSize or 1)
        self.maxScroll = math.max(0, self.contentSize - self.viewSize)
        self.value = math.max(0, math.min(self.maxScroll, currentVal or 0))
        UpdateThumbVisual()
        return self.value
    end

    thumb:SetScript("OnMouseDown", function(_, mouseBtn)
        if mouseBtn ~= "LeftButton" or bar.maxScroll <= 0 then
            return
        end
        isDragging = true
        local scale = bar:GetEffectiveScale() or 1
        local cx, cy = GetCursorPosition()
        dragStartMouse = isVertical and (cy / scale) or (cx / scale)
        dragStartVal = bar.value

        thumb:SetScript("OnUpdate", function()
            if not isDragging then
                return
            end
            local curScale = bar:GetEffectiveScale() or 1
            local mx, my = GetCursorPosition()
            local curMouse = isVertical and (my / curScale) or (mx / curScale)
            local deltaPx = isVertical and (dragStartMouse - curMouse) or (curMouse - dragStartMouse)
            local trackLen = isVertical and bar:GetHeight() or bar:GetWidth()
            local thumbLen = isVertical and thumb:GetHeight() or thumb:GetWidth()
            local travel = math.max(1, trackLen - thumbLen)
            local newVal = dragStartVal + (deltaPx / travel) * bar.maxScroll
            newVal = math.max(0, math.min(bar.maxScroll, newVal))
            bar.value = newVal
            UpdateThumbVisual()
            if type(onScrollChange) == "function" then
                onScrollChange(newVal)
            end
        end)
    end)

    thumb:SetScript("OnMouseUp", function()
        if isDragging then
            isDragging = false
            thumb:SetScript("OnUpdate", nil)
        end
    end)

    bar:SetScript("OnMouseDown", function(_, mouseBtn)
        if mouseBtn ~= "LeftButton" or bar.maxScroll <= 0 then
            return
        end
        local scale = bar:GetEffectiveScale() or 1
        local cx, cy = GetCursorPosition()
        cx, cy = cx / scale, cy / scale
        local frac
        if isVertical then
            local top = bar:GetTop() or 0
            local h = math.max(1, bar:GetHeight() or 1)
            frac = (top - cy) / h
        else
            local left = bar:GetLeft() or 0
            local w = math.max(1, bar:GetWidth() or 1)
            frac = (cx - left) / w
        end
        local newVal = math.max(0, math.min(bar.maxScroll, frac * bar.maxScroll))
        bar.value = newVal
        UpdateThumbVisual()
        if type(onScrollChange) == "function" then
            onScrollChange(newVal)
        end
    end)

    bar:Hide()
    return bar
end

local function CreateCornerResizeGrip(parent, onReset)
    local grip = CreateFrame("Button", nil, parent)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -2, 2)
    grip:EnableMouse(true)

    local c = Theme.COLORS.HEADER_BLUE_TEXT
    -- Pixel-crisp diagonal resize notches (bottom-right triangle)
    local dots = {
        { -3, 3 }, { -7, 3 }, { -11, 3 },
        { -3, 7 }, { -7, 7 },
        { -3, 11 },
    }
    grip.dots = {}
    for _, pos in ipairs(dots) do
        local px = Theme:CreateSolidTexture(grip, "OVERLAY", c[1], c[2], c[3], 0.72)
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
            GameTooltip:SetText(ns.L["FARM_TOOLTIP_RESIZE"], 0.85, 0.92, 1.00)
            GameTooltip:Show()
        end
    end)
    grip:SetScript("OnLeave", function(self)
        for _, px in ipairs(self.dots) do
            Theme:SetSolidColor(px, c[1], c[2], c[3], 0.72)
        end
        if GameTooltip then GameTooltip:Hide() end
    end)
    grip:SetScript("OnMouseDown", function(_, mouseBtn)
        if mouseBtn == "LeftButton" then
            parent:StartSizing("BOTTOMRIGHT")
        end
    end)
    grip:SetScript("OnMouseUp", function(_, mouseBtn)
        if mouseBtn == "LeftButton" then
            parent:StopMovingOrSizing()
            SaveWindowSize(parent:GetWidth(), parent:GetHeight())
            FarmWindow:UpdateLayout()
        end
    end)
    grip:SetScript("OnDoubleClick", function(_, mouseBtn)
        if mouseBtn == "LeftButton" and type(onReset) == "function" then
            onReset()
        end
    end)

    return grip
end

local function EnsureFrame()
    if FarmWindow.frame then
        return FarmWindow.frame
    end

    local savedW, savedH = GetSavedWindowSize()

    local frame = CreateFrame("Frame", "BananaFarmFarmFrame", UIParent)
    frame:SetSize(savedW, savedH)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    frame:SetFrameStrata("MEDIUM")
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
    Theme:ApplyCardStyle(frame, 0.92, 0.40, Theme.COLORS.HEADER_BLUE, { 0.04, 0.055, 0.07 })

    if UISpecialFrames then
        table.insert(UISpecialFrames, "BananaFarmFarmFrame")
    end

    frame:SetScript("OnDragStart", function(self)
        self:StartMoving()
    end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
    end)
    frame:SetScript("OnShow", function()
        if ns.StackManager and ns.StackManager.RefreshFarmStatusBar then
            ns.StackManager:RefreshFarmStatusBar()
        end
    end)
    frame:SetScript("OnHide", function()
        if ns.StackManager and ns.StackManager.RefreshFarmStatusBar then
            ns.StackManager:RefreshFarmStatusBar()
        end
    end)
    frame:SetScript("OnSizeChanged", function()
        FarmWindow:UpdateLayout()
    end)

    -- 1. Header Bar
    local title = frame:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(title, Theme.COLORS.HEADER_BLUE_TEXT[1], Theme.COLORS.HEADER_BLUE_TEXT[2], Theme.COLORS.HEADER_BLUE_TEXT[3], 14)
    Theme:SetSingleLine(title)
    title:SetPoint("LEFT", frame, "TOPLEFT", 12, -math.floor(HEADER_H / 2))
    title:SetJustifyH("LEFT")
    frame.titleText = title

    local headerStatus = frame:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(headerStatus, 0.62, 0.62, 0.62, 12)
    Theme:SetSingleLine(headerStatus)
    headerStatus:SetPoint("LEFT", title, "RIGHT", 10, 0)
    headerStatus:SetJustifyH("LEFT")
    frame.headerStatus = headerStatus

    -- Minimize button ("-") instead of Close ("X")
    local minBtn = CreateFrame("Button", nil, frame)
    minBtn:SetSize(20, 20)
    minBtn:SetPoint("RIGHT", frame, "TOPRIGHT", -6, -math.floor(HEADER_H / 2))
    local minHover = Theme:CreateSolidTexture(minBtn, "HIGHLIGHT", Theme.COLORS.HEADER_BLUE[1], Theme.COLORS.HEADER_BLUE[2], Theme.COLORS.HEADER_BLUE[3], 0.25)
    minHover:SetAllPoints(minBtn)
    local minBar = Theme:CreateSolidTexture(minBtn, "OVERLAY", Theme.COLORS.HEADER_BLUE_TEXT[1], Theme.COLORS.HEADER_BLUE_TEXT[2], Theme.COLORS.HEADER_BLUE_TEXT[3], 0.95)
    minBar:SetSize(10, 2)
    minBar:SetPoint("CENTER", minBtn, "CENTER", 0, -1)
    minBtn:SetScript("OnEnter", function(self)
        Theme:SetSolidColor(minBar, 1, 1, 1, 1)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(ns.L["FARM_TOOLTIP_MINIMIZE"], 0.85, 0.92, 1.00)
            GameTooltip:Show()
        end
    end)
    minBtn:SetScript("OnLeave", function()
        Theme:SetSolidColor(minBar, Theme.COLORS.HEADER_BLUE_TEXT[1], Theme.COLORS.HEADER_BLUE_TEXT[2], Theme.COLORS.HEADER_BLUE_TEXT[3], 0.95)
        if GameTooltip then GameTooltip:Hide() end
    end)
    minBtn:SetScript("OnClick", function()
        frame:Hide()
    end)
    frame.minBtn = minBtn

    local yCursor = -HEADER_H

    local div1 = Theme:CreateSolidTexture(frame, "ARTWORK", Theme.COLORS.HEADER_BLUE[1], Theme.COLORS.HEADER_BLUE[2], Theme.COLORS.HEADER_BLUE[3], 0.30)
    div1:SetHeight(1)
    div1:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, yCursor)
    div1:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -10, yCursor)

    -- 2. New Farm Creation Bar (dynamically sized on resize)
    local newBarY = yCursor - 6
    local nameLbl = frame:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(nameLbl, 0.78, 0.78, 0.78, 12)
    nameLbl:SetPoint("LEFT", frame, "TOPLEFT", 12, newBarY - 11)
    frame.nameLabel = nameLbl

    local nameBox = CreateFlatEditBox(frame, 180, 22, Theme.COLORS.ACCENT_GREEN)
    nameBox:SetPoint("LEFT", nameLbl, "RIGHT", 6, 0)
    frame.nameBox = nameBox

    local zoneLbl = frame:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(zoneLbl, 0.78, 0.78, 0.78, 12)
    zoneLbl:SetPoint("LEFT", nameBox, "RIGHT", 10, 0)
    frame.zoneLabel = zoneLbl

    local zoneBox = CreateFlatEditBox(frame, 165, 22, Theme.COLORS.HEADER_BLUE)
    zoneBox:SetPoint("LEFT", zoneLbl, "RIGHT", 6, 0)
    frame.zoneBox = zoneBox

    local fillZoneBtn = CreateFlatButton(frame, 24, 22, Theme.COLORS.HEADER_BLUE, function()
        if ns.FarmSessions then
            local z = ns.FarmSessions:GetCurrentZoneInfo()
            zoneBox:SetText(z or "")
        end
    end)
    fillZoneBtn:SetPoint("LEFT", zoneBox, "RIGHT", 4, 0)
    fillZoneBtn.label:SetText("@")
    fillZoneBtn:SetScript("OnEnter", function(self)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(ns.L["FARM_TOOLTIP_FILL_ZONE"], 1, 1, 1)
            GameTooltip:Show()
        end
    end)
    fillZoneBtn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    frame.fillZoneBtn = fillZoneBtn

    local function TriggerCreateFarm()
        if not ns.FarmSessions then
            return
        end
        local nameText = nameBox:GetText() or ""
        local zoneText = zoneBox:GetText() or ""
        local run = ns.FarmSessions:CreateAndStart(nameText, zoneText)
        nameBox:SetText("")
        nameBox:ClearFocus()
        zoneBox:ClearFocus()
        if run and ns.FarmDetailWindow then
            ns.FarmDetailWindow:OpenRun(run.id)
        end
    end

    nameBox:SetScript("OnEnterPressed", TriggerCreateFarm)
    zoneBox:SetScript("OnEnterPressed", TriggerCreateFarm)

    local startBtn = CreateFlatButton(frame, 96, 22, Theme.COLORS.ACCENT_GREEN, TriggerCreateFarm)
    startBtn:SetPoint("RIGHT", frame, "TOPRIGHT", -12, newBarY - 11)
    frame.startBtn = startBtn

    yCursor = yCursor - NEW_BAR_H

    -- 3. Active Farm Banner
    local activeBar = CreateFrame("Frame", nil, frame)
    activeBar:SetHeight(ACTIVE_BAR_H - 6)
    activeBar:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, yCursor - 2)
    activeBar:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -10, yCursor - 2)
    Theme:ApplyCardStyle(activeBar, 0.78, 0.30, Theme.COLORS.ACCENT_GREEN, { 0.04, 0.07, 0.05 })
    frame.activeBar = activeBar

    local activeInfo = activeBar:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(activeInfo, 0.90, 0.98, 0.88, 12)
    Theme:SetSingleLine(activeInfo)
    activeInfo:SetPoint("LEFT", activeBar, "LEFT", 8, 0)
    activeInfo:SetJustifyH("LEFT")
    activeBar.infoText = activeInfo

    local finishActiveBtn = CreateFlatButton(activeBar, 66, 20, { 0.95, 0.55, 0.45 }, function()
        if ns.FarmSessions then
            ns.FarmSessions:FinishRun()
        end
    end)
    finishActiveBtn:SetPoint("RIGHT", activeBar, "RIGHT", -6, 0)
    activeBar.finishBtn = finishActiveBtn

    local pauseResumeActiveBtn = CreateFlatButton(activeBar, 72, 20, Theme.COLORS.GOLD_YELLOW, function()
        if not ns.FarmSessions then
            return
        end
        local state, run = ns.FarmSessions:GetActiveState()
        if state == "running" then
            ns.FarmSessions:PauseActive()
        elseif state == "paused" and run then
            ns.FarmSessions:ResumeRun(run.id)
            if ns.FarmDetailWindow then
                ns.FarmDetailWindow:OpenRun(run.id)
            end
        end
    end)
    pauseResumeActiveBtn:SetPoint("RIGHT", finishActiveBtn, "LEFT", -6, 0)
    activeBar.pauseResumeBtn = pauseResumeActiveBtn

    activeInfo:SetPoint("RIGHT", pauseResumeActiveBtn, "LEFT", -8, 0)

    yCursor = yCursor - ACTIVE_BAR_H

    -- 4. View Tabs (Sessions | Best Zones) + Filter Pills (Char | Loot Mode)
    local toolbarY = yCursor - 14

    local function CreateFilterPill(parent, width, height, onClick)
        local btn = CreateFrame("Button", nil, parent)
        btn:SetSize(width, height)
        btn:RegisterForClicks("LeftButtonUp")
        Theme:ApplyCardStyle(btn, 0.85, 0.42, { 0.48, 0.56, 0.68 }, { 0.055, 0.068, 0.09 })
        local hover = Theme:CreateSolidTexture(btn, "HIGHLIGHT", 0.65, 0.78, 0.95, 0.14)
        hover:SetAllPoints(btn)

        local lbl = btn:CreateFontString(nil, "OVERLAY")
        Theme:ApplyFont(lbl, 0.88, 0.92, 0.98, 10)
        Theme:SetSingleLine(lbl)
        lbl:SetPoint("LEFT", btn, "LEFT", 7, 0)
        lbl:SetPoint("RIGHT", btn, "RIGHT", -15, 0)
        lbl:SetJustifyH("LEFT")
        btn.label = lbl

        local arrow = btn:CreateFontString(nil, "OVERLAY")
        Theme:ApplyFont(arrow, 0.65, 0.75, 0.88, 9)
        arrow:SetPoint("RIGHT", btn, "RIGHT", -5, 0)
        arrow:SetText("v")
        btn.arrow = arrow

        btn:SetScript("OnClick", function(self)
            if onClick then onClick(self) end
        end)
        return btn
    end

    local viewSessionsBtn = CreateFlatButton(frame, 92, 20, Theme.COLORS.HEADER_BLUE, function()
        FarmWindow.activeView = "sessions"
        FarmWindow:Refresh()
    end)
    viewSessionsBtn:SetPoint("LEFT", frame, "TOPLEFT", 10, toolbarY)
    frame.viewSessionsBtn = viewSessionsBtn

    local viewZonesBtn = CreateFlatButton(frame, 108, 20, Theme.COLORS.ACCENT_GREEN, function()
        FarmWindow.activeView = "zones"
        FarmWindow.zonesScroll = 0
        FarmWindow:Refresh()
    end)
    viewZonesBtn:SetPoint("LEFT", viewSessionsBtn, "RIGHT", 5, 0)
    frame.viewZonesBtn = viewZonesBtn

    local charFilterBtn = CreateFilterPill(frame, 158, 20, function(btn)
        if not ns.FarmSessions or not ns.Menu then
            return
        end
        local L = ns.L
        local chars = ns.FarmSessions:GetCharacters()
        local items = {
            {
                type = "radio",
                text = L["FARM_FILTER_ALL_CHARS"],
                isChecked = function()
                    return ns.FarmSessions:GetFilterChar() == "ALL"
                end,
                func = function()
                    ns.FarmSessions:SetFilterChar("ALL")
                end,
            },
        }
        if #chars > 0 then
            table.insert(items, { type = "divider" })
            for _, ck in ipairs(chars) do
                local charKey = ck
                table.insert(items, {
                    type = "radio",
                    text = charKey,
                    isChecked = function()
                        return ns.FarmSessions:GetFilterChar() == charKey
                    end,
                    func = function()
                        ns.FarmSessions:SetFilterChar(charKey)
                    end,
                })
            end
        end
        ns.Menu:Open(btn, items, false)
    end)
    charFilterBtn:SetPoint("LEFT", viewZonesBtn, "RIGHT", 18, 0)
    frame.charFilterBtn = charFilterBtn

    local priceModeBtn = CreateFilterPill(frame, 128, 20, function()
        if ns.FarmSessions then
            ns.FarmSessions:TogglePriceMode()
        end
    end)
    priceModeBtn:SetPoint("LEFT", charFilterBtn, "RIGHT", 6, 0)
    frame.priceModeBtn = priceModeBtn

    local countText = frame:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(countText, 0.65, 0.65, 0.65, 12)
    Theme:SetSingleLine(countText)
    countText:SetPoint("RIGHT", frame, "TOPRIGHT", -12, toolbarY)
    countText:SetJustifyH("RIGHT")
    frame.countText = countText

    yCursor = yCursor - TOOLBAR_H

    -- 5. Scrollable Table Container (Header + Rows + Vertical & Horizontal Scrollbars)
    local tableArea = CreateFrame("Frame", nil, frame)
    tableArea:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, yCursor)
    tableArea:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -10, FOOTER_H + 4)
    frame.tableArea = tableArea

    -- Header ScrollFrame (clips & syncs horizontal scroll with rows)
    local headerScroll = CreateFrame("ScrollFrame", nil, tableArea)
    headerScroll:SetHeight(COL_HEADER_H)
    headerScroll:SetPoint("TOPLEFT", tableArea, "TOPLEFT", 0, 0)
    headerScroll:SetPoint("TOPRIGHT", tableArea, "TOPRIGHT", 0, 0)
    frame.headerScroll = headerScroll

    local colHeaderContent = CreateFrame("Frame", nil, headerScroll)
    colHeaderContent:SetSize(FarmWindow.tableContentWidth, COL_HEADER_H)
    local colBg = Theme:CreateSolidTexture(colHeaderContent, "BACKGROUND", 0.08, 0.11, 0.14, 0.85)
    colBg:SetAllPoints(colHeaderContent)
    headerScroll:SetScrollChild(colHeaderContent)
    frame.colHeaderContent = colHeaderContent

    frame.colButtons = {}
    local xOff = 4
    for _, col in ipairs(COLUMNS) do
        local colBtn = CreateFrame("Button", nil, colHeaderContent)
        colBtn:SetSize(col.width, COL_HEADER_H)
        colBtn:SetPoint("LEFT", colHeaderContent, "LEFT", xOff, 0)
        if col.sortable then
            local hl = Theme:CreateSolidTexture(colBtn, "HIGHLIGHT", Theme.COLORS.HEADER_BLUE[1], Theme.COLORS.HEADER_BLUE[2], Theme.COLORS.HEADER_BLUE[3], 0.18)
            hl:SetAllPoints(colBtn)
            local sortKey = col.key
            colBtn:SetScript("OnClick", function()
                if ns.FarmSessions then
                    ns.FarmSessions:SetSort(sortKey)
                end
            end)
        end
        local lbl = colBtn:CreateFontString(nil, "OVERLAY")
        Theme:ApplyFont(lbl, Theme.COLORS.HEADER_BLUE_TEXT[1], Theme.COLORS.HEADER_BLUE_TEXT[2], Theme.COLORS.HEADER_BLUE_TEXT[3], 12)
        Theme:SetSingleLine(lbl)
        lbl:SetPoint("LEFT", colBtn, "LEFT", 3, 0)
        lbl:SetPoint("RIGHT", colBtn, "RIGHT", -3, 0)
        lbl:SetJustifyH(col.align)
        colBtn.label = lbl
        colBtn.colDef = col
        table.insert(frame.colButtons, colBtn)
        xOff = xOff + col.width
    end

    -- Rows ScrollFrame
    local rowsScroll = CreateFrame("ScrollFrame", nil, tableArea)
    rowsScroll:SetPoint("TOPLEFT", headerScroll, "BOTTOMLEFT", 0, -2)
    rowsScroll:SetPoint("BOTTOMRIGHT", tableArea, "BOTTOMRIGHT", 0, 0)
    rowsScroll:EnableMouseWheel(true)
    frame.rowsScroll = rowsScroll

    local rowsContent = CreateFrame("Frame", nil, rowsScroll)
    rowsContent:SetSize(FarmWindow.tableContentWidth, ROW_HEIGHT)
    rowsScroll:SetScrollChild(rowsContent)
    frame.rowsContent = rowsContent
    frame.rows = {}

    -- Best Zones Ranked Panel (shares tableArea space when activeView == "zones")
    local zonesPanel = CreateFrame("Frame", nil, tableArea)
    zonesPanel:SetAllPoints(tableArea)
    zonesPanel:Hide()
    frame.zonesPanel = zonesPanel

    local zHdr = CreateFrame("Frame", nil, zonesPanel)
    zHdr:SetHeight(COL_HEADER_H)
    zHdr:SetPoint("TOPLEFT", zonesPanel, "TOPLEFT", 0, 0)
    zHdr:SetPoint("TOPRIGHT", zonesPanel, "TOPRIGHT", 0, 0)
    local zHdrBg = Theme:CreateSolidTexture(zHdr, "BACKGROUND", 0.08, 0.11, 0.14, 0.85)
    zHdrBg:SetAllPoints(zHdr)

    local ZONE_COLS = {
        { key = "zone", labelKey = "FARM_ZONE_COL_ZONE", x = 8, w = 265, align = "LEFT" },
        { key = "runs", labelKey = "FARM_ZONE_COL_RUNS", x = 278, w = 54, align = "RIGHT" },
        { key = "totalElapsed", labelKey = "FARM_ZONE_COL_TIME", x = 338, w = 86, align = "RIGHT" },
        { key = "avgXph", labelKey = "FARM_ZONE_COL_AVG_XPH", x = 430, w = 110, align = "RIGHT" },
        { key = "avgGph", labelKey = "FARM_ZONE_COL_AVG_GPH", x = 546, w = 132, align = "RIGHT" },
        { key = "totalGold", labelKey = "FARM_ZONE_COL_TOTAL_GOLD", x = 684, w = 128, align = "RIGHT" },
    }
    frame.zoneColDefs = ZONE_COLS
    frame.zoneColBtns = {}
    for i, col in ipairs(ZONE_COLS) do
        local cBtn = CreateFrame("Button", nil, zHdr)
        cBtn:SetSize(col.w, COL_HEADER_H)
        cBtn:SetPoint("LEFT", zHdr, "LEFT", col.x, 0)
        local hl = Theme:CreateSolidTexture(cBtn, "HIGHLIGHT", Theme.COLORS.ACCENT_GREEN[1], Theme.COLORS.ACCENT_GREEN[2], Theme.COLORS.ACCENT_GREEN[3], 0.18)
        hl:SetAllPoints(cBtn)
        local sKey = col.key
        cBtn:SetScript("OnClick", function()
            FarmWindow.zonesSortBy = sKey
            FarmWindow.zonesScroll = 0
            FarmWindow:Refresh()
        end)
        local lbl = cBtn:CreateFontString(nil, "OVERLAY")
        Theme:ApplyFont(lbl, Theme.COLORS.ACCENT_GREEN[1], Theme.COLORS.ACCENT_GREEN[2], Theme.COLORS.ACCENT_GREEN[3], 11)
        Theme:SetSingleLine(lbl)
        lbl:SetAllPoints(cBtn)
        lbl:SetJustifyH(col.align)
        cBtn.label = lbl
        cBtn.colDef = col
        frame.zoneColBtns[i] = cBtn
    end

    local zBody = CreateFrame("Frame", nil, zonesPanel)
    zBody:SetPoint("TOPLEFT", zHdr, "BOTTOMLEFT", 0, -2)
    zBody:SetPoint("BOTTOMRIGHT", zonesPanel, "BOTTOMRIGHT", 0, 0)
    zBody:EnableMouseWheel(true)
    zBody:SetScript("OnMouseWheel", function(_, delta)
        if delta > 0 then
            FarmWindow.zonesScroll = math.max(0, FarmWindow.zonesScroll - 2)
        else
            FarmWindow.zonesScroll = FarmWindow.zonesScroll + 2
        end
        FarmWindow:Refresh()
    end)
    frame.zonesBody = zBody

    frame.zonesScrollBar = Theme:CreateScrollBar(zBody, Theme.COLORS.ACCENT_GREEN, function(newOffset)
        FarmWindow.zonesScroll = newOffset
        FarmWindow:Refresh()
    end)

    local zEmpty = zBody:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(zEmpty, 0.58, 0.64, 0.72, 11)
    zEmpty:SetPoint("CENTER", zBody, "CENTER", 0, 0)
    frame.zonesEmpty = zEmpty

    frame.zoneRows = {}
    for i = 1, 20 do
        local row = CreateFrame("Frame", nil, zBody)
        row:SetHeight(ROW_HEIGHT)
        row:SetPoint("TOPLEFT", zBody, "TOPLEFT", 0, -((i - 1) * ROW_HEIGHT))
        row:SetPoint("TOPRIGHT", zBody, "TOPRIGHT", -8, -((i - 1) * ROW_HEIGHT))
        row:EnableMouse(true)

        local bg = Theme:CreateSolidTexture(row, "BACKGROUND", 0.07, 0.08, 0.10, (i % 2 == 0) and 0.42 or 0.22)
        bg:SetAllPoints(row)
        local hl = Theme:CreateSolidTexture(row, "HIGHLIGHT", Theme.COLORS.ACCENT_GREEN[1], Theme.COLORS.ACCENT_GREEN[2], Theme.COLORS.ACCENT_GREEN[3], 0.14)
        hl:SetAllPoints(row)

        row.cols = {}
        for j, col in ipairs(ZONE_COLS) do
            local fs = row:CreateFontString(nil, "OVERLAY")
            Theme:ApplyFont(fs, 0.92, 0.92, 0.92, 11)
            Theme:SetSingleLine(fs)
            fs:SetPoint("LEFT", row, "LEFT", col.x, 0)
            fs:SetWidth(col.w)
            fs:SetJustifyH(col.align)
            row.cols[j] = fs
        end

        row:SetScript("OnEnter", function(self)
            local z = self.zoneData
            if not z or not GameTooltip then return end
            local L = ns.L
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:ClearLines()
            GameTooltip:AddLine(z.zone or "--", 0.42, 0.95, 0.55)
            GameTooltip:AddDoubleLine(L["FARM_ZONE_COL_RUNS"] or "Runs:", tostring(z.runs or 0), 0.78, 0.84, 0.90, 1, 1, 1)
            GameTooltip:AddDoubleLine(L["FARM_ZONE_COL_TIME"] or "Total Time:", Format.Time(z.totalElapsed or 0), 0.78, 0.84, 0.90, 1, 1, 1)
            GameTooltip:AddDoubleLine(L["FARM_ZONE_COL_AVG_GPH"] or "Avg Gold/h:", Format.Money(z.avgGph or 0), 0.78, 0.84, 0.90, 1.00, 0.84, 0.30)
            GameTooltip:AddDoubleLine(L["FARM_ZONE_TT_BEST_GPH"] or "Best Run Gold/h:", Format.Money(math.floor((z.bestGph or 0) + 0.5)), 0.78, 0.84, 0.90, 1.00, 0.92, 0.45)
            GameTooltip:AddDoubleLine(L["FARM_ZONE_COL_AVG_XPH"] or "Avg XP/h:", Format.Number(z.avgXph or 0), 0.78, 0.84, 0.90, 0.55, 0.95, 0.65)
            GameTooltip:AddDoubleLine(L["FARM_ZONE_TT_MOBS_ITEMS"] or "Mobs / Items:", string.format("%s / %s", Format.Number(z.totalMobs or 0), Format.Number(z.totalItems or 0)), 0.78, 0.84, 0.90, 0.90, 0.92, 0.96)
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)

        row:Hide()
        frame.zoneRows[i] = row
    end

    -- Empty state text
    local emptyText = tableArea:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(emptyText, 0.62, 0.62, 0.62, 13)
    emptyText:SetPoint("CENTER", rowsScroll, "CENTER", 0, 0)
    emptyText:SetJustifyH("CENTER")
    frame.emptyText = emptyText

    -- Vertical & Horizontal Custom Scrollbars
    local vScrollBar = CreateCustomScrollbar(tableArea, true, function(val)
        FarmWindow.vScroll = val
        rowsScroll:SetVerticalScroll(val)
    end)
    frame.vScrollBar = vScrollBar

    local hScrollBar = CreateCustomScrollbar(tableArea, false, function(val)
        FarmWindow.hScroll = val
        rowsScroll:SetHorizontalScroll(val)
        headerScroll:SetHorizontalScroll(val)
    end)
    frame.hScrollBar = hScrollBar

    rowsScroll:SetScript("OnMouseWheel", function(_, delta)
        if vScrollBar.maxScroll <= 0 then
            return
        end
        local step = ROW_HEIGHT * 2
        local newVal = math.max(0, math.min(vScrollBar.maxScroll, FarmWindow.vScroll - (delta * step)))
        FarmWindow.vScroll = newVal
        rowsScroll:SetVerticalScroll(newVal)
        vScrollBar:SetMetrics(rowsScroll:GetHeight(), rowsContent:GetHeight(), newVal)
    end)

    -- 6. Footer bar + Bottom-Right Resize Grip
    local footerDiv = Theme:CreateSolidTexture(frame, "ARTWORK", Theme.COLORS.HEADER_BLUE[1], Theme.COLORS.HEADER_BLUE[2], Theme.COLORS.HEADER_BLUE[3], 0.25)
    footerDiv:SetHeight(1)
    footerDiv:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 10, FOOTER_H)
    footerDiv:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -10, FOOTER_H)

    local footerHint = frame:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(footerHint, 0.60, 0.60, 0.60, 11)
    Theme:SetSingleLine(footerHint)
    footerHint:SetPoint("LEFT", frame, "BOTTOMLEFT", 12, math.floor(FOOTER_H / 2))
    footerHint:SetPoint("RIGHT", frame, "BOTTOMRIGHT", -24, math.floor(FOOTER_H / 2))
    footerHint:SetJustifyH("LEFT")
    frame.footerHint = footerHint

    frame.resizeGrip = CreateCornerResizeGrip(frame, function()
        frame:SetSize(DEFAULT_WIDTH, DEFAULT_HEIGHT)
        SaveWindowSize(DEFAULT_WIDTH, DEFAULT_HEIGHT)
        FarmWindow:UpdateLayout()
    end)

    FarmWindow.frame = frame
    FarmWindow:RefreshLabels()
    FarmWindow:UpdateLayout()
    return frame
end

function FarmWindow:AutoFitColumns()
    local frame = self.frame
    if not frame or not frame.colButtons then
        return
    end

    local runsCount = #(self.cachedRuns or {})
    local totalW = 8

    for cIdx, col in ipairs(COLUMNS) do
        local w
        if col.fixedWidth then
            w = col.fixedWidth
        else
            local colBtn = frame.colButtons[cIdx]
            local maxW = (colBtn and MeasureFontStringWidth(colBtn.label) or 30) + 18
            for i = 1, runsCount do
                local row = frame.rows[i]
                local cell = row and row.cells and row.cells[col.key]
                if cell then
                    local cw = MeasureFontStringWidth(cell) + 14
                    if cw > maxW then
                        maxW = cw
                    end
                end
            end
            w = math.max(col.minWidth or 44, math.min(col.maxWidth or 360, math.ceil(maxW)))
        end
        col.width = w
        totalW = totalW + w
    end

    self.tableContentWidth = totalW
    if frame.colHeaderContent then
        frame.colHeaderContent:SetWidth(totalW)
    end
    if frame.rowsContent then
        frame.rowsContent:SetWidth(totalW)
    end

    -- Reposition column header buttons
    local xOff = 4
    for cIdx, col in ipairs(COLUMNS) do
        local colBtn = frame.colButtons[cIdx]
        if colBtn then
            colBtn:ClearAllPoints()
            colBtn:SetSize(col.width, COL_HEADER_H)
            colBtn:SetPoint("LEFT", frame.colHeaderContent, "LEFT", xOff, 0)
        end
        xOff = xOff + col.width
    end

    -- Reposition cells & action buttons inside every created row
    for i = 1, #frame.rows do
        local row = frame.rows[i]
        row:SetWidth(totalW)
        local cellX = 4
        for _, col in ipairs(COLUMNS) do
            if col.key ~= "actions" then
                local cell = row.cells[col.key]
                if cell then
                    cell:ClearAllPoints()
                    cell:SetPoint("LEFT", row, "LEFT", cellX + 3, 0)
                    cell:SetWidth(col.width - 6)
                end
            else
                if row.actionBtn then
                    row.actionBtn:ClearAllPoints()
                    row.actionBtn:SetPoint("LEFT", row, "LEFT", cellX + 2, 0)
                end
                if row.finBtn and row.actionBtn then
                    row.finBtn:ClearAllPoints()
                    row.finBtn:SetPoint("LEFT", row.actionBtn, "RIGHT", 3, 0)
                end
                if row.delBtn then
                    row.delBtn:ClearAllPoints()
                    row.delBtn:SetPoint("RIGHT", row, "LEFT", cellX + col.width - 2, 0)
                end
                if row.viewBtn and row.delBtn then
                    row.viewBtn:ClearAllPoints()
                    row.viewBtn:SetPoint("RIGHT", row.delBtn, "LEFT", -3, 0)
                end
            end
            cellX = cellX + col.width
        end
    end
end

function FarmWindow:UpdateLayout()
    local frame = self.frame
    if not frame then
        return
    end

    local fw = frame:GetWidth() or DEFAULT_WIDTH
    local contentW = self.tableContentWidth or ComputeTotalColumnsWidth()

    -- Adapt Name & Zone EditBox widths to current window width so controls never overlap
    local nameLblW = math.max(40, (frame.nameLabel:GetStringWidth() or 46))
    local zoneLblW = math.max(32, (frame.zoneLabel:GetStringWidth() or 36))
    local fixedNewBarW = 12 + nameLblW + 6 + 10 + zoneLblW + 6 + 4 + 24 + 10 + 96 + 12
    local availBoxesW = math.max(120, fw - fixedNewBarW)
    local nameW = math.max(60, math.floor(availBoxesW * 0.52))
    local zoneW = math.max(60, availBoxesW - nameW)
    frame.nameBox:SetWidth(nameW)
    frame.zoneBox:SetWidth(zoneW)

    -- Compute whether vertical / horizontal scrollbars are needed
    local areaW = (frame.tableArea:GetWidth() or (fw - 20))
    local areaH = (frame.tableArea:GetHeight() or 220)
    local contentH = math.max(ROW_HEIGHT, (#(self.cachedRuns or {}) * ROW_HEIGHT))

    local baseRowsH = math.max(1, areaH - COL_HEADER_H - 2)
    local needH = (contentW > areaW + 1)
    local rowsViewH = baseRowsH - (needH and (SCROLLBAR_THICKNESS + 2) or 0)
    local needV = (contentH > rowsViewH + 1)
    local rowsViewW = areaW - (needV and (SCROLLBAR_THICKNESS + 2) or 0)

    -- Re-check horizontal need after reserving vertical scrollbar width
    if not needH and (contentW > rowsViewW + 1) then
        needH = true
        rowsViewH = baseRowsH - (SCROLLBAR_THICKNESS + 2)
        if not needV and (contentH > rowsViewH + 1) then
            needV = true
            rowsViewW = areaW - (SCROLLBAR_THICKNESS + 2)
        end
    end

    local rightInset = needV and -(SCROLLBAR_THICKNESS + 2) or 0
    local bottomInset = needH and (SCROLLBAR_THICKNESS + 2) or 0

    frame.headerScroll:ClearAllPoints()
    frame.headerScroll:SetPoint("TOPLEFT", frame.tableArea, "TOPLEFT", 0, 0)
    frame.headerScroll:SetPoint("TOPRIGHT", frame.tableArea, "TOPRIGHT", rightInset, 0)

    frame.rowsScroll:ClearAllPoints()
    frame.rowsScroll:SetPoint("TOPLEFT", frame.headerScroll, "BOTTOMLEFT", 0, -2)
    frame.rowsScroll:SetPoint("BOTTOMRIGHT", frame.tableArea, "BOTTOMRIGHT", rightInset, bottomInset)

    frame.rowsContent:SetSize(contentW, contentH)

    -- Vertical scrollbar positioning & metrics
    if needV then
        frame.vScrollBar:ClearAllPoints()
        frame.vScrollBar:SetWidth(SCROLLBAR_THICKNESS)
        frame.vScrollBar:SetPoint("TOPRIGHT", frame.tableArea, "TOPRIGHT", 0, -(COL_HEADER_H + 2))
        frame.vScrollBar:SetPoint("BOTTOMRIGHT", frame.tableArea, "BOTTOMRIGHT", 0, bottomInset)
        frame.vScrollBar:Show()
        self.vScroll = frame.vScrollBar:SetMetrics(rowsViewH, contentH, self.vScroll)
    else
        frame.vScrollBar:Hide()
        frame.vScrollBar:SetMetrics(rowsViewH, contentH, 0)
        self.vScroll = 0
    end
    frame.rowsScroll:SetVerticalScroll(self.vScroll)

    -- Horizontal scrollbar positioning & metrics
    if needH then
        frame.hScrollBar:ClearAllPoints()
        frame.hScrollBar:SetHeight(SCROLLBAR_THICKNESS)
        frame.hScrollBar:SetPoint("BOTTOMLEFT", frame.tableArea, "BOTTOMLEFT", 0, 0)
        frame.hScrollBar:SetPoint("BOTTOMRIGHT", frame.tableArea, "BOTTOMRIGHT", rightInset, 0)
        frame.hScrollBar:Show()
        self.hScroll = frame.hScrollBar:SetMetrics(rowsViewW, contentW, self.hScroll)
    else
        frame.hScrollBar:Hide()
        frame.hScrollBar:SetMetrics(rowsViewW, contentW, 0)
        self.hScroll = 0
    end
    frame.rowsScroll:SetHorizontalScroll(self.hScroll)
    frame.headerScroll:SetHorizontalScroll(self.hScroll)
end

function FarmWindow:RefreshLabels()
    local frame = self.frame
    if not frame then
        return
    end
    local L = ns.L
    frame.titleText:SetText(L["FARM_WINDOW_TITLE"])
    frame.nameLabel:SetText(L["FARM_LABEL_NAME"])
    frame.zoneLabel:SetText(L["FARM_LABEL_ZONE"])
    frame.startBtn.label:SetText(L["FARM_BTN_START"])
    frame.activeBar.finishBtn.label:SetText(L["FARM_BTN_FINISH"])
    frame.emptyText:SetText(L["FARM_EMPTY_LIST"])
    frame.footerHint:SetText(L["FARM_FOOTER_HINT"])
    self:Refresh()
    self:UpdateLayout()
end

function FarmWindow:RefreshActiveBanner()
    local frame = self.frame
    if not frame or not ns.FarmSessions then
        return
    end
    local L = ns.L
    local fs = ns.FarmSessions
    local state, run = fs:GetActiveState()
    local bar = frame.activeBar

    if run and (state == "running" or state == "paused") then
        local mode = fs:GetPriceMode()
        local elapsed = fs:GetRunElapsed(run)
        local xph, gph = fs:GetRunRates(run, mode)
        local totalGold = fs:GetRunGoldTotal(run, mode)

        local tag = GetStatusTag(run)
        local summary = string.format(
            "%s  |cffffffff%s|r  |cffaaaaaa(%s)|r  |  %s  |  |cff8cf273%s XP/h|r  |  |cffffd647%s/h|r (%s)",
            tag,
            run.name or "--",
            run.zone or "--",
            Format.Time(elapsed),
            Format.Number(xph),
            Format.Money(gph),
            Format.Money(totalGold)
        )
        bar.infoText:SetText(summary)
        bar.pauseResumeBtn:Show()
        bar.finishBtn:Show()

        if state == "running" then
            bar.pauseResumeBtn.label:SetText(L["FARM_BTN_PAUSE"])
            frame.headerStatus:SetText("|cff26f226" .. L["FARM_HEADER_RUNNING"] .. "|r")
        else
            bar.pauseResumeBtn.label:SetText(L["FARM_BTN_RESUME"])
            frame.headerStatus:SetText("|cffffd647" .. L["FARM_HEADER_PAUSED"] .. "|r")
        end
    else
        bar.infoText:SetText("|cff999999" .. L["FARM_NO_ACTIVE_HINT"] .. "|r")
        bar.pauseResumeBtn:Hide()
        bar.finishBtn:Hide()
        frame.headerStatus:SetText("")
    end
end

function FarmWindow:RenderRows()
    local frame = self.frame
    if not frame or not ns.FarmSessions then
        return
    end
    local L = ns.L
    local fs = ns.FarmSessions
    local runs = self.cachedRuns or {}
    local mode = fs:GetPriceMode()
    local activeState, activeRun = fs:GetActiveState()

    if #runs == 0 then
        frame.emptyText:Show()
    else
        frame.emptyText:Hide()
    end

    for i = 1, #runs do
        local row = frame.rows[i]
        if not row then
            row = CreateRowWidget(frame.rowsContent, i)
            frame.rows[i] = row
        end

        local run = runs[i]
        row.runData = run
        local elapsed = fs:GetRunElapsed(run)
        local xph, gph = fs:GetRunRates(run, mode)
        local isRunningRow = (activeState == "running" and activeRun and activeRun.id == run.id)
        local isPausedActiveRow = (activeState == "paused" and activeRun and activeRun.id == run.id)

        if isRunningRow then
            Theme:SetSolidColor(row.bgTex, 0.10, 0.24, 0.12, 0.55)
        elseif isPausedActiveRow then
            Theme:SetSolidColor(row.bgTex, 0.24, 0.20, 0.08, 0.50)
        else
            Theme:SetSolidColor(row.bgTex, 0.07, 0.08, 0.10, (i % 2 == 0) and 0.42 or 0.22)
        end

        local nameStr = run.name or "--"
        if run.zone and run.zone ~= "" and run.zone ~= run.name then
            nameStr = nameStr .. " |cff888888(" .. run.zone .. ")|r"
        end
        if isRunningRow then
            nameStr = "|cff26f226" .. L["FARM_STATUS_RUNNING"] .. "|r " .. nameStr
        elseif isPausedActiveRow then
            nameStr = "|cffffd647" .. L["FARM_STATUS_PAUSED"] .. "|r " .. nameStr
        end

        row.cells.name:SetText(nameStr)
        row.cells.character:SetText(run.character or "--")
        row.cells.elapsed:SetText(Format.Time(elapsed))
        row.cells.xph:SetText("|cff8cf273" .. Format.Number(xph) .. "|r")
        row.cells.gph:SetText(Format.Money(gph))
        row.cells.gold:SetText(Format.Money(fs:GetRunGoldTotal(run, mode)))
        row.cells.updatedAt:SetText("|cff999999" .. FormatShortDate(run.updatedAt or run.createdAt) .. "|r")

        if isRunningRow then
            row.actionBtn.label:SetText(L["FARM_ROW_PAUSE"])
            row.actionBtn:SetAccent(Theme.COLORS.GOLD_YELLOW)
            row.finBtn.label:SetText(L["FARM_ROW_FINISH"])
            row.finBtn:Show()
        elseif isPausedActiveRow then
            row.actionBtn.label:SetText(L["FARM_BTN_RESUME"])
            row.actionBtn:SetAccent(Theme.COLORS.GOLD_YELLOW)
            row.finBtn.label:SetText(L["FARM_ROW_FINISH"])
            row.finBtn:Show()
        else
            row.actionBtn.label:SetText(L["FARM_ROW_RESUME"])
            row.actionBtn:SetAccent(Theme.COLORS.ACCENT_GREEN)
            row.finBtn:Hide()
        end

        row:Show()
    end

    for i = #runs + 1, #frame.rows do
        frame.rows[i].runData = nil
        frame.rows[i]:Hide()
    end
end

function FarmWindow:RefreshLiveValues()
    if not self.frame or not self.frame:IsShown() then
        return
    end
    self:RefreshActiveBanner()
    self:RenderRows()
end

function FarmWindow:Refresh()
    local frame = self.frame
    if not frame or not ns.FarmSessions then
        return
    end
    local L = ns.L
    local fs = ns.FarmSessions

    -- Update filter & price mode button labels
    local filterChar = fs:GetFilterChar()
    if filterChar == "ALL" then
        frame.charFilterBtn.label:SetText(L["FARM_FILTER_PREFIX"] .. L["FARM_FILTER_ALL_CHARS"])
    else
        frame.charFilterBtn.label:SetText(L["FARM_FILTER_PREFIX"] .. filterChar)
    end

    local mode = fs:GetPriceMode()
    if mode == "vendor" then
        frame.priceModeBtn.label:SetText(L["FARM_PRICE_MODE_VENDOR"])
    else
        frame.priceModeBtn.label:SetText(L["FARM_PRICE_MODE_AH"])
    end

    if frame.viewSessionsBtn and frame.viewZonesBtn then
        frame.viewSessionsBtn.label:SetText(L["FARM_VIEW_SESSIONS"] or "Sessions")
        frame.viewZonesBtn.label:SetText(L["FARM_VIEW_BEST_ZONES"] or "Best Zones")
        local isZones = (self.activeView == "zones")
        frame.viewSessionsBtn:SetAccent(isZones and { 0.45, 0.52, 0.62 } or Theme.COLORS.HEADER_BLUE)
        frame.viewZonesBtn:SetAccent(isZones and Theme.COLORS.ACCENT_GREEN or { 0.45, 0.52, 0.62 })
    end

    if self.activeView == "zones" and frame.zonesPanel then
        frame.headerScroll:Hide()
        frame.rowsScroll:Hide()
        if frame.vScrollBar then frame.vScrollBar:Hide() end
        if frame.hScrollBar then frame.hScrollBar:Hide() end
        frame.zonesPanel:Show()

        for _, cBtn in ipairs(frame.zoneColBtns) do
            local def = cBtn.colDef
            local base = L[def.labelKey] or def.key
            if self.zonesSortBy == def.key then
                cBtn.label:SetText(base .. " v")
            else
                cBtn.label:SetText(base)
            end
        end

        local zones = fs:GetBestZonesSummary(mode, filterChar, self.zonesSortBy)
        frame.countText:SetText(string.format(L["FARM_ZONES_COUNT_FMT"] or "%d zones ranked", #zones))

        local bodyH = math.max(ROW_HEIGHT, frame.zonesBody:GetHeight() or 220)
        local visibleCap = math.max(1, math.min(20, math.floor(bodyH / ROW_HEIGHT)))
        local maxScroll = math.max(0, #zones - visibleCap)
        if self.zonesScroll > maxScroll then
            self.zonesScroll = maxScroll
        end
        if frame.zonesScrollBar then
            frame.zonesScrollBar:Update(self.zonesScroll, visibleCap, #zones)
        end

        if #zones == 0 then
            frame.zonesEmpty:SetText(L["FARM_ZONES_EMPTY"] or "No farm sessions recorded yet.")
            frame.zonesEmpty:Show()
            for i = 1, #frame.zoneRows do frame.zoneRows[i]:Hide() end
        else
            frame.zonesEmpty:Hide()
            for i = 1, #frame.zoneRows do
                local row = frame.zoneRows[i]
                local idx = i + self.zonesScroll
                local z = (i <= visibleCap) and zones[idx] or nil
                if z then
                    row.zoneData = z
                    local rankTag = (idx == 1 and "|cffffd700#1|r ")
                        or (idx == 2 and "|cffcfd8dc#2|r ")
                        or (idx == 3 and "|cffcd7f32#3|r ")
                        or ("|cff778899#" .. idx .. "|r ")
                    row.cols[1]:SetText(rankTag .. (z.zone or "--"))
                    row.cols[2]:SetText(tostring(z.runs or 0))
                    row.cols[3]:SetText(Format.Time(z.totalElapsed or 0))
                    row.cols[4]:SetText("|cff8cf273" .. Format.Number(z.avgXph or 0) .. "|r")
                    row.cols[5]:SetText("|cffffd647" .. Format.Money(z.avgGph or 0) .. "|r")
                    row.cols[6]:SetText(Format.Money(z.totalGold or 0))
                    row:Show()
                else
                    row.zoneData = nil
                    row:Hide()
                end
            end
        end

        self:RefreshActiveBanner()
        return
    end

    if frame.zonesPanel then
        frame.zonesPanel:Hide()
    end
    frame.headerScroll:Show()
    frame.rowsScroll:Show()

    -- Update sort indicators on column headers
    local sortBy, sortDesc = fs:GetSortConfig()
    for _, colBtn in ipairs(frame.colButtons) do
        local def = colBtn.colDef
        local baseText = L[def.labelKey] or def.key
        if def.sortable and sortBy == def.key then
            colBtn.label:SetText(baseText .. (sortDesc and " v" or " ^"))
        else
            colBtn.label:SetText(baseText)
        end
    end

    self.cachedRuns = fs:GetFilteredSortedRuns()
    frame.countText:SetText(string.format(L["FARM_RUNS_COUNT_FMT"], #self.cachedRuns))

    self:RefreshActiveBanner()
    self:RenderRows()
    self:AutoFitColumns()
    self:UpdateLayout()
end

function FarmWindow:IsShown()
    return self.frame ~= nil and self.frame:IsShown()
end

function FarmWindow:Open()
    local frame = EnsureFrame()
    if ns.FarmSessions then
        local z = ns.FarmSessions:GetCurrentZoneInfo()
        frame.zoneBox:SetText(z or "")
    end
    frame:Show()
    self:Refresh()
end

function FarmWindow:Close()
    if self.frame then
        self.frame:Hide()
    end
end

function FarmWindow:Toggle()
    local frame = EnsureFrame()
    if frame:IsShown() then
        frame:Hide()
    else
        self:Open()
    end
end
