local _, ns = ...

local Format = ns.Format
local Price = ns.Price

local function Readable(val)
    if ns.Compat and ns.Compat.Readable then
        return ns.Compat.Readable(val)
    end
    if val == nil or (type(issecretvalue) == "function" and issecretvalue(val) == true) then
        return nil
    end
    return val
end

local POPUP_KEY = "XPTRACKERFOREVER_SET_GOLD_GOAL"

local function BuildLootPattern(template, isMultiple)
    if not template then
        return nil
    end
    local p = template:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
    if isMultiple then
        p = p:gsub("%%%%1%%%$s", "(.+)"):gsub("%%%%s", "(.+)", 1)
        p = p:gsub("%%%%2%%%$d", "(%%d+)"):gsub("%%%%d", "(%%d+)", 1)
    else
        p = p:gsub("%%%%1%%%$s", "(.+)"):gsub("%%%%s", "(.+)", 1)
    end
    return "^" .. p .. "$"
end

local multiLootPatterns = {}
local singleLootPatterns = {}

local function RegisterLootPattern(list, template, isMultiple)
    local pat = BuildLootPattern(template, isMultiple)
    if pat then
        table.insert(list, pat)
    end
end

RegisterLootPattern(multiLootPatterns, LOOT_ITEM_SELF_MULTIPLE, true)
RegisterLootPattern(multiLootPatterns, LOOT_ITEM_PUSHED_SELF_MULTIPLE, true)
RegisterLootPattern(singleLootPatterns, LOOT_ITEM_SELF, false)
RegisterLootPattern(singleLootPatterns, LOOT_ITEM_PUSHED_SELF, false)

local function ParseSelfLootMessage(msg)
    msg = Readable(msg)
    if type(msg) ~= "string" or not msg:find("|Hitem:", 1, true) then
        return nil, nil
    end

    for _, pat in ipairs(multiLootPatterns) do
        local itemText, qtyStr = msg:match(pat)
        local qty = tonumber(qtyStr)
        if itemText and qty and qty > 0 then
            local itemLink = itemText:match("(|c%x+|Hitem:.-|h%[.-%]|h|r)") or itemText:match("(|Hitem:.-|h%[.-%]|h)")
            if itemLink then
                return itemLink, qty
            end
        end
    end

    for _, pat in ipairs(singleLootPatterns) do
        local itemText = msg:match(pat)
        if itemText then
            local itemLink = itemText:match("(|c%x+|Hitem:.-|h%[.-%]|h|r)") or itemText:match("(|Hitem:.-|h%[.-%]|h)")
            if itemLink then
                return itemLink, 1
            end
        end
    end

    return nil, nil
end

local GoldModule = {
    order = 20,
    themeId = "gold",
    titleKey = "MODULE_GOLD_TITLE",
    shortTitleKey = "MODULE_GOLD_SHORT",
    defaultEnabled = true,
    defaultMinimizedMetric = "liquidGoldPerHour",
    events = {
        "PLAYER_MONEY",
        "CHAT_MSG_LOOT",
        "BAG_UPDATE_DELAYED",
        "MAIL_SHOW",
        "MAIL_CLOSED",
        "MAIL_INBOX_UPDATE",
    },

    -- Runtime session state
    sessionAccumulated = 0,
    sessionSegmentStart = nil,
    lastMoney = 0,
    sessionEarned = 0,
    sessionSpent = 0,
    sessionNet = 0,
    lootedItemsValue = 0,
    lootLog = {},
    lootByLink = {},
    bagVendorValue = 0,
    bagScanPending = false,
    lastChange = 0,
    displayedLiquidPerHour = 0,
    displayedTotalPerHour = 0,

    -- Mailbox gold filtering state
    mailOpen = false,
    mailClosedAt = 0,
    inboxSnapshot = {},
    pendingAHCredit = 0,
    pendingAHCreditExpires = 0,
    mailHooksRegistered = false,
    lastFilteredMoneyEvent = nil,
}

function GoldModule:GetSessionElapsed()
    local elapsed = self.sessionAccumulated or 0
    if self.sessionSegmentStart and not (ns.Session and ns.Session:IsPaused()) then
        elapsed = elapsed + math.max(0, GetTime() - self.sessionSegmentStart)
    end
    return elapsed
end

function GoldModule:GetLootLog()
    return self.lootLog
end

function GoldModule:ClearLootLog()
    self.lootLog = {}
    self.lootByLink = {}
    self.lootedItemsValue = 0
    self:RecalculateRates()
    if ns.StackManager then
        ns.StackManager:RefreshModuleValues(self.id)
    end
    if ns.LootLogWindow then
        ns.LootLogWindow:Refresh()
    end
end

local function GetCurrentRealmKey()
    return (type(GetRealmName) == "function" and GetRealmName()) or "DefaultRealm"
end

local function GetCurrentCharKey()
    return (type(UnitName) == "function" and UnitName("player")) or "Player"
end

