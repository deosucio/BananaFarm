local _, ns = ...

local Theme = ns.Theme
local Format = ns.Format

local HubPages = {
    overviewAHDays = 0,     -- 0 = All Time | 30 | 7 | 1
    econSubTab = "balance", -- "balance" | "transactions" | "characters"
    econDays = 7,           -- 1 | 7 | 30 | 0
    econChar = "ALL",
    econGroupBy = "category", -- "category" | "zone" | "character"
    econCategory = "ALL",
    econSearch = "",
    econScroll = 0,

    lootChar = "ALL",
    lootMinQuality = 0,
    lootOnlyOverrides = false,
    lootSearch = "",
    lootSortBy = "count",
    lootSortAsc = false,
    lootScroll = 0,
}
ns.HubPages = HubPages

local CUSTOM_PRICE_POPUP = "BANANAFARM_SET_CUSTOM_ITEM_PRICE"

local QUALITY_COLORS = {
    [0] = { 0.62, 0.62, 0.62 },
    [1] = { 1.00, 1.00, 1.00 },
    [2] = { 0.12, 1.00, 0.00 },
    [3] = { 0.00, 0.52, 1.00 },
    [4] = { 0.68, 0.28, 0.96 },
    [5] = { 1.00, 0.50, 0.00 },
}

local function CreateFlatBtn(parent, width, height, color, onClick)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(width, height)
    btn:RegisterForClicks("LeftButtonUp")
    local c = color or Theme.COLORS.HEADER_BLUE

    local bg = Theme:CreateSolidTexture(btn, "BACKGROUND", c[1], c[2], c[3], 0.14)
    bg:SetAllPoints(btn)
    local hover = Theme:CreateSolidTexture(btn, "HIGHLIGHT", c[1], c[2], c[3], 0.22)
    hover:SetAllPoints(btn)
    local top = Theme:CreateSolidTexture(btn, "BORDER", c[1], c[2], c[3], 0.45)
    top:SetHeight(1)
    top:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)
    top:SetPoint("TOPRIGHT", btn, "TOPRIGHT", 0, 0)
    local bot = Theme:CreateSolidTexture(btn, "BORDER", c[1], c[2], c[3], 0.45)
    bot:SetHeight(1)
    bot:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 0, 0)
    bot:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 0, 0)

    local lbl = btn:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(lbl, c[1], c[2], c[3], 11)
    Theme:SetSingleLine(lbl)
    lbl:SetPoint("CENTER", btn, "CENTER", 0, 0)

    btn._bg = bg
    btn._top = top
    btn._bot = bot
    btn._color = c
    btn.label = lbl

    btn:SetScript("OnClick", function(self)
        if onClick then
            onClick(self)
        end
    end)
    return btn
end

local function SetFlatSelected(btn, selected)
    if not btn or not btn._color then
        return
    end
    local c = btn._color
    if selected then
        Theme:SetSolidColor(btn._bg, c[1], c[2], c[3], 0.30)
        Theme:SetSolidColor(btn._top, c[1], c[2], c[3], 0.90)
        Theme:SetSolidColor(btn._bot, c[1], c[2], c[3], 0.90)
        btn.label:SetTextColor(1, 1, 1)
    else
        Theme:SetSolidColor(btn._bg, c[1], c[2], c[3], 0.10)
        Theme:SetSolidColor(btn._top, c[1], c[2], c[3], 0.35)
        Theme:SetSolidColor(btn._bot, c[1], c[2], c[3], 0.35)
        btn.label:SetTextColor(c[1], c[2], c[3])
    end
end

local function FormatSignedMoney(copper)
    copper = tonumber(copper) or 0
    if copper > 0 then
        return "|cff55ee77+" .. Format.Money(copper) .. "|r"
    elseif copper < 0 then
        return "|cffff6b6b-" .. Format.Money(-copper) .. "|r"
    end
    return "|cff99a3ad" .. Format.Money(0) .. "|r"
end

local function FormatRelativeTime(ts)
    if not ts or ts <= 0 then
        return "--"
    end
    local now = (type(time) == "function" and time()) or 0
    local diff = math.max(0, now - ts)
    local L = ns.L
    if diff < 60 then
        return L["LOOT_LEDGER_JUST_NOW"] or "just now"
    elseif diff < 3600 then
        return string.format(L["LOOT_LEDGER_MIN_AGO_FMT"] or "%dm ago", math.floor(diff / 60))
    elseif diff < 86400 then
        return string.format(L["LOOT_LEDGER_HR_AGO_FMT"] or "%dh ago", math.floor(diff / 3600))
    end
    return string.format(L["LOOT_LEDGER_DAY_AGO_FMT"] or "%dd ago", math.floor(diff / 86400))
end

local function FormatTxTimestamp(ts)
    if not ts or ts <= 0 or type(date) ~= "function" then
        return "--"
    end
    return date("%m-%d %H:%M", ts)
end

local function EnsureCustomPricePopup()
    if not StaticPopupDialogs or StaticPopupDialogs[CUSTOM_PRICE_POPUP] then
        return
    end
    StaticPopupDialogs[CUSTOM_PRICE_POPUP] = {
        text = "",
        button1 = OKAY or "OK",
        button2 = CANCEL or "Cancel",
        hasEditBox = true,
        maxLetters = 12,
        OnShow = function(self, data)
            local eb = self.editBox or self.EditBox
            if eb then
                local curCopper = (data and data.curCopper) or 0
                if curCopper > 0 then
                    eb:SetText(string.format("%.2f", curCopper / 10000))
                else
                    eb:SetText("")
                end
                eb:SetFocus()
                eb:HighlightText()
            end
        end,
        OnAccept = function(self, data)
            local eb = self.editBox or self.EditBox
            local txt = (eb and eb:GetText() or ""):gsub(",", ".")
            local goldVal = tonumber(txt)
            if data and data.itemID and goldVal and goldVal >= 0 and ns.LootLedger then
                ns.LootLedger:SetItemOverride(data.itemID, "custom", math.floor(goldVal * 10000 + 0.5))
                if ns.ProgressWindow and ns.ProgressWindow:IsShown() then
                    ns.ProgressWindow:Refresh()
                end
            end
        end,
        EditBoxOnEnterPressed = function(self)
            local parent = self:GetParent()
            local data = parent and parent.data
            local txt = (self:GetText() or ""):gsub(",", ".")
            local goldVal = tonumber(txt)
            if data and data.itemID and goldVal and goldVal >= 0 and ns.LootLedger then
                ns.LootLedger:SetItemOverride(data.itemID, "custom", math.floor(goldVal * 10000 + 0.5))
                if ns.ProgressWindow and ns.ProgressWindow:IsShown() then
                    ns.ProgressWindow:Refresh()
                end
            end
            if parent then
                parent:Hide()
            end
        end,
        EditBoxOnEscapePressed = function(self)
            local parent = self:GetParent()
            if parent then
                parent:Hide()
            end
        end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        preferredIndex = 3,
    }
end

local function OpenLootItemMenu(anchor, itemData)
    if not ns.Menu or not itemData or not itemData.itemID or not ns.LootLedger then
        return
    end
    local L = ns.L
    local pal = Theme:GetModulePalette("gold")
    local itemID = itemData.itemID
    local curOv = itemData.override

    local items = {
        { type = "title", text = itemData.name or ("Item #" .. tostring(itemID)) },
        {
            type = "button",
            text = L["HUB_LOOT_MENU_SET_CUSTOM"] or "Set Custom Price (in Gold)...",
            func = function()
                EnsureCustomPricePopup()
                if StaticPopupDialogs and StaticPopupDialogs[CUSTOM_PRICE_POPUP] then
                    StaticPopupDialogs[CUSTOM_PRICE_POPUP].text = string.format(
                        L["HUB_LOOT_CUSTOM_PRICE_PROMPT_FMT"] or "Enter custom unit price in Gold for %s (e.g. 2.5):",
                        itemData.name or ""
                    )
                end
                if StaticPopup_Show then
                    StaticPopup_Show(CUSTOM_PRICE_POPUP, nil, nil, {
                        itemID = itemID,
                        curCopper = (curOv and curOv.mode == "custom" and curOv.copper) or itemData.ahUnit or itemData.vendorUnit or 0,
                    })
                end
            end,
        },
        {
            type = "radio",
            text = L["HUB_LOOT_MENU_VENDOR_ONLY"] or "Use Vendor Price Only (Exclude AH)",
            isChecked = function() return curOv and curOv.mode == "vendor_only" end,
            func = function()
                ns.LootLedger:SetItemOverride(itemID, "vendor_only", 0)
                if ns.ProgressWindow then ns.ProgressWindow:Refresh() end
            end,
        },
        {
            type = "radio",
            text = L["HUB_LOOT_MENU_IGNORE"] or "Ignore Item (Value = 0c)",
            isChecked = function() return curOv and curOv.mode == "ignore" end,
            func = function()
                ns.LootLedger:SetItemOverride(itemID, "ignore", 0)
                if ns.ProgressWindow then ns.ProgressWindow:Refresh() end
            end,
        },
    }

    if curOv then
        table.insert(items, { type = "divider" })
        table.insert(items, {
            type = "button",
            text = L["HUB_LOOT_MENU_CLEAR_OVERRIDE"] or "Clear Override (Auto Price)",
            func = function()
                ns.LootLedger:ClearItemOverride(itemID)
                if ns.ProgressWindow then ns.ProgressWindow:Refresh() end
            end,
        })
    end

    ns.Menu:Open(anchor, items, true, pal)
