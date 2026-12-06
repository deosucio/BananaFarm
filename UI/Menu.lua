local _, ns = ...

local Theme = ns.Theme

local Menu = {}
ns.Menu = Menu

local MENU_PADDING_X = 8
local MENU_PADDING_Y = 6
local ITEM_HEIGHT = 20
local TITLE_HEIGHT = 20
local DIVIDER_HEIGHT = 9
local MIN_MENU_WIDTH = 155
local MAX_MENU_WIDTH = 285
local ICON_SPACE = 18
local ARROW_SPACE = 14

local clickCatcher = nil
local levelPanels = {}

local function ResolvePalette(themeSpec)
    if type(themeSpec) == "table" and themeSpec.accent then
        return themeSpec
    end
    return Theme:GetModulePalette(themeSpec)
end

local function EnsureClickCatcher()
    if clickCatcher then
        return clickCatcher
    end

    local catcher = CreateFrame("Button", "BananaFarmMenuCatcher", UIParent)
    catcher:SetAllPoints(UIParent)
    catcher:SetFrameStrata("FULLSCREEN")
    catcher:SetFrameLevel(1)
    catcher:EnableMouse(true)
    catcher:RegisterForClicks("AnyDown")
    catcher:Hide()
    catcher:SetScript("OnClick", function()
        Menu:CloseAll()
    end)

    clickCatcher = catcher
    return catcher
end

local function ClearPanelHover(panel, exceptRow)
    if not panel then
        return
    end
    for i = 1, (panel._usedRows or 0) do
        local r = panel._rows[i]
        if r and r ~= exceptRow and r._hoverBg then
            r._hoverBg:Hide()
        end
    end
end

function Menu:CloseFromLevel(startLevel)
    for lvl = startLevel, #levelPanels do
        local panel = levelPanels[lvl]
        if panel then
            ClearPanelHover(panel, nil)
            panel:Hide()
            panel._activeSubmenuRow = nil
        end
    end
    if startLevel <= 1 and clickCatcher then
        clickCatcher:Hide()
    end
end

function Menu:CloseAll()
    self:CloseFromLevel(1)
end

local function RefreshPanelStates(panel)
    if not panel or not panel:IsShown() then
        return
    end
    local palette = panel._palette or Theme.PALETTES.default
    local accent = palette.accent

    for i = 1, (panel._usedRows or 0) do
        local row = panel._rows[i]
        local item = row and row._item
        if item and (item.type == "checkbox" or item.type == "radio") then
            local checked = item.isChecked and item.isChecked() or false
            if checked then
                row._checkFill:Show()
                Theme:SetSolidColor(row._checkFill, accent[1], accent[2], accent[3], 1)
                Theme:SetSolidColor(row._checkBorder, accent[1], accent[2], accent[3], 0.95)
            else
                row._checkFill:Hide()
                Theme:SetSolidColor(row._checkBorder, accent[1], accent[2], accent[3], 0.45)
            end
        end
    end
end

local function RefreshAllVisibleStates()
    for _, panel in ipairs(levelPanels) do
        if panel and panel:IsShown() then
            RefreshPanelStates(panel)
        end
    end
end

