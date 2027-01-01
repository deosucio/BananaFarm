local _, ns = ...

local Theme = ns.Theme
local Format = ns.Format

local OptionsWindow = {
    standaloneFrame = nil,
    blizzardPanel = nil,
    blizzardCategory = nil,
    instances = {},
}
ns.OptionsWindow = OptionsWindow

local WINDOW_WIDTH = 520
local WINDOW_HEIGHT = 540

local function ResolveMetricMenuLabel(metric)
    if metric.menuLabelKey then
        return ns.L[metric.menuLabelKey]
    end
    return metric.menuLabel or metric.key
end

-- Helper: crisp dark themed checkbox
local function CreateCheckbox(parent, width, palette, labelGetter, isCheckedFn, onToggleFn)
    local pal = palette or Theme.PALETTES.default
    local accent = pal.accent

    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(width or 200, 20)
    btn:RegisterForClicks("LeftButtonUp")

    local hoverBg = Theme:CreateSolidTexture(btn, "BACKGROUND", accent[1], accent[2], accent[3], 0.14)
    hoverBg:SetAllPoints(btn)
    hoverBg:Hide()

    local box = Theme:CreateSolidTexture(btn, "ARTWORK", accent[1], accent[2], accent[3], 0.75)
    box:SetDrawLayer("ARTWORK", 0)
    box:SetSize(12, 12)
    box:SetPoint("LEFT", btn, "LEFT", 2, 0)

    local inner = Theme:CreateSolidTexture(btn, "ARTWORK", 0.04, 0.04, 0.04, 0.95)
    inner:SetDrawLayer("ARTWORK", 2)
    inner:SetSize(10, 10)
    inner:SetPoint("CENTER", box, "CENTER", 0, 0)

    local fill = Theme:CreateSolidTexture(btn, "OVERLAY", accent[1], accent[2], accent[3], 1)
    fill:SetDrawLayer("OVERLAY", 2)
    fill:SetSize(6, 6)
    fill:SetPoint("CENTER", box, "CENTER", 0, 0)

    local label = btn:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(label, 0.95, 0.95, 0.95, 12)
    Theme:SetSingleLine(label)
    label:SetPoint("LEFT", box, "RIGHT", 7, 0)
    label:SetPoint("RIGHT", btn, "RIGHT", -2, 0)
    label:SetJustifyH("LEFT")

    function btn:Refresh()
        if labelGetter then
            label:SetText(type(labelGetter) == "function" and labelGetter() or labelGetter)
        end
        local checked = isCheckedFn and isCheckedFn() or false
        if checked then
            fill:Show()
            Theme:SetSolidColor(box, accent[1], accent[2], accent[3], 0.95)
        else
            fill:Hide()
            Theme:SetSolidColor(box, accent[1], accent[2], accent[3], 0.42)
        end
    end

    btn:SetScript("OnEnter", function()
        hoverBg:Show()
    end)
    btn:SetScript("OnLeave", function()
        hoverBg:Hide()
    end)
    btn:SetScript("OnClick", function()
        if onToggleFn then
            onToggleFn()
        end
        OptionsWindow:Refresh()
    end)

    return btn
end

-- Helper: crisp dark themed radio button
local function CreateRadio(parent, width, palette, labelGetter, isCheckedFn, onSelectFn)
    local pal = palette or Theme.PALETTES.default
    local accent = pal.accent

    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(width or 150, 20)
    btn:RegisterForClicks("LeftButtonUp")

    local hoverBg = Theme:CreateSolidTexture(btn, "BACKGROUND", accent[1], accent[2], accent[3], 0.14)
    hoverBg:SetAllPoints(btn)
    hoverBg:Hide()

    local box = Theme:CreateSolidTexture(btn, "ARTWORK", accent[1], accent[2], accent[3], 0.75)
    box:SetDrawLayer("ARTWORK", 0)
    box:SetSize(10, 10)
    box:SetPoint("LEFT", btn, "LEFT", 3, 0)

    local inner = Theme:CreateSolidTexture(btn, "ARTWORK", 0.04, 0.04, 0.04, 0.95)
    inner:SetDrawLayer("ARTWORK", 2)
    inner:SetSize(8, 8)
    inner:SetPoint("CENTER", box, "CENTER", 0, 0)

    local fill = Theme:CreateSolidTexture(btn, "OVERLAY", accent[1], accent[2], accent[3], 1)
    fill:SetDrawLayer("OVERLAY", 2)
    fill:SetSize(4, 4)
    fill:SetPoint("CENTER", box, "CENTER", 0, 0)

    local label = btn:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(label, 0.95, 0.95, 0.95, 12)
    Theme:SetSingleLine(label)
    label:SetPoint("LEFT", box, "RIGHT", 7, 0)
    label:SetPoint("RIGHT", btn, "RIGHT", -2, 0)
    label:SetJustifyH("LEFT")

    function btn:Refresh()
        if labelGetter then
            label:SetText(type(labelGetter) == "function" and labelGetter() or labelGetter)
        end
        local checked = isCheckedFn and isCheckedFn() or false
        if checked then
            fill:Show()
            Theme:SetSolidColor(box, accent[1], accent[2], accent[3], 0.95)
            label:SetTextColor(accent[1], accent[2], accent[3])
        else
            fill:Hide()
            Theme:SetSolidColor(box, accent[1], accent[2], accent[3], 0.42)
            label:SetTextColor(0.92, 0.92, 0.92)
        end
    end

    btn:SetScript("OnEnter", function()
        hoverBg:Show()
    end)
    btn:SetScript("OnLeave", function()
        hoverBg:Hide()
    end)
    btn:SetScript("OnClick", function()
        if onSelectFn then
            onSelectFn()
        end
        OptionsWindow:Refresh()
    end)

    return btn
end

-- Helper: crisp dark themed action button
local function CreateActionButton(parent, width, height, palette, labelGetter, onClickFn)
    local pal = palette or Theme.PALETTES.default
    local accent = pal.accent

    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(width or 120, height or 22)
    btn:RegisterForClicks("LeftButtonUp")
    Theme:ApplyCardStyle(btn, 0.78, 0.48, accent, pal.cardBg)

    local label = btn:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(label, accent[1], accent[2], accent[3], 12)
    Theme:SetSingleLine(label)
    label:SetPoint("LEFT", btn, "LEFT", 6, 0)
    label:SetPoint("RIGHT", btn, "RIGHT", -6, 0)
    label:SetJustifyH("CENTER")

    function btn:Refresh()
        if labelGetter then
            label:SetText(type(labelGetter) == "function" and labelGetter() or labelGetter)
        end
    end

    btn:SetScript("OnEnter", function()
        Theme:ApplyCardStyle(btn, 0.92, 0.92, accent, pal.menuBg)
        label:SetTextColor(pal.accentBright[1], pal.accentBright[2], pal.accentBright[3])
    end)
    btn:SetScript("OnLeave", function()
        Theme:ApplyCardStyle(btn, 0.78, 0.48, accent, pal.cardBg)
        label:SetTextColor(accent[1], accent[2], accent[3])
    end)
    btn:SetScript("OnClick", function(self)
        if onClickFn then
            onClickFn(self)
        end
        OptionsWindow:Refresh()
    end)

    return btn
end

