local _, ns = ...

local Theme = ns.Theme

local StackManager = {
    headerFrame = nil,
    footerFrame = nil,
    farmStatusBar = nil,
    cards = {},
    isResizing = false,
}
ns.StackManager = StackManager

local ICON_TAG = "|TInterface\\AddOns\\" .. (ns.addonName or "BananaFarm") .. "\\Media\\Icon:16:16:0:0|t "
local HEADER_BANANA_ICON = "Interface\\AddOns\\" .. (ns.addonName or "BananaFarm") .. "\\Media\\BananaIcon"

local function BuildMainDropdownMenu()
    local L = ns.L
    local isPaused = ns.Session and ns.Session:IsPaused() or false
    local isTrackerShown = ns.DB and ns.DB:IsWindowShown() or false
    local items = {
        {
            type = "title",
            text = ICON_TAG .. L["ADDON_NAME"],
        },
        {
            type = "button",
            text = isTrackerShown and L["MENU_HIDE_WINDOW"] or L["MENU_SHOW_WINDOW"],
            func = function()
                StackManager:ToggleWindow()
            end,
        },
        { type = "divider" },
        {
            type = "title",
            text = L["MENU_SESSION"],
        },
        {
            type = "button",
            text = isPaused and L["MENU_RESUME_SESSIONS"] or L["MENU_PAUSE_SESSIONS"],
            func = function()
                ns.Session:TogglePause(true)
            end,
        },
        {
            type = "button",
            text = L["MENU_RESET_ALL_SESSIONS"],
            func = function()
                ns.Session:ResetAll(true)
            end,
        },
        { type = "divider" },
        {
            type = "title",
            text = L["MENU_MODULES"],
        },
    }

    -- Section 1: Quick module visibility checkboxes (XP, and future Gold / Reputation)
    for _, mod in ns:IterateModules() do
        local modId = mod.id
        local modTitle = mod.titleKey and L[mod.titleKey] or (mod.title or mod.id)
        table.insert(items, {
            type = "checkbox",
            text = modTitle,
            isChecked = function()
                return ns.DB:IsModuleEnabled(modId)
            end,
            func = function()
                ns.DB:ToggleModule(modId)
            end,
        })
    end

    table.insert(items, { type = "divider" })

    -- Section 2: Per-module options (XP options, indicators, minimized priority indicator, etc.)
    table.insert(items, {
        type = "title",
        text = L["MENU_MODULE_SETTINGS"],
    })
    for _, mod in ns:IterateModules() do
        local modTitle = mod.titleKey and L[mod.titleKey] or (mod.title or mod.id)
        table.insert(items, {
            type = "submenu",
            text = modTitle,
            theme = Theme:GetModulePalette(mod),
            items = ns.BuildModuleMenuItems(mod, true),
        })
    end

    table.insert(items, { type = "divider" })

    -- Section 3: General tracker settings & actions
    table.insert(items, {
        type = "title",
        text = L["MENU_GENERAL"],
    })

    table.insert(items, {
        type = "button",
        text = L["MENU_FARM_SESSIONS"],
        func = function()
            if ns.FarmWindow then
                ns.FarmWindow:Open()
            end
        end,
    })

    table.insert(items, {
        type = "button",
        text = L["MENU_DAILY_PROGRESS"],
        func = function()
            if ns.ProgressWindow then
                ns.ProgressWindow:Open()
            end
        end,
    })

    table.insert(items, {
        type = "button",
        text = L["MENU_OPEN_OPTIONS"],
        func = function()
            if ns.OptionsWindow then
                ns.OptionsWindow:Open()
            end
        end,
    })

    local localeOptions = {
        { code = "enUS", labelKey = "LANG_ENUS" },
        { code = "esES", labelKey = "LANG_ESES" },
        { code = "auto", labelKey = "LANG_AUTO" },
    }
    local langItems = {}
    for _, opt in ipairs(localeOptions) do
        local optCode = opt.code
        table.insert(langItems, {
            type = "radio",
            text = L[opt.labelKey],
            isChecked = function()
                return ns.DB:GetLocale() == optCode
            end,
            func = function()
                ns.DB:SetLocale(optCode)
            end,
        })
    end
    table.insert(items, {
        type = "submenu",
        text = L["MENU_LANGUAGE"],
        items = langItems,
    })

    table.insert(items, {
        type = "checkbox",
        text = L["MENU_LOCK_WINDOW"],
        isChecked = function()
            return ns.DB:IsWindowLocked()
        end,
        func = function()
            local newLocked = not ns.DB:IsWindowLocked()
            ns.DB:SetWindowLocked(newLocked)
        end,
    })

    table.insert(items, {
        type = "button",
        text = L["MENU_CENTER_WINDOW"],
        func = function()
            StackManager:CenterWindow()
        end,
    })

    return items