function GoldModule:UpdateCharacterGoldCache()
    local modDB = ns.DB:GetModuleDB(self.id)
    modDB.realmCharacters = modDB.realmCharacters or {}
    local realm = GetCurrentRealmKey()
    local charName = GetCurrentCharKey()
    modDB.realmCharacters[realm] = modDB.realmCharacters[realm] or {}
    modDB.realmCharacters[realm][charName] = (GetMoney and GetMoney()) or 0
end

function GoldModule:GetRealmTotalCopper()
    local modDB = ns.DB:GetModuleDB(self.id)
    local realm = GetCurrentRealmKey()
    local currentChar = GetCurrentCharKey()
    local currentMoney = (GetMoney and GetMoney()) or 0

    local realmTable = modDB.realmCharacters and modDB.realmCharacters[realm]
    if not realmTable then
        return currentMoney
    end

    local total = currentMoney
    for charName, copper in pairs(realmTable) do
        if charName ~= currentChar and type(copper) == "number" then
            total = total + copper
        end
    end
    return total
end

function GoldModule:GetPriceSource()
    local modDB = ns.DB:GetModuleDB(self.id)
    return modDB.priceSource or "auto"
end

function GoldModule:SetPriceSource(source)
    local modDB = ns.DB:GetModuleDB(self.id)
    modDB.priceSource = source or "auto"
    if ns.StackManager then
        ns.StackManager:RefreshModuleValues(self.id)
    end
end

function GoldModule:GetGoalCopper()
    local modDB = ns.DB:GetModuleDB(self.id)
    return tonumber(modDB.goalCopper) or 0
end

function GoldModule:SetGoalGold(goldAmount, announce)
    local modDB = ns.DB:GetModuleDB(self.id)
    local numGold = tonumber(goldAmount) or 0

    if numGold <= 0 then
        modDB.goalCopper = 0
        if announce then
            ns:Print(ns.L["GOLD_CHAT_GOAL_CLEARED"])
        end
    else
        local copper = math.floor((numGold * 10000) + 0.5)
        modDB.goalCopper = copper
        -- Automatically reveal the goal indicators so the user sees progress immediately
        modDB.visible = modDB.visible or {}
        modDB.visible.goldGoal = true
        modDB.visible.remainingToGoal = true
        modDB.visible.timeToGoal = true
        if announce then
            ns:Print(string.format(ns.L["GOLD_CHAT_GOAL_SET_FMT"], Format.Money(copper)))
        end
    end

    if ns.StackManager then
        ns.StackManager:RelayoutModule(self.id)
        ns.StackManager:RefreshModuleValues(self.id)
    end
end

function GoldModule:OpenGoalPrompt()
    if not StaticPopupDialogs or not StaticPopup_Show then
        return
    end

    if not StaticPopupDialogs[POPUP_KEY] then
        StaticPopupDialogs[POPUP_KEY] = {
            text = ns.L["GOLD_POPUP_PROMPT"],
            button1 = ACCEPT or "Accept",
            button2 = CANCEL or "Cancel",
            hasEditBox = true,
            maxLetters = 10,
            OnShow = function(dialog)
                local textObj = (dialog.GetTextFontString and dialog:GetTextFontString()) or dialog.Text or dialog.text
                if textObj and textObj.SetText then
                    textObj:SetText(ns.L["GOLD_POPUP_PROMPT"])
                end
                local eb = (dialog.GetEditBox and dialog:GetEditBox()) or dialog.editBox or dialog.EditBox
                if eb then
                    local currentGoldGoal = math.floor(GoldModule:GetGoalCopper() / 10000)
                    eb:SetText(currentGoldGoal > 0 and tostring(currentGoldGoal) or "")
                    eb:HighlightText()
                    eb:SetFocus()
                end
            end,
            OnAccept = function(dialog)
                local eb = (dialog.GetEditBox and dialog:GetEditBox()) or dialog.editBox or dialog.EditBox
                local raw = eb and eb:GetText() or "0"
                local cleaned = raw:gsub("[^%d%.]", "")
                GoldModule:SetGoalGold(tonumber(cleaned) or 0, true)
            end,
            EditBoxOnEnterPressed = function(eb)
                local parent = eb:GetParent()
                local raw = eb:GetText() or "0"
                local cleaned = raw:gsub("[^%d%.]", "")
                GoldModule:SetGoalGold(tonumber(cleaned) or 0, true)
                if parent and parent.Hide then
                    parent:Hide()
                end
            end,
            EditBoxOnEscapePressed = function(eb)
                local parent = eb:GetParent()
                if parent and parent.Hide then
                    parent:Hide()
                end
            end,
            timeout = 0,
            whileDead = true,
            hideOnEscape = true,
            preferredIndex = 3,
        }
    end

    StaticPopupDialogs[POPUP_KEY].text = ns.L["GOLD_POPUP_PROMPT"]
    StaticPopup_Show(POPUP_KEY)
end