-- Helper: crisp dark themed dropdown selector using ns.Menu
local function CreateDropdown(parent, width, height, palette, valueGetter, buildItemsFn)
    local pal = palette or Theme.PALETTES.default
    local accent = pal.accent

    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(width or 240, height or 22)
    btn:RegisterForClicks("LeftButtonUp")
    Theme:ApplyCardStyle(btn, 0.82, 0.52, accent, pal.cardBg)

    local valueText = btn:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(valueText, 0.96, 0.96, 0.96, 12)
    Theme:SetSingleLine(valueText)
    valueText:SetPoint("LEFT", btn, "LEFT", 8, 0)
    valueText:SetPoint("RIGHT", btn, "RIGHT", -22, 0)
    valueText:SetJustifyH("LEFT")

    -- Crisp downward triangle chevron (pixel slices matching UI/Menu.lua style)
    local chevronWidths = { 7, 5, 3, 1 }
    local chevronY = { 2, 1, 0, -1 }
    for i = 1, #chevronWidths do
        local slice = Theme:CreateSolidTexture(btn, "OVERLAY", accent[1], accent[2], accent[3], 0.92)
        slice:SetSize(chevronWidths[i], 1)
        slice:SetPoint("RIGHT", btn, "RIGHT", -9 - math.floor((7 - chevronWidths[i]) / 2), chevronY[i])
    end

    function btn:Refresh()
        if valueGetter then
            valueText:SetText(type(valueGetter) == "function" and valueGetter() or tostring(valueGetter))
        end
    end

    btn:SetScript("OnEnter", function(self)
        Theme:ApplyCardStyle(self, 0.92, 0.92, accent, pal.menuBg)
    end)
    btn:SetScript("OnLeave", function(self)
        Theme:ApplyCardStyle(self, 0.82, 0.52, accent, pal.cardBg)
    end)
    btn:SetScript("OnClick", function(self)
        if not ns.Menu or not buildItemsFn then
            return
        end
        local items = buildItemsFn()
        if type(items) == "table" and #items > 0 then
            ns.Menu:Open(self, items, true, pal)
        end
    end)

    return btn
end

local function CreateSectionHeader(parent, palette, textGetter)
    local pal = palette or Theme.PALETTES.default
    local accent = pal.accent

    local holder = CreateFrame("Frame", nil, parent)
    holder:SetHeight(18)

    local fs = holder:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(fs, accent[1], accent[2], accent[3], 13)
    Theme:SetSingleLine(fs)
    fs:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, 0)
    fs:SetJustifyH("LEFT")

    local line = Theme:CreateSolidTexture(holder, "ARTWORK", accent[1], accent[2], accent[3], 0.35)
    line:SetHeight(1)
    line:SetPoint("BOTTOMLEFT", holder, "BOTTOMLEFT", 0, 0)
    line:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", 0, 0)

    function holder:Refresh()
        fs:SetText(type(textGetter) == "function" and textGetter() or textGetter)
    end

    return holder
end

