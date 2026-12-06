local _, ns = ...

local Theme = ns.Theme

local function ResolveMetricLabel(metric)
    if metric.labelKey then
        return ns.L[metric.labelKey]
    end
    return metric.label or metric.key
end

local function ResolveMetricShortLabel(metric)
    if metric.shortLabelKey then
        return ns.L[metric.shortLabelKey]
    end
    return metric.shortLabel or ResolveMetricLabel(metric)
end

local function ResolveMetricMenuLabel(metric)
    if metric.menuLabelKey then
        return ns.L[metric.menuLabelKey]
    end
    return metric.menuLabel or ResolveMetricLabel(metric)
end

function ns.BuildModuleMenuItems(mod, fromMainDropdown)
    local L = ns.L
    local items = {}

    if not fromMainDropdown then
        table.insert(items, {
            type = "title",
            text = mod.titleKey and L[mod.titleKey] or (mod.title or mod.id),
        })
    else
        table.insert(items, {
            type = "checkbox",
            text = L["MENU_ENABLE_MODULE"],
            isChecked = function()
                return ns.DB:IsModuleEnabled(mod.id)
            end,
            func = function()
                ns.DB:ToggleModule(mod.id)
            end,
        })
        table.insert(items, { type = "divider" })
    end

    -- Custom module-specific menu actions (e.g., Reset XP Session, Level History, Test Toast)
    if type(mod.GetMenuActions) == "function" then
        local customActions = mod:GetMenuActions()
        if type(customActions) == "table" and #customActions > 0 then
            for _, action in ipairs(customActions) do
                table.insert(items, action)
            end
            table.insert(items, { type = "divider" })
        end
    end

    -- Indicators checklist + Minimized Priority Indicator selector
    if type(mod.metrics) == "table" and #mod.metrics > 0 then
        local indicatorItems = {}
        local minimizedItems = {}
        local lastGroup = nil

        for _, metric in ipairs(mod.metrics) do
            if lastGroup ~= nil and metric.group ~= lastGroup then
                table.insert(indicatorItems, { type = "divider" })
                table.insert(minimizedItems, { type = "divider" })
            end
            lastGroup = metric.group

            local metricKey = metric.key
            local menuLabel = ResolveMetricMenuLabel(metric)

            table.insert(indicatorItems, {
                type = "checkbox",
                text = menuLabel,
                isChecked = function()
                    return ns.DB:IsMetricEnabled(mod.id, metricKey)
                end,
                func = function()
                    ns.DB:ToggleMetric(mod.id, metricKey)
                end,
            })

            table.insert(minimizedItems, {
                type = "radio",
                text = menuLabel,
                isChecked = function()
                    return ns.DB:GetMinimizedMetric(mod.id) == metricKey
                end,
                func = function()
                    ns.DB:SetMinimizedMetric(mod.id, metricKey)
                end,
            })
        end

        table.insert(indicatorItems, { type = "divider" })
        table.insert(indicatorItems, {
            type = "button",
            text = L["MENU_RESTORE_DEFAULTS"],
            func = function()
                ns.DB:ResetModuleMetrics(mod.id)
            end,
        })
        table.insert(indicatorItems, {
            type = "button",
            text = L["MENU_SHOW_ALL"],
            func = function()
                ns.DB:SetAllModuleMetrics(mod.id, true)
            end,
        })
        table.insert(indicatorItems, {
            type = "button",
            text = L["MENU_HIDE_ALL"],
            func = function()
                ns.DB:SetAllModuleMetrics(mod.id, false)
            end,
        })

        table.insert(items, {
            type = "submenu",
            text = L["MENU_SHOW_INDICATORS"],
            items = indicatorItems,
        })
        table.insert(items, {
            type = "submenu",
            text = L["MENU_MINIMIZED_INDICATOR"],
            items = minimizedItems,
        })
        table.insert(items, { type = "divider" })
    end

    local isMinimized = ns.DB:IsModuleMinimized(mod.id)
    table.insert(items, {
        type = "button",
        text = isMinimized and L["MENU_EXPAND_MODULE"] or L["MENU_MINIMIZE_MODULE"],
        func = function()
            ns.DB:ToggleModuleMinimized(mod.id)
        end,
    })

    if not fromMainDropdown then
        table.insert(items, {
            type = "button",
            text = L["MENU_HIDE_MODULE"],
            func = function()
                ns.DB:SetModuleEnabled(mod.id, false)
            end,
        })
    end

    return items
end

