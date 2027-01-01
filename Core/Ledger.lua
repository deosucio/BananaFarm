local _, ns = ...

local Compat = ns.Compat

local function Readable(val)
    if Compat and Compat.Readable then
        return Compat.Readable(val)
    end
    if val == nil or (type(issecretvalue) == "function" and issecretvalue(val) == true) then
        return nil
    end
    return val
end

local function IsSecretTable(val)
    if Compat and Compat.IsSecretTable then
        return Compat.IsSecretTable(val)
    end
    return type(issecrettable) == "function" and issecrettable(val) == true
end

local MAX_TRANSACTIONS = 3000
local MAX_AGE_SECONDS = 90 * 86400 -- 90 days rolling retention

local CATEGORY_KEYS = {
    repair = "LEDGER_CAT_REPAIR",
    taxi = "LEDGER_CAT_TAXI",
    vendor = "LEDGER_CAT_VENDOR",
    auction = "LEDGER_CAT_AUCTION",
    mail = "LEDGER_CAT_MAIL",
    quest = "LEDGER_CAT_QUEST",
    loot = "LEDGER_CAT_LOOT",
    trade = "LEDGER_CAT_TRADE",
    trainer = "LEDGER_CAT_TRAINER",
    bank = "LEDGER_CAT_BANK",
    other = "LEDGER_CAT_OTHER",
}

local CATEGORY_COLORS = {
    repair = { 0.95, 0.48, 0.50 },
    taxi = { 0.35, 0.85, 0.72 },
    vendor = { 0.92, 0.82, 0.48 },
    auction = { 1.00, 0.84, 0.25 },
    mail = { 0.55, 0.82, 1.00 },
    quest = { 0.45, 0.95, 0.55 },
    loot = { 0.78, 0.95, 0.45 },
    trade = { 0.78, 0.58, 1.00 },
    trainer = { 0.95, 0.65, 0.40 },
    bank = { 0.65, 0.75, 0.88 },
    other = { 0.72, 0.75, 0.80 },
}

local Ledger = {
    initialized = false,
    hooksInstalled = false,
    lastCopper = nil,

    -- Active UI context flags
    merchantOpen = false,
    mailOpen = false,
    auctionOpen = false,
    taxiOpen = false,
    tradeOpen = false,
    trainerOpen = false,
    guildBankOpen = false,
    lootOpen = false,

    -- Short-lived action timestamps
    recentRepairAt = 0,
    recentTaxiAt = 0,
    recentQuestAt = 0,
    recentLootAt = 0,
    recentLootMoneyAt = 0,
    recentTradeAt = 0,

    -- Mail snapshot & pending AH/mail money capture
    inboxSnapshot = {},
    pendingMailQueue = {},
    callbacks = {},
}
ns.Ledger = Ledger

local function GetNowEpoch()
    if type(time) == "function" then
        return time()
    end
    return 0
end

local function GetDateKey(ts)
    if type(date) == "function" then
        return date("%Y-%m-%d", ts or GetNowEpoch())
    end
    return "unknown"
end

local function GetCharMeta()
    local name = (type(UnitName) == "function" and Readable(UnitName("player"))) or "Unknown"
    local realm = (type(GetRealmName) == "function" and Readable(GetRealmName())) or nil
    if (type(realm) ~= "string" or realm == "") and type(GetNormalizedRealmName) == "function" then
        realm = Readable(GetNormalizedRealmName())
    end
    local faction = (type(UnitFactionGroup) == "function" and Readable(UnitFactionGroup("player"))) or "Neutral"
    local _, classFile = nil, nil
    if type(UnitClass) == "function" then
        local _, cf = UnitClass("player")
        classFile = Readable(cf)
    end
    local charKey = (type(realm) == "string" and realm ~= "") and (name .. "-" .. realm) or name
    return charKey, name, (realm or ""), faction, classFile
end

local function GetCurrentZoneName()
    local zone = (type(GetRealZoneText) == "function" and Readable(GetRealZoneText())) or nil
    if not zone or zone == "" then
        zone = (type(GetZoneText) == "function" and Readable(GetZoneText())) or nil
    end
    return (type(zone) == "string" and zone ~= "") and zone or (ns.L["FARM_UNKNOWN_ZONE"] or "Unknown")
end