-- Builds the shared tabbed options UI inside any container frame (standalone window or Blizzard AddOns panel)
local function BuildTabbedOptionsUI(container, isEmbedded)
    local instance = {
        container = container,
        isEmbedded = isEmbedded,
        activeTab = "general",
        tabs = {},
        pages = {},
        refreshables = {},
    }

    local function Track(widget)
        table.insert(instance.refreshables, widget)
        return widget
    end

    -- Tab bar
    local tabBar = CreateFrame("Frame", nil, container)
    tabBar:SetHeight(26)
    tabBar:SetPoint("TOPLEFT", container, "TOPLEFT", 12, isEmbedded and -46 or -36)
    tabBar:SetPoint("TOPRIGHT", container, "TOPRIGHT", -12, isEmbedded and -46 or -36)

    local tabDefs = {
        { id = "general", labelKey = "MENU_GENERAL", palette = Theme.PALETTES.blue },
        { id = "xp", labelKey = "MODULE_XP_SHORT", palette = Theme.PALETTES.xp },
        { id = "gold", labelKey = "MODULE_GOLD_SHORT", palette = Theme.PALETTES.gold },
        { id = "honor", labelKey = "MODULE_HONOR_SHORT", palette = Theme.PALETTES.honor },
        { id = "reputation", labelKey = "MODULE_REP_TITLE", palette = Theme.PALETTES.reputation },
    }

    -- Content container below tabs
    local pageHost = CreateFrame("Frame", nil, container)
    pageHost:SetPoint("TOPLEFT", tabBar, "BOTTOMLEFT", 0, -6)
    pageHost:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", -12, 12)
    Theme:ApplyCardStyle(pageHost, 0.45, 0.25, Theme.COLORS.HEADER_BLUE, Theme.COLORS.HEADER_BLUE_BG)

    local function SelectTab(tabId)
        instance.activeTab = tabId
        for _, def in ipairs(tabDefs) do
            local tabBtn = instance.tabs[def.id]
            local page = instance.pages[def.id]
            local pageScroll = instance.pageScrolls and instance.pageScrolls[def.id]
            local isSelected = (def.id == tabId)
            if pageScroll then
                if isSelected then
                    pageScroll:Show()
                else
                    pageScroll:Hide()
                end
            elseif page then
                if isSelected then
                    page:Show()
                else
                    page:Hide()
                end
            end
            if tabBtn then
                local pal = def.palette
                if isSelected then
                    Theme:ApplyCardStyle(tabBtn, 0.92, 0.85, pal.accent, pal.menuBg)
                    tabBtn._label:SetTextColor(pal.accentBright[1], pal.accentBright[2], pal.accentBright[3])
                    Theme:ApplyCardStyle(pageHost, 0.48, 0.30, pal.accent, pal.cardBg)
                else
                    Theme:ApplyCardStyle(tabBtn, 0.55, 0.25, pal.accent, { 0.05, 0.05, 0.05 })
                    tabBtn._label:SetTextColor(pal.accent[1] * 0.85, pal.accent[2] * 0.85, pal.accent[3] * 0.85)
                end
            end
        end
    end

    instance.pageScrolls = {}
    local tabGap = (#tabDefs >= 5) and 5 or 6
    local tabWidth = math.floor(((WINDOW_WIDTH - 24) - ((#tabDefs - 1) * tabGap)) / #tabDefs)
    for i, def in ipairs(tabDefs) do
        local tabBtn = CreateFrame("Button", nil, tabBar)
        tabBtn:SetSize(tabWidth, 24)
        tabBtn:SetPoint("LEFT", tabBar, "LEFT", (i - 1) * (tabWidth + tabGap), 0)
        tabBtn:RegisterForClicks("LeftButtonUp")

        local label = tabBtn:CreateFontString(nil, "OVERLAY")
        Theme:ApplyFont(label, def.palette.accent[1], def.palette.accent[2], def.palette.accent[3], 12)
        Theme:SetSingleLine(label)
        label:SetPoint("CENTER", tabBtn, "CENTER", 0, 0)
        tabBtn._label = label

        function tabBtn:Refresh()
            self._label:SetText(ns.L[def.labelKey])
        end
        Track(tabBtn)

        tabBtn:SetScript("OnClick", function()
            SelectTab(def.id)
        end)

        instance.tabs[def.id] = tabBtn

        local scroll = CreateFrame("ScrollFrame", nil, pageHost)
        scroll:SetPoint("TOPLEFT", pageHost, "TOPLEFT", 12, -10)
        scroll:SetPoint("BOTTOMRIGHT", pageHost, "BOTTOMRIGHT", -12, 10)
        scroll:EnableMouseWheel(true)
        scroll:Hide()

        local page = CreateFrame("Frame", nil, scroll)
        page:SetSize(468, 420)
        scroll:SetScrollChild(page)

        scroll:SetScript("OnMouseWheel", function(self, delta)
            local contentH = page:GetHeight() or 0
            local viewH = self:GetHeight() or 0
            local maxScroll = math.max(0, contentH - viewH)
            if maxScroll <= 0 then
                self:SetVerticalScroll(0)
                return
            end
            local cur = self:GetVerticalScroll() or 0
            local nextVal = math.max(0, math.min(maxScroll, cur - (delta * 28)))
            self:SetVerticalScroll(nextVal)
        end)
        scroll:SetScript("OnShow", function(self)
            local w = self:GetWidth()
            if w and w > 40 then
                page:SetWidth(w)
            end
            self:SetVerticalScroll(0)
        end)

        instance.pageScrolls[def.id] = scroll
        instance.pages[def.id] = page
    end

    -- =========================================================================
    -- TAB 1: GENERAL
    -- =========================================================================
    do
        local page = instance.pages.general
        local pal = Theme.PALETTES.blue
        local y = 0

        -- Active Modules
        local hMod = Track(CreateSectionHeader(page, pal, function() return ns.L["MENU_MODULES"] end))
        hMod:SetPoint("TOPLEFT", page, "TOPLEFT", 0, y)
        hMod:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, y)
        y = y - 24

        local modIndex = 0
        for _, mod in ns:IterateModules() do
            local modId = mod.id
            local modPal = Theme:GetModulePalette(mod)
            local cb = Track(CreateCheckbox(
                page,
                210,
                modPal,
                function()
                    return mod.titleKey and ns.L[mod.titleKey] or (mod.title or mod.id)
                end,
                function()
                    return ns.DB:IsModuleEnabled(modId)
                end,
                function()
                    ns.DB:ToggleModule(modId)
                end
            ))
            cb:SetPoint("TOPLEFT", page, "TOPLEFT", (modIndex % 2) * 225, y - math.floor(modIndex / 2) * 22)
            modIndex = modIndex + 1
        end
        y = y - (math.max(1, math.ceil(modIndex / 2)) * 22) - 10

        -- Language
        local hLang = Track(CreateSectionHeader(page, pal, function() return ns.L["MENU_LANGUAGE"] end))
        hLang:SetPoint("TOPLEFT", page, "TOPLEFT", 0, y)
        hLang:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, y)
        y = y - 24

        local langOpts = {
            { code = "enUS", key = "LANG_ENUS" },
            { code = "esES", key = "LANG_ESES" },
            { code = "auto", key = "LANG_AUTO" },
        }
        for i, opt in ipairs(langOpts) do
            local code = opt.code
            local rb = Track(CreateRadio(
                page,
                148,
                pal,
                function() return ns.L[opt.key] end,
                function() return ns.DB:GetLocale() == code end,
                function() ns.DB:SetLocale(code) end
            ))
            rb:SetPoint("TOPLEFT", page, "TOPLEFT", (i - 1) * 154, y)
        end
        y = y - 30

        -- Coin Icons
        local hCoins = Track(CreateSectionHeader(page, pal, function() return ns.L["OPTIONS_COIN_ICONS_SECTION"] end))
        hCoins:SetPoint("TOPLEFT", page, "TOPLEFT", 0, y)
        hCoins:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, y)
        y = y - 24

        local coinOpts = {
            { style = "custom", key = "OPTIONS_COIN_ICONS_CUSTOM" },
            { style = "wow", key = "OPTIONS_COIN_ICONS_WOW" },
        }
        for i, opt in ipairs(coinOpts) do
            local style = opt.style
            local rb = Track(CreateRadio(
                page,
                220,
                pal,
                function()
                    local icons = Format.GetCoinIcons(style)
                    return string.format("%s  %s%s%s", ns.L[opt.key], icons.gold, icons.silver, icons.copper)
                end,
                function() return ns.DB:GetCoinIconStyle() == style end,
                function() ns.DB:SetCoinIconStyle(style) end
            ))
            rb:SetPoint("TOPLEFT", page, "TOPLEFT", (i - 1) * 230, y)
        end
        y = y - 30

        -- Window & Layout
        local hWin = Track(CreateSectionHeader(page, pal, function() return ns.L["OPTIONS_WINDOW_SECTION"] end))
        hWin:SetPoint("TOPLEFT", page, "TOPLEFT", 0, y)
        hWin:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, y)
        y = y - 24

        local lockCb = Track(CreateCheckbox(
            page,
            230,
            pal,
            function() return ns.L["MENU_LOCK_WINDOW"] end,
            function() return ns.DB:IsWindowLocked() end,
            function() ns.DB:SetWindowLocked(not ns.DB:IsWindowLocked()) end
        ))
        lockCb:SetPoint("TOPLEFT", page, "TOPLEFT", 0, y)

        local shownCb = Track(CreateCheckbox(
            page,
            210,
            pal,
            function() return ns.L["OPTIONS_SHOW_TRACKER"] end,
            function() return ns.DB:IsWindowShown() end,
            function()
                if ns.StackManager then
                    ns.StackManager:ToggleWindow()
                end
            end
        ))
        shownCb:SetPoint("TOPLEFT", page, "TOPLEFT", 235, y)
        y = y - 28

        -- Width controls
        local widthLabel = page:CreateFontString(nil, "OVERLAY")
        Theme:ApplyFont(widthLabel, 0.92, 0.92, 0.92, 12)
        widthLabel:SetPoint("TOPLEFT", page, "TOPLEFT", 2, y - 4)
        Track({
            Refresh = function()
                widthLabel:SetText(string.format(ns.L["OPTIONS_WIDTH_FMT"], ns.DB:GetWindowWidth()))
            end,
        })

        local btnMinus = Track(CreateActionButton(page, 40, 22, pal, "-10", function()
            if ns.StackManager then
                ns.StackManager:SetWidth(ns.DB:GetWindowWidth() - 10, true)
            end
        end))
        btnMinus:SetPoint("TOPLEFT", page, "TOPLEFT", 160, y)

        local btnPlus = Track(CreateActionButton(page, 40, 22, pal, "+10", function()
            if ns.StackManager then
                ns.StackManager:SetWidth(ns.DB:GetWindowWidth() + 10, true)
            end
        end))
        btnPlus:SetPoint("LEFT", btnMinus, "RIGHT", 6, 0)

        local btnResetW = Track(CreateActionButton(page, 115, 22, pal, function() return ns.L["OPTIONS_RESET_WIDTH"] end, function()
            if ns.StackManager then
                ns.StackManager:SetWidth(Theme.DEFAULT_WIDTH, true)
            end
        end))
        btnResetW:SetPoint("LEFT", btnPlus, "RIGHT", 8, 0)
        y = y - 34

        -- Dungeon Farming Auto-Open
        local cbAutoDungeon = Track(CreateCheckbox(
            page,
            380,
            pal,
            function() return ns.L["OPTIONS_AUTO_OPEN_DUNGEON_FARM"] end,
            function() return ns.DB:IsAutoOpenDungeonFarmEnabled() end,
            function()
                ns.DB:SetAutoOpenDungeonFarmEnabled(not ns.DB:IsAutoOpenDungeonFarmEnabled())
            end
        ))
        cbAutoDungeon:SetPoint("TOPLEFT", page, "TOPLEFT", 0, y)
        y = y - 24

        -- Auto-Pause All Timers on AFK
        local cbAutoPauseAFK = Track(CreateCheckbox(
            page,
            420,
            pal,
            function() return ns.L["OPTIONS_AUTO_PAUSE_AFK"] end,
            function() return ns.DB:IsAutoPauseAFKEnabled() end,
            function()
                ns.DB:SetAutoPauseAFKEnabled(not ns.DB:IsAutoPauseAFKEnabled())
            end
        ))
        cbAutoPauseAFK:SetPoint("TOPLEFT", page, "TOPLEFT", 0, y)
        y = y - 28

        -- Actions
        local hAct = Track(CreateSectionHeader(page, pal, function() return ns.L["OPTIONS_ACTIONS_SECTION"] end))
        hAct:SetPoint("TOPLEFT", page, "TOPLEFT", 0, y)
        hAct:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, y)
        y = y - 26

        local btnResetAll = Track(CreateActionButton(page, 185, 24, pal, function() return ns.L["MENU_RESET_ALL_SESSIONS"] end, function()
            ns.Session:ResetAll(true)
        end))
        btnResetAll:SetPoint("TOPLEFT", page, "TOPLEFT", 0, y)

        local btnCenter = Track(CreateActionButton(page, 150, 24, pal, function() return ns.L["MENU_CENTER_WINDOW"] end, function()
            if ns.StackManager then
                ns.StackManager:CenterWindow()
            end
        end))
        btnCenter:SetPoint("LEFT", btnResetAll, "RIGHT", 10, 0)
    end

    -- =========================================================================
    -- Helper: Module Indicators + Minimized Priority selector block
    -- =========================================================================
    local function BuildModuleIndicatorsBlock(page, mod, pal, startY)
        local y = startY
        local hInd = Track(CreateSectionHeader(page, pal, function() return ns.L["MENU_SHOW_INDICATORS"] end))
        hInd:SetPoint("TOPLEFT", page, "TOPLEFT", 0, y)
        hInd:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, y)
        y = y - 22

        local metrics = mod.metrics or {}
        for i, metric in ipairs(metrics) do
            local mKey = metric.key
            local col = (i - 1) % 2
            local rowIdx = math.floor((i - 1) / 2)
            local cb = Track(CreateCheckbox(
                page,
                220,
                pal,
                function() return ResolveMetricMenuLabel(metric) end,
                function() return ns.DB:IsMetricEnabled(mod.id, mKey) end,
                function() ns.DB:ToggleMetric(mod.id, mKey) end
            ))
            cb:SetPoint("TOPLEFT", page, "TOPLEFT", col * 230, y - (rowIdx * 19))
        end

        local numRows = math.ceil(#metrics / 2)
        y = y - (numRows * 19) - 6

        local btnDef = Track(CreateActionButton(page, 140, 20, pal, function() return ns.L["MENU_RESTORE_DEFAULTS"] end, function()
            ns.DB:ResetModuleMetrics(mod.id)
        end))
        btnDef:SetPoint("TOPLEFT", page, "TOPLEFT", 0, y)

        local btnAll = Track(CreateActionButton(page, 110, 20, pal, function() return ns.L["MENU_SHOW_ALL"] end, function()
            ns.DB:SetAllModuleMetrics(mod.id, true)
        end))
        btnAll:SetPoint("LEFT", btnDef, "RIGHT", 8, 0)

        local btnNone = Track(CreateActionButton(page, 110, 20, pal, function() return ns.L["MENU_HIDE_ALL"] end, function()
            ns.DB:SetAllModuleMetrics(mod.id, false)
        end))
        btnNone:SetPoint("LEFT", btnAll, "RIGHT", 8, 0)
        y = y - 28

        -- Compact single-row dropdown selector: Minimized Indicator
        local minLabel = page:CreateFontString(nil, "OVERLAY")
        Theme:ApplyFont(minLabel, pal.accent[1], pal.accent[2], pal.accent[3], 12)
        Theme:SetSingleLine(minLabel)
        minLabel:SetPoint("TOPLEFT", page, "TOPLEFT", 2, y - 4)
        Track({
            Refresh = function()
                minLabel:SetText((ns.L["MENU_MINIMIZED_INDICATOR"] or "Minimized Indicator") .. ":")
            end,
        })

        local ddMin = Track(CreateDropdown(
            page,
            265,
            22,
            pal,
            function()
                local curKey = ns.DB:GetMinimizedMetric(mod.id)
                for _, metric in ipairs(metrics) do
                    if metric.key == curKey then
                        return ResolveMetricMenuLabel(metric)
                    end
                end
                return metrics[1] and ResolveMetricMenuLabel(metrics[1]) or "-"
            end,
            function()
                local items = {}
                for _, metric in ipairs(metrics) do
                    local mKey = metric.key
                    table.insert(items, {
                        type = "radio",
                        text = ResolveMetricMenuLabel(metric),
                        isChecked = function()
                            return ns.DB:GetMinimizedMetric(mod.id) == mKey
                        end,
                        func = function()
                            ns.DB:SetMinimizedMetric(mod.id, mKey)
                            if ns.Menu then
                                ns.Menu:CloseAll()
                            end
                            OptionsWindow:Refresh()
                        end,
                    })
                end
                return items
            end
        ))
        ddMin:SetPoint("TOPLEFT", page, "TOPLEFT", 185, y)

        y = y - 32
        page:SetHeight(math.max(360, math.abs(y) + 34))
        return y
    end

    -- =========================================================================
    -- TAB 2: EXPERIENCE (XP)
    -- =========================================================================
    do
        local page = instance.pages.xp
        local mod = ns:GetModule("xp")
        local pal = Theme.PALETTES.xp
        if mod then
            local y = 0
            local cbEnable = Track(CreateCheckbox(
                page,
                150,
                pal,
                function() return ns.L["MENU_ENABLE_MODULE"] end,
                function() return ns.DB:IsModuleEnabled("xp") end,
                function() ns.DB:ToggleModule("xp") end
            ))
            cbEnable:SetPoint("TOPLEFT", page, "TOPLEFT", 0, y)

            local cbMin = Track(CreateCheckbox(
                page,
                150,
                pal,
                function() return ns.L["MENU_MINIMIZE_MODULE"] end,
                function() return ns.DB:IsModuleMinimized("xp") end,
                function() ns.DB:ToggleModuleMinimized("xp") end
            ))
            cbMin:SetPoint("TOPLEFT", page, "TOPLEFT", 160, y)
            y = y - 22

            local cbTooltip = Track(CreateCheckbox(
                page,
                320,
                pal,
                function() return ns.L["XP_MENU_MOB_TOOLTIP"] end,
                function() return ns.DB:GetModuleDB("xp").showMobTooltip ~= false end,
                function()
                    local db = ns.DB:GetModuleDB("xp")
                    db.showMobTooltip = (db.showMobTooltip == false)
                end
            ))
            cbTooltip:SetPoint("TOPLEFT", page, "TOPLEFT", 0, y)
            y = y - 22

            local cbAnnounceGuild = Track(CreateCheckbox(
                page,
                225,
                pal,
                function() return ns.L["XP_MENU_ANNOUNCE_GUILD"] end,
                function() return ns.DB:GetModuleDB("xp").announceLevelUpGuild ~= false end,
                function()
                    local db = ns.DB:GetModuleDB("xp")
                    db.announceLevelUpGuild = (db.announceLevelUpGuild == false)
                end
            ))
            cbAnnounceGuild:SetPoint("TOPLEFT", page, "TOPLEFT", 0, y)

            local cbAnnounceParty = Track(CreateCheckbox(
                page,
                225,
                pal,
                function() return ns.L["XP_MENU_ANNOUNCE_PARTY"] end,
                function() return ns.DB:GetModuleDB("xp").announceLevelUpParty ~= false end,
                function()
                    local db = ns.DB:GetModuleDB("xp")
                    db.announceLevelUpParty = (db.announceLevelUpParty == false)
                end
            ))
            cbAnnounceParty:SetPoint("TOPLEFT", page, "TOPLEFT", 230, y)
            y = y - 26

            y = BuildModuleIndicatorsBlock(page, mod, pal, y)

            local btnReset = Track(CreateActionButton(page, 155, 22, pal, function() return ns.L["XP_MENU_RESET_SESSION"] end, function()
                mod:ResetSession(false)
            end))
            btnReset:SetPoint("TOPLEFT", page, "TOPLEFT", 0, y)

            local btnHist = Track(CreateActionButton(page, 155, 22, pal, function() return ns.L["XP_MENU_VIEW_HISTORY"] end, function()
                mod:PrintHistory()
            end))
            btnHist:SetPoint("LEFT", btnReset, "RIGHT", 8, 0)
            y = y - 34

            -- Experience Bar Section (Mode A: Blizzard Overlay, Mode B: Custom Bar, Original)
            local hBar = Track(CreateSectionHeader(page, pal, function() return ns.L["XPBAR_OPT_SECTION"] end))
            hBar:SetPoint("TOPLEFT", page, "TOPLEFT", 0, y)
            hBar:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, y)
            y = y - 24

            local barModes = {
                { mode = "custom", key = "XPBAR_OPT_MODE_CUSTOM" },
                { mode = "blizzard", key = "XPBAR_OPT_MODE_BLIZZARD" },
            }
            for i, opt in ipairs(barModes) do
                local m = opt.mode
                local rb = Track(CreateRadio(
                    page,
                    220,
                    pal,
                    function() return ns.L[opt.key] end,
                    function() return ns.DB:GetXPBarMode() == m end,
                    function() ns.DB:SetXPBarMode(m) end
                ))
                rb:SetPoint("TOPLEFT", page, "TOPLEFT", (i - 1) * 230, y)
            end
            y = y - 26

            local cbInc = Track(CreateCheckbox(
                page,
                225,
                pal,
                function() return ns.L["XPBAR_OPT_SHOW_INCOMPLETE"] end,
                function() return ns.DB:GetXPBarConfig().showIncomplete == true end,
                function()
                    local c = ns.DB:GetXPBarConfig()
                    c.showIncomplete = not c.showIncomplete
                    if ns.XPBar then ns.XPBar:Refresh() end
                end
            ))
            cbInc:SetPoint("TOPLEFT", page, "TOPLEFT", 0, y)

            local cbBarLock = Track(CreateCheckbox(
                page,
                225,
                pal,
                function() return ns.L["XPBAR_OPT_LOCK_CUSTOM"] end,
                function() return ns.DB:GetXPBarConfig().locked == true end,
                function()
                    local c = ns.DB:GetXPBarConfig()
                    c.locked = not c.locked
                end
            ))
            cbBarLock:SetPoint("TOPLEFT", page, "TOPLEFT", 230, y)
            y = y - 26

            -- Custom Bar Width control
            local barWLabel = page:CreateFontString(nil, "OVERLAY")
            Theme:ApplyFont(barWLabel, 0.90, 0.90, 0.90, 12)
            barWLabel:SetPoint("TOPLEFT", page, "TOPLEFT", 2, y - 4)
            Track({
                Refresh = function()
                    local c = ns.DB:GetXPBarConfig()
                    local effW = (ns.XPBar and ns.XPBar.GetEffectiveWidth and ns.XPBar:GetEffectiveWidth()) or c.width or 560
                    if c.width == nil then
                        barWLabel:SetText(string.format(ns.L["XPBAR_OPT_WIDTH_AUTO_FMT"], effW))
                    else
                        barWLabel:SetText(string.format(ns.L["XPBAR_OPT_WIDTH_FMT"], c.width))
                    end
                end,
            })

            local btnBarWMinus = Track(CreateActionButton(page, 42, 22, pal, "-40", function()
                local c = ns.DB:GetXPBarConfig()
                local curW = c.width or (ns.XPBar and ns.XPBar:GetEffectiveWidth()) or 560
                c.width = math.max(220, curW - 40)
                if ns.XPBar then ns.XPBar:Refresh() end
            end))
            btnBarWMinus:SetPoint("TOPLEFT", page, "TOPLEFT", 185, y)

            local btnBarWPlus = Track(CreateActionButton(page, 42, 22, pal, "+40", function()
                local c = ns.DB:GetXPBarConfig()
                local curW = c.width or (ns.XPBar and ns.XPBar:GetEffectiveWidth()) or 560
                c.width = math.min(2000, curW + 40)
                if ns.XPBar then ns.XPBar:Refresh() end
            end))
            btnBarWPlus:SetPoint("LEFT", btnBarWMinus, "RIGHT", 6, 0)

            local btnSnap = Track(CreateActionButton(page, 175, 22, pal, function() return ns.L["XPBAR_OPT_SNAP_BLIZZARD"] end, function()
                if ns.XPBar then
                    ns.XPBar:SnapCustomToBlizzard()
                end
            end))
            btnSnap:SetPoint("LEFT", btnBarWPlus, "RIGHT", 8, 0)
            y = y - 34

            -- Sleeping Bag Rest Timer Section (WoW Forever / Classic)
            if ns:IsFeatureSupported("sleepingBagTimer") then
                local hSleep = Track(CreateSectionHeader(page, pal, function() return ns.L["SLEEPBAG_OPT_SECTION"] end))
                hSleep:SetPoint("TOPLEFT", page, "TOPLEFT", 0, y)
                hSleep:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, y)
                y = y - 24

                local cbSleepEnable = Track(CreateCheckbox(
                    page,
                    245,
                    pal,
                    function() return ns.L["SLEEPBAG_OPT_ENABLE"] end,
                    function() return ns.DB:GetSleepingBagConfig().enabled == true end,
                    function()
                        local c = ns.DB:GetSleepingBagConfig()
                        c.enabled = not c.enabled
                        if ns.SleepingBagTimer then ns.SleepingBagTimer:SyncAuraState() end
                    end
                ))
                cbSleepEnable:SetPoint("TOPLEFT", page, "TOPLEFT", 0, y)

                local cbSleepSound = Track(CreateCheckbox(
                    page,
                    220,
                    pal,
                    function() return ns.L["SLEEPBAG_OPT_SOUND"] end,
                    function() return ns.DB:GetSleepingBagConfig().sound == true end,
                    function()
                        local c = ns.DB:GetSleepingBagConfig()
                        c.sound = not c.sound
                    end
                ))
                cbSleepSound:SetPoint("TOPLEFT", page, "TOPLEFT", 250, y)
                y = y - 26

                local btnSleepPreview = Track(CreateActionButton(page, 130, 22, pal, function() return ns.L["SLEEPBAG_OPT_PREVIEW"] end, function()
                    if ns.SleepingBagTimer then
                        ns.SleepingBagTimer:TogglePreview()
                    end
                end))
                btnSleepPreview:SetPoint("TOPLEFT", page, "TOPLEFT", 0, y)

                local btnSleepReset = Track(CreateActionButton(page, 145, 22, pal, function() return ns.L["SLEEPBAG_OPT_RESET_POS"] end, function()
                    if ns.SleepingBagTimer then
                        ns.SleepingBagTimer:ResetPosition()
                    end
                end))
                btnSleepReset:SetPoint("LEFT", btnSleepPreview, "RIGHT", 8, 0)

                local btnSleepWarn = Track(CreateActionButton(page, 165, 22, pal, function()
                    local mins = tonumber(ns.DB:GetSleepingBagConfig().warnMinutes) or 0
                    local valStr = (mins > 0)
                        and string.format(ns.L["SLEEPBAG_OPT_WARN_MIN_FMT"] or "%d min", mins)
                        or (ns.L["SLEEPBAG_OPT_WARN_OFF"] or "Off")
                    return (ns.L["SLEEPBAG_OPT_WARN_SHORT"] or "Expiry Alert") .. ": " .. valStr
                end, function(btn)
                    local warnOpts = { 0, 5, 10, 15 }
                    local items = {}
                    for _, mins in ipairs(warnOpts) do
                        local mVal = mins
                        local label = (mVal > 0)
                            and string.format(ns.L["SLEEPBAG_OPT_WARN_MIN_FMT"] or "%d min", mVal)
                            or (ns.L["SLEEPBAG_OPT_WARN_OFF"] or "Off")
                        table.insert(items, {
                            type = "radio",
                            text = label,
                            isChecked = function()
                                return (tonumber(ns.DB:GetSleepingBagConfig().warnMinutes) or 0) == mVal
                            end,
                            func = function()
                                local c = ns.DB:GetSleepingBagConfig()
                                c.warnMinutes = mVal
                                if ns.SleepingBagTimer then
                                    ns.SleepingBagTimer:SyncAuraState()
                                end
                                OptionsWindow:Refresh()
                            end,
                        })
                    end
                    ns.Menu:Open(btn, items, true, pal)
                end))
                btnSleepWarn:SetPoint("LEFT", btnSleepReset, "RIGHT", 8, 0)
                y = y - 30
            end

            page:SetHeight(math.max(360, math.abs(y) + 32))
        end
    end

    -- =========================================================================
    -- TAB 3: GOLD
    -- =========================================================================
    do
        local page = instance.pages.gold
        local mod = ns:GetModule("gold")
        local pal = Theme.PALETTES.gold
        if mod then
            local y = 0
            local cbEnable = Track(CreateCheckbox(
                page,
                145,
                pal,
                function() return ns.L["MENU_ENABLE_MODULE"] end,
                function() return ns.DB:IsModuleEnabled("gold") end,
                function() ns.DB:ToggleModule("gold") end
            ))
            cbEnable:SetPoint("TOPLEFT", page, "TOPLEFT", 0, y)

            local cbMin = Track(CreateCheckbox(
                page,
                145,
                pal,
                function() return ns.L["MENU_MINIMIZE_MODULE"] end,
                function() return ns.DB:IsModuleMinimized("gold") end,
                function() ns.DB:ToggleModuleMinimized("gold") end
            ))
            cbMin:SetPoint("TOPLEFT", page, "TOPLEFT", 155, y)

            local btnResetGold = Track(CreateActionButton(page, 150, 20, pal, function() return ns.L["GOLD_MENU_RESET_SESSION"] end, function()
                mod:ResetSession(false)
            end))
            btnResetGold:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, y)
            y = y - 24

            -- Price Source & Chat Loot Price row (gold-themed selector menus)
            local btnPrice = Track(CreateActionButton(page, 226, 22, pal, function()
                return ns.L["GOLD_MENU_PRICE_SOURCE_SHORT"] .. ": " .. ns.Price:GetActiveSourceShortName(mod:GetPriceSource())
            end, function(btn)
                local sourceDefs = {
                    { key = "auto", label = ns.L["GOLD_PRICE_AUTO"] },
                    { key = "vendor", label = ns.L["GOLD_PRICE_VENDOR"] },
                    { key = "tsm", label = ns.L["GOLD_PRICE_TSM"] },
                    { key = "auctionator", label = ns.L["GOLD_PRICE_AUCTIONATOR"] },
                    { key = "auctioneer", label = ns.L["GOLD_PRICE_AUCTIONEER"] },
                }
                local items = {}
                for _, def in ipairs(sourceDefs) do
                    local srcKey = def.key
                    local text = def.label
                    if srcKey ~= "auto" and srcKey ~= "vendor" and not ns.Price:IsAddonAvailable(srcKey) then
                        text = text .. ns.L["GOLD_PRICE_NOT_LOADED"]
                    end
                    table.insert(items, {
                        type = "radio",
                        text = text,
                        isChecked = function() return mod:GetPriceSource() == srcKey end,
                        func = function()
                            mod:SetPriceSource(srcKey)
                            OptionsWindow:Refresh()
                        end,
                    })
                end
                ns.Menu:Open(btn, items, true, pal)
            end))
            btnPrice:SetPoint("TOPLEFT", page, "TOPLEFT", 0, y)

            local btnChatLoot = Track(CreateActionButton(page, 226, 22, pal, function()
                local mode = mod:GetChatLootPriceMode()
                local shortVal = (mode == "vendor" and ns.L["GOLD_CHAT_LOOT_SHORT_VENDOR"])
                    or (mode == "off" and ns.L["GOLD_CHAT_LOOT_SHORT_OFF"])
                    or ns.L["GOLD_CHAT_LOOT_SHORT_AH"]
                return ns.L["GOLD_CHAT_LOOT_SHORT_LABEL"] .. ": " .. shortVal
            end, function(btn)
                local modeDefs = {
                    { key = "ah", label = ns.L["GOLD_CHAT_LOOT_AH"] },
                    { key = "vendor", label = ns.L["GOLD_CHAT_LOOT_VENDOR"] },
                    { key = "off", label = ns.L["GOLD_CHAT_LOOT_OFF"] },
                }
                local items = {}
                for _, def in ipairs(modeDefs) do
                    local mKey = def.key
                    table.insert(items, {
                        type = "radio",
                        text = def.label,
                        isChecked = function() return mod:GetChatLootPriceMode() == mKey end,
                        func = function()
                            mod:SetChatLootPriceMode(mKey)
                            OptionsWindow:Refresh()
                        end,
                    })
                end
                ns.Menu:Open(btn, items, true, pal)
            end))
            btnChatLoot:SetPoint("LEFT", btnPrice, "RIGHT", 6, 0)
            y = y - 26

            -- Mailbox Gold & Goal row
            local btnMailbox = Track(CreateActionButton(page, 226, 22, pal, function()
                local mode = mod:GetMailboxMode()
                local shortVal = (mode == "ah_only" and ns.L["GOLD_MAILBOX_SHORT_AH_ONLY"])
                    or (mode == "none" and ns.L["GOLD_MAILBOX_SHORT_NONE"])
                    or ns.L["GOLD_MAILBOX_SHORT_ALL"]
                return ns.L["GOLD_MAILBOX_SHORT_LABEL"] .. ": " .. shortVal
            end, function(btn)
                local modeDefs = {
                    { key = "all", label = ns.L["GOLD_MAILBOX_ALL"] },
                    { key = "ah_only", label = ns.L["GOLD_MAILBOX_AH_ONLY"] },
                    { key = "none", label = ns.L["GOLD_MAILBOX_NONE"] },
                }
                local items = {}
                for _, def in ipairs(modeDefs) do
                    local mKey = def.key
                    table.insert(items, {
                        type = "radio",
                        text = def.label,
                        isChecked = function() return mod:GetMailboxMode() == mKey end,
                        func = function()
                            mod:SetMailboxMode(mKey)
                            OptionsWindow:Refresh()
                        end,
                    })
                end
                ns.Menu:Open(btn, items, true, pal)
            end))
            btnMailbox:SetPoint("TOPLEFT", page, "TOPLEFT", 0, y)

            local btnGoal = Track(CreateActionButton(page, 226, 22, pal, function()
                local goal = mod:GetGoalCopper()
                local goalStr = (goal > 0) and Format.Money(goal) or ns.L["GOLD_GOAL_NOT_SET"]
                return ns.L["GOLD_MENU_GOAL"] .. ": " .. goalStr
            end, function(btn)
                local items = {
                    {
                        type = "button",
                        text = ns.L["GOLD_MENU_SET_CUSTOM_GOAL"],
                        func = function() mod:OpenGoalPrompt() end,
                    },
                    { type = "divider" },
                }
                for _, goldAmt in ipairs({ 100, 500, 1000, 5000, 10000 }) do
                    local presetCopper = goldAmt * 10000
                    table.insert(items, {
                        type = "radio",
                        text = Format.Money(presetCopper),
                        isChecked = function() return mod:GetGoalCopper() == presetCopper end,
                        func = function()
                            mod:SetGoalGold(goldAmt, true)
                            OptionsWindow:Refresh()
                        end,
                    })
                end
                table.insert(items, { type = "divider" })
                table.insert(items, {
                    type = "button",
                    text = ns.L["GOLD_MENU_CLEAR_GOAL"],
                    func = function()
                        mod:SetGoalGold(0, true)
                        OptionsWindow:Refresh()
                    end,
                })
                ns.Menu:Open(btn, items, true, pal)
            end))
            btnGoal:SetPoint("LEFT", btnMailbox, "RIGHT", 6, 0)
            y = y - 28

            -- Valuable Loot Alert (Toast) Section
            local hLootAlert = Track(CreateSectionHeader(page, pal, function() return ns.L["LOOT_ALERT_OPT_SECTION"] end))
            hLootAlert:SetPoint("TOPLEFT", page, "TOPLEFT", 0, y)
            hLootAlert:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, y)
            y = y - 24

            local cbLootAlert = Track(CreateCheckbox(
                page,
                250,
                pal,
                function() return ns.L["LOOT_ALERT_OPT_ENABLE"] end,
                function() return ns.DB:GetLootAlertConfig().enabled == true end,
                function()
                    local c = ns.DB:GetLootAlertConfig()
                    c.enabled = not c.enabled
                end
            ))
            cbLootAlert:SetPoint("TOPLEFT", page, "TOPLEFT", 0, y)

            local cbLootSound = Track(CreateCheckbox(
                page,
                190,
                pal,
                function() return ns.L["LOOT_ALERT_OPT_SOUND"] end,
                function() return ns.DB:GetLootAlertConfig().sound == true end,
                function()
                    local c = ns.DB:GetLootAlertConfig()
                    c.sound = not c.sound
                end
            ))
            cbLootSound:SetPoint("TOPLEFT", page, "TOPLEFT", 260, y)
            y = y - 26

            local btnMinVal = Track(CreateActionButton(page, 165, 22, pal, function()
                local mg = tonumber(ns.DB:GetLootAlertConfig().minGold) or 0
                local valStr = (mg > 0) and Format.Money(mg * 10000) or (ns.L["LOOT_ALERT_OPT_VAL_OFF"] or "Quality only")
                return string.format(ns.L["LOOT_ALERT_OPT_MIN_VAL_FMT"] or "Min Value: %s", valStr)
            end, function(btn)
                local items = {}
                for _, gVal in ipairs({ 1, 5, 10, 25, 50, 100, 0 }) do
                    local goldNum = gVal
                    local label = (goldNum > 0) and Format.Money(goldNum * 10000) or (ns.L["LOOT_ALERT_OPT_VAL_OFF"] or "Quality only")
                    table.insert(items, {
                        type = "radio",
                        text = label,
                        isChecked = function() return (tonumber(ns.DB:GetLootAlertConfig().minGold) or 0) == goldNum end,
                        func = function()
                            ns.DB:GetLootAlertConfig().minGold = goldNum
                            OptionsWindow:Refresh()
                        end,
                    })
                end
                ns.Menu:Open(btn, items, true, pal)
            end))
            btnMinVal:SetPoint("TOPLEFT", page, "TOPLEFT", 0, y)

            local btnMinQual = Track(CreateActionButton(page, 165, 22, pal, function()
                local mq = tonumber(ns.DB:GetLootAlertConfig().minQuality) or 0
                local qStr = (mq == 2 and (ns.L["LOOT_ALERT_OPT_QUAL_2"] or "Uncommon+"))
                    or (mq == 3 and (ns.L["LOOT_ALERT_OPT_QUAL_3"] or "Rare+"))
                    or (mq == 4 and (ns.L["LOOT_ALERT_OPT_QUAL_4"] or "Epic+"))
                    or (ns.L["LOOT_ALERT_OPT_QUAL_OFF"] or "Value only")
                return string.format(ns.L["LOOT_ALERT_OPT_MIN_QUAL_FMT"] or "Min Quality: %s", qStr)
            end, function(btn)
                local qDefs = {
                    { val = 2, key = "LOOT_ALERT_OPT_QUAL_2", fb = "Uncommon+" },
                    { val = 3, key = "LOOT_ALERT_OPT_QUAL_3", fb = "Rare+" },
                    { val = 4, key = "LOOT_ALERT_OPT_QUAL_4", fb = "Epic+" },
                    { val = 0, key = "LOOT_ALERT_OPT_QUAL_OFF", fb = "Value only" },
                }
                local items = {}
                for _, def in ipairs(qDefs) do
                    local qVal = def.val
                    table.insert(items, {
                        type = "radio",
                        text = ns.L[def.key] or def.fb,
                        isChecked = function() return (tonumber(ns.DB:GetLootAlertConfig().minQuality) or 0) == qVal end,
                        func = function()
                            ns.DB:GetLootAlertConfig().minQuality = qVal
                            OptionsWindow:Refresh()
                        end,
                    })
                end
                ns.Menu:Open(btn, items, true, pal)
            end))
            btnMinQual:SetPoint("LEFT", btnMinVal, "RIGHT", 6, 0)

            local btnTestLoot = Track(CreateActionButton(page, 115, 22, pal, function() return ns.L["LOOT_ALERT_OPT_TEST"] end, function()
                if ns.Toast and ns.Toast.TestLoot then
                    ns.Toast:TestLoot()
                end
            end))
            btnTestLoot:SetPoint("LEFT", btnMinQual, "RIGHT", 6, 0)
            y = y - 26

            local btnResetLootPos = Track(CreateActionButton(page, 135, 20, pal, function() return ns.L["LOOT_ALERT_OPT_RESET_POS"] end, function()
                if ns.Toast and ns.Toast.ResetLootPosition then
                    ns.Toast:ResetLootPosition()
                end
            end))
            btnResetLootPos:SetPoint("TOPLEFT", page, "TOPLEFT", 0, y)
            y = y - 24

            local cbLootTooltip = Track(CreateCheckbox(
                page,
                420,
                pal,
                function() return ns.L["LOOT_LEDGER_OPT_TOOLTIP"] end,
                function() return ns.LootLedger and ns.LootLedger:IsTooltipEnabled() end,
                function()
                    if ns.LootLedger then
                        ns.LootLedger:SetTooltipEnabled(not ns.LootLedger:IsTooltipEnabled())
                    end
                end
            ))
            cbLootTooltip:SetPoint("TOPLEFT", page, "TOPLEFT", 0, y)
            y = y - 28

            BuildModuleIndicatorsBlock(page, mod, pal, y)
        end
    end

    -- =========================================================================
    -- TAB 4: HONOR (PvP)
    -- =========================================================================
    do
        local page = instance.pages.honor
        local mod = ns:GetModule("honor")
        local pal = Theme.PALETTES.honor
        if page and mod then
            local y = 0
            local cbEnable = Track(CreateCheckbox(
                page,
                145,
                pal,
                function() return ns.L["MENU_ENABLE_MODULE"] end,
                function() return ns.DB:IsModuleEnabled("honor") end,
                function() ns.DB:ToggleModule("honor") end
            ))
            cbEnable:SetPoint("TOPLEFT", page, "TOPLEFT", 0, y)

            local cbMin = Track(CreateCheckbox(
                page,
                145,
                pal,
                function() return ns.L["MENU_MINIMIZE_MODULE"] end,
                function() return ns.DB:IsModuleMinimized("honor") end,
                function() ns.DB:ToggleModuleMinimized("honor") end
            ))
            cbMin:SetPoint("TOPLEFT", page, "TOPLEFT", 155, y)

            local btnResetHonor = Track(CreateActionButton(page, 150, 20, pal, function() return ns.L["HONOR_MENU_RESET_SESSION"] end, function()
                mod:ResetSession(false)
            end))
            btnResetHonor:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, y)
            y = y - 26

            local btnHonorGoal = Track(CreateActionButton(page, 226, 22, pal, function()
                local goal = mod:GetGoalHonor()
                local goalStr = (goal > 0) and Format.Number(goal) or (ns.L["HONOR_GOAL_NOT_SET"] or "Not set")
                return (ns.L["HONOR_MENU_GOAL"] or "Honor Goal") .. ": " .. goalStr
            end, function(btn)
                local items = {
                    {
                        type = "button",
                        text = ns.L["HONOR_MENU_SET_CUSTOM_GOAL"] or "Set Custom Goal...",
                        func = function() mod:OpenGoalPrompt() end,
                    },
                    { type = "divider" },
                }
                for _, preset in ipairs({ 1000, 2500, 5000, 10000, 15000, 25000 }) do
                    local pVal = preset
                    table.insert(items, {
                        type = "radio",
                        text = Format.Number(pVal),
                        isChecked = function() return mod:GetGoalHonor() == pVal end,
                        func = function()
                            mod:SetGoalHonor(pVal, true)
                            OptionsWindow:Refresh()
                        end,
                    })
                end
                table.insert(items, { type = "divider" })
                table.insert(items, {
                    type = "button",
                    text = ns.L["HONOR_MENU_CLEAR_GOAL"] or "Clear Honor Goal",
                    func = function()
                        mod:SetGoalHonor(0, true)
                        OptionsWindow:Refresh()
                    end,
                })
                ns.Menu:Open(btn, items, true, pal)
            end))
            btnHonorGoal:SetPoint("TOPLEFT", page, "TOPLEFT", 0, y)
            y = y - 28

            BuildModuleIndicatorsBlock(page, mod, pal, y)
        end
    end

    -- =========================================================================
    -- TAB 5: REPUTATION
    -- =========================================================================
    do
        local page = instance.pages.reputation
        local mod = ns:GetModule("reputation")
        local pal = Theme.PALETTES.reputation
        if page and mod then
            local y = 0
            local cbEnable = Track(CreateCheckbox(
                page,
                145,
                pal,
                function() return ns.L["MENU_ENABLE_MODULE"] end,
                function() return ns.DB:IsModuleEnabled("reputation") end,
                function() ns.DB:ToggleModule("reputation") end
            ))
            cbEnable:SetPoint("TOPLEFT", page, "TOPLEFT", 0, y)

            local cbMin = Track(CreateCheckbox(
                page,
                145,
                pal,
                function() return ns.L["MENU_MINIMIZE_MODULE"] end,
                function() return ns.DB:IsModuleMinimized("reputation") end,
                function() ns.DB:ToggleModuleMinimized("reputation") end
            ))
            cbMin:SetPoint("TOPLEFT", page, "TOPLEFT", 155, y)

            local btnResetRep = Track(CreateActionButton(page, 165, 20, pal, function() return ns.L["REP_MENU_RESET_SESSION"] end, function()
                mod:ResetSession(false)
            end))
            btnResetRep:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, y)
            y = y - 26

            local btnRepGoal = Track(CreateActionButton(page, 226, 22, pal, function()
                local goal = mod:GetGoalRep()
                local goalStr = (goal > 0) and Format.Number(goal) or (ns.L["REP_GOAL_NOT_SET"] or "Not set")
                return (ns.L["REP_MENU_GOAL"] or "Reputation Goal") .. ": " .. goalStr
            end, function(btn)
                local items = {
                    {
                        type = "button",
                        text = ns.L["REP_MENU_SET_CUSTOM_GOAL"] or "Set Custom Goal...",
                        func = function() mod:OpenGoalPrompt() end,
                    },
                    { type = "divider" },
                }
                for _, preset in ipairs({ 1000, 3000, 6000, 12000, 21000 }) do
                    local pVal = preset
                    table.insert(items, {
                        type = "radio",
                        text = Format.Number(pVal),
                        isChecked = function() return mod:GetGoalRep() == pVal end,
                        func = function()
                            mod:SetGoalRep(pVal, true)
                            OptionsWindow:Refresh()
                        end,
                    })
                end
                table.insert(items, { type = "divider" })
                table.insert(items, {
                    type = "button",
                    text = ns.L["REP_MENU_CLEAR_GOAL"] or "Clear Reputation Goal",
                    func = function()
                        mod:SetGoalRep(0, true)
                        OptionsWindow:Refresh()
                    end,
                })
                ns.Menu:Open(btn, items, true, pal)
            end))
            btnRepGoal:SetPoint("TOPLEFT", page, "TOPLEFT", 0, y)
            y = y - 28

            BuildModuleIndicatorsBlock(page, mod, pal, y)
        end
    end

    function instance:Refresh()
        for _, w in ipairs(self.refreshables) do
            if type(w.Refresh) == "function" then
                w:Refresh()
            end
        end
        SelectTab(self.activeTab)
    end

    table.insert(OptionsWindow.instances, instance)
    SelectTab("general")
    instance:Refresh()
    return instance