local function CreateMenuRow(panel)
    local row = CreateFrame("Button", nil, panel)
    row:RegisterForClicks("LeftButtonUp")
    row:EnableMouse(true)

    local hoverBg = Theme:CreateSolidTexture(row, "BACKGROUND", 1, 1, 1, 0.14)
    hoverBg:SetAllPoints(row)
    hoverBg:Hide()
    row._hoverBg = hoverBg

    -- Divider line (used only for type == "divider")
    local divLine = Theme:CreateSolidTexture(row, "ARTWORK", 1, 1, 1, 0.28)
    divLine:SetHeight(1)
    divLine:SetPoint("LEFT", row, "LEFT", MENU_PADDING_X, 0)
    divLine:SetPoint("RIGHT", row, "RIGHT", -MENU_PADDING_X, 0)
    divLine:Hide()
    row._divLine = divLine

    -- Checkbox / Radio indicator box (left)
    local checkBorder = Theme:CreateSolidTexture(row, "ARTWORK", 1, 1, 1, 0.6)
    checkBorder:SetDrawLayer("ARTWORK", 0)
    checkBorder:SetSize(10, 10)
    checkBorder:SetPoint("LEFT", row, "LEFT", MENU_PADDING_X, 0)
    checkBorder:Hide()
    row._checkBorder = checkBorder

    local checkInnerBg = Theme:CreateSolidTexture(row, "ARTWORK", 0.04, 0.04, 0.04, 0.95)
    checkInnerBg:SetDrawLayer("ARTWORK", 2)
    checkInnerBg:SetSize(8, 8)
    checkInnerBg:SetPoint("CENTER", checkBorder, "CENTER", 0, 0)
    checkInnerBg:Hide()
    row._checkInnerBg = checkInnerBg

    local checkFill = Theme:CreateSolidTexture(row, "OVERLAY", 1, 1, 1, 1)
    checkFill:SetDrawLayer("OVERLAY", 2)
    checkFill:SetSize(6, 6)
    checkFill:SetPoint("CENTER", checkBorder, "CENTER", 0, 0)
    checkFill:Hide()
    row._checkFill = checkFill

    -- Label
    local label = row:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(label, 1, 1, 1, 12)
    Theme:SetSingleLine(label)
    label:SetJustifyH("LEFT")
    row._label = label

    -- Right-pointing submenu arrow (pixel triangle)
    local arrowParts = {}
    local heights = { 7, 5, 3, 1 }
    local xOffsets = { -11, -10, -9, -8 }
    for i = 1, #heights do
        local slice = Theme:CreateSolidTexture(row, "OVERLAY", 1, 1, 1, 0.9)
        slice:SetSize(1, heights[i])
        slice:SetPoint("RIGHT", row, "RIGHT", xOffsets[i], 0)
        slice:Hide()
        arrowParts[i] = slice
    end
    row._arrowParts = arrowParts

    row:SetScript("OnEnter", function(self)
        local item = self._item
        local owner = self._ownerPanel
        if not item or not owner then
            return
        end
        if item.type == "title" or item.type == "divider" then
            return
        end

        ClearPanelHover(owner, self)

        local palette = owner._palette or Theme.PALETTES.default
        local hover = palette.menuHover or { palette.accent[1], palette.accent[2], palette.accent[3], 0.18 }
        Theme:SetSolidColor(self._hoverBg, hover[1], hover[2], hover[3], hover[4] or 0.18)
        self._hoverBg:Show()

        if item.type == "submenu" and type(item.items) == "table" and #item.items > 0 then
            owner._activeSubmenuRow = self
            local subPalette = item.theme and ResolvePalette(item.theme) or palette
            Menu:_ShowLevel(owner._level + 1, item.items, self, true, subPalette)
        else
            owner._activeSubmenuRow = nil
            Menu:CloseFromLevel(owner._level + 1)
        end
    end)

    row:SetScript("OnLeave", function(self)
        local owner = self._ownerPanel
        if owner and owner._activeSubmenuRow == self then
            return
        end
        self._hoverBg:Hide()
    end)

    row:SetScript("OnClick", function(self)
        local item = self._item
        if not item or item.type == "title" or item.type == "divider" then
            return
        end

        if item.type == "button" then
            local fn = item.func
            Menu:CloseAll()
            if fn then
                fn()
            end
        elseif item.type == "checkbox" or item.type == "radio" then
            if item.func then
                item.func()
            end
            RefreshAllVisibleStates()
        elseif item.type == "submenu" and type(item.items) == "table" and #item.items > 0 then
            local owner = self._ownerPanel
            local palette = owner._palette or Theme.PALETTES.default
            local hover = palette.menuHover or { palette.accent[1], palette.accent[2], palette.accent[3], 0.18 }
            ClearPanelHover(owner, self)
            Theme:SetSolidColor(self._hoverBg, hover[1], hover[2], hover[3], hover[4] or 0.18)
            self._hoverBg:Show()
            local subPalette = item.theme and ResolvePalette(item.theme) or palette
            owner._activeSubmenuRow = self
            Menu:_ShowLevel(owner._level + 1, item.items, self, true, subPalette)
        end
    end)

    return row