end

-- =============================================================================
-- 1. OVERVIEW / DASHBOARD PAGE
-- =============================================================================

local function CreateFilterPill(parent, width, height, onClick, tooltipGetter)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(width, height)
    btn:RegisterForClicks("LeftButtonUp")
    local borderCol = { 0.48, 0.56, 0.68 }
    Theme:ApplyCardStyle(btn, 0.85, 0.42, borderCol, { 0.055, 0.068, 0.09 })
    local hover = Theme:CreateSolidTexture(btn, "HIGHLIGHT", 0.65, 0.78, 0.95, 0.14)
    hover:SetAllPoints(btn)

    local lbl = btn:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(lbl, 0.88, 0.92, 0.98, 10)
    Theme:SetSingleLine(lbl)
    lbl:SetPoint("LEFT", btn, "LEFT", 7, 0)
    lbl:SetPoint("RIGHT", btn, "RIGHT", -14, 0)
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
    if tooltipGetter then
        btn:SetScript("OnEnter", function(self)
            if GameTooltip then
                local tip = type(tooltipGetter) == "function" and tooltipGetter() or tooltipGetter
                if tip and tip ~= "" then
                    GameTooltip:SetOwner(self, "ANCHOR_TOP")
                    GameTooltip:SetText(tip, 0.92, 0.95, 1.00, 1, true)
                    GameTooltip:Show()
                end
            end
        end)
        btn:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)
    end
    return btn
end

local function OpenCharacterFilterMenu(anchor, currentCharKey, onSelect)
    if not ns.Menu then return end
    local pal = Theme:GetModulePalette("blue")
    local items = {
        {
            type = "radio",
            text = ns.L["HUB_CHAR_ALL"] or "All Characters",
            isChecked = function() return currentCharKey == "ALL" end,
            func = function() onSelect("ALL") end,
        },
    }
    local chars = (ns.Ledger and ns.Ledger:GetCharacters()) or {}
    if #chars > 0 then
        table.insert(items, { type = "divider" })
        for _, c in ipairs(chars) do
            local ck = c.charKey
            local label = c.name or ck
            table.insert(items, {
                type = "radio",
                text = label,
                isChecked = function() return currentCharKey == ck end,
                func = function() onSelect(ck) end,
            })
        end
    end
    ns.Menu:Open(anchor, items, true, pal)
end

local function CreateCardBox(parent, width, height, accentColor, bgColor)
    local box = CreateFrame("Frame", nil, parent)
    if width then
        box:SetWidth(width)
    end
    if height then
        box:SetHeight(height)
    end
    Theme:ApplyCardStyle(box, 0.72, 0.34, accentColor or Theme.COLORS.HEADER_BLUE, bgColor or { 0.04, 0.055, 0.08 })
    return box
end