end

local function CreateStandaloneWindow()
    local frame = CreateFrame("Frame", "BananaFarmOptionsFrame", UIParent)
    frame:SetSize(WINDOW_WIDTH, WINDOW_HEIGHT)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    frame:SetFrameStrata("DIALOG")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:Hide()
    Theme:ApplyCardStyle(frame, 0.92, 0.40, Theme.COLORS.HEADER_BLUE, { 0.04, 0.055, 0.07 })

    local blueText = Theme.COLORS.HEADER_BLUE_TEXT
    local title = frame:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(title, blueText[1], blueText[2], blueText[3], 14)
    title:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -10)
    title:SetJustifyH("LEFT")
    frame._titleText = title

    local closeBtn = CreateActionButton(frame, 22, 20, Theme.PALETTES.blue, "X", function()
        frame:Hide()
    end)
    closeBtn:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -8, -7)
    closeBtn:Refresh()

    frame:SetScript("OnDragStart", function(self)
        self:StartMoving()
    end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
    end)
    frame:SetScript("OnShow", function()
        OptionsWindow:Refresh()
    end)

    BuildTabbedOptionsUI(frame, false)

    if type(UISpecialFrames) == "table" then
        table.insert(UISpecialFrames, "BananaFarmOptionsFrame")
    end

    return frame