end

local function EnsureLevelPanel(level)
    if levelPanels[level] then
        return levelPanels[level]
    end

    local panel = CreateFrame("Frame", "BananaFarmMenuLevel" .. level, UIParent)
    panel:SetFrameStrata("FULLSCREEN_DIALOG")
    panel:SetFrameLevel(10 + (level * 5))
    panel:SetClampedToScreen(true)
    panel:EnableMouse(true)
    panel:Hide()
    panel._level = level
    panel._rows = {}
    panel._usedRows = 0

    -- Left vertical accent bar to reinforce module color identity at a glance
    local accentStripe = Theme:CreateSolidTexture(panel, "ARTWORK", 0.55, 0.95, 0.45, 0.95)
    accentStripe:SetWidth(2)
    accentStripe:SetPoint("TOPLEFT", panel, "TOPLEFT", 1, -1)
    accentStripe:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 1, 1)
    panel._accentStripe = accentStripe

    levelPanels[level] = panel
    return panel
end

function Menu:_ShowLevel(level, items, anchorRegion, isSubmenuOrAnchored, palette)
    if type(items) ~= "table" or #items == 0 then
        return
    end

    palette = ResolvePalette(palette)
    self:CloseFromLevel(level + 1)

    local panel = EnsureLevelPanel(level)
    panel._palette = palette
    panel._activeSubmenuRow = nil

    -- Apply themed dark background + colored border + left accent bar
    Theme:ApplyCardStyle(panel, 0.94, 0.65, palette.menuBorder, palette.menuBg)
    Theme:SetSolidColor(panel._accentStripe, palette.accent[1], palette.accent[2], palette.accent[3], 0.95)

    local hasLeftIcon = false
    local hasRightArrow = false
    for _, item in ipairs(items) do
        if item.type == "checkbox" or item.type == "radio" then
            hasLeftIcon = true
        elseif item.type == "submenu" then
            hasRightArrow = true
        end
    end

    local leftTextPad = MENU_PADDING_X + (hasLeftIcon and ICON_SPACE or 2)
    local rightTextPad = MENU_PADDING_X + (hasRightArrow and ARROW_SPACE or 2)

    local maxTextWidth = 0
    local currentY = -MENU_PADDING_Y

    for idx, item in ipairs(items) do
        local row = panel._rows[idx]
        if not row then
            row = CreateMenuRow(panel)
            panel._rows[idx] = row
        end
        row._item = item
        row._ownerPanel = panel
        row._hoverBg:Hide()
        row._divLine:Hide()
        row._checkBorder:Hide()
        row._checkInnerBg:Hide()
        row._checkFill:Hide()
        row._label:Hide()
        for _, slice in ipairs(row._arrowParts) do
            slice:Hide()
        end

        local rowHeight = ITEM_HEIGHT
        if item.type == "divider" then
            rowHeight = DIVIDER_HEIGHT
            Theme:SetSolidColor(row._divLine, palette.divider[1], palette.divider[2], palette.divider[3], 0.35)
            row._divLine:Show()
            row:EnableMouse(false)
        elseif item.type == "title" then
            rowHeight = TITLE_HEIGHT
            row:EnableMouse(false)
            row._label:ClearAllPoints()
            row._label:SetPoint("LEFT", row, "LEFT", MENU_PADDING_X + 2, 0)
            row._label:SetPoint("RIGHT", row, "RIGHT", -MENU_PADDING_X, 0)
            Theme:ApplyFont(row._label, palette.accent[1], palette.accent[2], palette.accent[3], 12)
            row._label:SetText(item.text or "")
            row._label:Show()
            local w = row._label:GetStringWidth() or 0
            if w > maxTextWidth then
                maxTextWidth = w
            end
        else
            row:EnableMouse(true)
            row._label:ClearAllPoints()
            row._label:SetPoint("LEFT", row, "LEFT", leftTextPad, 0)
            row._label:SetPoint("RIGHT", row, "RIGHT", -rightTextPad, 0)

            -- Optional per-item accent (e.g. Gold submenu inside Main Menu)
            local itemPalette = item.theme and ResolvePalette(item.theme) or nil
            if itemPalette then
                Theme:ApplyFont(row._label, itemPalette.accent[1], itemPalette.accent[2], itemPalette.accent[3], 12)
            else
                Theme:ApplyFont(row._label, 0.96, 0.96, 0.96, 12)
            end
            row._label:SetText(item.text or "")
            row._label:Show()

            local w = row._label:GetStringWidth() or 0
            if w > maxTextWidth then
                maxTextWidth = w
            end

            if item.type == "checkbox" or item.type == "radio" then
                if item.type == "radio" then
                    row._checkBorder:SetSize(8, 8)
                    row._checkInnerBg:SetSize(6, 6)
                    row._checkFill:SetSize(4, 4)
                else
                    row._checkBorder:SetSize(10, 10)
                    row._checkInnerBg:SetSize(8, 8)
                    row._checkFill:SetSize(6, 6)
                end
                row._checkBorder:Show()
                row._checkInnerBg:Show()
            elseif item.type == "submenu" then
                local arrowColor = itemPalette and itemPalette.accent or palette.accent
                for _, slice in ipairs(row._arrowParts) do
                    Theme:SetSolidColor(slice, arrowColor[1], arrowColor[2], arrowColor[3], 0.92)
                    slice:Show()
                end
            end
        end

        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", panel, "TOPLEFT", 2, currentY)
        row:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -2, currentY)
        row:SetHeight(rowHeight)
        row:Show()

        currentY = currentY - rowHeight
    end

    panel._usedRows = #items
    for idx = #items + 1, #panel._rows do
        panel._rows[idx]:Hide()
    end

    local computedWidth = math.ceil(maxTextWidth + leftTextPad + rightTextPad + 12)
    local panelWidth = math.max(MIN_MENU_WIDTH, math.min(MAX_MENU_WIDTH, computedWidth))
    local panelHeight = (-currentY) + MENU_PADDING_Y
    panel:SetSize(panelWidth, panelHeight)

    panel:ClearAllPoints()
    if level == 1 then
        if isSubmenuOrAnchored and anchorRegion then
            panel:SetPoint("TOPLEFT", anchorRegion, "BOTTOMLEFT", 0, -2)
        else
            local scale = (UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale()) or 1
            local cx, cy = GetCursorPosition()
            cx = (cx or 0) / scale
            cy = (cy or 0) / scale
            panel:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", cx + 2, cy - 2)
        end
    else
        local uiRight = (UIParent and UIParent.GetRight and UIParent:GetRight()) or 1200
        local anchorRight = (anchorRegion and anchorRegion.GetRight and anchorRegion:GetRight()) or 0
        if (anchorRight + panelWidth + 6) > uiRight then
            panel:SetPoint("TOPRIGHT", anchorRegion, "TOPLEFT", -3, MENU_PADDING_Y)
        else
            panel:SetPoint("TOPLEFT", anchorRegion, "TOPRIGHT", 3, MENU_PADDING_Y)
        end
    end

    panel:Show()
    RefreshPanelStates(panel)
end

function Menu:Open(anchorRegion, items, anchorToRegion, themeSpec)
    if type(items) ~= "table" or #items == 0 then
        return
    end

    local catcher = EnsureClickCatcher()
    catcher:Show()

    self:_ShowLevel(1, items, anchorRegion, anchorToRegion, themeSpec)
end