end

function StackManager:OpenMainMenu(anchor, alignRight)
    if ns.Menu then
        ns.Menu:Open(anchor, BuildMainDropdownMenu(), alignRight ~= false)
    end
end

local function StartStackDrag()
    if not StackManager.headerFrame or StackManager.isResizing or ns.DB:IsWindowLocked() then
        return
    end
    StackManager.headerFrame:StartMoving()
end

local function StopStackDrag()
    if not StackManager.headerFrame then
        return
    end
    StackManager.headerFrame:StopMovingOrSizing()
    local point, _, relativePoint, xOfs, yOfs = StackManager.headerFrame:GetPoint()
    if point then
        ns.DB:SaveWindowPosition(point, relativePoint, xOfs, yOfs)
    end
end

local function PinHeaderTopLeft()
    local header = StackManager.headerFrame
    if not header or type(header.GetLeft) ~= "function" or type(header.GetTop) ~= "function" then
        return
    end
    local left = header:GetLeft()
    local top = header:GetTop()
    local uiTop = (UIParent and type(UIParent.GetTop) == "function" and UIParent:GetTop()) or nil
    if left and top and uiTop then
        header:ClearAllPoints()
        header:SetPoint("TOPLEFT", UIParent, "TOPLEFT", left, top - uiTop)
    end
end

function StackManager:SetWidth(newWidth, persist)
    local minW = Theme.MIN_WIDTH
    local maxW = Theme.MAX_WIDTH
    local clamped = math.max(minW, math.min(maxW, math.floor((newWidth or Theme.DEFAULT_WIDTH) + 0.5)))

    if persist ~= false then
        ns.DB:SetWindowWidth(clamped)
    else
        ns.DB:GetWindowConfig().width = clamped
    end

    if self.headerFrame then
        self.headerFrame:SetWidth(clamped)
    end
    for _, mod in ns:IterateModules() do
        local card = self.cards[mod.id]
        if card then
            card:SetWidth(clamped)
        end
    end
    if self.footerFrame then
        self.footerFrame:SetWidth(clamped)
    end
    if self.farmStatusBar then
        self.farmStatusBar:SetWidth(clamped)
    end
end

function StackManager:RefreshLockState()
    local locked = ns.DB:IsWindowLocked()
    if self.footerFrame then
        if self.footerFrame.lockBtn then
            self.footerFrame.lockBtn:SetLocked(locked)
        end
        if self.footerFrame.resizeBtn then
            self.footerFrame.resizeBtn:SetLocked(locked)
        end
    end
end

function StackManager:RefreshFarmButtonState()
    if not self.footerFrame or not self.footerFrame.farmBtn then
        return
    end
    local btn = self.footerFrame.farmBtn
    local state = (ns.FarmSessions and ns.FarmSessions:GetActiveState()) or "idle"
    local labelText = ns.L["FOOTER_FARM_BTN"] or "Farm"

    if state == "running" then
        btn.label:SetText("|cff26f226*|r " .. labelText)
        btn.label:SetTextColor(0.55, 0.95, 0.45)
    elseif state == "paused" then
        btn.label:SetText("|cffffd647*|r " .. labelText)
        btn.label:SetTextColor(1.00, 0.85, 0.28)
    else
        btn.label:SetText(labelText)
        btn.label:SetTextColor(0.68, 0.82, 0.92)
    end
    self:RefreshFarmStatusBar()
end

