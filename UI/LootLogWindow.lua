local _, ns = ...

local Theme = ns.Theme
local Format = ns.Format

local LootLogWindow = {
    frame = nil,
    scrollOffset = 0,
}
ns.LootLogWindow = LootLogWindow

local WINDOW_WIDTH = 330
local VISIBLE_ROWS = 10
local ROW_HEIGHT = 18
local HEADER_H = 26
local FOOTER_H = 26
local WINDOW_HEIGHT = HEADER_H + (VISIBLE_ROWS * ROW_HEIGHT) + FOOTER_H + 16

local function GetSourceBadge(src)
    local L = ns.L
    if src == "tsm" then
        return "|cff88ccff[" .. L["GOLD_SOURCE_SHORT_TSM"] .. "]|r"
    elseif src == "auctionator" then
        return "|cff88ccff[" .. L["GOLD_SOURCE_SHORT_ATR"] .. "]|r"
    elseif src == "auctioneer" then
        return "|cff88ccff[" .. L["GOLD_SOURCE_SHORT_AUC"] .. "]|r"
    end
    return "|cffaaaaaa[" .. L["GOLD_SOURCE_SHORT_VENDOR"] .. "]|r"
end

local function EnsureFrame()
    if LootLogWindow.frame then
        return LootLogWindow.frame
    end

    local goldPal = Theme:GetModulePalette("gold")
    local frame = CreateFrame("Frame", "BananaFarmLootLogFrame", UIParent)
    frame:SetSize(WINDOW_WIDTH, WINDOW_HEIGHT)
    frame:SetPoint("CENTER", UIParent, "CENTER", 260, 40)
    frame:SetFrameStrata("MEDIUM")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:EnableMouseWheel(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:Hide()
    Theme:ApplyCardStyle(frame, 0.88, 0.35, goldPal.accent, goldPal.cardBg)

    frame:SetScript("OnDragStart", function(self)
        self:StartMoving()
    end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
    end)

    -- Header bar
    local title = frame:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(title, goldPal.accent[1], goldPal.accent[2], goldPal.accent[3])
    Theme:SetSingleLine(title)
    title:SetPoint("LEFT", frame, "TOPLEFT", Theme.PADDING_X, -math.floor(HEADER_H / 2))
    title:SetJustifyH("LEFT")
    frame.titleText = title

    local closeBtn = CreateFrame("Button", nil, frame)
    closeBtn:SetSize(18, 18)
    closeBtn:SetPoint("RIGHT", frame, "TOPRIGHT", -6, -math.floor(HEADER_H / 2))
    local closeHover = Theme:CreateSolidTexture(closeBtn, "BACKGROUND", 1, 0.35, 0.35, 0.25)
    closeHover:SetAllPoints(closeBtn)
    closeHover:Hide()
    local closeTxt = closeBtn:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(closeTxt, 0.95, 0.55, 0.55, 13)
    closeTxt:SetPoint("CENTER", closeBtn, "CENTER", 0, 0)
    closeTxt:SetText("X")
    closeBtn:SetScript("OnEnter", function()
        closeHover:Show()
        closeTxt:SetTextColor(1, 0.85, 0.85)
    end)
    closeBtn:SetScript("OnLeave", function()
        closeHover:Hide()
        closeTxt:SetTextColor(0.95, 0.55, 0.55)
    end)
    closeBtn:SetScript("OnClick", function()
        frame:Hide()
    end)

    title:SetPoint("RIGHT", closeBtn, "LEFT", -6, 0)

    local topDiv = Theme:CreateSolidTexture(
        frame,
        "ARTWORK",
        goldPal.divider[1],
        goldPal.divider[2],
        goldPal.divider[3],
        goldPal.divider[4]
    )
    topDiv:SetHeight(1)
    topDiv:SetPoint("TOPLEFT", frame, "TOPLEFT", Theme.PADDING_X, -HEADER_H)
    topDiv:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -Theme.PADDING_X, -HEADER_H)

    -- Empty state message
    local muted = Theme.COLORS.MUTED_GRAY
    local emptyText = frame:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(emptyText, muted[1], muted[2], muted[3])
    emptyText:SetPoint("CENTER", frame, "CENTER", 0, 4)
    emptyText:SetJustifyH("CENTER")
    frame.emptyText = emptyText

    -- Fixed pool of scrollable item rows
    frame.rows = {}
    for i = 1, VISIBLE_ROWS do
        local rowBtn = CreateFrame("Button", nil, frame)
        rowBtn:SetHeight(ROW_HEIGHT)
        local yOff = -HEADER_H - 6 - ((i - 1) * ROW_HEIGHT)
        rowBtn:SetPoint("TOPLEFT", frame, "TOPLEFT", Theme.PADDING_X, yOff)
        rowBtn:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -Theme.PADDING_X, yOff)

        local hover = Theme:CreateSolidTexture(rowBtn, "BACKGROUND", goldPal.accent[1], goldPal.accent[2], goldPal.accent[3], 0.14)
        hover:SetAllPoints(rowBtn)
        hover:Hide()

        local valText = rowBtn:CreateFontString(nil, "OVERLAY")
        Theme:ApplyFont(valText, 1, 1, 1, 12)
        Theme:SetSingleLine(valText)
        valText:SetPoint("RIGHT", rowBtn, "RIGHT", -2, 0)
        valText:SetJustifyH("RIGHT")

        local itemText = rowBtn:CreateFontString(nil, "OVERLAY")
        Theme:ApplyFont(itemText, 1, 1, 1, 12)
        Theme:SetSingleLine(itemText)
        itemText:SetPoint("LEFT", rowBtn, "LEFT", 2, 0)
        itemText:SetPoint("RIGHT", valText, "LEFT", -8, 0)
        itemText:SetJustifyH("LEFT")

        rowBtn.itemText = itemText
        rowBtn.valText = valText
        rowBtn.entry = nil

        rowBtn:SetScript("OnEnter", function(self)
            hover:Show()
            if self.entry and self.entry.itemLink and GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                if GameTooltip.SetHyperlink then
                    GameTooltip:SetHyperlink(self.entry.itemLink)
                end
                GameTooltip:Show()
            end
        end)
        rowBtn:SetScript("OnLeave", function()
            hover:Hide()
            if GameTooltip then
                GameTooltip:Hide()
            end
        end)

        rowBtn:Hide()
        frame.rows[i] = rowBtn
    end

    -- Footer divider + summary + clear button
    local botDiv = Theme:CreateSolidTexture(
        frame,
        "ARTWORK",
        goldPal.divider[1],
        goldPal.divider[2],
        goldPal.divider[3],
        goldPal.divider[4]
    )
    botDiv:SetHeight(1)
    botDiv:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", Theme.PADDING_X, FOOTER_H)
    botDiv:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -Theme.PADDING_X, FOOTER_H)

    local countText = frame:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(countText, muted[1], muted[2], muted[3], 12)
    Theme:SetSingleLine(countText)
    countText:SetPoint("LEFT", frame, "BOTTOMLEFT", Theme.PADDING_X, math.floor(FOOTER_H / 2))
    countText:SetJustifyH("LEFT")
    frame.countText = countText

    local clearBtn = CreateFrame("Button", nil, frame)
    clearBtn:SetSize(46, 18)
    clearBtn:SetPoint("RIGHT", frame, "BOTTOMRIGHT", -Theme.PADDING_X, math.floor(FOOTER_H / 2))
    local clearBg = Theme:CreateSolidTexture(clearBtn, "BACKGROUND", goldPal.accent[1], goldPal.accent[2], goldPal.accent[3], 0.16)
    clearBg:SetAllPoints(clearBtn)
    local clearTxt = clearBtn:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(clearTxt, goldPal.accent[1], goldPal.accent[2], goldPal.accent[3], 11)
    clearTxt:SetPoint("CENTER", clearBtn, "CENTER", 0, 0)
    clearBtn.label = clearTxt
    clearBtn:SetScript("OnEnter", function()
        Theme:SetSolidColor(clearBg, goldPal.accent[1], goldPal.accent[2], goldPal.accent[3], 0.30)
    end)
    clearBtn:SetScript("OnLeave", function()
        Theme:SetSolidColor(clearBg, goldPal.accent[1], goldPal.accent[2], goldPal.accent[3], 0.16)
    end)
    clearBtn:SetScript("OnClick", function()
        local goldMod = ns:GetModule("gold")
        if goldMod and goldMod.ClearLootLog then
            goldMod:ClearLootLog()
        end
    end)
    frame.clearBtn = clearBtn

    local totalText = frame:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(totalText, 1, 1, 1, 12)
    Theme:SetSingleLine(totalText)
    totalText:SetPoint("RIGHT", clearBtn, "LEFT", -8, 0)
    totalText:SetPoint("LEFT", countText, "RIGHT", 8, 0)
    totalText:SetJustifyH("RIGHT")
    frame.totalText = totalText

    frame:SetScript("OnMouseWheel", function(_, delta)
        local goldMod = ns:GetModule("gold")
        local log = (goldMod and goldMod.GetLootLog) and goldMod:GetLootLog() or {}
        local maxOffset = math.max(0, #log - VISIBLE_ROWS)
        if delta > 0 then
            LootLogWindow.scrollOffset = math.max(0, LootLogWindow.scrollOffset - 1)
        else
            LootLogWindow.scrollOffset = math.min(maxOffset, LootLogWindow.scrollOffset + 1)
        end
        LootLogWindow:Refresh()
    end)

    LootLogWindow.frame = frame
    return frame
end

function LootLogWindow:Refresh()
    local frame = self.frame
    if not frame then
        return
    end

    local L = ns.L
    frame.titleText:SetText(L["LOOT_LOG_TITLE"])
    frame.emptyText:SetText(L["LOOT_LOG_EMPTY"])
    frame.clearBtn.label:SetText(L["LOOT_LOG_CLEAR"])

    local goldMod = ns:GetModule("gold")
    local log = (goldMod and goldMod.GetLootLog) and goldMod:GetLootLog() or {}
    local totalCopper = (goldMod and goldMod.lootedItemsValue) or 0

    local count = #log
    local maxOffset = math.max(0, count - VISIBLE_ROWS)
    if self.scrollOffset > maxOffset then
        self.scrollOffset = maxOffset
    end

    if count == 0 then
        frame.emptyText:Show()
        frame.countText:SetText(string.format(L["LOOT_LOG_ITEMS_COUNT_FMT"], 0))
    else
        frame.emptyText:Hide()
        if count > VISIBLE_ROWS then
            frame.countText:SetText(string.format(
                "%d-%d / %d",
                self.scrollOffset + 1,
                math.min(count, self.scrollOffset + VISIBLE_ROWS),
                count
            ))
        else
            frame.countText:SetText(string.format(L["LOOT_LOG_ITEMS_COUNT_FMT"], count))
        end
    end

    frame.totalText:SetText(string.format(L["LOOT_LOG_TOTAL_FMT"], Format.Money(totalCopper)))

    for i = 1, VISIBLE_ROWS do
        local rowBtn = frame.rows[i]
        local entry = log[self.scrollOffset + i]
        if entry then
            rowBtn.entry = entry
            local qtySuffix = (entry.count and entry.count > 1) and (" x" .. tostring(entry.count)) or ""
            rowBtn.itemText:SetText((entry.itemLink or "?") .. qtySuffix)
            rowBtn.valText:SetText(Format.Money(entry.totalValue or 0) .. " " .. GetSourceBadge(entry.source))
            rowBtn:Show()
        else
            rowBtn.entry = nil
            rowBtn:Hide()
        end
    end
end

function LootLogWindow:Open()
    local frame = EnsureFrame()
    self:Refresh()
    frame:Show()
end

function LootLogWindow:Close()
    if self.frame then
        self.frame:Hide()
    end
end

function LootLogWindow:Toggle()
    local frame = EnsureFrame()
    if frame:IsShown() then
        frame:Hide()
    else
        self:Refresh()
        frame:Show()
    end
end