GoldModule.metrics = {
    -- Group 1: Time & Wallet
    {
        key = "sessionTime",
        labelKey = "GOLD_METRIC_SESSION_TIME_LABEL",
        shortLabelKey = "GOLD_METRIC_SESSION_TIME_SHORT",
        menuLabelKey = "GOLD_METRIC_SESSION_TIME_MENU",
        group = 1,
        default = true,
        valueColor = { 0.15, 0.95, 0.15 },
        getText = function(self)
            return Format.Time(self:GetSessionElapsed())
        end,
    },
    {
        key = "currentGold",
        labelKey = "GOLD_METRIC_CURRENT_LABEL",
        shortLabelKey = "GOLD_METRIC_CURRENT_SHORT",
        menuLabelKey = "GOLD_METRIC_CURRENT_MENU",
        group = 1,
        default = true,
        getText = function()
            return Format.Money((GetMoney and GetMoney()) or 0)
        end,
    },
    {
        key = "realmGold",
        labelKey = "GOLD_METRIC_REALM_LABEL",
        shortLabelKey = "GOLD_METRIC_REALM_SHORT",
        menuLabelKey = "GOLD_METRIC_REALM_MENU",
        group = 1,
        default = false,
        getText = function(self)
            return Format.Money(self:GetRealmTotalCopper())
        end,
    },
    {
        key = "bagVendorValue",
        labelKey = "GOLD_METRIC_BAG_VENDOR_LABEL",
        shortLabelKey = "GOLD_METRIC_BAG_VENDOR_SHORT",
        menuLabelKey = "GOLD_METRIC_BAG_VENDOR_MENU",
        group = 1,
        default = true,
        getText = function(self)
            return Format.Money(self.bagVendorValue or 0)
        end,
    },

    -- Group 2: Cash Flow & Looted Items Value
    {
        key = "sessionEarned",
        labelKey = "GOLD_METRIC_EARNED_LABEL",
        shortLabelKey = "GOLD_METRIC_EARNED_SHORT",
        menuLabelKey = "GOLD_METRIC_EARNED_MENU",
        group = 2,
        default = false,
        getText = function(self)
            return Format.Money(self.sessionEarned, self.sessionEarned > 0)
        end,
        getColor = function(self)
            if self.sessionEarned > 0 then
                return 0.20, 1.00, 0.20
            end
            return 1, 1, 1
        end,
    },
    {
        key = "sessionSpent",
        labelKey = "GOLD_METRIC_SPENT_LABEL",
        shortLabelKey = "GOLD_METRIC_SPENT_SHORT",
        menuLabelKey = "GOLD_METRIC_SPENT_MENU",
        group = 2,
        default = false,
        getText = function(self)
            if self.sessionSpent > 0 then
                return "-" .. Format.Money(self.sessionSpent)
            end
            return Format.Money(0)
        end,
        getColor = function(self)
            if self.sessionSpent > 0 then
                return 1.00, 0.42, 0.42
            end
            return 1, 1, 1
        end,
    },
    {
        key = "sessionNet",
        labelKey = "GOLD_METRIC_NET_LABEL",
        shortLabelKey = "GOLD_METRIC_NET_SHORT",
        menuLabelKey = "GOLD_METRIC_NET_MENU",
        group = 2,
        default = true,
        getText = function(self)
            return Format.Money(self.sessionNet, true)
        end,
        getColor = function(self)
            if self.sessionNet > 0 then
                return 0.20, 1.00, 0.20
            elseif self.sessionNet < 0 then
                return 1.00, 0.42, 0.42
            end
            return 1, 1, 1
        end,
    },
    {
        key = "lootedValue",
        labelKey = "GOLD_METRIC_LOOTED_LABEL",
        shortLabelKey = "GOLD_METRIC_LOOTED_SHORT",
        menuLabelKey = "GOLD_METRIC_LOOTED_MENU",
        group = 2,
        default = true,
        getText = function(self)
            return Format.Money(self.lootedItemsValue)
        end,
    },

    -- Group 3: Rates & Gold Goal
    {
        key = "lastChange",
        labelKey = "GOLD_METRIC_LAST_CHANGE_LABEL",
        shortLabelKey = "GOLD_METRIC_LAST_CHANGE_SHORT",
        menuLabelKey = "GOLD_METRIC_LAST_CHANGE_MENU",
        group = 3,
        default = true,
        getText = function(self)
            if self.lastChange ~= 0 then
                return Format.Money(self.lastChange, true)
            end
            return "-"
        end,
        getColor = function(self)
            if self.lastChange > 0 then
                return 0.20, 1.00, 0.20
            elseif self.lastChange < 0 then
                return 1.00, 0.42, 0.42
            end
            return 1, 1, 1
        end,
    },
    {
        key = "liquidGoldPerHour",
        labelKey = "GOLD_METRIC_LIQUID_GPH_LABEL",
        shortLabelKey = "GOLD_METRIC_LIQUID_GPH_SHORT",
        menuLabelKey = "GOLD_METRIC_LIQUID_GPH_MENU",
        group = 3,
        default = true,
        getText = function(self)
            return Format.Money(self.displayedLiquidPerHour)
        end,
        getColor = function(self)
            if self.displayedLiquidPerHour < 0 then
                return 1.00, 0.42, 0.42
            end
            return 1, 1, 1
        end,
    },
    {
        key = "totalValuePerHour",
        labelKey = "GOLD_METRIC_TOTAL_GPH_LABEL",
        shortLabelKey = "GOLD_METRIC_TOTAL_GPH_SHORT",
        menuLabelKey = "GOLD_METRIC_TOTAL_GPH_MENU",
        group = 3,
        default = false,
        getText = function(self)
            return Format.Money(self.displayedTotalPerHour)
        end,
    },
    {
        key = "goldGoal",
        labelKey = "GOLD_METRIC_GOAL_LABEL",
        shortLabelKey = "GOLD_METRIC_GOAL_SHORT",
        menuLabelKey = "GOLD_METRIC_GOAL_MENU",
        group = 3,
        default = false,
        getText = function(self)
            local goal = self:GetGoalCopper()
            if goal <= 0 then
                return ns.L["GOLD_GOAL_NOT_SET"]
            end
            return Format.Money(goal)
        end,
    },
    {
        key = "remainingToGoal",
        labelKey = "GOLD_METRIC_REM_GOAL_LABEL",
        shortLabelKey = "GOLD_METRIC_REM_GOAL_SHORT",
        menuLabelKey = "GOLD_METRIC_REM_GOAL_MENU",
        group = 3,
        default = false,
        getText = function(self)
            local goal = self:GetGoalCopper()
            if goal <= 0 then
                return "-"
            end
            local current = (GetMoney and GetMoney()) or 0
            if current >= goal then
                return ns.L["GOLD_GOAL_REACHED"]
            end
            local rem = goal - current
            local pct = math.min(100, (current / goal) * 100)
            return string.format("%s (%.1f%%)", Format.Money(rem), pct)
        end,
        getColor = function(self)
            local goal = self:GetGoalCopper()
            if goal > 0 and ((GetMoney and GetMoney()) or 0) >= goal then
                return 0.20, 1.00, 0.20
            end
            return 1, 1, 1
        end,
    },
    {
        key = "timeToGoal",
        labelKey = "GOLD_METRIC_TTL_GOAL_LABEL",
        shortLabelKey = "GOLD_METRIC_TTL_GOAL_SHORT",
        menuLabelKey = "GOLD_METRIC_TTL_GOAL_MENU",
        group = 3,
        default = false,
        getText = function(self)
            local goal = self:GetGoalCopper()
            if goal <= 0 then
                return "-"
            end
            local current = (GetMoney and GetMoney()) or 0
            if current >= goal then
                return "0m"
            end
            local rem = goal - current
            local useTotal = ns.DB:IsMetricEnabled(self.id, "totalValuePerHour")
            local rate = useTotal and self.displayedTotalPerHour or self.displayedLiquidPerHour
            if rate and rate > 0 then
                return Format.Duration((rem / rate) * 3600)
            end
            return "-"
        end,
    },
}

