local _, ns = ...

local Theme = ns.Theme

local Toast = {}
ns.Toast = Toast

local HOLD_SECONDS = 8
local FADE_SECONDS = 2
local TOAST_WIDTH = 290

local toastFrame = nil
local toastElapsed = 0

local function EnsureToastFrame()
    if toastFrame then
        return toastFrame
    end

    local frame = CreateFrame("Frame", "BananaFarmToastFrame", UIParent)
    frame:SetSize(TOAST_WIDTH, 110)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
    frame:SetFrameStrata("HIGH")
    frame:EnableMouse(true)
    frame:Hide()
    Theme:ApplyCardStyle(frame, 0.80, 0.28)

    local green = Theme.COLORS.ACCENT_GREEN
    local divGreen = Theme.COLORS.DIVIDER_GREEN

    local title = frame:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(title, green[1], green[2], green[3])
    title:SetPoint("TOPLEFT", frame, "TOPLEFT", Theme.PADDING_X, -Theme.PADDING_Y)
    title:SetJustifyH("LEFT")
    frame.titleText = title

    local brand = frame:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(brand, green[1], green[2], green[3])
    brand:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -Theme.PADDING_X, -Theme.PADDING_Y)
    brand:SetJustifyH("RIGHT")
    frame.brandText = brand

    local divider = Theme:CreateSolidTexture(frame, "ARTWORK", divGreen[1], divGreen[2], divGreen[3], 0.45)
    divider:SetHeight(1)
    divider:SetPoint("TOPLEFT", frame, "TOPLEFT", Theme.PADDING_X, -Theme.PADDING_Y - Theme.ROW_HEIGHT - 1)
    divider:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -Theme.PADDING_X, -Theme.PADDING_Y - Theme.ROW_HEIGHT - 1)

    frame.rows = {}

    frame:SetScript("OnMouseUp", function(self)
        self:Hide()
    end)

    frame:SetScript("OnUpdate", function(self, elapsed)
        toastElapsed = toastElapsed + elapsed
        if toastElapsed <= HOLD_SECONDS then
            self:SetAlpha(1)
            return
        end
        local fadeProgress = (toastElapsed - HOLD_SECONDS) / FADE_SECONDS
        if fadeProgress >= 1 then
            self:SetAlpha(0)
            self:Hide()
        else
            self:SetAlpha(1 - fadeProgress)
        end
    end)

    toastFrame = frame
    return frame
end

local function GetOrCreateToastRow(frame, index)
    if not frame.rows[index] then
        local yOffset = -Theme.PADDING_Y - Theme.ROW_HEIGHT - Theme.DIVIDER_GAP - 2 - ((index - 1) * Theme.ROW_HEIGHT)

        local label = frame:CreateFontString(nil, "OVERLAY")
        Theme:ApplyFont(label, 1, 1, 1)
        label:SetPoint("TOPLEFT", frame, "TOPLEFT", Theme.PADDING_X, yOffset)
        label:SetJustifyH("LEFT")

        local value = frame:CreateFontString(nil, "OVERLAY")
        Theme:ApplyFont(value, 1, 1, 1)
        value:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -Theme.PADDING_X, yOffset)
        value:SetJustifyH("RIGHT")

        label:SetPoint("RIGHT", value, "LEFT", -8, 0)
        label:SetWordWrap(false)

        frame.rows[index] = {
            label = label,
            value = value,
        }
    end
    return frame.rows[index]
end