local function BuildFarmBarMetricMenu()
    local L = ns.L
    local cur = (ns.FarmSessions and ns.FarmSessions:GetBarMetric()) or "none"
    local opts = {
        { key = "none", labelKey = "FARM_BAR_METRIC_NONE" },
        { key = "xph", labelKey = "FARM_BAR_METRIC_XPH" },
        { key = "xp", labelKey = "FARM_BAR_METRIC_XP" },
        { key = "gph", labelKey = "FARM_BAR_METRIC_GPH" },
        { key = "gold", labelKey = "FARM_BAR_METRIC_GOLD" },
        { key = "name", labelKey = "FARM_BAR_METRIC_NAME" },
    }
    local items = {
        {
            type = "title",
            text = L["FARM_BAR_METRIC_MENU_TITLE"],
        },
    }
    for _, opt in ipairs(opts) do
        local k = opt.key
        table.insert(items, {
            type = "radio",
            text = L[opt.labelKey],
            isChecked = function()
                return cur == k
            end,
            func = function()
                if ns.FarmSessions then
                    ns.FarmSessions:SetBarMetric(k)
                end
            end,
        })
    end
    return items
end

function StackManager:RefreshFarmStatusBar()
    local bar = self.farmStatusBar
    if not bar then
        return
    end

    local state, run = "idle", nil
    if ns.FarmSessions then
        state, run = ns.FarmSessions:GetActiveState()
    end

    local isFarmOpen = ns.FarmWindow and ns.FarmWindow.IsShown and ns.FarmWindow:IsShown()
    if (state == "running" or state == "paused") and run and not isFarmOpen then
        local L = ns.L
        local fs = ns.FarmSessions
        local elapsed = fs:GetRunElapsed(run)
        local timeStr = ns.Format and ns.Format.Time(elapsed) or "00:00:00"
        if state == "running" then
            local pal = Theme:GetModulePalette("xp")
            Theme:ApplyCardStyle(bar, 0.82, 0.45, pal.accent, pal.cardBg)
            bar.leftText:SetTextColor(pal.accent[1], pal.accent[2], pal.accent[3])
            bar.leftText:SetText(L["FARM_BAR_LABEL"])
            bar.rightText:SetText("|cff26f226" .. L["FARM_STATUS_RUNNING"] .. "|r " .. timeStr)
        else
            local pal = Theme:GetModulePalette("gold")
            Theme:ApplyCardStyle(bar, 0.82, 0.45, pal.accent, pal.cardBg)
            bar.leftText:SetTextColor(pal.accent[1], pal.accent[2], pal.accent[3])
            bar.leftText:SetText(L["FARM_BAR_LABEL"])
            bar.rightText:SetText("|cffffd647" .. L["FARM_STATUS_PAUSED"] .. "|r " .. timeStr)
        end

        local metric = fs:GetBarMetric()
        if metric and metric ~= "none" then
            local mode = fs:GetPriceMode()
            local xph, gph = fs:GetRunRates(run, mode)
            local totalGold = fs:GetRunGoldTotal(run, mode)
            local mLabel, mVal = "", ""
            if metric == "xph" then
                mLabel = L["FARM_COL_XPH"] .. ":"
                mVal = "|cff8cf273" .. ns.Format.Number(xph) .. "|r"
            elseif metric == "xp" then
                mLabel = L["FARM_TT_XP"]
                mVal = "|cff8cf273" .. ns.Format.Number(run.xpGained or 0) .. "|r"
            elseif metric == "gph" then
                mLabel = L["FARM_COL_GPH"] .. ":"
                mVal = ns.Format.Money(gph)
            elseif metric == "gold" then
                mLabel = L["FARM_COL_GOLD"] .. ":"
                mVal = ns.Format.Money(totalGold)
            elseif metric == "name" then
                mLabel = L["FARM_LABEL_NAME"]
                mVal = "|cffffffff" .. (run.name or "--") .. "|r"
            end
            bar:SetHeight(Theme.FOOTER_HEIGHT + 15)
            bar.subLeftText:SetText(mLabel)
            bar.subRightText:SetText(mVal)
            bar.subLeftText:Show()
            bar.subRightText:Show()
        else
            bar:SetHeight(Theme.FOOTER_HEIGHT)
            bar.subLeftText:Hide()
            bar.subRightText:Hide()
        end

        bar:Show()
    else
        bar:Hide()
    end