function ns.CreateModuleCard(parentFrame, mod, onDragStart, onDragStop)
    local palette = Theme:GetModulePalette(mod)
    local accent = palette.accent
    local accentBright = palette.accentBright
    local divColor = palette.divider
    local sectionDivColor = palette.sectionDivider

    local card = CreateFrame("Frame", "BananaFarmCard_" .. mod.id, parentFrame)
    card:SetSize(ns.DB:GetWindowWidth(), Theme.CARD_HEADER_HEIGHT)
    card:EnableMouse(true)
    card:RegisterForDrag("LeftButton")
    Theme:ApplyCardStyle(card, 0.66, 0.28, accent, palette.cardBg)

    card.module = mod
    card.palette = palette
    card.rows = {}
    card.metricsByKey = {}
    card.sectionDividers = {}

    -- Module header title (left, natural width so module name is never clipped)
    local titleText = card:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(titleText, accent[1], accent[2], accent[3])
    Theme:SetSingleLine(titleText)
    titleText:SetPoint("LEFT", card, "TOPLEFT", Theme.PADDING_X, -math.floor(Theme.CARD_HEADER_HEIGHT / 2))
    titleText:SetJustifyH("LEFT")
    card.titleText = titleText

    -- Minimize / Expand button (right)
    local minBtn = Theme:CreateMinimizeButton(
        card,
        function()
            return ns.DB:IsModuleMinimized(mod.id) and ns.L["TOOLTIP_EXPAND"] or ns.L["TOOLTIP_MINIMIZE"]
        end,
        function()
            ns.DB:ToggleModuleMinimized(mod.id)
        end,
        accent,
        accentBright
    )
    minBtn:SetPoint("RIGHT", card, "TOPRIGHT", -6, -math.floor(Theme.CARD_HEADER_HEIGHT / 2))
    card.minimizeBtn = minBtn

    -- Right-aligned header status (shows module header summary when expanded, or priority indicator when minimized)
    local statusText = card:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(statusText, accent[1], accent[2], accent[3])
    Theme:SetSingleLine(statusText)
    statusText:SetPoint("LEFT", titleText, "RIGHT", 8, 0)
    statusText:SetPoint("RIGHT", minBtn, "LEFT", -6, 0)
    statusText:SetJustifyH("RIGHT")
    statusText:SetText("")
    card.statusText = statusText

    -- Header divider (hidden when minimized)
    local headerDivider = Theme:CreateSolidTexture(
        card,
        "ARTWORK",
        divColor[1],
        divColor[2],
        divColor[3],
        divColor[4]
    )
    headerDivider:SetHeight(1)
    headerDivider:SetPoint("TOPLEFT", card, "TOPLEFT", Theme.PADDING_X, -Theme.CARD_HEADER_HEIGHT)
    headerDivider:SetPoint("TOPRIGHT", card, "TOPRIGHT", -Theme.PADDING_X, -Theme.CARD_HEADER_HEIGHT)
    card.headerDivider = headerDivider

    -- Content container for indicator rows
    local content = CreateFrame("Frame", nil, card)
    content:SetPoint("TOPLEFT", card, "TOPLEFT", 0, -Theme.CARD_HEADER_HEIGHT)
    content:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", 0, 0)
    card.content = content

    local muted = Theme.COLORS.MUTED_GRAY
    local emptyText = content:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(emptyText, muted[1], muted[2], muted[3])
    emptyText:SetPoint("TOPLEFT", content, "TOPLEFT", Theme.PADDING_X, -Theme.DIVIDER_GAP)
    emptyText:SetPoint("TOPRIGHT", content, "TOPRIGHT", -Theme.PADDING_X, -Theme.DIVIDER_GAP)
    emptyText:SetJustifyH("CENTER")
    emptyText:Hide()
    card.emptyText = emptyText

    -- Pre-create FontStrings for module metrics
    for _, metric in ipairs(mod.metrics or {}) do
        local label = content:CreateFontString(nil, "OVERLAY")
        Theme:ApplyFont(label, 1, 1, 1)
        Theme:SetSingleLine(label)
        label:SetJustifyH("LEFT")

        local vc = metric.valueColor
        local value = content:CreateFontString(nil, "OVERLAY")
        Theme:ApplyFont(value, vc and vc[1] or 1, vc and vc[2] or 1, vc and vc[3] or 1)
        Theme:SetSingleLine(value)
        value:SetJustifyH("RIGHT")
        value:SetText("-")

        card.metricsByKey[metric.key] = metric
        card.rows[metric.key] = {
            metric = metric,
            label = label,
            value = value,
        }
    end

    local function GetOrCreateSectionDivider(index)
        if not card.sectionDividers[index] then
            local sep = Theme:CreateSolidTexture(
                content,
                "ARTWORK",
                sectionDivColor[1],
                sectionDivColor[2],
                sectionDivColor[3],
                sectionDivColor[4]
            )
            sep:SetHeight(1)
            card.sectionDividers[index] = sep
        end
        return card.sectionDividers[index]
    end

    function card:RefreshLabels()
        local shortTitle = mod.shortTitleKey and ns.L[mod.shortTitleKey] or (mod.shortTitle or mod.id)
        self.titleText:SetText(shortTitle)
        self.emptyText:SetText(ns.L["NO_INDICATORS_SELECTED"])

        for _, metric in ipairs(mod.metrics or {}) do
            local row = self.rows[metric.key]
            if row then
                row.label:SetText(ResolveMetricLabel(metric))
            end
        end
    end

    function card:Relayout()
        local width = ns.DB:GetWindowWidth()
        local isMinimized = ns.DB:IsModuleMinimized(mod.id)
        self.minimizeBtn:SetMinimized(isMinimized)

        if isMinimized then
            self.headerDivider:Hide()
            self.content:Hide()
            self:SetSize(width, Theme.CARD_HEADER_HEIGHT)
            return
        end

        self.headerDivider:Show()
        self.content:Show()

        for _, sep in ipairs(self.sectionDividers) do
            sep:Hide()
        end

        local currentY = -Theme.DIVIDER_GAP
        local lastVisibleGroup = nil
        local usedDividers = 0
        local visibleCount = 0

        for _, metric in ipairs(mod.metrics or {}) do
            local row = self.rows[metric.key]
            if row and ns.DB:IsMetricEnabled(mod.id, metric.key) then
                if lastVisibleGroup ~= nil and metric.group ~= lastVisibleGroup then
                    usedDividers = usedDividers + 1
                    local sep = GetOrCreateSectionDivider(usedDividers)
                    local sepY = currentY - 2
                    sep:ClearAllPoints()
                    sep:SetPoint("TOPLEFT", self.content, "TOPLEFT", Theme.PADDING_X, sepY)
                    sep:SetPoint("TOPRIGHT", self.content, "TOPRIGHT", -Theme.PADDING_X, sepY)
                    sep:Show()
                    currentY = currentY - Theme.SECTION_DIVIDER_GAP
                end

                row.value:ClearAllPoints()
                row.value:SetPoint("TOPRIGHT", self.content, "TOPRIGHT", -Theme.PADDING_X, currentY)
                row.value:Show()

                row.label:ClearAllPoints()
                row.label:SetPoint("TOPLEFT", self.content, "TOPLEFT", Theme.PADDING_X, currentY)
                row.label:SetPoint("RIGHT", row.value, "LEFT", -8, 0)
                row.label:Show()

                currentY = currentY - Theme.ROW_HEIGHT
                lastVisibleGroup = metric.group
                visibleCount = visibleCount + 1
            elseif row then
                row.label:Hide()
                row.value:Hide()
            end
        end

        if visibleCount == 0 then
            self.emptyText:Show()
            currentY = currentY - Theme.ROW_HEIGHT
        else
            self.emptyText:Hide()
        end

        local totalHeight = Theme.CARD_HEADER_HEIGHT + (-currentY) + Theme.PADDING_Y
        self:SetSize(width, totalHeight)
    end

    function card:UpdateValues()
        if ns.DB:IsModuleMinimized(mod.id) then
            local prioKey = ns.DB:GetMinimizedMetric(mod.id)
            local prioMetric = (prioKey and self.metricsByKey[prioKey]) or (mod.metrics and mod.metrics[1])
            if prioMetric and type(prioMetric.getText) == "function" then
                local valText = prioMetric.getText(mod) or "-"
                local shortLabel = ResolveMetricShortLabel(prioMetric)
                local r, g, b = 1, 1, 1
                if type(prioMetric.getColor) == "function" then
                    r, g, b = prioMetric.getColor(mod)
                elseif prioMetric.valueColor then
                    r = prioMetric.valueColor[1] or 1
                    g = prioMetric.valueColor[2] or 1
                    b = prioMetric.valueColor[3] or 1
                end
                self.statusText:SetTextColor(r or 1, g or 1, b or 1)
                self.statusText:SetText(string.format("|cff%s%s|r %s", palette.shortLabelHex or "c8f7be", shortLabel, valText))
            else
                self.statusText:SetText("")
            end
            return
        end

        self.statusText:SetTextColor(accent[1], accent[2], accent[3])
        if type(mod.GetHeaderStatus) == "function" then
            self.statusText:SetText(mod:GetHeaderStatus() or "")
        else
            self.statusText:SetText("")
        end

        for _, metric in ipairs(mod.metrics or {}) do
            if ns.DB:IsMetricEnabled(mod.id, metric.key) then
                local row = self.rows[metric.key]
                if row and type(metric.getText) == "function" then
                    row.value:SetText(metric.getText(mod) or "-")
                    if type(metric.getColor) == "function" then
                        local r, g, b = metric.getColor(mod)
                        row.value:SetTextColor(r or 1, g or 1, b or 1)
                    end
                end
            end
        end
    end

    card:SetScript("OnDragStart", function()
        if onDragStart then
            onDragStart()
        end
    end)
    card:SetScript("OnDragStop", function()
        if onDragStop then
            onDragStop()
        end
    end)
    card:SetScript("OnMouseUp", function(self, button)
        if button == "RightButton" then
            ns.Menu:Open(self, ns.BuildModuleMenuItems(mod, false), false, palette)
        end
    end)

    card:RefreshLabels()
    card:Relayout()
    return card
end