local function ReadPlayerCopper()
    if type(GetMoney) ~= "function" then
        return nil
    end
    local ok, copper = pcall(GetMoney)
    if not ok then
        return nil
    end
    return tonumber(Readable(copper))
end

local function EscapePattern(text)
    return text:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
end

local ahSubjectPatterns = {}
local function RegisterAHSubjectPattern(template)
    if type(template) ~= "string" or template == "" then
        return
    end
    local pat = EscapePattern(template)
    pat = pat:gsub("%%%d+%$s", ".+"):gsub("%%s", ".+")
    pat = pat:gsub("%%%d+%$d", "%%d+"):gsub("%%d", "%%d+")
    table.insert(ahSubjectPatterns, "^" .. pat .. "$")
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
    if lower:find("auction house", 1, true) or lower:find("casa de subastas", 1, true) or lower:find("subasta", 1, true) then
        return true
    end
    return false
end

local function InspectInboxMail(index)
    if type(index) ~= "number" or index < 1 then
        return nil
    end
    local info = {
        money = 0,
        isAH = false,
        isAHSale = false,
        itemName = nil,
        counterparty = nil,
        qty = 1,
        sender = nil,
        subject = nil,
    }

    if type(GetInboxHeaderInfo) == "function" then
        local ok, _, _, sender, subject, money, _, daysLeft, _, _, _, _, canReply = pcall(GetInboxHeaderInfo, index)
        if ok then
            info.sender = Readable(sender)
            info.subject = Readable(subject)
            info.money = tonumber(Readable(money)) or 0
            info.daysLeft = tonumber(Readable(daysLeft)) or 0
            if not Readable(canReply) then
                if IsAuctionHouseSender(info.sender) then
                    info.isAH = true
                elseif type(info.subject) == "string" and info.subject ~= "" then
                    for _, pat in ipairs(ahSubjectPatterns) do
                        if info.subject:match(pat) then
                            info.isAH = true
                            break
                        end
                    end
                end
            end
        end
    end

    if type(GetInboxInvoiceInfo) == "function" then
        local ok, invoiceType, itemName, playerName, _, _, _, _, _, _, _, count = pcall(GetInboxInvoiceInfo, index)
        if ok then
            invoiceType = Readable(invoiceType)
            if type(invoiceType) == "string" and invoiceType ~= "" then
                info.isAH = true
                if invoiceType == "seller" or invoiceType == "seller_temp_invoice" then
                    info.isAHSale = true
                end
                local nm = Readable(itemName)
                if type(nm) == "string" and nm ~= "" then
                    info.itemName = nm
                end
                local pl = Readable(playerName)
                if type(pl) == "string" and pl ~= "" then
                    info.counterparty = pl
                end
                local cnt = tonumber(Readable(count))
                if cnt and cnt > 0 then
                    info.qty = cnt
                end
            end
        end
    end

    -- Fallback: parse sold item name & quantity from mail subject if invoice info is unavailable
    if info.isAH and not info.itemName and type(info.subject) == "string" and info.subject ~= "" then
        local soldPrefix = (type(AUCTION_SOLD_MAIL_SUBJECT) == "string" and AUCTION_SOLD_MAIL_SUBJECT:match("^(.-)%%s")) or nil
        if soldPrefix and soldPrefix ~= "" and info.subject:sub(1, #soldPrefix) == soldPrefix then
            info.isAHSale = true
            local rest = info.subject:sub(#soldPrefix + 1)
            local nm, qtyStr = rest:match("^(.-)%s*%((%d+)%)%s*$")
            if nm and nm ~= "" then
                info.itemName = nm:gsub("^%s+", ""):gsub("%s+$", "")
                info.qty = tonumber(qtyStr) or 1
            else
                info.itemName = rest:gsub("^%s+", ""):gsub("%s+$", "")
                info.qty = 1
            end
        end
    end

    return info
end

function Ledger:GetDB()
    if ns.DB and ns.DB.Init then
        ns.DB:Init()
    end
    BananaFarmDB = BananaFarmDB or {}
    if type(BananaFarmDB.ledger) ~= "table" then
        BananaFarmDB.ledger = {}
    end
    local ldb = BananaFarmDB.ledger
    if type(ldb.transactions) ~= "table" then
        ldb.transactions = {}
    end
    if type(ldb.ahSales) ~= "table" then
        ldb.ahSales = {}
    end
    if type(ldb.characters) ~= "table" then
        ldb.characters = {}
    end
    if type(ldb.seenAHMails) ~= "table" then
        ldb.seenAHMails = {}
    end
    -- Clean up legacy trailing-dash character keys (e.g. "Jp-" -> "Jp")
    local toMigrate = {}
    for k, c in pairs(ldb.characters) do
        if type(k) == "string" and k:sub(-1) == "-" then
            table.insert(toMigrate, k)
        end
    end
    for _, oldKey in ipairs(toMigrate) do
        local oldEntry = ldb.characters[oldKey]
        local cleanKey = oldKey:sub(1, -2)
        if cleanKey ~= "" and type(oldEntry) == "table" then
            local existing = ldb.characters[cleanKey]
            if not existing or (oldEntry.lastSeen or 0) > (existing.lastSeen or 0) then
                oldEntry.charKey = cleanKey
                ldb.characters[cleanKey] = oldEntry
            end
        end
        ldb.characters[oldKey] = nil
    end
    return ldb
end

function Ledger:GetCategoryLabel(category)
    local key = CATEGORY_KEYS[category] or CATEGORY_KEYS.other
    return (ns.L and ns.L[key]) or category or "Other"
end

function Ledger:GetCategoryColor(category)
    return CATEGORY_COLORS[category] or CATEGORY_COLORS.other
end

function Ledger:RegisterCallback(fn)
    if type(fn) == "function" then
        table.insert(self.callbacks, fn)
    end
end

function Ledger:NotifyChange()
    for _, fn in ipairs(self.callbacks) do
        pcall(fn)
    end
end

function Ledger:UpdateCharacterSnapshot(copper)
    local ldb = self:GetDB()
    local charKey, name, realm, faction, classFile = GetCharMeta()
    local cur = tonumber(copper)
    if cur == nil then
        cur = ReadPlayerCopper()
    end
    if cur == nil then
        return
    end
    local existing = ldb.characters[charKey]
    if type(existing) ~= "table" then
        existing = {}
        ldb.characters[charKey] = existing
    end
    existing.charKey = charKey
    existing.name = name
    existing.realm = realm
    existing.faction = faction
    existing.classFile = classFile or existing.classFile
    existing.copper = cur
    existing.lastSeen = GetNowEpoch()
end

function Ledger:PruneOldTransactions()
    local ldb = self:GetDB()
    local list = ldb.transactions
    local cutoff = GetNowEpoch() - MAX_AGE_SECONDS

    -- Remove entries older than retention window from the front
    while #list > 0 and (list[1].ts or 0) < cutoff do
        table.remove(list, 1)
    end
    while #list > MAX_TRANSACTIONS do
        table.remove(list, 1)
    end
end

function Ledger:RecordAHSale(itemName, qty, netCopper, buyer)
    if type(itemName) ~= "string" or itemName == "" or (tonumber(netCopper) or 0) <= 0 then
        return
    end
    local ldb = self:GetDB()
    local key = itemName:lower()
    local qtyNum = math.max(1, math.floor(tonumber(qty) or 1))
    local unitCopper = math.floor((netCopper / qtyNum) + 0.5)
    local nowEpoch = GetNowEpoch()

    local rec = ldb.ahSales[key]
    if type(rec) ~= "table" then
        rec = {
            name = itemName,
            count = 0,
            sales = 0,
            totalCopper = 0,
            minUnit = unitCopper,
            maxUnit = unitCopper,
            lastSoldAt = nowEpoch,
            lastBuyer = buyer,
        }
        ldb.ahSales[key] = rec
    end

    rec.name = itemName
    rec.count = (rec.count or 0) + qtyNum
    rec.sales = (rec.sales or 0) + 1
    rec.totalCopper = (rec.totalCopper or 0) + netCopper
    rec.minUnit = math.min(rec.minUnit or unitCopper, unitCopper)
    rec.maxUnit = math.max(rec.maxUnit or unitCopper, unitCopper)
    rec.lastSoldAt = nowEpoch
    if buyer and buyer ~= "" then
        rec.lastBuyer = buyer
    end
end

function Ledger:RecordAHSaleFromMailInfo(info)
    if not info or not info.isAHSale or not info.itemName or (info.money or 0) <= 0 then
        return
    end
    local ldb = self:GetDB()
    local charKey = GetCharMeta()
    local nowEpoch = GetNowEpoch()
    local expBucket = math.floor((nowEpoch + math.floor((info.daysLeft or 0) * 86400)) / 300)
    local mailKey = table.concat({
        charKey,
        info.itemName:lower(),
        tostring(info.qty or 1),
        tostring(info.money),
        tostring(expBucket),
    }, "|")

    if ldb.seenAHMails[mailKey] then
        return
    end
    ldb.seenAHMails[mailKey] = nowEpoch

    -- Prune old dedup entries (> 45 days)
    local cutoff = nowEpoch - (45 * 86400)
    for k, seenTs in pairs(ldb.seenAHMails) do
        if type(seenTs) ~= "number" or seenTs < cutoff then
            ldb.seenAHMails[k] = nil
        end
    end

    self:RecordAHSale(info.itemName, info.qty or 1, info.money, info.counterparty or info.sender)
end

function Ledger:RefreshInboxSnapshot()
    local snap = {}
    if type(GetInboxNumItems) == "function" then
        local okNum, numItems = pcall(GetInboxNumItems)
        numItems = okNum and tonumber(Readable(numItems)) or 0
        for i = 1, numItems do
            local info = InspectInboxMail(i)
            if info then
                snap[i] = info
                -- Immediately capture unread AH sale mails in inbox (deduplicated)
                if info.isAHSale and info.itemName and (info.money or 0) > 0 then
                    self:RecordAHSaleFromMailInfo(info)
                end
            end
        end
    end
    self.inboxSnapshot = snap
end

function Ledger:QueuePendingMail(index)
    local info = (self.inboxSnapshot and self.inboxSnapshot[index]) or InspectInboxMail(index)
    if not info or (info.money or 0) <= 0 then
        return
    end
    table.insert(self.pendingMailQueue, {
        time = GetTime(),
        money = info.money,
        isAH = info.isAH,
        isAHSale = info.isAHSale,
        itemName = info.itemName,
        counterparty = info.counterparty or info.sender,
        qty = info.qty or 1,
    })
end

function Ledger:ConsumeMatchingMail(deltaCopper)
    local now = GetTime()
    -- Drop stale entries older than 5 seconds
    local i = 1
    while i <= #self.pendingMailQueue do
        if (now - self.pendingMailQueue[i].time) > 5.0 then
            table.remove(self.pendingMailQueue, i)
        else
            i = i + 1
        end
    end

    -- Exact money match first
    for idx, entry in ipairs(self.pendingMailQueue) do
        if entry.money == deltaCopper then
            table.remove(self.pendingMailQueue, idx)
            return entry
        end
    end
    -- Fallback to oldest pending mail entry if within 2 seconds
    if #self.pendingMailQueue > 0 and (now - self.pendingMailQueue[1].time) <= 2.0 then
        return table.remove(self.pendingMailQueue, 1)
    end
    return nil
end

function Ledger:ClassifyTransaction(delta)
    local now = GetTime()

    -- 1. Repairs (negative delta during merchant repair)
    if delta < 0 then
        local inRepair = (type(InRepairMode) == "function" and Readable(InRepairMode()) == true)
        if inRepair or (now - (self.recentRepairAt or 0)) <= 2.5 then
            return "repair", nil, 1
        end
    end

    -- 2. Flight Paths / Taxi
    if delta < 0 and (self.taxiOpen or (now - (self.recentTaxiAt or 0)) <= 4.0) then
        return "taxi", nil, 1
    end

    -- 3. Auction House (buying/posting while AH window is open)
    if self.auctionOpen then
        return "auction", nil, 1
    end

    -- 4. Mailbox (taking AH sale proceeds, outbids, or player mail / sending mail)
    if self.mailOpen then
        if delta > 0 then
            local mailEntry = self:ConsumeMatchingMail(delta)
            if not mailEntry and type(self.inboxSnapshot) == "table" then
                -- Fallback for bulk "Open All": match by exact copper amount in last inbox snapshot
                for idx, snapInfo in pairs(self.inboxSnapshot) do
                    if snapInfo and snapInfo.money == delta then
                        mailEntry = snapInfo
                        self.inboxSnapshot[idx] = nil
                        break
                    end
                end
            end
            if mailEntry then
                if mailEntry.isAH then
                    if mailEntry.isAHSale and mailEntry.itemName then
                        self:RecordAHSaleFromMailInfo(mailEntry)
                    end
                    return "auction", mailEntry.itemName, mailEntry.qty
                end
                return "mail", mailEntry.counterparty, 1
            end
        end
        return "mail", nil, 1
    end

    -- 5. Merchant / Vendor buy or sell
    if self.merchantOpen then
        return "vendor", nil, 1
    end

    -- 6. Quest rewards
    if delta > 0 and (now - (self.recentQuestAt or 0)) <= 3.0 then
        return "quest", nil, 1
    end

    -- 7. Player-to-Player Trade
    if self.tradeOpen or (now - (self.recentTradeAt or 0)) <= 3.0 then
        return "trade", nil, 1
    end

    -- 8. Class / Profession Trainer
    if delta < 0 and self.trainerOpen then
        return "trainer", nil, 1
    end

    -- 9. Guild Bank
    if self.guildBankOpen then
        return "bank", nil, 1
    end

    -- 10. Direct Looted Coins
    if delta > 0 and (self.lootOpen or (now - (self.recentLootAt or 0)) <= 3.0 or (now - (self.recentLootMoneyAt or 0)) <= 3.0) then
        return "loot", nil, 1
    end

    return "other", nil, 1
end

function Ledger:OnMoneyChanged()
    local cur = ReadPlayerCopper()
    if cur == nil then
        return
    end

    self:UpdateCharacterSnapshot(cur)

    if self.lastCopper == nil then
        self.lastCopper = cur
        return
    end

    local delta = cur - self.lastCopper
    self.lastCopper = cur
    if delta == 0 then
        return
    end

    local category, detail, qty = self:ClassifyTransaction(delta)
    local charKey, charName, realm, faction = GetCharMeta()
    local nowEpoch = GetNowEpoch()

    local ldb = self:GetDB()
    local tx = {
        ts = nowEpoch,
        dateKey = GetDateKey(nowEpoch),
        charKey = charKey,
        charName = charName,
        realm = realm,
        faction = faction,
        zone = GetCurrentZoneName(),
        category = category,
        amount = delta,
        detail = detail,
        qty = (qty and qty > 1) and qty or nil,
    }
    table.insert(ldb.transactions, tx)
    if category == "auction" and delta > 0 and ns.DailyProgress and ns.DailyProgress.RecordAuctionGold then
        ns.DailyProgress:RecordAuctionGold(delta)
    end
    if category == "other" and delta > 0 then
        self.lastOtherIncomeTx = tx
        self.lastOtherIncomeAt = GetTime()
    end

    self:PruneOldTransactions()
    self:NotifyChange()
end

-- =============================================================================
-- Query APIs (for Dashboard, Economy & Loot UIs)
-- =============================================================================

local function GetCutoffForDays(days)
    if not days or days <= 0 then
        return 0
    end
    if days == 1 and type(date) == "function" then
        -- Start of local today (00:00:00)
        local t = date("*t")
        if type(t) == "table" and type(time) == "function" then
            t.hour, t.min, t.sec = 0, 0, 0
            return time(t)
        end
    end
    return GetNowEpoch() - (days * 86400)
end

function Ledger:GetTransactions(opts)
    opts = opts or {}
    local ldb = self:GetDB()
    local cutoff = GetCutoffForDays(opts.days)
    local filterChar = opts.charKey
    local filterCat = opts.category
    local search = (type(opts.search) == "string" and opts.search ~= "") and opts.search:lower() or nil

    local results = {}
    -- Return newest first
    for i = #ldb.transactions, 1, -1 do
        local tx = ldb.transactions[i]
        if (tx.ts or 0) >= cutoff then
            local okChar = (not filterChar or filterChar == "ALL" or tx.charKey == filterChar)
            local okCat = (not filterCat or filterCat == "ALL" or tx.category == filterCat)
            local okSearch = true
            if search then
                local hay = table.concat({
                    tx.zone or "",
                    tx.detail or "",
                    tx.charName or "",
                    self:GetCategoryLabel(tx.category) or "",
                }, " "):lower()
                okSearch = hay:find(search, 1, true) ~= nil
            end
            if okChar and okCat and okSearch then
                table.insert(results, tx)
            end
        end
    end
    return results
end

function Ledger:GetBalanceSummary(opts)
    local txs = self:GetTransactions(opts)
    local earned, spent = 0, 0
    local byCategory, byZone, byCharacter = {}, {}, {}

    local function AddBucket(map, key, label, amount)
        local b = map[key]
        if not b then
            b = { key = key, label = label, earned = 0, spent = 0, net = 0, count = 0 }
            map[key] = b
        end
        if amount > 0 then
            b.earned = b.earned + amount
        else
            b.spent = b.spent + (-amount)
        end
        b.net = b.earned - b.spent
        b.count = b.count + 1
    end

    for _, tx in ipairs(txs) do
        local amt = tonumber(tx.amount) or 0
        if amt > 0 then
            earned = earned + amt
        else
            spent = spent + (-amt)
        end
        AddBucket(byCategory, tx.category or "other", self:GetCategoryLabel(tx.category), amt)
        AddBucket(byZone, tx.zone or "Unknown", tx.zone or "Unknown", amt)
        AddBucket(byCharacter, tx.charKey or "Unknown", tx.charName or tx.charKey or "Unknown", amt)
    end

    local function SortBuckets(map)
        local list = {}
        for _, b in pairs(map) do
            table.insert(list, b)
        end
        table.sort(list, function(a, b)
            return math.abs(a.net) > math.abs(b.net)
        end)
        return list
    end

    return {
        earned = earned,
        spent = spent,
        net = earned - spent,
        count = #txs,
        byCategory = SortBuckets(byCategory),
        byZone = SortBuckets(byZone),
        byCharacter = SortBuckets(byCharacter),
    }
end

function Ledger:GetTopCategories(days, charKey, limit)
    local summary = self:GetBalanceSummary({ days = days or 7, charKey = charKey })
    local income, expense = {}, {}
    for _, b in ipairs(summary.byCategory) do
        if b.earned > 0 then
            table.insert(income, { key = b.key, label = b.label, amount = b.earned })
        end
        if b.spent > 0 then
            table.insert(expense, { key = b.key, label = b.label, amount = b.spent })
        end
    end
    table.sort(income, function(a, b) return a.amount > b.amount end)
    table.sort(expense, function(a, b) return a.amount > b.amount end)
    if limit and limit > 0 then
        while #income > limit do table.remove(income) end
        while #expense > limit do table.remove(expense) end
    end
    return income, expense, summary
end

function Ledger:GetTopAHSales(limit, days)
    local ldb = self:GetDB()
    local cutoff = GetCutoffForDays(days)
    local list = {}
    for _, rec in pairs(ldb.ahSales) do
        if type(rec) == "table" and (rec.totalCopper or 0) > 0 and (cutoff == 0 or (rec.lastSoldAt or 0) >= cutoff) then
            table.insert(list, rec)
        end
    end
    table.sort(list, function(a, b)
        return (a.totalCopper or 0) > (b.totalCopper or 0)
    end)
    if limit and limit > 0 then
        while #list > limit do
            table.remove(list)
        end
    end
    return list
end

function Ledger:GetItemAHSaleStats(itemName)
    if type(itemName) ~= "string" or itemName == "" then
        return nil
    end
    local ldb = self:GetDB()
    local rec = ldb.ahSales[itemName:lower()]
    if type(rec) ~= "table" or (rec.count or 0) <= 0 then
        return nil
    end
    return {
        name = rec.name,
        count = rec.count,
        sales = rec.sales or 1,
        totalCopper = rec.totalCopper or 0,
        avgUnit = math.floor(((rec.totalCopper or 0) / math.max(1, rec.count)) + 0.5),
        minUnit = rec.minUnit or 0,
        maxUnit = rec.maxUnit or 0,
        lastSoldAt = rec.lastSoldAt or 0,
        lastBuyer = rec.lastBuyer,
    }
end

function Ledger:GetCharacters()
    local ldb = self:GetDB()
    local list = {}
    local totalCopper = 0
    for _, c in pairs(ldb.characters) do
        if type(c) == "table" then
            table.insert(list, c)
            totalCopper = totalCopper + (tonumber(c.copper) or 0)
        end
    end
    table.sort(list, function(a, b)
        if (a.realm or "") ~= (b.realm or "") then
            return (a.realm or "") < (b.realm or "")
        end
        return (a.copper or 0) > (b.copper or 0)
    end)
    return list, totalCopper
end

-- =============================================================================
-- Initialization & Event Wiring
-- =============================================================================

function Ledger:InstallHooks()
    if self.hooksInstalled or type(hooksecurefunc) ~= "function" then
        return
    end
    self.hooksInstalled = true

    if type(RepairAllItems) == "function" then
        hooksecurefunc("RepairAllItems", function()
            Ledger.recentRepairAt = GetTime()
        end)
    end
    if type(TakeTaxiNode) == "function" then
        hooksecurefunc("TakeTaxiNode", function()
            Ledger.recentTaxiAt = GetTime()
        end)
    end
    if type(TakeInboxMoney) == "function" then
        hooksecurefunc("TakeInboxMoney", function(index)
            Ledger:QueuePendingMail(index)
        end)
    end
    if type(AutoLootMailItem) == "function" then
        hooksecurefunc("AutoLootMailItem", function(index)
            Ledger:QueuePendingMail(index)
        end)
    end
    if type(GetQuestReward) == "function" then
        hooksecurefunc("GetQuestReward", function()
            Ledger.recentQuestAt = GetTime()
        end)
    end
end

function Ledger:OnEnteringWorld()
    local cur = ReadPlayerCopper()
    if cur ~= nil then
        self.lastCopper = cur
        self:UpdateCharacterSnapshot(cur)
    end
    self:PruneOldTransactions()
end

function Ledger:Init()
    if self.initialized then
        return
    end
    self.initialized = true
    self:GetDB()
    self:InstallHooks()

    ns:RegisterEvent("PLAYER_MONEY", function()
        self:OnMoneyChanged()
    end)
    ns:RegisterEvent("MERCHANT_SHOW", function()
        self.merchantOpen = true
    end)
    ns:RegisterEvent("MERCHANT_CLOSED", function()
        self.merchantOpen = false
    end)
    ns:RegisterEvent("MAIL_SHOW", function()
        self.mailOpen = true
        self:RefreshInboxSnapshot()
    end)
    ns:RegisterEvent("MAIL_CLOSED", function()
        self.mailOpen = false
    end)
    ns:RegisterEvent("MAIL_INBOX_UPDATE", function()
        if self.mailOpen then
            self:RefreshInboxSnapshot()
        end
    end)
    ns:RegisterEvent("AUCTION_HOUSE_SHOW", function()
        self.auctionOpen = true
    end)
    ns:RegisterEvent("AUCTION_HOUSE_CLOSED", function()
        self.auctionOpen = false
    end)
    ns:RegisterEvent("TAXIMAP_OPENED", function()
        self.taxiOpen = true
    end)
    ns:RegisterEvent("TAXIMAP_CLOSED", function()
        self.taxiOpen = false
        self.recentTaxiAt = GetTime()
    end)
    ns:RegisterEvent("QUEST_TURNED_IN", function()
        self.recentQuestAt = GetTime()
    end)
    ns:RegisterEvent("CHAT_MSG_MONEY", function()
        local now = GetTime()
        self.recentLootMoneyAt = now
        -- In WoW, PLAYER_MONEY often fires slightly before CHAT_MSG_MONEY.
        -- Retroactively reclassify the just-recorded "other" income as "loot".
        if self.lastOtherIncomeTx and (now - (self.lastOtherIncomeAt or 0)) <= 1.5 and self.lastOtherIncomeTx.category == "other" then
            self.lastOtherIncomeTx.category = "loot"
            self.lastOtherIncomeTx = nil
            self:NotifyChange()
        end
    end)
    ns:RegisterEvent("LOOT_OPENED", function()
        self.lootOpen = true
        self.recentLootAt = GetTime()
    end)
    ns:RegisterEvent("LOOT_READY", function()
        self.lootOpen = true
        self.recentLootAt = GetTime()
    end)
    ns:RegisterEvent("LOOT_CLOSED", function()
        self.lootOpen = false
        self.recentLootAt = GetTime()
    end)
    ns:RegisterEvent("TRADE_SHOW", function()
        self.tradeOpen = true
    end)
    ns:RegisterEvent("TRADE_CLOSED", function()
        self.tradeOpen = false
        self.recentTradeAt = GetTime()
    end)
    ns:RegisterEvent("TRAINER_SHOW", function()
        self.trainerOpen = true
    end)
    ns:RegisterEvent("TRAINER_CLOSED", function()
        self.trainerOpen = false
    end)
    ns:RegisterEvent("GUILDBANKFRAME_OPENED", function()
        self.guildBankOpen = true
    end)
    ns:RegisterEvent("GUILDBANKFRAME_CLOSED", function()
        self.guildBankOpen = false
    end)
end