end

local function RegisterBlizzardAddOnPanel()
    local panel = CreateFrame("Frame", "BananaFarmBlizzardOptionsPanel", UIParent)
    panel.name = "Banana Farm"

    local blueText = Theme.COLORS.HEADER_BLUE_TEXT
    local title = panel:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(title, blueText[1], blueText[2], blueText[3], 16)
    title:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, -12)
    title:SetJustifyH("LEFT")
    panel._titleText = title

    local subtitle = panel:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(subtitle, 0.78, 0.78, 0.78, 12)
    subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
    subtitle:SetJustifyH("LEFT")
    panel._subtitleText = subtitle

    BuildTabbedOptionsUI(panel, true)

    panel:SetScript("OnShow", function()
        OptionsWindow:Refresh()
    end)

    if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
        local category = Settings.RegisterCanvasLayoutCategory(panel, panel.name)
        if category then
            Settings.RegisterAddOnCategory(category)
            OptionsWindow.blizzardCategory = category
        end
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
    end

    return panel
end

function OptionsWindow:Init()
    if self.standaloneFrame then
        return
    end
    self.standaloneFrame = CreateStandaloneWindow()
    self.blizzardPanel = RegisterBlizzardAddOnPanel()
    self:RefreshLabels()
    self:Refresh()