function HubPages:BuildOverviewPage(parent)
    local page = CreateFrame("Frame", nil, parent)
    page:SetAllPoints(parent)

    local goldPal = Theme:GetModulePalette("gold")
    local bluePal = Theme:GetModulePalette("blue")
    local xpPal = Theme:GetModulePalette("xp")

    -- Top Hero Banner (Current Gold, Trends, Gold Goal Progress Bar)
    local hero = CreateCardBox(page, nil, 72, goldPal.accent, { 0.065, 0.055, 0.032 })
    hero:SetPoint("TOPLEFT", page, "TOPLEFT", 12, -4)
    hero:SetPoint("TOPRIGHT", page, "TOPRIGHT", -12, -4)
    page.hero = hero

    local goldLabel = hero:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(goldLabel, 0.72, 0.76, 0.82, 10)
    goldLabel:SetPoint("TOPLEFT", hero, "TOPLEFT", 10, -7)
    page.goldLabel = goldLabel

    local curGoldText = hero:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(curGoldText, 1.00, 0.90, 0.45, 16)
    Theme:SetSingleLine(curGoldText)
    curGoldText:SetPoint("TOPLEFT", hero, "TOPLEFT", 10, -21)
    page.curGoldText = curGoldText

    local todayChip = hero:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(todayChip, 0.90, 0.92, 0.95, 11)
    Theme:SetSingleLine(todayChip)
    todayChip:SetPoint("LEFT", curGoldText, "RIGHT", 16, 0)
    page.todayChip = todayChip

    local weekChip = hero:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(weekChip, 0.90, 0.92, 0.95, 11)
    Theme:SetSingleLine(weekChip)
    weekChip:SetPoint("LEFT", todayChip, "RIGHT", 16, 0)
    page.weekChip = weekChip

    local realmTotalText = hero:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(realmTotalText, 0.78, 0.84, 0.92, 10)
    Theme:SetSingleLine(realmTotalText)
    realmTotalText:SetPoint("TOPRIGHT", hero, "TOPRIGHT", -10, -8)
    page.realmTotalText = realmTotalText

    -- Gold Goal Progress Bar inside Hero
    local goalTrack = CreateFrame("Frame", nil, hero)
    goalTrack:SetHeight(16)
    goalTrack:SetPoint("BOTTOMLEFT", hero, "BOTTOMLEFT", 10, 8)
    goalTrack:SetPoint("BOTTOMRIGHT", hero, "BOTTOMRIGHT", -10, 8)
    local goalBg = Theme:CreateSolidTexture(goalTrack, "BACKGROUND", 0.08, 0.07, 0.05, 0.90)
    goalBg:SetAllPoints(goalTrack)
    local goalFill = Theme:CreateSolidTexture(goalTrack, "ARTWORK", 1.00, 0.82, 0.25, 0.55)
    goalFill:SetPoint("TOPLEFT", goalTrack, "TOPLEFT", 0, 0)
    goalFill:SetPoint("BOTTOMLEFT", goalTrack, "BOTTOMLEFT", 0, 0)
    goalFill:SetWidth(0.001)
    local goalText = goalTrack:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(goalText, 1.00, 0.96, 0.82, 10)
    Theme:SetSingleLine(goalText)
    goalText:SetPoint("CENTER", goalTrack, "CENTER", 0, 0)
    page.goalTrack = goalTrack
    page.goalFill = goalFill
    page.goalText = goalText

    -- Middle Row: Active Farm (left) + Top AH Sales (right)
    local midTop = -84
    local halfW = 368

    local farmCard = CreateCardBox(page, halfW, 108, bluePal.accent, bluePal.cardBg)
    farmCard:SetPoint("TOPLEFT", page, "TOPLEFT", 12, midTop)
    page.farmCard = farmCard

    local farmTitle = farmCard:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(farmTitle, bluePal.accentBright[1], bluePal.accentBright[2], bluePal.accentBright[3], 11)
    farmTitle:SetPoint("TOPLEFT", farmCard, "TOPLEFT", 10, -8)
    page.farmTitle = farmTitle

    local farmState = farmCard:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(farmState, 0.42, 0.95, 0.55, 10)
    farmState:SetPoint("TOPRIGHT", farmCard, "TOPRIGHT", -10, -8)
    page.farmState = farmState

    local farmInfo = farmCard:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(farmInfo, 0.95, 0.95, 0.95, 12)
    farmInfo:SetPoint("TOPLEFT", farmCard, "TOPLEFT", 10, -26)
    farmInfo:SetPoint("TOPRIGHT", farmCard, "TOPRIGHT", -10, -26)
    farmInfo:SetJustifyH("LEFT")
    page.farmInfo = farmInfo

    local farmSub = farmCard:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(farmSub, 0.72, 0.80, 0.88, 10)
    farmSub:SetPoint("TOPLEFT", farmCard, "TOPLEFT", 10, -44)
    farmSub:SetPoint("TOPRIGHT", farmCard, "TOPRIGHT", -10, -44)
    farmSub:SetJustifyH("LEFT")
    page.farmSub = farmSub

    local farmRates = farmCard:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(farmRates, 1.00, 0.86, 0.35, 11)
    farmRates:SetPoint("TOPLEFT", farmCard, "TOPLEFT", 10, -61)
    farmRates:SetPoint("TOPRIGHT", farmCard, "TOPRIGHT", -10, -61)
    farmRates:SetJustifyH("LEFT")
    page.farmRates = farmRates

    local farmActionBtn = CreateFlatBtn(farmCard, 102, 21, Theme.COLORS.ACCENT_GREEN, function()
        if not ns.FarmSessions then return end
        local state, run = ns.FarmSessions:GetActiveState()
        if state == "running" then
            ns.FarmSessions:PauseActive()
        elseif state == "paused" and run then
            ns.FarmSessions:ResumeRun(run.id)
        elseif ns.FarmWindow then
            ns.FarmWindow:Open()
        end
        if ns.ProgressWindow then ns.ProgressWindow:Refresh() end
    end)
    farmActionBtn:SetPoint("BOTTOMLEFT", farmCard, "BOTTOMLEFT", 10, 8)
    page.farmActionBtn = farmActionBtn

    local farmDetailBtn = CreateFlatBtn(farmCard, 106, 21, Theme.COLORS.GOLD_YELLOW, function()
        if not ns.FarmSessions or not ns.FarmDetailWindow then return end
        local _, run = ns.FarmSessions:GetActiveState()
        if run then
            ns.FarmDetailWindow:OpenRun(run.id)
        end
    end)
    farmDetailBtn:SetPoint("LEFT", farmActionBtn, "RIGHT", 6, 0)
    page.farmDetailBtn = farmDetailBtn

    local farmOpenBtn = CreateFlatBtn(farmCard, 106, 21, Theme.COLORS.HEADER_BLUE, function()
        if ns.FarmWindow then
            ns.FarmWindow:Open()
        end
    end)
    farmOpenBtn:SetPoint("LEFT", farmDetailBtn, "RIGHT", 6, 0)
    page.farmOpenBtn = farmOpenBtn

    -- Top AH Sales Card
    local ahCard = CreateCardBox(page, halfW, 108, goldPal.accent, { 0.06, 0.05, 0.035 })
    ahCard:SetPoint("TOPRIGHT", page, "TOPRIGHT", -12, midTop)
    page.ahCard = ahCard

    local ahTitle = ahCard:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(ahTitle, goldPal.accentBright[1], goldPal.accentBright[2], goldPal.accentBright[3], 11)
    ahTitle:SetPoint("TOPLEFT", ahCard, "TOPLEFT", 10, -8)
    page.ahTitle = ahTitle

    local ahRangeBtn = CreateFilterPill(ahCard, 82, 17, function(btn)
        local opts = {
            { d = 0, key = "HUB_RANGE_ALL", fb = "All Time" },
            { d = 30, key = "HUB_RANGE_30D", fb = "30 Days" },
            { d = 7, key = "HUB_RANGE_7D", fb = "7 Days" },
            { d = 1, key = "HUB_RANGE_TODAY", fb = "Today" },
        }
        local items = {}
        for _, o in ipairs(opts) do
            local dv = o.d
            table.insert(items, {
                type = "radio",
                text = ns.L[o.key] or o.fb,
                isChecked = function() return HubPages.overviewAHDays == dv end,
                func = function()
                    HubPages.overviewAHDays = dv
                    if ns.ProgressWindow then ns.ProgressWindow:Refresh() end
                end,
            })
        end
        ns.Menu:Open(btn, items, true, goldPal)
    end)
    ahRangeBtn:SetPoint("TOPRIGHT", ahCard, "TOPRIGHT", -8, -5)
    page.ahRangeBtn = ahRangeBtn

    page.ahRows = {}
    for i = 1, 4 do
        local yOff = -26 - ((i - 1) * 19)
        local left = ahCard:CreateFontString(nil, "OVERLAY")
        Theme:ApplyFont(left, 0.92, 0.92, 0.92, 10)
        Theme:SetSingleLine(left)
        left:SetPoint("TOPLEFT", ahCard, "TOPLEFT", 10, yOff)
        left:SetJustifyH("LEFT")

        local right = ahCard:CreateFontString(nil, "OVERLAY")
        Theme:ApplyFont(right, 1.00, 0.84, 0.30, 10)
        Theme:SetSingleLine(right)
        right:SetPoint("TOPRIGHT", ahCard, "TOPRIGHT", -10, yOff)
        right:SetJustifyH("RIGHT")

        left:SetPoint("RIGHT", right, "LEFT", -6, 0)
        page.ahRows[i] = { left = left, right = right }
    end

    -- Bottom Row: 3 cards (Top Income 7d | Top Expenses 7d | Today's Activity Snapshot)
    local botTop = -200
    local thirdW = 242

    local function BuildListCard(anchorPoint, xOfs, accent, bg)
        local c = CreateCardBox(page, thirdW, 154, accent, bg)
        c:SetPoint(anchorPoint, page, anchorPoint, xOfs, botTop)
        local hdr = c:CreateFontString(nil, "OVERLAY")
        Theme:ApplyFont(hdr, accent[1], accent[2], accent[3], 11)
        hdr:SetPoint("TOPLEFT", c, "TOPLEFT", 10, -8)
        c.hdr = hdr

        local subHdr = c:CreateFontString(nil, "OVERLAY")
        Theme:ApplyFont(subHdr, 0.58, 0.64, 0.72, 9)
        subHdr:SetPoint("TOPRIGHT", c, "TOPRIGHT", -10, -9)
        c.subHdr = subHdr

        c.rows = {}
        for i = 1, 5 do
            local yOff = -28 - ((i - 1) * 19)
            local l = c:CreateFontString(nil, "OVERLAY")
            Theme:ApplyFont(l, 0.88, 0.90, 0.92, 10)
            Theme:SetSingleLine(l)
            l:SetPoint("TOPLEFT", c, "TOPLEFT", 10, yOff)
            l:SetJustifyH("LEFT")

            local r = c:CreateFontString(nil, "OVERLAY")
            Theme:ApplyFont(r, 0.95, 0.95, 0.95, 10)
            Theme:SetSingleLine(r)
            r:SetPoint("TOPRIGHT", c, "TOPRIGHT", -10, yOff)
            r:SetJustifyH("RIGHT")

            l:SetPoint("RIGHT", r, "LEFT", -6, 0)
            c.rows[i] = { left = l, right = r }
        end

        local tot = c:CreateFontString(nil, "OVERLAY")
        Theme:ApplyFont(tot, 0.82, 0.86, 0.92, 10)
        Theme:SetSingleLine(tot)
        tot:SetPoint("BOTTOMLEFT", c, "BOTTOMLEFT", 10, 8)
        tot:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", -10, 8)
        tot:SetJustifyH("RIGHT")
        c.totalText = tot
        return c
    end

    page.incCard = BuildListCard("TOPLEFT", 12, xpPal.accent, { 0.04, 0.065, 0.045 })
    page.expCard = BuildListCard("TOP", 0, { 0.96, 0.42, 0.45 }, { 0.085, 0.04, 0.045 })
    page.todayCard = BuildListCard("TOPRIGHT", -12, bluePal.accent, bluePal.cardBg)

    return page
end

function HubPages:RefreshOverview(page)
    if not page then return end
    local L = ns.L
    local curCopper = (type(GetMoney) == "function" and tonumber(GetMoney())) or 0
    local charName = (type(UnitName) == "function" and UnitName("player")) or ""

    page.goldLabel:SetText(string.format(L["HUB_OVERVIEW_CUR_GOLD_FMT"] or "Current Gold — %s", charName))
    page.curGoldText:SetText(Format.Money(curCopper))

    local todaySum = ns.Ledger and ns.Ledger:GetBalanceSummary({ days = 1 }) or { net = 0 }
    local weekSum = ns.Ledger and ns.Ledger:GetBalanceSummary({ days = 7 }) or { net = 0 }
    page.todayChip:SetText((L["HUB_RANGE_TODAY"] or "Today") .. ": " .. FormatSignedMoney(todaySum.net))
    page.weekChip:SetText((L["HUB_RANGE_7D"] or "7 Days") .. ": " .. FormatSignedMoney(weekSum.net))

    local chars, totalAll = ns.Ledger and ns.Ledger:GetCharacters() or {}, curCopper
    page.realmTotalText:SetText(string.format(L["HUB_OVERVIEW_ACCOUNT_GOLD_FMT"] or "All Characters (%d): %s", math.max(1, #chars), Format.Money(totalAll)))

    -- Gold Goal Bar
    local goldMod = ns.GetModule and ns:GetModule("gold")
    local goalCopper = (goldMod and goldMod.GetGoalCopper and goldMod:GetGoalCopper()) or 0
    local trackW = math.max(100, page.goalTrack:GetWidth() or 720)
    if goalCopper > 0 then
        local pct = math.min(1, curCopper / goalCopper)
        page.goalFill:SetWidth(math.max(1, trackW * pct))
        page.goalFill:Show()
        local rem = math.max(0, goalCopper - curCopper)
        page.goalText:SetText(string.format(
            L["HUB_OVERVIEW_GOAL_FMT"] or "Gold Goal: %.0f%% — Target %s · Remaining %s",
            pct * 100, Format.Money(goalCopper), Format.Money(rem)
        ))
    else
        page.goalFill:Hide()
        page.goalText:SetText(L["HUB_OVERVIEW_NO_GOAL"] or "No Gold Goal set (configure in Options -> Gold or /bfarm goal <amount>)")
    end

    -- Active Farm Card
    page.farmTitle:SetText(L["HUB_OVERVIEW_FARM_TITLE"] or "Active Farm Session")
    page.farmDetailBtn.label:SetText(L["HUB_OVERVIEW_OPEN_DETAIL"] or "Open Detail")
    page.farmOpenBtn.label:SetText(L["FARM_DETAIL_BTN_ALL_FARMS"] or "All Farms")
    local fState, fRun = "idle", nil
    if ns.FarmSessions then
        fState, fRun = ns.FarmSessions:GetActiveState()
    end
    if fRun and (fState == "running" or fState == "paused") then
        local elapsed = ns.FarmSessions:GetRunElapsed(fRun)
        local priceMode = ns.FarmSessions:GetPriceMode()
        local _, gph = ns.FarmSessions:GetRunRates(fRun, priceMode)
        local totalGold = ns.FarmSessions:GetRunGoldTotal(fRun, priceMode)
        page.farmState:SetText(fState == "running" and (L["FARM_STATUS_RUNNING"] or "RUNNING") or (L["FARM_STATUS_PAUSED"] or "PAUSED"))
        page.farmState:SetTextColor(fState == "running" and 0.42 or 1.00, fState == "running" and 0.95 or 0.78, fState == "running" and 0.55 or 0.25)
        page.farmInfo:SetText(fRun.name or fRun.zone or "--")
        page.farmSub:SetText(string.format("%s · %s · %d %s", fRun.zone or "", Format.Duration(elapsed), fRun.lootCount or 0, L["FARM_COL_ITEMS"] or "items"))
        page.farmRates:SetText(string.format("%s/h  ·  %s %s", Format.Money(math.floor(gph + 0.5)), L["FARM_COL_GOLD"] or "Gold", Format.Money(totalGold)))
        page.farmActionBtn.label:SetText(fState == "running" and (L["FARM_BTN_PAUSE"] or "Pause") or (L["FARM_BTN_RESUME"] or "Resume"))
        page.farmDetailBtn:Show()
        page.farmOpenBtn:Show()
    else
        page.farmState:SetText(L["HUB_OVERVIEW_FARM_IDLE"] or "IDLE")
        page.farmState:SetTextColor(0.58, 0.64, 0.72)
        page.farmInfo:SetText(L["HUB_OVERVIEW_NO_FARM"] or "No active farm session")
        page.farmSub:SetText(L["HUB_OVERVIEW_NO_FARM_HINT"] or "Start a named farm or enter a dungeon / battleground to track live rates.")
        page.farmRates:SetText("")
        page.farmActionBtn.label:SetText(L["HUB_OVERVIEW_START_FARM"] or "Open Farms")
        page.farmDetailBtn:Hide()
        page.farmOpenBtn:Hide()
    end

    -- Top AH Sales Card
    page.ahTitle:SetText(L["HUB_OVERVIEW_TOP_AH"] or "Top Auction House Sales")
    local ahPeriodLbl = (self.overviewAHDays == 1 and (L["HUB_RANGE_TODAY"] or "Today"))
        or (self.overviewAHDays == 7 and (L["HUB_RANGE_7D"] or "7 Days"))
        or (self.overviewAHDays == 30 and (L["HUB_RANGE_30D"] or "30 Days"))
        or (L["HUB_RANGE_ALL"] or "All Time")
    page.ahRangeBtn.label:SetText(ahPeriodLbl)
    local topAH = ns.Ledger and ns.Ledger:GetTopAHSales(4, self.overviewAHDays) or {}
    if #topAH == 0 then
        page.ahRows[1].left:SetText("|cff778899" .. (L["HUB_OVERVIEW_NO_AH"] or "No AH sales recorded yet. Open your mailbox to sync.") .. "|r")
        page.ahRows[1].right:SetText("")
        for i = 2, 4 do
            page.ahRows[i].left:SetText("")
            page.ahRows[i].right:SetText("")
        end
    else
        for i = 1, 4 do
            local r = topAH[i]
            if r then
                page.ahRows[i].left:SetText(string.format("%s |cff8899aa(x%d)|r", r.name or "Item", r.count or 1))
                page.ahRows[i].right:SetText(Format.Money(r.totalCopper or 0))
            else
                page.ahRows[i].left:SetText("")
                page.ahRows[i].right:SetText("")
            end
        end
    end

    -- Top Income & Top Expenses (7 days)
    local topInc, topExp, sum7 = {}, {}, { earned = 0, spent = 0 }
    if ns.Ledger then
        topInc, topExp, sum7 = ns.Ledger:GetTopCategories(7, nil, 5)
    end

    page.incCard.hdr:SetText(L["HUB_OVERVIEW_TOP_INCOME"] or "Top Income")
    page.incCard.subHdr:SetText(L["HUB_RANGE_7D"] or "7 Days")
    for i = 1, 5 do
        local item = topInc[i]
        if item then
            page.incCard.rows[i].left:SetText(item.label)
            page.incCard.rows[i].right:SetText("|cff55ee77+" .. Format.Money(item.amount) .. "|r")
        elseif i == 1 then
            page.incCard.rows[i].left:SetText("|cff778899" .. (L["HUB_OVERVIEW_EMPTY_7D"] or "Nothing in 7 days") .. "|r")
            page.incCard.rows[i].right:SetText("")
        else
            page.incCard.rows[i].left:SetText("")
            page.incCard.rows[i].right:SetText("")
        end
    end
    page.incCard.totalText:SetText((L["HUB_TOTAL_PREFIX"] or "Total: ") .. "|cff55ee77+" .. Format.Money(sum7.earned or 0) .. "|r")

    page.expCard.hdr:SetText(L["HUB_OVERVIEW_TOP_EXPENSE"] or "Top Expenses")
    page.expCard.subHdr:SetText(L["HUB_RANGE_7D"] or "7 Days")
    for i = 1, 5 do
        local item = topExp[i]
        if item then
            page.expCard.rows[i].left:SetText(item.label)
            page.expCard.rows[i].right:SetText("|cffff6b6b-" .. Format.Money(item.amount) .. "|r")
        elseif i == 1 then
            page.expCard.rows[i].left:SetText("|cff778899" .. (L["HUB_OVERVIEW_EMPTY_7D"] or "Nothing in 7 days") .. "|r")
            page.expCard.rows[i].right:SetText("")
        else
            page.expCard.rows[i].left:SetText("")
            page.expCard.rows[i].right:SetText("")
        end
    end
    page.expCard.totalText:SetText((L["HUB_TOTAL_PREFIX"] or "Total: ") .. "|cffff6b6b-" .. Format.Money(sum7.spent or 0) .. "|r")

    -- Today's Multi-Domain Snapshot
    page.todayCard.hdr:SetText(L["HUB_OVERVIEW_TODAY_SNAP"] or "Today's Activity")
    page.todayCard.subHdr:SetText(L["HUB_RANGE_TODAY"] or "Today")
    local todayDP = (ns.DailyProgress and ns.DailyProgress.GetOrCreateTodayEntry and ns.DailyProgress:GetOrCreateTodayEntry()) or {}
    local lootItemsList, lootTotalQty = {}, 0
    if ns.LootLedger then
        lootItemsList, lootTotalQty = ns.LootLedger:GetItems({})
    end
    local snapRows = {
        { L["HUB_SNAP_XP"] or "XP Gained", "|cff66ee88" .. Format.Number(todayDP.xpGained or 0) .. "|r" },
        { L["HUB_SNAP_KILLS"] or "Mobs / PvP", string.format("%s / |cffff7777%s|r", Format.Number(todayDP.kills or 0), Format.Number(todayDP.pvpKills or 0)) },
        { L["HUB_SNAP_HONOR"] or "Honor Gained", "|cffff8899" .. Format.Number(todayDP.honor or 0) .. "|r" },
        { L["HUB_SNAP_LOOT_CAT"] or "Loot Catalog", string.format("%d (%s)", #lootItemsList, Format.Number(lootTotalQty)) },
        { L["HUB_SNAP_TX_TODAY"] or "Transactions (Today)", Format.Number(todaySum.count or 0) },
    }
    for i = 1, 5 do
        page.todayCard.rows[i].left:SetText(snapRows[i][1])
        page.todayCard.rows[i].right:SetText(snapRows[i][2])
    end
    page.todayCard.totalText:SetText((L["HUB_NET_TODAY_PREFIX"] or "Today Net: ") .. FormatSignedMoney(todaySum.net))
end

-- =============================================================================
-- 2. ECONOMY PAGE (Balance | Transactions | Characters)
-- =============================================================================

local ECON_VISIBLE_ROWS = 11
local ECON_ROW_H = 22

function HubPages:BuildEconomyPage(parent)
    local page = CreateFrame("Frame", nil, parent)
    page:SetAllPoints(parent)

    local goldPal = Theme:GetModulePalette("gold")

    -- Sub-tabs row
    local subBal = CreateFlatBtn(page, 95, 21, Theme.COLORS.GOLD_YELLOW, function()
        HubPages.econSubTab = "balance"
        HubPages.econScroll = 0
        if ns.ProgressWindow then ns.ProgressWindow:Refresh() end
    end)
    subBal:SetPoint("TOPLEFT", page, "TOPLEFT", 12, -4)
    page.subBal = subBal

    local subTx = CreateFlatBtn(page, 110, 21, Theme.COLORS.HEADER_BLUE, function()
        HubPages.econSubTab = "transactions"
        HubPages.econScroll = 0
        if ns.ProgressWindow then ns.ProgressWindow:Refresh() end
    end)
    subTx:SetPoint("LEFT", subBal, "RIGHT", 5, 0)
    page.subTx = subTx

    local subChars = CreateFlatBtn(page, 100, 21, Theme.COLORS.ACCENT_GREEN, function()
        HubPages.econSubTab = "characters"
        HubPages.econScroll = 0
        if ns.ProgressWindow then ns.ProgressWindow:Refresh() end
    end)
    subChars:SetPoint("LEFT", subTx, "RIGHT", 5, 0)
    page.subChars = subChars

    -- Filter pills (visually distinct from sub-tabs)
    local charBtn = CreateFilterPill(page, 108, 21, function(btn)
        OpenCharacterFilterMenu(btn, HubPages.econChar, function(ck)
            HubPages.econChar = ck
            HubPages.econScroll = 0
            if ns.ProgressWindow then ns.ProgressWindow:Refresh() end
        end)
    end)
    charBtn:SetPoint("LEFT", subChars, "RIGHT", 16, 0)
    page.charBtn = charBtn

    local rangeBtn = CreateFilterPill(page, 84, 21, function(btn)
        local opts = {
            { d = 1, key = "HUB_RANGE_TODAY", fb = "Today" },
            { d = 7, key = "HUB_RANGE_7D", fb = "7 Days" },
            { d = 30, key = "HUB_RANGE_30D", fb = "30 Days" },
            { d = 0, key = "HUB_RANGE_ALL", fb = "All Time" },
        }
        local items = {}
        for _, o in ipairs(opts) do
            local daysVal = o.d
            table.insert(items, {
                type = "radio",
                text = ns.L[o.key] or o.fb,
                isChecked = function() return HubPages.econDays == daysVal end,
                func = function()
                    HubPages.econDays = daysVal
                    HubPages.econScroll = 0
                    if ns.ProgressWindow then ns.ProgressWindow:Refresh() end
                end,
            })
        end
        ns.Menu:Open(btn, items, true, goldPal)
    end)
    rangeBtn:SetPoint("LEFT", charBtn, "RIGHT", 5, 0)
    page.rangeBtn = rangeBtn

    -- Group-by filter pill (for Balance)
    local groupBtn = CreateFilterPill(page, 108, 21, function(btn)
        local opts = {
            { k = "category", key = "HUB_ECON_BY_CAT", fb = "By Category" },
            { k = "zone", key = "HUB_ECON_BY_ZONE", fb = "By Zone" },
            { k = "character", key = "HUB_ECON_BY_CHAR", fb = "By Character" },
        }
        local items = {}
        for _, o in ipairs(opts) do
            local gk = o.k
            table.insert(items, {
                type = "radio",
                text = ns.L[o.key] or o.fb,
                isChecked = function() return HubPages.econGroupBy == gk end,
                func = function()
                    HubPages.econGroupBy = gk
                    HubPages.econScroll = 0
                    if ns.ProgressWindow then ns.ProgressWindow:Refresh() end
                end,
            })
        end
        ns.Menu:Open(btn, items, true, goldPal)
    end)
    groupBtn:SetPoint("LEFT", rangeBtn, "RIGHT", 5, 0)
    page.groupBtn = groupBtn

    -- Search box (for Transactions)
    local searchBox = CreateFrame("EditBox", nil, page, BackdropTemplateMixin and "BackdropTemplate" or nil)
    searchBox:SetSize(135, 21)
    searchBox:SetPoint("TOPRIGHT", page, "TOPRIGHT", -12, -4)
    searchBox:SetAutoFocus(false)
    Theme:ApplyFont(searchBox, 0.95, 0.95, 0.95, 11)
    Theme:ApplyCardStyle(searchBox, 0.85, 0.40, Theme.COLORS.HEADER_BLUE, { 0.04, 0.05, 0.07 })
    searchBox:SetTextInsets(6, 6, 0, 0)
    searchBox:SetScript("OnTextChanged", function(self)
        HubPages.econSearch = self:GetText() or ""
        HubPages.econScroll = 0
        if ns.ProgressWindow and ns.ProgressWindow:IsShown() then
            ns.ProgressWindow:Refresh()
        end
    end)
    searchBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    searchBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    page.searchBox = searchBox

    -- Summary bar
    local summaryBar = page:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(summaryBar, 0.88, 0.90, 0.94, 11)
    Theme:SetSingleLine(summaryBar)
    summaryBar:SetPoint("TOPLEFT", page, "TOPLEFT", 14, -32)
    summaryBar:SetPoint("TOPRIGHT", page, "TOPRIGHT", -14, -32)
    summaryBar:SetJustifyH("LEFT")
    page.summaryBar = summaryBar

    -- Table header
    local hdr = CreateFrame("Frame", nil, page)
    hdr:SetHeight(22)
    hdr:SetPoint("TOPLEFT", page, "TOPLEFT", 12, -52)
    hdr:SetPoint("TOPRIGHT", page, "TOPRIGHT", -12, -52)
    Theme:ApplyCardStyle(hdr, 0.78, 0.35, goldPal.accent, { 0.06, 0.055, 0.04 })
    page.hdr = hdr

    local colPositions = {
        { x = 8, w = 258, align = "LEFT" },
        { x = 272, w = 152, align = "RIGHT" },
        { x = 430, w = 152, align = "RIGHT" },
        { x = 588, w = 140, align = "RIGHT" },
    }
    page.colHeaders = {}
    for i, c in ipairs(colPositions) do
        local fs = hdr:CreateFontString(nil, "OVERLAY")
        Theme:ApplyFont(fs, goldPal.accentBright[1], goldPal.accentBright[2], goldPal.accentBright[3], 10)
        Theme:SetSingleLine(fs)
        fs:SetPoint("LEFT", hdr, "LEFT", c.x, 0)
        fs:SetWidth(c.w)
        fs:SetJustifyH(c.align)
        page.colHeaders[i] = fs
    end

    -- Table body
    local body = CreateFrame("Frame", nil, page)
    body:SetPoint("TOPLEFT", hdr, "BOTTOMLEFT", 0, -2)
    body:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -12, 8)
    Theme:ApplyCardStyle(body, 0.55, 0.25, goldPal.accent, { 0.035, 0.04, 0.05 })
    body:EnableMouseWheel(true)
    body:SetScript("OnMouseWheel", function(_, delta)
        if delta > 0 then
            HubPages.econScroll = math.max(0, HubPages.econScroll - 2)
        else
            HubPages.econScroll = HubPages.econScroll + 2
        end
        if ns.ProgressWindow then ns.ProgressWindow:Refresh() end
    end)
    page.body = body
    page.scrollBar = Theme:CreateScrollBar(body, goldPal.accent, function(newOffset)
        HubPages.econScroll = newOffset
        if ns.ProgressWindow then ns.ProgressWindow:Refresh() end
    end)

    local emptyText = body:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(emptyText, 0.58, 0.64, 0.72, 11)
    emptyText:SetPoint("CENTER", body, "CENTER", 0, 0)
    page.emptyText = emptyText

    page.rows = {}
    for i = 1, ECON_VISIBLE_ROWS do
        local row = CreateFrame("Frame", nil, body)
        row:SetHeight(ECON_ROW_H)
        row:SetPoint("TOPLEFT", body, "TOPLEFT", 2, -2 - ((i - 1) * ECON_ROW_H))
        row:SetPoint("TOPRIGHT", body, "TOPRIGHT", -2, -2 - ((i - 1) * ECON_ROW_H))
        local rBg = Theme:CreateSolidTexture(row, "BACKGROUND", 1, 1, 1, (i % 2 == 0) and 0.035 or 0.0)
        rBg:SetAllPoints(row)

        row.cols = {}
        for j, c in ipairs(colPositions) do
            local fs = row:CreateFontString(nil, "OVERLAY")
            Theme:ApplyFont(fs, 0.92, 0.92, 0.92, 10)
            Theme:SetSingleLine(fs)
            fs:SetPoint("LEFT", row, "LEFT", c.x - 2, 0)
            fs:SetWidth(c.w)
            fs:SetJustifyH(c.align)
            row.cols[j] = fs
        end
        row:Hide()
        page.rows[i] = row
    end

    return page
end

function HubPages:RefreshEconomy(page)
    if not page or not ns.Ledger then return end
    local L = ns.L

    page.subBal.label:SetText(L["HUB_ECON_TAB_BALANCE"] or "Balance")
    page.subTx.label:SetText(L["HUB_ECON_TAB_TX"] or "Transactions")
    page.subChars.label:SetText(L["HUB_ECON_TAB_CHARS"] or "Characters")

    SetFlatSelected(page.subBal, self.econSubTab == "balance")
    SetFlatSelected(page.subTx, self.econSubTab == "transactions")
    SetFlatSelected(page.subChars, self.econSubTab == "characters")

    local rangeText = (self.econDays == 1 and (L["HUB_RANGE_TODAY"] or "Today"))
        or (self.econDays == 7 and (L["HUB_RANGE_7D"] or "7 Days"))
        or (self.econDays == 30 and (L["HUB_RANGE_30D"] or "30 Days"))
        or (L["HUB_RANGE_ALL"] or "All Time")
    page.rangeBtn.label:SetText(rangeText)

    local groupText = (self.econGroupBy == "zone" and (L["HUB_ECON_BY_ZONE"] or "By Zone"))
        or (self.econGroupBy == "character" and (L["HUB_ECON_BY_CHAR"] or "By Character"))
        or (L["HUB_ECON_BY_CAT"] or "By Category")
    page.groupBtn.label:SetText(groupText)

    local charText = (self.econChar == "ALL") and (L["HUB_CHAR_ALL_SHORT"] or "Char: All") or self.econChar
    page.charBtn.label:SetText(charText)

    local rowsData = {}
    if self.econSubTab == "balance" then
        page.charBtn:Show()
        page.rangeBtn:Show()
        page.groupBtn:Show()
        page.searchBox:Hide()

        page.colHeaders[1]:SetText(groupText)
        page.colHeaders[2]:SetText(L["HUB_ECON_COL_EARNED"] or "EARNED")
        page.colHeaders[3]:SetText(L["HUB_ECON_COL_SPENT"] or "SPENT")
        page.colHeaders[4]:SetText(L["HUB_ECON_COL_NET"] or "NET")

        local sum = ns.Ledger:GetBalanceSummary({ days = self.econDays, charKey = self.econChar })
        page.summaryBar:SetText(string.format(
            "%s |cff55ee77%s|r    %s |cffff6b6b-%s|r    %s %s",
            L["HUB_ECON_EARNED_PREFIX"] or "Earned:", Format.Money(sum.earned),
            L["HUB_ECON_SPENT_PREFIX"] or "Spent:", Format.Money(sum.spent),
            L["HUB_ECON_NET_PREFIX"] or "Net:", FormatSignedMoney(sum.net)
        ))

        local list = (self.econGroupBy == "zone" and sum.byZone)
            or (self.econGroupBy == "character" and sum.byCharacter)
            or sum.byCategory
        for _, b in ipairs(list) do
            table.insert(rowsData, {
                b.label .. string.format(" |cff778899(%d)|r", b.count or 0),
                "|cff55ee77" .. Format.Money(b.earned) .. "|r",
                (b.spent > 0) and ("|cffff6b6b-" .. Format.Money(b.spent) .. "|r") or "|cff7788990|r",
                FormatSignedMoney(b.net),
            })
        end
    elseif self.econSubTab == "transactions" then
        page.charBtn:Show()
        page.rangeBtn:Show()
        page.groupBtn:Hide()
        page.searchBox:Show()

        page.colHeaders[1]:SetText(L["HUB_ECON_COL_CAT_DETAIL"] or "CATEGORY / DETAIL")
        page.colHeaders[2]:SetText(L["HUB_ECON_COL_ZONE"] or "ZONE")
        page.colHeaders[3]:SetText(L["HUB_ECON_COL_TIME"] or "TIME")
        page.colHeaders[4]:SetText(L["HUB_ECON_COL_AMOUNT"] or "AMOUNT")

        local txs = ns.Ledger:GetTransactions({ days = self.econDays, charKey = self.econChar, search = self.econSearch })
        page.summaryBar:SetText(string.format(L["HUB_ECON_TX_COUNT_FMT"] or "%d transactions (newest first)", #txs))

        for _, tx in ipairs(txs) do
            local catLbl = ns.Ledger:GetCategoryLabel(tx.category)
            local col1 = catLbl
            if tx.detail and tx.detail ~= "" then
                col1 = catLbl .. " · |cffffe28a" .. tx.detail .. (tx.qty and (" x" .. tx.qty) or "") .. "|r"
            end
            table.insert(rowsData, {
                col1,
                "|cff99a8b8" .. (tx.zone or "") .. "|r",
                "|cff778899" .. FormatTxTimestamp(tx.ts) .. "|r",
                FormatSignedMoney(tx.amount),
            })
        end
    else
        page.charBtn:Hide()
        page.rangeBtn:Hide()
        page.groupBtn:Hide()
        page.searchBox:Hide()

        page.colHeaders[1]:SetText(L["HUB_ECON_COL_CHAR"] or "CHARACTER")
        page.colHeaders[2]:SetText(L["HUB_ECON_COL_REALM"] or "REALM / FACTION")
        page.colHeaders[3]:SetText(L["HUB_ECON_COL_LAST_SEEN"] or "LAST SEEN")
        page.colHeaders[4]:SetText(L["HUB_ECON_COL_GOLD"] or "GOLD")

        local chars, totalAll = ns.Ledger:GetCharacters()
        page.summaryBar:SetText(string.format(L["HUB_OVERVIEW_ACCOUNT_GOLD_FMT"] or "All Characters (%d): %s", #chars, Format.Money(totalAll)))

        for _, c in ipairs(chars) do
            local realmFac = (c.realm and c.realm ~= "" and (c.realm .. " · ") or "") .. (c.faction or "")
            table.insert(rowsData, {
                c.name or c.charKey or "Unknown",
                "|cff99a8b8" .. realmFac .. "|r",
                "|cff778899" .. FormatRelativeTime(c.lastSeen) .. "|r",
                "|cffffd647" .. Format.Money(c.copper or 0) .. "|r",
            })
        end
    end

    local maxScroll = math.max(0, #rowsData - ECON_VISIBLE_ROWS)
    if self.econScroll > maxScroll then
        self.econScroll = maxScroll
    end
    if page.scrollBar then
        page.scrollBar:Update(self.econScroll, ECON_VISIBLE_ROWS, #rowsData)
    end

    if #rowsData == 0 then
        page.emptyText:SetText(L["HUB_ECON_EMPTY"] or "No records for this period yet.")
        page.emptyText:Show()
        for i = 1, ECON_VISIBLE_ROWS do page.rows[i]:Hide() end
    else
        page.emptyText:Hide()
        for i = 1, ECON_VISIBLE_ROWS do
            local data = rowsData[i + self.econScroll]
            local row = page.rows[i]
            if data then
                for j = 1, 4 do
                    row.cols[j]:SetText(data[j] or "")
                end
                row:Show()
            else
                row:Hide()
            end
        end
    end
end

-- =============================================================================
-- 3. LOOT & AH LEDGER PAGE (Persistent Catalog + Custom Prices / Exclusions)
-- =============================================================================

local LOOT_VISIBLE_ROWS = 11
local LOOT_ROW_H = 22

function HubPages:BuildLootPage(parent)
    local page = CreateFrame("Frame", nil, parent)
    page:SetAllPoints(parent)

    local goldPal = Theme:GetModulePalette("gold")

    -- Character filter pill
    local lootCharBtn = CreateFilterPill(page, 108, 21, function(btn)
        OpenCharacterFilterMenu(btn, HubPages.lootChar, function(ck)
            HubPages.lootChar = ck
            HubPages.lootScroll = 0
            if ns.ProgressWindow then ns.ProgressWindow:Refresh() end
        end)
    end)
    lootCharBtn:SetPoint("TOPLEFT", page, "TOPLEFT", 12, -4)
    page.lootCharBtn = lootCharBtn

    -- Quality Filter pill
    local qualBtn = CreateFilterPill(page, 112, 21, function(btn)
        local opts = {
            { q = 0, key = "HUB_LOOT_QUAL_ALL", fb = "Quality: All" },
            { q = 1, key = "HUB_LOOT_QUAL_1", fb = "Common+" },
            { q = 2, key = "HUB_LOOT_QUAL_2", fb = "Uncommon+" },
            { q = 3, key = "HUB_LOOT_QUAL_3", fb = "Rare+" },
            { q = 4, key = "HUB_LOOT_QUAL_4", fb = "Epic+" },
        }
        local items = {}
        for _, o in ipairs(opts) do
            local qv = o.q
            table.insert(items, {
                type = "radio",
                text = ns.L[o.key] or o.fb,
                isChecked = function() return HubPages.lootMinQuality == qv end,
                func = function()
                    HubPages.lootMinQuality = qv
                    HubPages.lootScroll = 0
                    if ns.ProgressWindow then ns.ProgressWindow:Refresh() end
                end,
            })
        end
        ns.Menu:Open(btn, items, true, goldPal)
    end)
    qualBtn:SetPoint("LEFT", lootCharBtn, "RIGHT", 5, 0)
    page.qualBtn = qualBtn

    -- Custom Prices filter toggle (with explanatory tooltip)
    local ovBtn = CreateFlatBtn(page, 134, 21, Theme.COLORS.GOLD_YELLOW, function()
        HubPages.lootOnlyOverrides = not HubPages.lootOnlyOverrides
        HubPages.lootScroll = 0
        if ns.ProgressWindow then ns.ProgressWindow:Refresh() end
    end)
    ovBtn:SetPoint("LEFT", qualBtn, "RIGHT", 5, 0)
    ovBtn:SetScript("OnEnter", function(self)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(ns.L["HUB_LOOT_OVERRIDES_TIP"] or "Filter to show only items with a custom price or AH exclusion. Click any item row below to set one.", 1.0, 0.92, 0.65, 1, true)
            GameTooltip:Show()
        end
    end)
    ovBtn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    page.ovBtn = ovBtn

    -- Sort selector pill
    local sortBtn = CreateFilterPill(page, 122, 21, function(btn)
        local opts = {
            { k = "count", key = "HUB_LOOT_SORT_COUNT", fb = "Sort: Looted" },
            { k = "lastLootedAt", key = "HUB_LOOT_SORT_RECENT", fb = "Sort: Recent" },
            { k = "ahUnit", key = "HUB_LOOT_SORT_AH", fb = "Sort: AH Price" },
            { k = "mySale", key = "HUB_LOOT_SORT_MYSALE", fb = "Sort: My Sale" },
            { k = "name", key = "HUB_LOOT_SORT_NAME", fb = "Sort: Name" },
        }
        local items = {}
        for _, o in ipairs(opts) do
            local sk = o.k
            table.insert(items, {
                type = "radio",
                text = ns.L[o.key] or o.fb,
                isChecked = function() return HubPages.lootSortBy == sk end,
                func = function()
                    HubPages.lootSortBy = sk
                    HubPages.lootSortAsc = (sk == "name")
                    HubPages.lootScroll = 0
                    if ns.ProgressWindow then ns.ProgressWindow:Refresh() end
                end,
            })
        end
        ns.Menu:Open(btn, items, true, goldPal)
    end)
    sortBtn:SetPoint("LEFT", ovBtn, "RIGHT", 5, 0)
    page.sortBtn = sortBtn

    -- Search box
    local searchBox = CreateFrame("EditBox", nil, page, BackdropTemplateMixin and "BackdropTemplate" or nil)
    searchBox:SetSize(160, 21)
    searchBox:SetPoint("TOPRIGHT", page, "TOPRIGHT", -12, -4)
    searchBox:SetAutoFocus(false)
    Theme:ApplyFont(searchBox, 0.95, 0.95, 0.95, 11)
    Theme:ApplyCardStyle(searchBox, 0.85, 0.40, Theme.COLORS.HEADER_BLUE, { 0.04, 0.05, 0.07 })
    searchBox:SetTextInsets(6, 6, 0, 0)
    searchBox:SetScript("OnTextChanged", function(self)
        HubPages.lootSearch = self:GetText() or ""
        HubPages.lootScroll = 0
        if ns.ProgressWindow and ns.ProgressWindow:IsShown() then
            ns.ProgressWindow:Refresh()
        end
    end)
    searchBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    searchBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    page.searchBox = searchBox

    -- Summary line
    local summaryBar = page:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(summaryBar, 0.84, 0.88, 0.92, 10)
    Theme:SetSingleLine(summaryBar)
    summaryBar:SetPoint("TOPLEFT", page, "TOPLEFT", 14, -32)
    summaryBar:SetPoint("TOPRIGHT", page, "TOPRIGHT", -14, -32)
    summaryBar:SetJustifyH("LEFT")
    page.summaryBar = summaryBar

    -- Table header
    local hdr = CreateFrame("Frame", nil, page)
    hdr:SetHeight(22)
    hdr:SetPoint("TOPLEFT", page, "TOPLEFT", 12, -52)
    hdr:SetPoint("TOPRIGHT", page, "TOPRIGHT", -12, -52)
    Theme:ApplyCardStyle(hdr, 0.78, 0.35, goldPal.accent, { 0.06, 0.055, 0.04 })

    local lootCols = {
        { x = 28, w = 230, align = "LEFT" },   -- Item
        { x = 264, w = 56, align = "RIGHT" },  -- Count
        { x = 326, w = 76, align = "RIGHT" },  -- Last Seen
        { x = 408, w = 94, align = "RIGHT" },  -- Vendor
        { x = 508, w = 102, align = "RIGHT" }, -- AH / Custom
        { x = 616, w = 112, align = "RIGHT" }, -- My AH Sale
    }
    page.colHeaders = {}
    for i, c in ipairs(lootCols) do
        local fs = hdr:CreateFontString(nil, "OVERLAY")
        Theme:ApplyFont(fs, goldPal.accentBright[1], goldPal.accentBright[2], goldPal.accentBright[3], 10)
        Theme:SetSingleLine(fs)
        fs:SetPoint("LEFT", hdr, "LEFT", c.x, 0)
        fs:SetWidth(c.w)
        fs:SetJustifyH(c.align)
        page.colHeaders[i] = fs
    end

    local body = CreateFrame("Frame", nil, page)
    body:SetPoint("TOPLEFT", hdr, "BOTTOMLEFT", 0, -2)
    body:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -12, 8)
    Theme:ApplyCardStyle(body, 0.55, 0.25, goldPal.accent, { 0.035, 0.04, 0.05 })
    body:EnableMouseWheel(true)
    body:SetScript("OnMouseWheel", function(_, delta)
        if delta > 0 then
            HubPages.lootScroll = math.max(0, HubPages.lootScroll - 2)
        else
            HubPages.lootScroll = HubPages.lootScroll + 2
        end
        if ns.ProgressWindow then ns.ProgressWindow:Refresh() end
    end)

    page.scrollBar = Theme:CreateScrollBar(body, goldPal.accent, function(newOffset)
        HubPages.lootScroll = newOffset
        if ns.ProgressWindow then ns.ProgressWindow:Refresh() end
    end)

    local emptyText = body:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(emptyText, 0.58, 0.64, 0.72, 11)
    emptyText:SetPoint("CENTER", body, "CENTER", 0, 0)
    page.emptyText = emptyText

    page.rows = {}
    for i = 1, LOOT_VISIBLE_ROWS do
        local row = CreateFrame("Button", nil, body)
        row:SetHeight(LOOT_ROW_H)
        row:SetPoint("TOPLEFT", body, "TOPLEFT", 2, -2 - ((i - 1) * LOOT_ROW_H))
        row:SetPoint("TOPRIGHT", body, "TOPRIGHT", -2, -2 - ((i - 1) * LOOT_ROW_H))
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")

        local rBg = Theme:CreateSolidTexture(row, "BACKGROUND", 1, 1, 1, (i % 2 == 0) and 0.035 or 0.0)
        rBg:SetAllPoints(row)
        local rHover = Theme:CreateSolidTexture(row, "HIGHLIGHT", goldPal.accent[1], goldPal.accent[2], goldPal.accent[3], 0.14)
        rHover:SetAllPoints(row)

        local icon = row:CreateTexture(nil, "ARTWORK")
        icon:SetSize(16, 16)
        icon:SetPoint("LEFT", row, "LEFT", 6, 0)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        row.icon = icon

        row.cols = {}
        for j, c in ipairs(lootCols) do
            local fs = row:CreateFontString(nil, "OVERLAY")
            Theme:ApplyFont(fs, 0.92, 0.92, 0.92, 10)
            Theme:SetSingleLine(fs)
            fs:SetPoint("LEFT", row, "LEFT", c.x - 2, 0)
            fs:SetWidth(c.w)
            fs:SetJustifyH(c.align)
            row.cols[j] = fs
        end

        row:SetScript("OnEnter", function(self)
            if self.itemData and self.itemData.itemLink and GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                pcall(GameTooltip.SetHyperlink, GameTooltip, self.itemData.itemLink)
                GameTooltip:Show()
            end
        end)
        row:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)
        row:SetScript("OnClick", function(self)
            if not self.itemData then return end
            if type(IsShiftKeyDown) == "function" and IsShiftKeyDown() and self.itemData.itemLink then
                if ChatEdit_InsertLink then
                    ChatEdit_InsertLink(self.itemData.itemLink)
                end
                return
            end
            OpenLootItemMenu(self, self.itemData)
        end)

        row:Hide()
        page.rows[i] = row
    end

    return page
end

function HubPages:RefreshLoot(page)
    if not page or not ns.LootLedger then return end
    local L = ns.L

    local lcText = (self.lootChar == "ALL") and (L["HUB_CHAR_ALL_SHORT"] or "Char: All") or self.lootChar
    page.lootCharBtn.label:SetText(lcText)

    local qLabel = (self.lootMinQuality == 1 and (L["HUB_LOOT_QUAL_1"] or "Common+"))
        or (self.lootMinQuality == 2 and (L["HUB_LOOT_QUAL_2"] or "Uncommon+"))
        or (self.lootMinQuality == 3 and (L["HUB_LOOT_QUAL_3"] or "Rare+"))
        or (self.lootMinQuality == 4 and (L["HUB_LOOT_QUAL_4"] or "Epic+"))
        or (L["HUB_LOOT_QUAL_ALL"] or "Quality: All")
    page.qualBtn.label:SetText(qLabel)

    page.ovBtn.label:SetText(string.format("%s (%d)", L["HUB_LOOT_OVERRIDES"] or "Overrides", ns.LootLedger:GetOverrideCount()))
    SetFlatSelected(page.ovBtn, self.lootOnlyOverrides)

    local sLabel = (self.lootSortBy == "lastLootedAt" and (L["HUB_LOOT_SORT_RECENT"] or "Sort: Recent"))
        or (self.lootSortBy == "ahUnit" and (L["HUB_LOOT_SORT_AH"] or "Sort: AH Price"))
        or (self.lootSortBy == "mySale" and (L["HUB_LOOT_SORT_MYSALE"] or "Sort: My Sale"))
        or (self.lootSortBy == "name" and (L["HUB_LOOT_SORT_NAME"] or "Sort: Name"))
        or (L["HUB_LOOT_SORT_COUNT"] or "Sort: Looted")
    page.sortBtn.label:SetText(sLabel)

    page.colHeaders[1]:SetText(L["HUB_LOOT_COL_ITEM"] or "ITEM")
    page.colHeaders[2]:SetText(L["HUB_LOOT_COL_COUNT"] or "LOOTED")
    page.colHeaders[3]:SetText(L["HUB_LOOT_COL_LAST"] or "LAST")
    page.colHeaders[4]:SetText(L["HUB_LOOT_COL_VENDOR"] or "VENDOR")
    page.colHeaders[5]:SetText(L["HUB_LOOT_COL_AH"] or "AH / PRICE")
    page.colHeaders[6]:SetText(L["HUB_LOOT_COL_MYSALE"] or "MY AH SALE")

    local items, totalQty = ns.LootLedger:GetItems({
        charKey = self.lootChar,
        minQuality = self.lootMinQuality,
        onlyOverrides = self.lootOnlyOverrides,
        search = self.lootSearch,
        sortBy = self.lootSortBy,
        sortAsc = self.lootSortAsc,
    })

    page.summaryBar:SetText(string.format(
        L["HUB_LOOT_SUMMARY_FMT"] or "%s items looted (%d unique) · Click any item to set custom price or exclude from AH",
        Format.Number(totalQty), #items
    ))

    local maxScroll = math.max(0, #items - LOOT_VISIBLE_ROWS)
    if self.lootScroll > maxScroll then
        self.lootScroll = maxScroll
    end
    if page.scrollBar then
        page.scrollBar:Update(self.lootScroll, LOOT_VISIBLE_ROWS, #items)
    end

    if #items == 0 then
        if self.lootOnlyOverrides then
            page.emptyText:SetText(L["HUB_LOOT_EMPTY_OVERRIDES"] or "No custom prices set yet. Uncheck this filter and click any item to set one.")
        else
            page.emptyText:SetText(L["HUB_LOOT_EMPTY"] or "No looted items recorded yet.")
        end
        page.emptyText:Show()
        for i = 1, LOOT_VISIBLE_ROWS do page.rows[i]:Hide() end
    else
        page.emptyText:Hide()
        for i = 1, LOOT_VISIBLE_ROWS do
            local item = items[i + self.lootScroll]
            local row = page.rows[i]
            if item then
                row.itemData = item
                row.icon:SetTexture(item.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
                local qc = QUALITY_COLORS[item.quality or 1] or QUALITY_COLORS[1]
                row.cols[1]:SetText(item.name)
                row.cols[1]:SetTextColor(qc[1], qc[2], qc[3])
                row.cols[2]:SetText(Format.Number(item.count or 0))
                row.cols[3]:SetText("|cff8899aa" .. FormatRelativeTime(item.lastLootedAt) .. "|r")
                row.cols[4]:SetText((item.vendorUnit > 0) and Format.Money(item.vendorUnit) or "|cff667788-|r")

                local ov = item.override
                if ov and ov.mode == "custom" then
                    row.cols[5]:SetText("|cff66e0ff*" .. Format.Money(ov.copper or 0) .. "|r")
                elseif ov and ov.mode == "vendor_only" then
                    row.cols[5]:SetText("|cff99a8b8" .. (L["HUB_LOOT_TAG_VENDOR"] or "Vendor only") .. "|r")
                elseif ov and ov.mode == "ignore" then
                    row.cols[5]:SetText("|cffff6b6b" .. (L["HUB_LOOT_TAG_IGNORED"] or "Ignored") .. "|r")
                elseif item.ahUnit > 0 then
                    row.cols[5]:SetText("|cffffd647" .. Format.Money(item.ahUnit) .. "|r")
                else
                    row.cols[5]:SetText("|cff667788-|r")
                end

                if item.ahSale and (item.ahSale.totalCopper or 0) > 0 then
                    row.cols[6]:SetText(string.format("|cff55ee77%dx|r %s", item.ahSale.count or 1, Format.Money(item.ahSale.totalCopper)))
                else
                    row.cols[6]:SetText("|cff667788-|r")
                end
                row:Show()
            else
                row.itemData = nil
                row:Hide()
            end
        end
    end
end