function GoldModule:OnInit()
    local modDB = ns.DB:GetModuleDB(self.id)
    modDB.priceSource = modDB.priceSource or "auto"
    modDB.goalCopper = tonumber(modDB.goalCopper) or 0
    modDB.realmCharacters = modDB.realmCharacters or {}
end

function GoldModule:ScanBagVendorValue(silentRefresh)
    local getNumSlots = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
    local getItemInfoContainer = (C_Container and C_Container.GetContainerItemInfo) or GetContainerItemInfo
    local getItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo

    if not getNumSlots or not getItemInfoContainer or not getItemInfo then
        return
    end

    local maxBag = NUM_TOTAL_EQUIPPED_BAG_SLOTS
        or (Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag)
        or NUM_BAG_SLOTS
        or 4
    local totalCopper = 0
    local hasUncachedItem = false

    for bag = 0, maxBag do
        local numSlots = getNumSlots(bag) or 0
        for slot = 1, numSlots do
            local itemLink, itemID, stackCount

            if C_Container and C_Container.GetContainerItemInfo then
                local info = C_Container.GetContainerItemInfo(bag, slot)
                if info then
                    itemLink = info.hyperlink
                    itemID = info.itemID
                    stackCount = info.stackCount or 1
                end
            else
                local _, count, _, _, _, _, link, _, _, id = GetContainerItemInfo(bag, slot)
                if link or id then
                    itemLink = link
                    itemID = id
                    stackCount = count or 1
                end
            end

            local lookup = itemLink or itemID
            if lookup and stackCount and stackCount > 0 then
                local itemName, _, _, _, _, _, _, _, _, _, vendorPrice = getItemInfo(lookup)
                if itemName then
                    vendorPrice = tonumber(vendorPrice) or 0
                    if vendorPrice > 0 then
                        totalCopper = totalCopper + (vendorPrice * stackCount)
                    end
                else
                    hasUncachedItem = true
                    if itemID and Item and type(Item.CreateFromItemID) == "function" then
                        pcall(Item.CreateFromItemID, Item, itemID)
                    end
                end
            end
        end
    end

    self.bagVendorValue = totalCopper

    if hasUncachedItem and not self.bagScanPending and C_Timer and C_Timer.After then
        self.bagScanPending = true
        C_Timer.After(0.4, function()
            self.bagScanPending = false
            self:ScanBagVendorValue(false)
        end)
    end

    if not silentRefresh and ns.StackManager then
        ns.StackManager:RefreshModuleValues(self.id)
    end