end

function StackManager:RefreshPauseState()
    local isPaused = ns.Session and ns.Session:IsPaused() or false
    if self.headerFrame then
        if self.headerFrame.pauseBtn then
            self.headerFrame.pauseBtn:SetPaused(isPaused)
        end
        if self.headerFrame.titleText then
            if isPaused then
                local gold = Theme.COLORS.GOLD_YELLOW
                self.headerFrame.titleText:SetTextColor(gold[1], gold[2], gold[3])
                self.headerFrame.titleText:SetText(ns.L["ADDON_NAME"] .. ns.L["HEADER_PAUSED_TAG"])
            else
                local blueText = Theme.COLORS.HEADER_BLUE_TEXT
                self.headerFrame.titleText:SetTextColor(blueText[1], blueText[2], blueText[3])
                self.headerFrame.titleText:SetText(ns.L["ADDON_NAME"])
            end
        end
    end
end

function StackManager:Init()
    if self.headerFrame then
        return
    end

    local initialWidth = ns.DB:GetWindowWidth()

    -- Top window #1: Bluish title bar ("Banana Farm") + pause toggle + dropdown menu button
    local header = CreateFrame("Frame", "BananaFarmFrame", UIParent)
    header:SetSize(initialWidth, Theme.TOPBAR_HEIGHT)
    header:SetMovable(true)
    header:EnableMouse(true)
    header:SetClampedToScreen(true)
    header:RegisterForDrag("LeftButton")
    Theme:ApplyCardStyle(header, 0.82, 0.38, Theme.COLORS.HEADER_BLUE, Theme.COLORS.HEADER_BLUE_BG)

    local headerIcon = header:CreateTexture(nil, "ARTWORK")
    headerIcon:SetSize(16, 16)
    headerIcon:SetPoint("LEFT", header, "LEFT", Theme.PADDING_X - 2, 0)
    headerIcon:SetTexture(HEADER_BANANA_ICON)
    header.icon = headerIcon

    local blueText = Theme.COLORS.HEADER_BLUE_TEXT
    local title = header:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(title, blueText[1], blueText[2], blueText[3])
    Theme:SetSingleLine(title)
    title:SetPoint("LEFT", headerIcon, "RIGHT", 5, 0)
    title:SetJustifyH("LEFT")
    header.titleText = title

    local menuBtn = Theme:CreateDropdownButton(
        header,
        function()
            return ns.L["TOOLTIP_MODULES_MENU"]
        end,
        function(btn)
            ns.Menu:Open(btn, BuildMainDropdownMenu(), true)
        end
    )
    menuBtn:SetPoint("RIGHT", header, "RIGHT", -6, 0)
    header.menuBtn = menuBtn

    local pauseBtn = Theme:CreatePauseButton(
        header,
        function()
            return (ns.Session and ns.Session:IsPaused()) and ns.L["TOOLTIP_RESUME"] or ns.L["TOOLTIP_PAUSE"]
        end,
        function()
            ns.Session:TogglePause(true)
        end
    )
    pauseBtn:SetPoint("RIGHT", menuBtn, "LEFT", -4, 0)
    header.pauseBtn = pauseBtn

    title:SetPoint("RIGHT", pauseBtn, "LEFT", -6, 0)

    header:SetScript("OnDragStart", StartStackDrag)
    header:SetScript("OnDragStop", StopStackDrag)
    header:SetScript("OnMouseUp", function(frame, button)
        if button == "RightButton" then
            ns.Menu:Open(frame, BuildMainDropdownMenu(), false)
        end
    end)

    self.headerFrame = header

    -- Bottom bar: Options menu button (left) + Lock toggle & Horizontal resize handle (right)
    local footer = CreateFrame("Frame", "BananaFarmFooterFrame", header)
    footer:SetSize(initialWidth, Theme.FOOTER_HEIGHT)
    footer:EnableMouse(true)
    footer:RegisterForDrag("LeftButton")
    Theme:ApplyCardStyle(footer, 0.82, 0.38, Theme.COLORS.HEADER_BLUE, Theme.COLORS.HEADER_BLUE_BG)

    local optionsBtn = Theme:CreateOptionsButton(
        footer,
        function()
            return ns.L["TOOLTIP_OPTIONS"]
        end,
        function()
            if ns.OptionsWindow then
                ns.OptionsWindow:Toggle()
            end
        end
    )
    optionsBtn:SetPoint("LEFT", footer, "LEFT", 6, 0)
    footer.optionsBtn = optionsBtn

    local farmBtn = CreateFrame("Button", nil, footer)
    farmBtn:SetSize(48, 16)
    farmBtn:SetPoint("LEFT", optionsBtn, "RIGHT", 6, 0)
    local farmHover = Theme:CreateSolidTexture(farmBtn, "HIGHLIGHT", Theme.COLORS.ACCENT_GREEN[1], Theme.COLORS.ACCENT_GREEN[2], Theme.COLORS.ACCENT_GREEN[3], 0.16)
    farmHover:SetAllPoints(farmBtn)
    local farmLabel = farmBtn:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(farmLabel, 0.68, 0.82, 0.92, 11)
    Theme:SetSingleLine(farmLabel)
    farmLabel:SetPoint("CENTER", farmBtn, "CENTER", 0, 0)
    farmBtn.label = farmLabel
    farmBtn:SetScript("OnClick", function()
        if ns.FarmWindow then
            ns.FarmWindow:Toggle()
        end
    end)
    farmBtn:SetScript("OnEnter", function(self)
        if not GameTooltip then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:ClearLines()
        local state, run = "idle", nil
        if ns.FarmSessions then
            state, run = ns.FarmSessions:GetActiveState()
        end
        if state == "running" and run then
            GameTooltip:AddLine(ns.L["TOOLTIP_FARM_RUNNING_FMT"]:format(run.name or "--"), 0.55, 0.95, 0.45)
        elseif state == "paused" and run then
            GameTooltip:AddLine(ns.L["TOOLTIP_FARM_PAUSED_FMT"]:format(run.name or "--"), 1.00, 0.85, 0.28)
        else
            GameTooltip:AddLine(ns.L["TOOLTIP_FARM_IDLE"], 0.85, 0.92, 1.00)
        end
        GameTooltip:Show()
    end)
    farmBtn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    footer.farmBtn = farmBtn

    local progBtn = CreateFrame("Button", nil, footer)
    progBtn:SetSize(44, 16)
    progBtn:SetPoint("LEFT", farmBtn, "RIGHT", 4, 0)
    local progHover = Theme:CreateSolidTexture(progBtn, "HIGHLIGHT", Theme.COLORS.HEADER_BLUE[1], Theme.COLORS.HEADER_BLUE[2], Theme.COLORS.HEADER_BLUE[3], 0.18)
    progHover:SetAllPoints(progBtn)
    local progLabel = progBtn:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(progLabel, 0.68, 0.82, 0.92, 11)
    Theme:SetSingleLine(progLabel)
    progLabel:SetPoint("CENTER", progBtn, "CENTER", 0, 0)
    progLabel:SetText(ns.L["FOOTER_PROG_BTN"] or "Stats")
    progBtn.label = progLabel
    progBtn:SetScript("OnClick", function()
        if ns.ProgressWindow then
            ns.ProgressWindow:Toggle()
        end
    end)
    progBtn:SetScript("OnEnter", function(self)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(ns.L["TOOLTIP_DAILY_PROGRESS"], 0.85, 0.92, 1.00)
            GameTooltip:Show()
        end
    end)
    progBtn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    footer.progBtn = progBtn

    local resizeBtn = Theme:CreateResizeButton(
        footer,
        function()
            return ns.DB:IsWindowLocked() and ns.L["TOOLTIP_RESIZE_LOCKED"] or ns.L["TOOLTIP_RESIZE"]
        end
    )
    resizeBtn:SetPoint("RIGHT", footer, "RIGHT", -4, 0)
    footer.resizeBtn = resizeBtn

    local lockBtn = Theme:CreateLockButton(
        footer,
        function()
            return ns.DB:IsWindowLocked() and ns.L["TOOLTIP_UNLOCK"] or ns.L["TOOLTIP_LOCK"]
        end,
        function()
            local newLocked = not ns.DB:IsWindowLocked()
            ns.DB:SetWindowLocked(newLocked)
        end
    )
    lockBtn:SetPoint("RIGHT", resizeBtn, "LEFT", -4, 0)
    footer.lockBtn = lockBtn

    local resizeStartCursorX = 0
    local resizeStartWidth = initialWidth

    resizeBtn:SetScript("OnMouseDown", function(btn, mouseButton)
        if mouseButton ~= "LeftButton" or ns.DB:IsWindowLocked() then
            return
        end
        PinHeaderTopLeft()
        local scale = (header.GetEffectiveScale and header:GetEffectiveScale()) or 1
        local cursorX = (GetCursorPosition and GetCursorPosition()) or 0
        resizeStartCursorX = cursorX / scale
        resizeStartWidth = ns.DB:GetWindowWidth()
        self.isResizing = true

        btn:SetScript("OnUpdate", function()
            if not self.isResizing then
                return
            end
            local curScale = (header.GetEffectiveScale and header:GetEffectiveScale()) or 1
            local curX = ((GetCursorPosition and GetCursorPosition()) or 0) / curScale
            local targetWidth = resizeStartWidth + (curX - resizeStartCursorX)
            if math.floor(targetWidth + 0.5) ~= ns.DB:GetWindowWidth() then
                self:SetWidth(targetWidth, false)
            end
        end)
    end)

    resizeBtn:SetScript("OnMouseUp", function(btn, mouseButton)
        if mouseButton ~= "LeftButton" or not self.isResizing then
            return
        end
        self.isResizing = false
        btn:SetScript("OnUpdate", nil)
        ns.DB:SetWindowWidth(ns.DB:GetWindowWidth())
        local point, _, relativePoint, xOfs, yOfs = header:GetPoint()
        if point then
            ns.DB:SaveWindowPosition(point, relativePoint, xOfs, yOfs)
        end
    end)

    resizeBtn:SetScript("OnDoubleClick", function(_, mouseButton)
        if mouseButton == "LeftButton" and not ns.DB:IsWindowLocked() then
            self:SetWidth(Theme.DEFAULT_WIDTH, true)
        end
    end)

    footer:SetScript("OnDragStart", StartStackDrag)
    footer:SetScript("OnDragStop", StopStackDrag)
    footer:SetScript("OnMouseUp", function(frame, button)
        if button == "RightButton" then
            ns.Menu:Open(frame, BuildMainDropdownMenu(), false)
        end
    end)

    self.footerFrame = footer

    -- Minimized Farm Status Bar (appears below footer only when FarmWindow is minimized AND a farm is running/paused)
    local farmBar = CreateFrame("Button", "BananaFarmFarmStatusBar", header)
    farmBar:SetSize(initialWidth, Theme.FOOTER_HEIGHT)
    farmBar:EnableMouse(true)
    farmBar:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    farmBar:RegisterForDrag("LeftButton")
    Theme:ApplyCardStyle(farmBar, 0.82, 0.40, Theme.COLORS.ACCENT_GREEN, { 0.045, 0.065, 0.045 })

    local farmBarHover = Theme:CreateSolidTexture(farmBar, "HIGHLIGHT", 1, 1, 1, 0.10)
    farmBarHover:SetAllPoints(farmBar)

    local fbLeft = farmBar:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(fbLeft, 0.55, 0.95, 0.45, 11)
    Theme:SetSingleLine(fbLeft)
    fbLeft:SetPoint("TOPLEFT", farmBar, "TOPLEFT", Theme.PADDING_X, -4)
    fbLeft:SetJustifyH("LEFT")
    farmBar.leftText = fbLeft

    local fbRight = farmBar:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(fbRight, 0.95, 0.95, 0.95, 11)
    Theme:SetSingleLine(fbRight)
    fbRight:SetPoint("TOPRIGHT", farmBar, "TOPRIGHT", -Theme.PADDING_X, -4)
    fbRight:SetJustifyH("RIGHT")
    farmBar.rightText = fbRight

    fbLeft:SetPoint("RIGHT", fbRight, "LEFT", -6, 0)

    local fbSubLeft = farmBar:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(fbSubLeft, 0.78, 0.78, 0.78, 11)
    Theme:SetSingleLine(fbSubLeft)
    fbSubLeft:SetPoint("BOTTOMLEFT", farmBar, "BOTTOMLEFT", Theme.PADDING_X, 4)
    fbSubLeft:SetJustifyH("LEFT")
    fbSubLeft:Hide()
    farmBar.subLeftText = fbSubLeft

    local fbSubRight = farmBar:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(fbSubRight, 0.95, 0.95, 0.95, 11)
    Theme:SetSingleLine(fbSubRight)
    fbSubRight:SetPoint("BOTTOMRIGHT", farmBar, "BOTTOMRIGHT", -Theme.PADDING_X, 4)
    fbSubRight:SetJustifyH("RIGHT")
    fbSubRight:Hide()
    farmBar.subRightText = fbSubRight

    fbSubLeft:SetPoint("RIGHT", fbSubRight, "LEFT", -6, 0)

    farmBar:SetScript("OnDragStart", StartStackDrag)
    farmBar:SetScript("OnDragStop", StopStackDrag)
    farmBar:SetScript("OnClick", function(self, mouseBtn)
        if mouseBtn == "RightButton" then
            if ns.Menu then
                ns.Menu:Open(self, BuildFarmBarMetricMenu(), false)
            end
        elseif ns.FarmWindow then
            ns.FarmWindow:Open()
        end
    end)
    farmBar:SetScript("OnEnter", function(self)
        if not GameTooltip or not ns.FarmSessions then
            return
        end
        local state, run = ns.FarmSessions:GetActiveState()
        if not run then
            return
        end
        local mode = ns.FarmSessions:GetPriceMode()
        local elapsed = ns.FarmSessions:GetRunElapsed(run)
        local xph, gph = ns.FarmSessions:GetRunRates(run, mode)
        local totalGold = ns.FarmSessions:GetRunGoldTotal(run, mode)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:ClearLines()
        GameTooltip:AddLine((run.name or "--") .. " (" .. (run.zone or "--") .. ")", 0.55, 0.95, 0.45)
        GameTooltip:AddDoubleLine(ns.L["FARM_TT_DURATION"], ns.Format.Time(elapsed), 0.72, 0.72, 0.72, 1, 1, 1)
        GameTooltip:AddDoubleLine("XP/h:", ns.Format.Number(xph), 0.72, 0.72, 0.72, 0.55, 0.95, 0.45)
        GameTooltip:AddDoubleLine("Gold/h:", ns.Format.Money(gph), 0.72, 0.72, 0.72, 1, 0.88, 0.35)
        GameTooltip:AddDoubleLine(ns.L["FARM_COL_GOLD"] .. ":", ns.Format.Money(totalGold), 0.72, 0.72, 0.72, 1, 0.92, 0.45)
        GameTooltip:AddLine(ns.L["FARM_BAR_TOOLTIP_CLICK"], 0.65, 0.80, 0.95)
        GameTooltip:AddLine(ns.L["FARM_BAR_TOOLTIP_RIGHTCLICK"], 0.72, 0.72, 0.72)
        GameTooltip:Show()
    end)
    farmBar:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    farmBar:Hide()
    self.farmStatusBar = farmBar

    for _, mod in ns:IterateModules() do
        self:EnsureModuleCard(mod)
    end

    self:RestorePosition()
    self:RefreshLockState()
    self:RefreshPauseState()
    self:RefreshFarmButtonState()
    self:RefreshLabels()
    self:RelayoutAll()
    self:RefreshValues()

    if ns.DB:IsWindowShown() then
        header:Show()
    else
        header:Hide()
    end