end

function OptionsWindow:RefreshLabels()
    if self.standaloneFrame and self.standaloneFrame._titleText then
        self.standaloneFrame._titleText:SetText(ns.L["ADDON_NAME"] .. " — " .. ns.L["OPTIONS_TITLE"])
    end
    if self.blizzardPanel then
        if self.blizzardPanel._titleText then
            self.blizzardPanel._titleText:SetText(ns.L["ADDON_NAME"])
        end
        if self.blizzardPanel._subtitleText then
            self.blizzardPanel._subtitleText:SetText(ns.L["OPTIONS_SUBTITLE"])
        end
    end
    self:Refresh()
end

function OptionsWindow:Refresh()
    for _, inst in ipairs(self.instances) do
        inst:Refresh()
    end
end

function OptionsWindow:Open()
    if not self.standaloneFrame then
        self:Init()
    end
    if self.standaloneFrame then
        self.standaloneFrame:Show()
        self:Refresh()
    end
end

function OptionsWindow:Close()
    if self.standaloneFrame then
        self.standaloneFrame:Hide()
    end
end

function OptionsWindow:Toggle()
    if not self.standaloneFrame then
        self:Init()
    end
    if self.standaloneFrame then
        if self.standaloneFrame:IsShown() then
            self.standaloneFrame:Hide()
        else
            self.standaloneFrame:Show()
            self:Refresh()
        end
    end
end