end

function GoldModule:GetChatLootPriceMode()
    local modDB = ns.DB:GetModuleDB(self.id)
    local mode = modDB.chatLootPriceMode
    if mode ~= "ah" and mode ~= "vendor" and mode ~= "off" then
        mode = "ah"
        modDB.chatLootPriceMode = mode
    end
    return mode
end

function GoldModule:SetChatLootPriceMode(mode)
    if mode ~= "ah" and mode ~= "vendor" and mode ~= "off" then
        mode = "ah"
    end
    local modDB = ns.DB:GetModuleDB(self.id)
    modDB.chatLootPriceMode = mode
end

function GoldModule:GetMailboxMode()
    local modDB = ns.DB:GetModuleDB(self.id)
    local mode = modDB.mailboxMode
    if mode ~= "all" and mode ~= "ah_only" and mode ~= "none" then
        mode = "all"
        modDB.mailboxMode = mode
    end
    return mode
end

function GoldModule:SetMailboxMode(mode)
    if mode ~= "all" and mode ~= "ah_only" and mode ~= "none" then
        mode = "all"
    end
    local modDB = ns.DB:GetModuleDB(self.id)
    modDB.mailboxMode = mode
end

local ahSubjectPatterns = {}
local function RegisterAHSubjectPattern(template)
    if type(template) ~= "string" or template == "" then
        return
    end
    local p = template:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
    p = p:gsub("%%%%1%%%$s", ".*"):gsub("%%%%s", ".*")
    table.insert(ahSubjectPatterns, "^" .. p .. "$")
end

RegisterAHSubjectPattern(AUCTION_SOLD_MAIL_SUBJECT)
RegisterAHSubjectPattern(AUCTION_OUTBID_MAIL_SUBJECT)
RegisterAHSubjectPattern(AUCTION_REMOVED_MAIL_SUBJECT)
RegisterAHSubjectPattern(AUCTION_EXPIRED_MAIL_SUBJECT)
RegisterAHSubjectPattern(AUCTION_WON_MAIL_SUBJECT)
RegisterAHSubjectPattern(AUCTION_INVOICE_MAIL_SUBJECT)

local function IsAuctionHouseSender(sender)
    if type(sender) ~= "string" or sender == "" then
        return false
    end
    local lower = sender:lower()
    if type(AUCTION_HOUSE) == "string" and AUCTION_HOUSE ~= "" and lower:find(AUCTION_HOUSE:lower(), 1, true) then
        return true
    end
    if type(BUTTON_LAG_AUCTIONHOUSE) == "string" and BUTTON_LAG_AUCTIONHOUSE ~= "" and lower:find(BUTTON_LAG_AUCTIONHOUSE:lower(), 1, true) then
        return true
    end
    if lower:find("auction house", 1, true) or lower:find("casa de subastas", 1, true) then
        return true
    end
    if lower:find("black market", 1, true) or lower:find("mercado negro", 1, true) then
        return true
    end
    return false
end

local function IsAuctionHouseMail(index)
    if type(index) ~= "number" or index < 1 then
        return false
    end

    if type(GetInboxInvoiceInfo) == "function" then
        local ok, invoiceType = pcall(GetInboxInvoiceInfo, index)
        if ok and type(invoiceType) == "string" and invoiceType ~= "" then
            return true
        end
    end

    if type(GetInboxHeaderInfo) == "function" then
        local ok, _, _, sender, subject, _, _, _, _, _, _, _, canReply = pcall(GetInboxHeaderInfo, index)
        if ok and not canReply then
            if IsAuctionHouseSender(sender) then
                return true
            end
            if type(subject) == "string" and subject ~= "" then
                for _, pat in ipairs(ahSubjectPatterns) do
                    if subject:match(pat) then
                        return true
                    end
                end
            end
        end
    end

    return false
end

function GoldModule:RefreshInboxSnapshot()
    local snap = {}
    if type(GetInboxNumItems) == "function" and type(GetInboxHeaderInfo) == "function" then
        local numItems = GetInboxNumItems() or 0
        for i = 1, numItems do
            local ok, _, _, _, _, money = pcall(GetInboxHeaderInfo, i)
            if ok then
                snap[i] = {
                    money = tonumber(money) or 0,
                    isAH = IsAuctionHouseMail(i),
                }
            end
        end
    end
    self.inboxSnapshot = snap
end