end

function StackManager:EnsureModuleCard(mod)
    if not self.headerFrame or not mod or not mod.id then
        return nil
    end
    if not self.cards[mod.id] then
        self.cards[mod.id] = ns.CreateModuleCard(self.headerFrame, mod, StartStackDrag, StopStackDrag)
    end
    return self.cards[mod.id]
end

function StackManager:RestorePosition()
    if not self.headerFrame then
        return
    end
    local win = ns.DB:GetWindowConfig()
    self.headerFrame:ClearAllPoints()
    self.headerFrame:SetPoint(
        win.point or "CENTER",
        UIParent,
        win.relativePoint or "CENTER",
        win.xOfs or 0,
        win.yOfs or 140
    )
end

function StackManager:CenterWindow()
    ns.DB:ResetWindowPosition()
    if self.headerFrame then
        self:RestorePosition()
        self.headerFrame:Show()
    end
end

function StackManager:ShowWindow()
    ns.DB:SetWindowShown(true)
    if self.headerFrame then
        self.headerFrame:Show()
        self:RefreshValues()
    end
end

function StackManager:HideWindow()
    ns.DB:SetWindowShown(false)
    if self.headerFrame then
        self.headerFrame:Hide()
    end
end

function StackManager:ToggleWindow()
    if self.headerFrame and self.headerFrame:IsShown() then
        self:HideWindow()
    else
        self:ShowWindow()
    end