function Toast:Show(data)
    if type(data) ~= "table" then
        return
    end

    local frame = EnsureToastFrame()
    frame.titleText:SetText(data.title or "")
    frame.brandText:SetText(data.brand or ns.L["XP_TOAST_BRAND"])

    local rowList = data.rows or {}
    for i, rowData in ipairs(rowList) do
        local row = GetOrCreateToastRow(frame, i)
        row.label:SetText(rowData.label or "")
        row.value:SetText(rowData.value or "-")
        local c = rowData.color
        row.value:SetTextColor(c and c[1] or 1, c and c[2] or 1, c and c[3] or 1)
        row.label:Show()
        row.value:Show()
    end

    for i = #rowList + 1, #frame.rows do
        frame.rows[i].label:Hide()
        frame.rows[i].value:Hide()
    end

    local totalHeight = (Theme.PADDING_Y * 2) + (Theme.ROW_HEIGHT * (#rowList + 1)) + Theme.DIVIDER_GAP + 6
    frame:SetSize(TOAST_WIDTH, totalHeight)

    toastElapsed = 0
    frame:SetAlpha(1)
    frame:Show()
end

-- =============================================================================
-- Valuable Loot Drop Toast
-- =============================================================================

local LOOT_HOLD_SECONDS = 6
local LOOT_FADE_SECONDS = 1.8
local LOOT_TOAST_WIDTH = 300
local LOOT_TOAST_HEIGHT = 54

local QUALITY_COLORS = {
    [0] = { 0.62, 0.62, 0.62 },
    [1] = { 1.00, 1.00, 1.00 },
    [2] = { 0.12, 1.00, 0.00 },
    [3] = { 0.00, 0.52, 1.00 },
    [4] = { 0.68, 0.28, 0.96 },
    [5] = { 1.00, 0.50, 0.00 },
}

local lootToastFrame = nil
local lootToastElapsed = 0
local lootToastHovered = false
local lootToastDragging = false

local function ApplyLootToastPosition(frame)
    if not frame or not ns.DB or not ns.DB.GetLootAlertConfig then
        return
    end
    local cfg = ns.DB:GetLootAlertConfig()
    frame:ClearAllPoints()
    frame:SetPoint(cfg.point or "TOP", UIParent, cfg.relativePoint or "TOP", cfg.xOfs or 0, cfg.yOfs or -110)
end

local function PlayLootAlertSound()
    if type(PlaySound) ~= "function" then
        return
    end
    local soundId = (SOUNDKIT and (SOUNDKIT.UI_EPICLOOT_TOAST or SOUNDKIT.IG_QUEST_LIST_COMPLETE or SOUNDKIT.MAP_PING)) or 8959
    pcall(PlaySound, soundId, "Master")
end

local function EnsureLootToastFrame()
    if lootToastFrame then
        return lootToastFrame
    end

    local pal = Theme:GetModulePalette("gold")
    local frame = CreateFrame("Frame", "BananaFarmLootToastFrame", UIParent)
    frame:SetSize(LOOT_TOAST_WIDTH, LOOT_TOAST_HEIGHT)
    ApplyLootToastPosition(frame)
    frame:SetFrameStrata("HIGH")
    frame:SetToplevel(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:Hide()
    Theme:ApplyCardStyle(frame, 0.92, 0.65, pal.accent, pal.cardBg)

    local iconFrame = CreateFrame("Frame", nil, frame)
    iconFrame:SetSize(36, 36)
    iconFrame:SetPoint("LEFT", frame, "LEFT", 9, 0)
    Theme:ApplyCardStyle(iconFrame, 0.95, 0.70, pal.accent, { 0.05, 0.05, 0.05 })
    frame.iconFrame = iconFrame

    local icon = iconFrame:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", iconFrame, "TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", iconFrame, "BOTTOMRIGHT", -1, 1)
    icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    frame.icon = icon

    local textLeft = 9 + 36 + 9
    local headerText = frame:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(headerText, 1.00, 0.84, 0.30, 10)
    Theme:SetSingleLine(headerText)
    headerText:SetPoint("TOPLEFT", frame, "TOPLEFT", textLeft, -7)
    headerText:SetJustifyH("LEFT")
    frame.headerText = headerText

    local sourceText = frame:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(sourceText, 0.72, 0.82, 0.95, 9)
    Theme:SetSingleLine(sourceText)
    sourceText:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -9, -7)
    sourceText:SetPoint("LEFT", headerText, "RIGHT", 6, 0)
    sourceText:SetJustifyH("RIGHT")
    frame.sourceText = sourceText

    local itemText = frame:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(itemText, 1.00, 1.00, 1.00, 12)
    Theme:SetSingleLine(itemText)
    itemText:SetPoint("TOPLEFT", frame, "TOPLEFT", textLeft, -21)
    itemText:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -9, -21)
    itemText:SetJustifyH("LEFT")
    frame.itemText = itemText

    local valueText = frame:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(valueText, 1.00, 0.88, 0.42, 11)
    Theme:SetSingleLine(valueText)
    valueText:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", textLeft, 7)
    valueText:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -9, 7)
    valueText:SetJustifyH("LEFT")
    frame.valueText = valueText

    frame:SetScript("OnDragStart", function(self)
        lootToastDragging = true
        self:StartMoving()
    end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        lootToastDragging = false
        local point, _, relativePoint, xOfs, yOfs = self:GetPoint()
        if point and ns.DB and ns.DB.SaveLootAlertPosition then
            ns.DB:SaveLootAlertPosition(point, relativePoint, xOfs, yOfs)
        end
    end)
    frame:SetScript("OnMouseUp", function(self, btn)
        if btn == "RightButton" or (btn == "LeftButton" and not lootToastDragging) then
            self:Hide()
        end
    end)
    frame:SetScript("OnEnter", function(self)
        lootToastHovered = true
        lootToastElapsed = 0
        self:SetAlpha(1)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            if self.itemLink then
                pcall(GameTooltip.SetHyperlink, GameTooltip, self.itemLink)
            else
                GameTooltip:SetText(self.itemName or (ns.L["LOOT_ALERT_TITLE"] or "Valuable Loot!"), 1, 0.84, 0.30)
            end
            GameTooltip:AddLine(ns.L["LOOT_ALERT_DRAG_HINT"] or "Drag to move · Click to dismiss", 0.58, 0.62, 0.68)
            GameTooltip:Show()
        end
    end)
    frame:SetScript("OnLeave", function()
        lootToastHovered = false
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    frame:SetScript("OnUpdate", function(self, elapsed)
        if lootToastHovered or lootToastDragging then
            lootToastElapsed = 0
            self:SetAlpha(1)
            return
        end
        lootToastElapsed = lootToastElapsed + elapsed
        if lootToastElapsed <= LOOT_HOLD_SECONDS then
            self:SetAlpha(1)
            return
        end
        local fadeProgress = (lootToastElapsed - LOOT_HOLD_SECONDS) / LOOT_FADE_SECONDS
        if fadeProgress >= 1 then
            self:SetAlpha(0)
            self:Hide()
        else
            self:SetAlpha(1 - fadeProgress)
        end
    end)

    lootToastFrame = frame
    return frame
end

function Toast:ShowLoot(data)
    if type(data) ~= "table" then
        return
    end

    local frame = EnsureLootToastFrame()
    ApplyLootToastPosition(frame)

    local pal = Theme:GetModulePalette("gold")
    local quality = tonumber(data.quality) or 1
    local qColor = QUALITY_COLORS[quality] or QUALITY_COLORS[1]
    local borderColor = (quality >= 2 and qColor) or pal.accent

    Theme:ApplyCardStyle(frame, 0.92, 0.70, borderColor, pal.cardBg)
    Theme:ApplyCardStyle(frame.iconFrame, 0.95, 0.75, borderColor, { 0.05, 0.05, 0.05 })

    frame.icon:SetTexture(data.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
    frame.headerText:SetText(ns.L["LOOT_ALERT_TITLE"] or "Valuable Loot!")

    local srcLabel = ""
    if data.source and ns.Price and ns.Price.GetActiveSourceShortName then
        srcLabel = ns.Price:GetActiveSourceShortName(data.source) or ""
    end
    frame.sourceText:SetText(srcLabel)

    local qty = tonumber(data.qty) or 1
    local nameStr = data.name or "Item"
    if qty > 1 then
        nameStr = string.format("%s x%d", nameStr, qty)
    end
    frame.itemText:SetText(nameStr)
    frame.itemText:SetTextColor(qColor[1], qColor[2], qColor[3])

    local totalCopper = tonumber(data.totalCopper) or 0
    if totalCopper > 0 and ns.Format and ns.Format.Money then
        frame.valueText:SetText(ns.Format.Money(totalCopper))
        frame.valueText:SetTextColor(1.00, 0.86, 0.35)
    else
        frame.valueText:SetText(ns.L["LOOT_ALERT_NO_PRICE"] or "High Quality Drop")
        frame.valueText:SetTextColor(qColor[1], qColor[2], qColor[3])
    end

    frame.itemLink = data.itemLink
    frame.itemName = data.name

    lootToastElapsed = 0
    lootToastHovered = false
    lootToastDragging = false
    frame:SetAlpha(1)
    frame:Show()

    local cfg = ns.DB and ns.DB.GetLootAlertConfig and ns.DB:GetLootAlertConfig()
    if cfg and cfg.sound and not data.silent then
        PlayLootAlertSound()
    end
end

function Toast:EvaluateLootDrop(itemLink, qty, totalCopper, source, itemName, quality, icon)
    if not ns.DB or not ns.DB.GetLootAlertConfig then
        return
    end
    local cfg = ns.DB:GetLootAlertConfig()
    if not cfg.enabled then
        return
    end

    local minCopper = (tonumber(cfg.minGold) or 0) * 10000
    local minQuality = tonumber(cfg.minQuality) or 0
    local val = tonumber(totalCopper) or 0
    local qual = tonumber(quality) or 1

    local passValue = (minCopper > 0) and (val >= minCopper)
    local passQuality = (minQuality > 0) and (qual >= minQuality)
    if not passValue and not passQuality then
        return
    end

    self:ShowLoot({
        itemLink = itemLink,
        name = itemName,
        qty = qty,
        totalCopper = val,
        source = source,
        quality = qual,
        icon = icon,
    })
end

function Toast:TestLoot()
    self:ShowLoot({
        itemLink = nil,
        name = "Teebu's Blazing Longsword",
        qty = 1,
        totalCopper = 2450000,
        source = "tsm",
        quality = 4,
        icon = "Interface\\Icons\\INV_Sword_22",
    })
end

function Toast:ResetLootPosition()
    if ns.DB and ns.DB.ResetLootAlertPosition then
        ns.DB:ResetLootAlertPosition()
    end
    if lootToastFrame then
        ApplyLootToastPosition(lootToastFrame)
    end
end