function GoldModule:OnInboxMoneyTaken(index)
    if type(index) ~= "number" or index < 1 then
        return
    end

    local money = 0
    local isAH = false

    if type(GetInboxHeaderInfo) == "function" then
        local ok, _, _, _, _, liveMoney = pcall(GetInboxHeaderInfo, index)
        if ok and tonumber(liveMoney) and tonumber(liveMoney) > 0 then
            money = tonumber(liveMoney)
            isAH = IsAuctionHouseMail(index)
        end
    end

    local cached = self.inboxSnapshot and self.inboxSnapshot[index]
    if money <= 0 and cached and (cached.money or 0) > 0 then
        money = cached.money
        isAH = cached.isAH == true
    end

    if isAH and money > 0 then
        local now = GetTime()
        if now > (self.pendingAHCreditExpires or 0) then
            self.pendingAHCredit = 0
        end
        self.pendingAHCredit = (self.pendingAHCredit or 0) + money
        self.pendingAHCreditExpires = now + 5
        if cached then
            cached.money = 0
        end
    end
end

function GoldModule:IsMailboxContextActive()
    if self.mailOpen then
        return true
    end
    if MailFrame and type(MailFrame.IsShown) == "function" and MailFrame:IsShown() then
        return true
    end
    if (self.mailClosedAt or 0) > 0 and (GetTime() - self.mailClosedAt) <= 0.4 then
        return true
    end
    return false
end

function GoldModule:FilterMailboxDelta(curMoney, delta)
    if not delta or delta == 0 then
        return 0
    end

    local now = GetTime()
    local last = self.lastFilteredMoneyEvent
    if last and last.curMoney == curMoney and last.delta == delta and (now - last.t) < 0.05 then
        return last.allowed
    end

    local mode = self:GetMailboxMode()
    local allowed = delta

    if mode ~= "all" and self:IsMailboxContextActive() then
        if mode == "none" then
            allowed = 0
        elseif mode == "ah_only" then
            if delta < 0 then
                allowed = 0
            else
                if now > (self.pendingAHCreditExpires or 0) then
                    self.pendingAHCredit = 0
                end
                if (self.pendingAHCredit or 0) > 0 then
                    allowed = math.min(delta, self.pendingAHCredit)
                    self.pendingAHCredit = math.max(0, self.pendingAHCredit - allowed)
                else
                    allowed = 0
                end
            end
        end
    end

    self.lastFilteredMoneyEvent = {
        t = now,
        curMoney = curMoney,
        delta = delta,
        allowed = allowed,
    }
    return allowed
end

function GoldModule:MAIL_SHOW()
    self.mailOpen = true
    self.mailClosedAt = 0
    self:RefreshInboxSnapshot()
end

function GoldModule:MAIL_CLOSED()
    self.mailOpen = false
    self.mailClosedAt = GetTime()
end

function GoldModule:MAIL_INBOX_UPDATE()
    if self.mailOpen or (MailFrame and type(MailFrame.IsShown) == "function" and MailFrame:IsShown()) then
        self:RefreshInboxSnapshot()
    end
end

local function LootChatMessageFilter(_, _, msg, ...)
    if type(msg) ~= "string" or msg:find("BananaFarm", 1, true) then
        return false
    end

    local mode = GoldModule:GetChatLootPriceMode()
    if mode == "off" then
        return false
    end

    local itemLink, qty = ParseSelfLootMessage(msg)
    if not itemLink or not qty or qty <= 0 then
        return false
    end

    local preferred = (mode == "vendor") and "vendor" or "auto"
    local unitVal, usedSrc, isCached = Price:EvaluateItemSync(itemLink, preferred)
    if not isCached or not unitVal or unitVal <= 0 then
        return false
    end

    local totalVal = unitVal * qty
    local isAH = (usedSrc ~= "vendor")
    local badge = isAH
        and ("|cff88ccff[" .. (ns.L["GOLD_SOURCE_SHORT_TSM"] or "AH") .. "]|r")
        or ("|cffaaaaaa[" .. (ns.L["GOLD_SOURCE_SHORT_VENDOR"] or "Vendor") .. "]|r")

    local newMsg = "|cfff5d742BananaFarm|r " .. msg .. " " .. Format.Money(totalVal) .. " " .. badge
    return false, newMsg, ...
end

function GoldModule:OnEnteringWorld(isInitialLogin, isReloadingUi)
    if not self.chatLootFilterRegistered then
        local addFilter = ChatFrame_AddMessageEventFilter
            or (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter)
        if type(addFilter) == "function" then
            self.chatLootFilterRegistered = true
            addFilter("CHAT_MSG_LOOT", LootChatMessageFilter)
        end
    end
    if not self.mailHooksRegistered and type(hooksecurefunc) == "function" then
        self.mailHooksRegistered = true
        if type(TakeInboxMoney) == "function" then
            hooksecurefunc("TakeInboxMoney", function(index)
                GoldModule:OnInboxMoneyTaken(index)
            end)
        end
        if type(AutoLootMailItem) == "function" then
            hooksecurefunc("AutoLootMailItem", function(index)
                GoldModule:OnInboxMoneyTaken(index)
            end)
        end
    end
    self:UpdateCharacterGoldCache()
    self:ScanBagVendorValue(true)
    if isInitialLogin or isReloadingUi or (not self.sessionSegmentStart and (self.sessionAccumulated or 0) == 0) then
        self:ResetSession(true)
    end