end

function StackManager:RefreshLabels()
    if not self.headerFrame then
        return
    end
    self:RefreshPauseState()
    for _, mod in ns:IterateModules() do
        local card = self.cards[mod.id]
        if card then
            card:RefreshLabels()
        end
    end
    if ns.LootLogWindow and ns.LootLogWindow.Refresh then
        ns.LootLogWindow:Refresh()
    end
end

function StackManager:RelayoutModule(moduleId)
    local card = self.cards[moduleId]
    if card then
        card:Relayout()
    end
end

-- Chains each enabled module card right below the previous visible window, ending with the footer bar
function StackManager:RelayoutAll()
    if not self.headerFrame then
        return
    end

    local width = ns.DB:GetWindowWidth()
    self.headerFrame:SetWidth(width)

    local previousFrame = self.headerFrame
    for _, mod in ns:IterateModules() do
        local card = self:EnsureModuleCard(mod)
        if card then
            if ns.DB:IsModuleEnabled(mod.id) then
                card:Relayout()
                card:ClearAllPoints()
                card:SetPoint("TOPLEFT", previousFrame, "BOTTOMLEFT", 0, -Theme.MODULE_GAP)
                card:SetPoint("TOPRIGHT", previousFrame, "BOTTOMRIGHT", 0, -Theme.MODULE_GAP)
                card:Show()
                previousFrame = card
            else
                card:Hide()
            end
        end
    end

    if self.footerFrame then
        self.footerFrame:SetWidth(width)
        self.footerFrame:ClearAllPoints()
        self.footerFrame:SetPoint("TOPLEFT", previousFrame, "BOTTOMLEFT", 0, -Theme.MODULE_GAP)
        self.footerFrame:SetPoint("TOPRIGHT", previousFrame, "BOTTOMRIGHT", 0, -Theme.MODULE_GAP)
        self.footerFrame:Show()
    end

    if self.farmStatusBar and self.footerFrame then
        self.farmStatusBar:SetWidth(width)
        self.farmStatusBar:ClearAllPoints()
        self.farmStatusBar:SetPoint("TOPLEFT", self.footerFrame, "BOTTOMLEFT", 0, -Theme.MODULE_GAP)
        self.farmStatusBar:SetPoint("TOPRIGHT", self.footerFrame, "BOTTOMRIGHT", 0, -Theme.MODULE_GAP)
        self:RefreshFarmStatusBar()
    end
end

function StackManager:RefreshModuleValues(moduleId)
    if not self.headerFrame or not self.headerFrame:IsShown() then
        return
    end
    local card = self.cards[moduleId]
    if card and ns.DB:IsModuleEnabled(moduleId) then
        card:UpdateValues()
    end
end

function StackManager:RefreshValues()
    if not self.headerFrame or not self.headerFrame:IsShown() then
        return
    end
    for _, mod in ns:IterateModules() do
        local card = self.cards[mod.id]
        if card and ns.DB:IsModuleEnabled(mod.id) then
            card:UpdateValues()
        end
    end
end