end

function GoldModule:RecalculateRates()
    local elapsed = self:GetSessionElapsed()
    if elapsed >= 1 then
        self.displayedLiquidPerHour = (self.sessionNet / elapsed) * 3600
        self.displayedTotalPerHour = ((self.sessionNet + self.lootedItemsValue) / elapsed) * 3600
    else
        self.displayedLiquidPerHour = 0
        self.displayedTotalPerHour = 0
    end
end

function GoldModule:ResetSession(silentRefresh)
    self.sessionAccumulated = 0
    self.sessionSegmentStart = (ns.Session and ns.Session:IsPaused()) and nil or GetTime()
    self.lastMoney = (GetMoney and GetMoney()) or 0
    self.sessionEarned = 0
    self.sessionSpent = 0
    self.sessionNet = 0
    self.lootedItemsValue = 0
    self.lootLog = {}
    self.lootByLink = {}
    self.lastChange = 0
    self.displayedLiquidPerHour = 0
    self.displayedTotalPerHour = 0
    self:UpdateCharacterGoldCache()

    if ns.LootLogWindow then
        ns.LootLogWindow:Refresh()
    end
    if not silentRefresh and ns.StackManager then
        ns.StackManager:RefreshModuleValues(self.id)
    end
end

function GoldModule:OnSessionPaused()
    if self.sessionSegmentStart then
        self.sessionAccumulated = (self.sessionAccumulated or 0) + math.max(0, GetTime() - self.sessionSegmentStart)
        self.sessionSegmentStart = nil
    end
end

function GoldModule:OnSessionResumed()
    self.sessionSegmentStart = GetTime()
    self.lastMoney = (GetMoney and GetMoney()) or 0
end

function GoldModule:OnSessionReset()
    self:ResetSession(true)
end

function GoldModule:OnRateTick()
    self:RecalculateRates()
end

function GoldModule:GetHeaderStatus()
    return "[" .. Price:GetActiveSourceShortName(self:GetPriceSource()) .. "]"
end

function GoldModule:GetMenuActions()
    local L = ns.L

    local sourceDefs = {
        { key = "auto", label = L["GOLD_PRICE_AUTO"] },
        { key = "vendor", label = L["GOLD_PRICE_VENDOR"] },
        { key = "tsm", label = L["GOLD_PRICE_TSM"] },
        { key = "auctionator", label = L["GOLD_PRICE_AUCTIONATOR"] },
        { key = "auctioneer", label = L["GOLD_PRICE_AUCTIONEER"] },
    }
    local priceItems = {}
    for _, def in ipairs(sourceDefs) do
        local srcKey = def.key
        local text = def.label
        if srcKey ~= "auto" and srcKey ~= "vendor" and not Price:IsAddonAvailable(srcKey) then
            text = text .. L["GOLD_PRICE_NOT_LOADED"]
        end
        table.insert(priceItems, {
            type = "radio",
            text = text,
            isChecked = function()
                return self:GetPriceSource() == srcKey
            end,
            func = function()
                self:SetPriceSource(srcKey)
            end,
        })
    end

    local goalItems = {
        {
            type = "button",
            text = L["GOLD_MENU_SET_CUSTOM_GOAL"],
            func = function()
                self:OpenGoalPrompt()
            end,
        },
        { type = "divider" },
    }

    local presets = { 100, 500, 1000, 5000, 10000 }
    for _, goldAmt in ipairs(presets) do
        local presetCopper = goldAmt * 10000
        table.insert(goalItems, {
            type = "radio",
            text = Format.Money(presetCopper),
            isChecked = function()
                return self:GetGoalCopper() == presetCopper
            end,
            func = function()
                self:SetGoalGold(goldAmt, true)
            end,
        })
    end

    table.insert(goalItems, { type = "divider" })
    table.insert(goalItems, {
        type = "button",
        text = L["GOLD_MENU_CLEAR_GOAL"],
        func = function()
            self:SetGoalGold(0, true)
        end,
    })

    local chatLootItems = {}
    for _, def in ipairs({
        { key = "ah", label = L["GOLD_CHAT_LOOT_AH"] },
        { key = "vendor", label = L["GOLD_CHAT_LOOT_VENDOR"] },
        { key = "off", label = L["GOLD_CHAT_LOOT_OFF"] },
    }) do
        local mKey = def.key
        table.insert(chatLootItems, {
            type = "radio",
            text = def.label,
            isChecked = function()
                return self:GetChatLootPriceMode() == mKey
            end,
            func = function()
                self:SetChatLootPriceMode(mKey)
            end,
        })
    end

    local mailboxItems = {}
    for _, def in ipairs({
        { key = "all", label = L["GOLD_MAILBOX_ALL"] },
        { key = "ah_only", label = L["GOLD_MAILBOX_AH_ONLY"] },
        { key = "none", label = L["GOLD_MAILBOX_NONE"] },
    }) do
        local mKey = def.key
        table.insert(mailboxItems, {
            type = "radio",
            text = def.label,
            isChecked = function()
                return self:GetMailboxMode() == mKey
            end,
            func = function()
                self:SetMailboxMode(mKey)
            end,
        })
    end

    return {
        {
            type = "button",
            text = L["GOLD_MENU_RESET_SESSION"],
            func = function()
                self:ResetSession(false)
            end,
        },
        {
            type = "button",
            text = L["GOLD_MENU_LOOT_LOG"],
            func = function()
                if ns.LootLogWindow then
                    ns.LootLogWindow:Toggle()
                end
            end,
        },
        {
            type = "submenu",
            text = L["GOLD_MENU_PRICE_SOURCE"],
            items = priceItems,
        },
        {
            type = "submenu",
            text = L["GOLD_CHAT_LOOT_MENU"],
            items = chatLootItems,
        },
        {
            type = "submenu",
            text = L["GOLD_MAILBOX_MENU"],
            items = mailboxItems,
        },
        {
            type = "submenu",
            text = L["GOLD_MENU_GOAL"],
            items = goalItems,
        },
    }
end

function GoldModule:PLAYER_MONEY()
    local currentMoney = (GetMoney and GetMoney()) or 0
    self:UpdateCharacterGoldCache()

    if ns.Session and ns.Session:IsPaused() then
        self.lastMoney = currentMoney
        return
    end

    if not self.sessionSegmentStart and (self.sessionAccumulated or 0) == 0 then
        self:ResetSession(false)
        return
    end

    local delta = currentMoney - self.lastMoney
    self.lastMoney = currentMoney
    delta = self:FilterMailboxDelta(currentMoney, delta)

    if delta ~= 0 then
        if delta > 0 then
            self.sessionEarned = self.sessionEarned + delta
        else
            self.sessionSpent = self.sessionSpent + (-delta)
        end
        self.sessionNet = self.sessionEarned - self.sessionSpent
        self.lastChange = delta

        if self.displayedLiquidPerHour == 0 then
            self:RecalculateRates()
        end
    end

    if ns.StackManager then
        ns.StackManager:RefreshModuleValues(self.id)
    end
end

local function GetLootItemMeta(itemLink)
    local name, quality, icon
    if C_Item and type(C_Item.GetItemInfo) == "function" then
        local ok, n, _, q, _, _, _, _, _, _, tex = pcall(C_Item.GetItemInfo, itemLink)
        if ok then
            name, quality, icon = Readable(n), Readable(q), Readable(tex)
        end
    elseif type(GetItemInfo) == "function" then
        local ok, n, _, q, _, _, _, _, _, _, tex = pcall(GetItemInfo, itemLink)
        if ok then
            name, quality, icon = Readable(n), Readable(q), Readable(tex)
        end
    end
    if not name then
        name = Readable(itemLink:match("%[(.-)%]")) or "Item"
    end
    return name, tonumber(quality) or 1, icon
end

function GoldModule:CHAT_MSG_LOOT(msg)
    if (ns.Session and ns.Session:IsPaused()) or (not self.sessionSegmentStart and (self.sessionAccumulated or 0) == 0) then
        return
    end

    local itemLink, qty = ParseSelfLootMessage(msg)
    if not itemLink or not qty or qty <= 0 then
        return
    end

    local preferredSource = self:GetPriceSource()
    Price:EvaluateItem(itemLink, preferredSource, function(unitCopper, usedSource)
        local unitVal = tonumber(unitCopper) or 0
        local addedVal = unitVal * qty

        local existing = self.lootByLink[itemLink]
        if existing then
            existing.count = existing.count + qty
            existing.unitValue = unitVal
            existing.totalValue = existing.totalValue + addedVal
            existing.source = usedSource or existing.source
            -- Bump most recently looted item to top of list
            for idx, entry in ipairs(self.lootLog) do
                if entry == existing then
                    table.remove(self.lootLog, idx)
                    break
                end
            end
            table.insert(self.lootLog, 1, existing)
        else
            local entry = {
                itemLink = itemLink,
                count = qty,
                unitValue = unitVal,
                totalValue = addedVal,
                source = usedSource or "vendor",
            }
            self.lootByLink[itemLink] = entry
            table.insert(self.lootLog, 1, entry)
        end

        if addedVal > 0 then
            self.lootedItemsValue = self.lootedItemsValue + addedVal
            if self.displayedTotalPerHour == 0 then
                self:RecalculateRates()
            end
        end

        if ns.Toast and ns.Toast.EvaluateLootDrop then
            local itemName, quality, icon = GetLootItemMeta(itemLink)
            ns.Toast:EvaluateLootDrop(itemLink, qty, addedVal, usedSource or "vendor", itemName, quality, icon)
        end

        if ns.StackManager then
            ns.StackManager:RefreshModuleValues(self.id)
        end
        if ns.LootLogWindow then
            ns.LootLogWindow:Refresh()
        end
    end)
end

function GoldModule:BAG_UPDATE_DELAYED()
    self:ScanBagVendorValue(false)
end

ns:RegisterModule("gold", GoldModule)
