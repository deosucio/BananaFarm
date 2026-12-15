local _, ns = ...

local Format = ns.Format

local function Readable(val)
    if ns.Compat and ns.Compat.Readable then
        return ns.Compat.Readable(val)
    end
    if val == nil or (type(issecretvalue) == "function" and issecretvalue(val) == true) then
        return nil
    end
    return val
end

local function SafeUnitGUID(unit)
    if ns.Compat and ns.Compat.SafeUnitGUID then
        return ns.Compat.SafeUnitGUID(unit)
    end
    if type(UnitGUID) ~= "function" or not unit then
        return nil
    end
    local ok, g = pcall(UnitGUID, unit)
    g = ok and Readable(g) or nil
    if type(g) == "string" and g ~= "" then
        return g
    end
    return nil
end

-- Build localized Blizzard combat-log pattern to capture mob kill XP (ignores quest/exploration XP)
local function BuildMobXPPattern()
    local template = COMBATLOG_XPGAIN_FIRSTPERSON
    if not template then
        return nil
    end
    local pattern = template:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
    pattern = pattern:gsub("%%%%%d+%%%$s", ".+"):gsub("%%%%s", ".+")
    pattern = pattern:gsub("%%%%%d+%%%$d", "(%%d+)"):gsub("%%%%d", "(%%d+)")
    return pattern
end

local mobXPPattern = BuildMobXPPattern()

-- Build localized patterns to parse copper amounts from CHAT_MSG_MONEY
local function BuildMoneyPattern(globalFmt)
    if type(globalFmt) ~= "string" then
        return nil
    end
    local p = globalFmt:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
    p = p:gsub("%%%%%d+%%%$d", "(%%d+)"):gsub("%%%%d", "(%%d+)")
    return p
end

local moneyGoldPat = BuildMoneyPattern(GOLD_AMOUNT)
local moneySilverPat = BuildMoneyPattern(SILVER_AMOUNT)
local moneyCopperPat = BuildMoneyPattern(COPPER_AMOUNT)

local function ParseMoneyMessageCopper(msg)
    msg = Readable(msg)
    if type(msg) ~= "string" then
        return 0
    end
    local g = (moneyGoldPat and tonumber(msg:match(moneyGoldPat))) or 0
    local s = (moneySilverPat and tonumber(msg:match(moneySilverPat))) or 0
    local c = (moneyCopperPat and tonumber(msg:match(moneyCopperPat))) or 0
    return (g * 10000) + (s * 100) + c
end

local function GetCurrentCharMeta()
    local name = (type(UnitName) == "function" and UnitName("player")) or "Player"
    if not name or name == "" then
        name = "Player"
    end
    local realm = (type(GetRealmName) == "function" and GetRealmName()) or ""
    if realm == "" and type(GetNormalizedRealmName) == "function" then
        realm = GetNormalizedRealmName() or ""
    end
    if realm == "" and type(UnitFullName) == "function" then
        local _, fullRealm = UnitFullName("player")
        realm = fullRealm or ""
    end
    local _, classFile = nil, nil
    if type(UnitClass) == "function" then
        _, classFile = UnitClass("player")
    end
    local charKey = (realm ~= "") and (name .. "-" .. realm) or name
    return name, realm, charKey, classFile
end

local XPModule = {
    order = 10,
    themeId = "xp",
    titleKey = "MODULE_XP_TITLE",
    shortTitleKey = "MODULE_XP_SHORT",
    defaultEnabled = true,
    defaultMinimizedMetric = "sessionTimeToLevel",
    events = {
        "PLAYER_XP_UPDATE",
        "PLAYER_LEVEL_UP",
        "UPDATE_EXHAUSTION",
        "CHAT_MSG_COMBAT_XP_GAIN",
        "UNIT_HEALTH",
        "QUEST_TURNED_IN",
        "CHAT_MSG_MONEY",
        "PLAYER_MONEY",
        "MERCHANT_SHOW",
        "MERCHANT_CLOSED",
        "MAIL_SHOW",
        "MAIL_CLOSED",
        "PLAYER_LOGOUT",
    },

    -- Runtime state
    sessionAccumulated = 0,
    sessionSegmentStart = nil,
    sessionXP = 0,
    sessionKills = 0,
    sessionQuests = 0,
    lastGain = 0,
    lastMobXP = 0,
    lastXP = 0,
    lastMaxXP = 0,
    lastLevel = 0,
    lastMoney = 0,
    merchantOpen = false,
    mailOpen = false,
    pendingLootedCopper = 0,
    pendingQuestCopper = 0,
    countedDeadGUIDs = {},
    lastTargetKillTime = 0,
    lastXPKillTime = 0,
    displayedSessionXPPerHour = 0,
    displayedLevelXPPerHour = 0,
    pendingCompletedMaxXP = nil,
    lastAnnouncedLevel = 0,
}

function XPModule:GetSessionElapsed()
    local elapsed = self.sessionAccumulated or 0
    if self.sessionSegmentStart and not (ns.Session and ns.Session:IsPaused()) then
        elapsed = elapsed + math.max(0, GetTime() - self.sessionSegmentStart)
    end
    return elapsed
end

local function GetRemainingXP()
    local currentXP = UnitXP("player") or 0
    local maxXP = UnitXPMax("player") or 0
    return math.max(0, maxXP - currentXP)
end

XPModule.metrics = {
    -- Group 1: Time
    {
        key = "sessionTime",
        labelKey = "XP_METRIC_SESSION_TIME_LABEL",
        shortLabelKey = "XP_METRIC_SESSION_TIME_SHORT",
        menuLabelKey = "XP_METRIC_SESSION_TIME_MENU",
        group = 1,
        default = true,
        valueColor = { 0.15, 0.95, 0.15 },
        getText = function(self)
            return Format.Time(self:GetSessionElapsed())
        end,
    },
    {
        key = "levelPlayed",
        labelKey = "XP_METRIC_LEVEL_PLAYED_LABEL",
        shortLabelKey = "XP_METRIC_LEVEL_PLAYED_SHORT",
        menuLabelKey = "XP_METRIC_LEVEL_PLAYED_MENU",
        group = 1,
        default = false,
        getText = function(self)
            if ns.Session:HasSyncedLevelTime() then
                return Format.LongTime(ns.Session:GetLevelTimePlayed(self:GetSessionElapsed()))
            end
            return "..."
        end,
    },
    {
        key = "totalPlayed",
        labelKey = "XP_METRIC_TOTAL_PLAYED_LABEL",
        shortLabelKey = "XP_METRIC_TOTAL_PLAYED_SHORT",
        menuLabelKey = "XP_METRIC_TOTAL_PLAYED_MENU",
        group = 1,
        default = false,
        getText = function()
            local total = ns.Session:GetTotalTimePlayed()
            return total and Format.LongTime(total) or "..."
        end,
    },

    -- Group 2: Experience
    {
        key = "levelXP",
        labelKey = "XP_METRIC_LEVEL_XP_LABEL",
        shortLabelKey = "XP_METRIC_LEVEL_XP_SHORT",
        menuLabelKey = "XP_METRIC_LEVEL_XP_MENU",
        group = 2,
        default = true,
        getText = function()
            local currentXP = UnitXP("player") or 0
            local maxXP = UnitXPMax("player") or 0
            local pct = (maxXP > 0) and (currentXP / maxXP * 100) or 0
            return string.format("%s (%.1f%%)", Format.Number(currentXP), pct)
        end,
    },
    {
        key = "remainingXP",
        labelKey = "XP_METRIC_REMAINING_XP_LABEL",
        shortLabelKey = "XP_METRIC_REMAINING_XP_SHORT",
        menuLabelKey = "XP_METRIC_REMAINING_XP_MENU",
        group = 2,
        default = true,
        getText = function()
            local maxXP = UnitXPMax("player") or 0
            local remainingXP = GetRemainingXP()
            local pct = (maxXP > 0) and (remainingXP / maxXP * 100) or 0
            return string.format("%s (%.1f%%)", Format.Number(remainingXP), pct)
        end,
    },
    {
        key = "maxXP",
        labelKey = "XP_METRIC_MAX_XP_LABEL",
        shortLabelKey = "XP_METRIC_MAX_XP_SHORT",
        menuLabelKey = "XP_METRIC_MAX_XP_MENU",
        group = 2,
        default = false,
        getText = function()
            return Format.Number(UnitXPMax("player") or 0)
        end,
    },
    {
        key = "sessionXP",
        labelKey = "XP_METRIC_SESSION_XP_LABEL",
        shortLabelKey = "XP_METRIC_SESSION_XP_SHORT",
        menuLabelKey = "XP_METRIC_SESSION_XP_MENU",
        group = 2,
        default = true,
        getText = function(self)
            local maxXP = UnitXPMax("player") or 0
            local pct = (maxXP > 0) and (self.sessionXP / maxXP * 100) or 0
            return string.format("%s (%.1f%%)", Format.Number(self.sessionXP), pct)
        end,
    },
    {
        key = "restedXP",
        labelKey = "XP_METRIC_RESTED_XP_LABEL",
        shortLabelKey = "XP_METRIC_RESTED_XP_SHORT",
        menuLabelKey = "XP_METRIC_RESTED_XP_MENU",
        group = 2,
        default = false,
        valueColor = { 0.35, 0.70, 1.00 },
        getText = function()
            local restedXP = GetXPExhaustion() or 0
            if restedXP <= 0 then
                return "0"
            end
            local maxXP = UnitXPMax("player") or 0
            local pct = (maxXP > 0) and (restedXP / maxXP * 100) or 0
            return string.format("%s (%.1f%%)", Format.Number(restedXP), pct)
        end,
    },
    {
        key = "completedQuestXP",
        labelKey = "XP_METRIC_QUEST_XP_LABEL",
        shortLabelKey = "XP_METRIC_QUEST_XP_SHORT",
        menuLabelKey = "XP_METRIC_QUEST_XP_MENU",
        group = 2,
        default = true,
        valueColor = { 1.00, 0.85, 0.28 },
        getText = function()
            local qxp = (ns.QuestXP and ns.QuestXP:GetCompletedXP()) or 0
            if qxp <= 0 then
                return "0"
            end
            local curXP = UnitXP("player") or 0
            local maxXP = UnitXPMax("player") or 0
            if maxXP > 0 and (curXP + qxp) >= maxXP then
                return string.format("%s (%s)", Format.Number(qxp), ns.L["XP_METRIC_QUEST_XP_LEVELUP"] or "+LVL!")
            end
            local pct = (maxXP > 0) and (qxp / maxXP * 100) or 0
            return string.format("%s (%.1f%%)", Format.Number(qxp), pct)
        end,
        getColor = function()
            local qxp = (ns.QuestXP and ns.QuestXP:GetCompletedXP()) or 0
            if qxp <= 0 then
                return 0.65, 0.65, 0.65
            end
            local curXP = UnitXP("player") or 0
            local maxXP = UnitXPMax("player") or 0
            if maxXP > 0 and (curXP + qxp) >= maxXP then
                return 0.25, 1.00, 0.35
            end
            return 1.00, 0.85, 0.28
        end,
    },

    -- Group 3: Rates & Estimates
    {
        key = "lastGain",
        labelKey = "XP_METRIC_LAST_GAIN_LABEL",
        shortLabelKey = "XP_METRIC_LAST_GAIN_SHORT",
        menuLabelKey = "XP_METRIC_LAST_GAIN_MENU",
        group = 3,
        default = true,
        getText = function(self)
            if self.lastGain > 0 then
                return "+" .. Format.Number(self.lastGain)
            end
            return "-"
        end,
        getColor = function(self)
            if self.lastGain > 0 then
                return 0.20, 1.00, 0.20
            end
            return 1, 1, 1
        end,
    },
    {
        key = "sessionKills",
        labelKey = "XP_METRIC_SESSION_KILLS_LABEL",
        shortLabelKey = "XP_METRIC_SESSION_KILLS_SHORT",
        menuLabelKey = "XP_METRIC_SESSION_KILLS_MENU",
        group = 3,
        default = true,
        getText = function(self)
            return Format.Number(self.sessionKills or 0)
        end,
    },
    {
        key = "levelKills",
        labelKey = "XP_METRIC_LEVEL_KILLS_LABEL",
        shortLabelKey = "XP_METRIC_LEVEL_KILLS_SHORT",
        menuLabelKey = "XP_METRIC_LEVEL_KILLS_MENU",
        group = 3,
        default = false,
        getText = function(self)
            local stats = self:GetCurrentLevelStats()
            return Format.Number(stats.kills or 0)
        end,
    },
    {
        key = "sessionQuests",
        labelKey = "XP_METRIC_SESSION_QUESTS_LABEL",
        shortLabelKey = "XP_METRIC_SESSION_QUESTS_SHORT",
        menuLabelKey = "XP_METRIC_SESSION_QUESTS_MENU",
        group = 3,
        default = false,
        getText = function(self)
            return Format.Number(self.sessionQuests or 0)
        end,
    },
    {
        key = "levelQuests",
        labelKey = "XP_METRIC_LEVEL_QUESTS_LABEL",
        shortLabelKey = "XP_METRIC_LEVEL_QUESTS_SHORT",
        menuLabelKey = "XP_METRIC_LEVEL_QUESTS_MENU",
        group = 3,
        default = false,
        getText = function(self)
            local stats = self:GetCurrentLevelStats()
            return Format.Number(stats.quests or 0)
        end,
    },
    {
        key = "killsToLevel",
        labelKey = "XP_METRIC_KILLS_TO_LEVEL_LABEL",
        shortLabelKey = "XP_METRIC_KILLS_TO_LEVEL_SHORT",
        menuLabelKey = "XP_METRIC_KILLS_TO_LEVEL_MENU",
        group = 3,
        default = true,
        valueColor = { 1.00, 0.85, 0.28 },
        getText = function(self)
            local remainingXP = GetRemainingXP()
            if remainingXP == 0 then
                return "0"
            elseif self.lastMobXP > 0 then
                return Format.Number(math.ceil(remainingXP / self.lastMobXP))
            end
            return "-"
        end,
    },
    {
        key = "sessionXPPerHour",
        labelKey = "XP_METRIC_SESSION_XPH_LABEL",
        shortLabelKey = "XP_METRIC_SESSION_XPH_SHORT",
        menuLabelKey = "XP_METRIC_SESSION_XPH_MENU",
        group = 3,
        default = true,
        getText = function(self)
            return Format.Number(self.displayedSessionXPPerHour)
        end,
    },
    {
        key = "levelXPPerHour",
        labelKey = "XP_METRIC_LEVEL_XPH_LABEL",
        shortLabelKey = "XP_METRIC_LEVEL_XPH_SHORT",
        menuLabelKey = "XP_METRIC_LEVEL_XPH_MENU",
        group = 3,
        default = false,
        getText = function(self)
            return Format.Number(self.displayedLevelXPPerHour)
        end,
    },
    {
        key = "sessionTimeToLevel",
        labelKey = "XP_METRIC_SESSION_TTL_LABEL",
        shortLabelKey = "XP_METRIC_SESSION_TTL_SHORT",
        menuLabelKey = "XP_METRIC_SESSION_TTL_MENU",
        group = 3,
        default = true,
        getText = function(self)
            local remainingXP = GetRemainingXP()
            if remainingXP == 0 then
                return "0m"
            elseif self.displayedSessionXPPerHour > 0 then
                return Format.Duration((remainingXP / self.displayedSessionXPPerHour) * 3600)
            end
            return "-"
        end,
    },
    {
        key = "levelTimeToLevel",
        labelKey = "XP_METRIC_LEVEL_TTL_LABEL",
        shortLabelKey = "XP_METRIC_LEVEL_TTL_SHORT",
        menuLabelKey = "XP_METRIC_LEVEL_TTL_MENU",
        group = 3,
        default = false,
        getText = function(self)
            local remainingXP = GetRemainingXP()
            if remainingXP == 0 then
                return "0m"
            elseif self.displayedLevelXPPerHour > 0 then
                return Format.Duration((remainingXP / self.displayedLevelXPPerHour) * 3600)
            end
            return "-"
        end,
    },
}

local function EnsureLevelStatsFields(tbl, level)
    tbl.level = level
    tbl.quests = tbl.quests or 0
    tbl.kills = tbl.kills or 0
    tbl.lootedGold = tbl.lootedGold or 0
    tbl.vendorGold = tbl.vendorGold or 0
    tbl.questGold = tbl.questGold or 0
    tbl.mailGold = tbl.mailGold or 0
    tbl.otherGold = tbl.otherGold or 0
    tbl.totalGold = tbl.totalGold or 0
    tbl.lastTimePlayed = tbl.lastTimePlayed or 0
    tbl.lastXP = tbl.lastXP or 0
    tbl.lastMaxXP = tbl.lastMaxXP or 0
    tbl.lastXPH = tbl.lastXPH or 0
    return tbl
end

function XPModule:GetAccountLevelSummariesDB()
    if ns.DB and ns.DB.Init then
        ns.DB:Init()
    end
    BananaFarmDB = BananaFarmDB or {}
    if type(BananaFarmDB.levelSummaries) ~= "table" then
        BananaFarmDB.levelSummaries = {}
    end
    return BananaFarmDB.levelSummaries
end

function XPModule:SyncCurrentCharSummary()
    local charName, realm, charKey, classFile = GetCurrentCharMeta()
    if not charName or charName == "" or charName == "Unknown" then
        return nil
    end

    local summaries = self:GetAccountLevelSummariesDB()
    -- Migrate and remove any legacy "Name-" entry with trailing hyphen
    local brokenKey = charName .. "-"
    if brokenKey ~= charKey and type(summaries[brokenKey]) == "table" then
        if type(summaries[charKey]) ~= "table" then
            summaries[charKey] = summaries[brokenKey]
            summaries[charKey].charKey = charKey
        end
        summaries[brokenKey] = nil
    end

    local charDB = ns.DB:GetCharModuleDB(self.id)
    local stats = self:GetCurrentLevelStats()

    stats.lastXP = (type(UnitXP) == "function" and UnitXP("player")) or stats.lastXP or 0
    stats.lastMaxXP = (type(UnitXPMax) == "function" and UnitXPMax("player")) or stats.lastMaxXP or 0
    stats.lastTimePlayed = ns.Session and ns.Session:GetLevelTimePlayed(self:GetSessionElapsed()) or stats.lastTimePlayed or 0
    stats.lastXPH = self.displayedLevelXPPerHour or 0

    local rec = summaries[charKey]
    if type(rec) ~= "table" then
        rec = {
            charKey = charKey,
            name = charName,
            realm = realm,
            classFile = classFile,
            history = {},
        }
        summaries[charKey] = rec
    else
        rec.name = charName
        rec.realm = realm
        if classFile then
            rec.classFile = classFile
        end
        rec.history = rec.history or {}
    end

    -- Deduplicate rec.history and merge any missing entries from per-character charDB.history
    local deduped = {}
    local existing = {}
    local changed = false
    for _, entry in ipairs(rec.history) do
        local key = tostring(entry.completedLevel or 0) .. "->" .. tostring(entry.newLevel or 0)
        if not existing[key] then
            existing[key] = true
            table.insert(deduped, entry)
        else
            changed = true
        end
    end
    if type(charDB.history) == "table" and #charDB.history > 0 then
        for _, entry in ipairs(charDB.history) do
            local key = tostring(entry.completedLevel or 0) .. "->" .. tostring(entry.newLevel or 0)
            if not existing[key] then
                existing[key] = true
                table.insert(deduped, entry)
                changed = true
            end
        end
    end
    if changed then
        table.sort(deduped, function(a, b)
            return (a.completedLevel or 0) < (b.completedLevel or 0)
        end)
        rec.history = deduped
    end

    rec.current = {
        level = stats.level,
        quests = stats.quests,
        kills = stats.kills,
        lootedGold = stats.lootedGold,
        vendorGold = stats.vendorGold,
        questGold = stats.questGold,
        mailGold = stats.mailGold,
        otherGold = stats.otherGold,
        totalGold = stats.totalGold,
        lastTimePlayed = math.floor((stats.lastTimePlayed or 0) + 0.5),
        lastXP = stats.lastXP,
        lastMaxXP = stats.lastMaxXP,
        lastXPH = math.floor((stats.lastXPH or 0) + 0.5),
    }

    return rec
end

function XPModule:GetLevelSummaryCharacters()
    self:SyncCurrentCharSummary()
    local summaries = self:GetAccountLevelSummariesDB()
    local list = {}
    for charKey, rec in pairs(summaries) do
        if type(rec) == "table" then
            table.insert(list, {
                charKey = charKey,
                name = rec.name or charKey,
                realm = rec.realm or "",
                classFile = rec.classFile,
                level = (rec.current and rec.current.level) or 1,
                historyCount = (type(rec.history) == "table" and #rec.history) or 0,
            })
        end
    end
    table.sort(list, function(a, b)
        if a.name == b.name then
            return a.charKey < b.charKey
        end
        return a.name < b.name
    end)
    return list
end

function XPModule:GetCharacterLevelSummary(charKey)
    self:SyncCurrentCharSummary()
    local _, _, currentCharKey = GetCurrentCharMeta()
    local targetKey = charKey or currentCharKey
    local summaries = self:GetAccountLevelSummariesDB()
    local rec = summaries[targetKey]
    if not rec then
        targetKey = currentCharKey
        rec = summaries[targetKey]
    end
    if not rec then
        return nil
    end
    return {
        charKey = targetKey,
        name = rec.name or targetKey,
        realm = rec.realm or "",
        classFile = rec.classFile,
        isCurrentChar = (targetKey == currentCharKey),
        current = rec.current,
        history = rec.history or {},
    }
end

function XPModule:GetCurrentLevelStats()
    local charDB = ns.DB:GetCharModuleDB(self.id)
    local curLevel = (type(UnitLevel) == "function" and UnitLevel("player")) or 1
    if type(charDB.currentLevelStats) ~= "table" or charDB.currentLevelStats.level ~= curLevel then
        charDB.currentLevelStats = EnsureLevelStatsFields({}, curLevel)
    else
        EnsureLevelStatsFields(charDB.currentLevelStats, curLevel)
    end
    return charDB.currentLevelStats
end

function XPModule:ResetCurrentLevelStats(newLevel)
    local charDB = ns.DB:GetCharModuleDB(self.id)
    local lvl = newLevel or (type(UnitLevel) == "function" and UnitLevel("player")) or 1
    charDB.currentLevelStats = EnsureLevelStatsFields({}, lvl)
    return charDB.currentLevelStats
end

function XPModule:OnInit()
    local modDB = ns.DB:GetModuleDB(self.id)
    if modDB.showMobTooltip == nil then
        modDB.showMobTooltip = true
    end
    local charDB = ns.DB:GetCharModuleDB(self.id)
    charDB.history = charDB.history or {}
    self:GetCurrentLevelStats()
end

function XPModule:OnEnteringWorld(isInitialLogin, isReloadingUi)
    self.lastMoney = (type(GetMoney) == "function" and GetMoney()) or 0
    self.merchantOpen = false
    self.mailOpen = false
    self.pendingLootedCopper = 0
    self.pendingQuestCopper = 0
    if isInitialLogin or isReloadingUi or not self.sessionSegmentStart then
        self.lastAnnouncedLevel = UnitLevel("player") or 0
        self:ResetSession(true)
    end
    self:SyncCurrentCharSummary()
end

function XPModule:RecalculateRates()
    local sessionElapsed = self:GetSessionElapsed()
    if sessionElapsed >= 1 and self.sessionXP > 0 then
        self.displayedSessionXPPerHour = self.sessionXP / sessionElapsed * 3600
    else
        self.displayedSessionXPPerHour = 0
    end

    local currentXP = UnitXP("player") or 0
    local levelElapsed = ns.Session:GetLevelTimePlayed(sessionElapsed)
    if levelElapsed >= 1 and currentXP > 0 then
        self.displayedLevelXPPerHour = currentXP / levelElapsed * 3600
    else
        self.displayedLevelXPPerHour = 0
    end
end

function XPModule:ResetSession(silentRefresh)
    self.sessionAccumulated = 0
    self.sessionSegmentStart = (ns.Session and ns.Session:IsPaused()) and nil or GetTime()
    self.sessionXP = 0
    self.sessionKills = 0
    self.sessionQuests = 0
    self.lastGain = 0
    self.lastMobXP = 0
    self.displayedSessionXPPerHour = 0
    self.lastXP = UnitXP("player") or 0
    self.lastMaxXP = UnitXPMax("player") or 0
    self.lastLevel = UnitLevel("player") or 1
    self:RecalculateRates()

    if not silentRefresh and ns.StackManager then
        ns.StackManager:RefreshModuleValues(self.id)
    end
end

function XPModule:OnSessionReset()
    self:ResetSession(true)
end

function XPModule:OnSessionPaused()
    if self.sessionSegmentStart then
        self.sessionAccumulated = (self.sessionAccumulated or 0) + math.max(0, GetTime() - self.sessionSegmentStart)
        self.sessionSegmentStart = nil
    end
end

function XPModule:OnSessionResumed()
    self.sessionSegmentStart = GetTime()
    self.lastXP = UnitXP("player") or 0
    self.lastMaxXP = UnitXPMax("player") or 0
    self.lastLevel = UnitLevel("player") or 1
end

function XPModule:OnTimePlayedSynced()
    self:RecalculateRates()
end

function XPModule:OnRateTick()
    self:RecalculateRates()
end

function XPModule:GetHeaderStatus()
    local level = UnitLevel("player") or 1
    return string.format(ns.L["XP_LEVEL_SHORT_FMT"], level)
end

function XPModule:GetMenuActions()
    local L = ns.L
    return {
        {
            type = "button",
            text = L["XP_MENU_RESET_SESSION"],
            func = function()
                self:ResetSession(false)
            end,
        },
        {
            type = "button",
            text = L["XP_MENU_VIEW_HISTORY"],
            func = function()
                self:PrintHistory()
            end,
        },
        {
            type = "checkbox",
            text = L["XP_MENU_MOB_TOOLTIP"],
            isChecked = function()
                return ns.DB:GetModuleDB(self.id).showMobTooltip ~= false
            end,
            func = function()
                local modDB = ns.DB:GetModuleDB(self.id)
                modDB.showMobTooltip = (modDB.showMobTooltip == false)
            end,
        },
        {
            type = "checkbox",
            text = L["XP_MENU_ANNOUNCE_GUILD"],
            isChecked = function()
                return ns.DB:GetModuleDB(self.id).announceLevelUpGuild ~= false
            end,
            func = function()
                local modDB = ns.DB:GetModuleDB(self.id)
                modDB.announceLevelUpGuild = (modDB.announceLevelUpGuild == false)
            end,
        },
        {
            type = "checkbox",
            text = L["XP_MENU_ANNOUNCE_PARTY"],
            isChecked = function()
                return ns.DB:GetModuleDB(self.id).announceLevelUpParty ~= false
            end,
            func = function()
                local modDB = ns.DB:GetModuleDB(self.id)
                modDB.announceLevelUpParty = (modDB.announceLevelUpParty == false)
            end,
        },
    }
end

function XPModule:ShowLevelUpSummary(newLevel, completedLevel, timePlayed, totalXP, xpPerHour, saveToHistory, levelQuests, levelKills, goldStats)
    local L = ns.L
    local playerName = (type(UnitName) == "function" and UnitName("player")) or "Player"
    local durStr = Format.Duration(timePlayed)
    local qCount = levelQuests or 0
    local kCount = levelKills or 0
    local qStr = Format.Number(qCount)
    local kStr = Format.Number(kCount)

    if saveToHistory then
        local modDB = ns.DB:GetModuleDB(self.id)
        local announceGuild = (modDB.announceLevelUpGuild ~= false)
        local announceParty = (modDB.announceLevelUpParty ~= false)
        local sendChat = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
        if (announceGuild or announceParty) and type(sendChat) == "function" then
            local announceMsg = string.format(
                L["XP_CHAT_LEVELUP_ANNOUNCE_FMT"],
                playerName,
                newLevel,
                durStr,
                qStr,
                kStr
            ):gsub("|", "-")

            if announceGuild and type(IsInGuild) == "function" and IsInGuild() then
                pcall(sendChat, announceMsg, "GUILD")
            end

            if announceParty then
                local inHomeParty = false
                local inInstanceParty = false
                if type(IsInGroup) == "function" then
                    if LE_PARTY_CATEGORY_HOME then
                        inHomeParty = IsInGroup(LE_PARTY_CATEGORY_HOME) and not (type(IsInRaid) == "function" and IsInRaid(LE_PARTY_CATEGORY_HOME))
                    else
                        inHomeParty = IsInGroup() and not (type(IsInRaid) == "function" and IsInRaid())
                    end
                    if LE_PARTY_CATEGORY_INSTANCE then
                        inInstanceParty = IsInGroup(LE_PARTY_CATEGORY_INSTANCE) and not (type(IsInRaid) == "function" and IsInRaid(LE_PARTY_CATEGORY_INSTANCE))
                    end
                elseif type(GetNumPartyMembers) == "function" then
                    inHomeParty = (GetNumPartyMembers() or 0) > 0
                end

                if inHomeParty then
                    pcall(sendChat, announceMsg, "PARTY")
                elseif inInstanceParty then
                    pcall(sendChat, announceMsg, "INSTANCE_CHAT")
                end
            end
        end

        local entry = {
            newLevel = newLevel,
            completedLevel = completedLevel,
            timePlayed = math.floor(timePlayed + 0.5),
            totalXP = totalXP,
            xpPerHour = math.floor(xpPerHour + 0.5),
            questsCompleted = qCount,
            mobsKilled = kCount,
            completedAt = (type(time) == "function" and time()) or 0,
            lootedGold = goldStats and goldStats.lootedGold or 0,
            vendorGold = goldStats and goldStats.vendorGold or 0,
            questGold = goldStats and goldStats.questGold or 0,
            mailGold = goldStats and goldStats.mailGold or 0,
            otherGold = goldStats and goldStats.otherGold or 0,
            totalGold = goldStats and goldStats.totalGold or 0,
        }

        local charDB = ns.DB:GetCharModuleDB(self.id)
        charDB.history = charDB.history or {}
        table.insert(charDB.history, entry)

        self:SyncCurrentCharSummary()

        if ns.ProgressWindow and ns.ProgressWindow.IsShown and ns.ProgressWindow:IsShown() then
            ns.ProgressWindow:Refresh()
        end
    end
end

function XPModule:PrintHistory()
    local L = ns.L
    local charDB = ns.DB:GetCharModuleDB(self.id)
    local history = charDB and charDB.history

    if not history or #history == 0 then
        ns:Print(L["XP_CHAT_HISTORY_EMPTY"])
        return
    end

    ns:Print(L["XP_CHAT_HISTORY_HEADER"])
    for _, entry in ipairs(history) do
        if DEFAULT_CHAT_FRAME then
            DEFAULT_CHAT_FRAME:AddMessage(string.format(
                L["XP_CHAT_HISTORY_ROW_FMT"],
                entry.completedLevel or 0,
                entry.newLevel or 0,
                Format.Duration(entry.timePlayed or 0),
                Format.Number(entry.totalXP or 0),
                Format.Number(entry.xpPerHour or 0)
            ))
        end
    end
end

function XPModule:PLAYER_XP_UPDATE()
    local currentXP = UnitXP("player") or 0
    local currentMaxXP = UnitXPMax("player") or 0
    local currentLevel = UnitLevel("player") or 1

    if ns.Session and ns.Session:IsPaused() then
        self.lastXP = currentXP
        self.lastMaxXP = currentMaxXP
        self.lastLevel = currentLevel
        return
    end

    if not self.sessionSegmentStart and (self.sessionAccumulated or 0) == 0 then
        self:ResetSession(false)
        return
    end

    if currentXP == self.lastXP and currentMaxXP == self.lastMaxXP and currentLevel == self.lastLevel then
        if ns.StackManager then
            ns.StackManager:RefreshModuleValues(self.id)
        end
        return
    end

    local delta = 0
    if currentLevel > self.lastLevel or currentXP < self.lastXP then
        if self.lastMaxXP > 0 then
            self.pendingCompletedMaxXP = self.lastMaxXP
        end
        delta = math.max(0, (self.lastMaxXP - self.lastXP) + currentXP)
    else
        delta = math.max(0, currentXP - self.lastXP)
    end

    if delta > 0 then
        self.sessionXP = self.sessionXP + delta
        self.lastGain = delta
        if self.displayedSessionXPPerHour == 0 then
            self:RecalculateRates()
        end
    end

    self.lastXP = currentXP
    self.lastMaxXP = currentMaxXP
    self.lastLevel = currentLevel

    self:SyncCurrentCharSummary()
    if ns.StackManager then
        ns.StackManager:RefreshModuleValues(self.id)
    end
    if ns.ProgressWindow and ns.ProgressWindow.IsShown and ns.ProgressWindow:IsShown() then
        ns.ProgressWindow:Refresh()
    end
end

function XPModule:UPDATE_EXHAUSTION()
    if ns.StackManager then
        ns.StackManager:RefreshModuleValues(self.id)
    end
end

function XPModule:PLAYER_LEVEL_UP(newLevel)
    newLevel = tonumber(newLevel) or UnitLevel("player") or 1
    if newLevel > self.lastAnnouncedLevel then
        self.lastAnnouncedLevel = newLevel

        local completedLevel = math.max(1, newLevel - 1)
        local totalXP = self.pendingCompletedMaxXP or self.lastMaxXP or 0
        self.pendingCompletedMaxXP = nil

        local timePlayed = ns.Session:GetLevelTimePlayed(self:GetSessionElapsed())
        local xpPerHour = (timePlayed > 0 and totalXP > 0) and (totalXP / timePlayed * 3600) or 0

        local charDB = ns.DB:GetCharModuleDB(self.id)
        local prevStats = charDB and charDB.currentLevelStats
        local levelQuests = (prevStats and prevStats.quests) or 0
        local levelKills = (prevStats and prevStats.kills) or 0
        local goldStats = prevStats and {
            lootedGold = prevStats.lootedGold or 0,
            vendorGold = prevStats.vendorGold or 0,
            questGold = prevStats.questGold or 0,
            mailGold = prevStats.mailGold or 0,
            otherGold = prevStats.otherGold or 0,
            totalGold = prevStats.totalGold or 0,
        } or nil

        self:ResetCurrentLevelStats(newLevel)
        ns.Session:ResetLevelClockOnLevelUp()
        self:ShowLevelUpSummary(newLevel, completedLevel, timePlayed, totalXP, xpPerHour, true, levelQuests, levelKills, goldStats)
        self:SyncCurrentCharSummary()
    end

    self:PLAYER_XP_UPDATE()
end

function XPModule:QUEST_TURNED_IN(_, _, moneyReward)
    local stats = self:GetCurrentLevelStats()
    stats.quests = (stats.quests or 0) + 1

    local rewardCopper = tonumber(moneyReward) or 0
    if rewardCopper > 0 then
        stats.questGold = (stats.questGold or 0) + rewardCopper
        local now = GetTime()
        if (self.recentOtherCopper or 0) > 0 and (now - (self.recentOtherTime or 0)) <= 2 then
            local moved = math.min(rewardCopper, self.recentOtherCopper)
            self.recentOtherCopper = self.recentOtherCopper - moved
            stats.otherGold = math.max(0, (stats.otherGold or 0) - moved)
            local leftover = rewardCopper - moved
            if leftover > 0 then
                self.pendingQuestCopper = (self.pendingQuestCopper or 0) + leftover
            end
        else
            self.pendingQuestCopper = (self.pendingQuestCopper or 0) + rewardCopper
        end
    end

    if not (ns.Session and ns.Session:IsPaused()) then
        self.sessionQuests = (self.sessionQuests or 0) + 1
    end

    self:SyncCurrentCharSummary()
    if ns.StackManager then
        ns.StackManager:RefreshModuleValues(self.id)
    end
    if ns.ProgressWindow and ns.ProgressWindow.IsShown and ns.ProgressWindow:IsShown() then
        ns.ProgressWindow:Refresh()
    end
end

function XPModule:MERCHANT_SHOW()
    self.merchantOpen = true
end

function XPModule:MERCHANT_CLOSED()
    self.merchantOpen = false
end

function XPModule:MAIL_SHOW()
    self.mailOpen = true
end

function XPModule:MAIL_CLOSED()
    self.mailOpen = false
end

function XPModule:CHAT_MSG_MONEY(msg)
    local copper = ParseMoneyMessageCopper(msg)
    if copper > 0 then
        local stats = self:GetCurrentLevelStats()
        stats.lootedGold = (stats.lootedGold or 0) + copper
        -- Handle both event orders: if PLAYER_MONEY already fired just before CHAT_MSG_MONEY, reclassify from otherGold
        local now = GetTime()
        if (self.recentOtherCopper or 0) > 0 and (now - (self.recentOtherTime or 0)) <= 2 then
            local moved = math.min(copper, self.recentOtherCopper)
            self.recentOtherCopper = self.recentOtherCopper - moved
            stats.otherGold = math.max(0, (stats.otherGold or 0) - moved)
            local leftover = copper - moved
            if leftover > 0 then
                self.pendingLootedCopper = (self.pendingLootedCopper or 0) + leftover
            end
        else
            self.pendingLootedCopper = (self.pendingLootedCopper or 0) + copper
        end
        self:SyncCurrentCharSummary()
        if ns.ProgressWindow and ns.ProgressWindow.IsShown and ns.ProgressWindow:IsShown() then
            ns.ProgressWindow:Refresh()
        end
    end
end

function XPModule:PLAYER_MONEY()
    local curMoney = (type(GetMoney) == "function" and GetMoney()) or 0
    local delta = curMoney - (self.lastMoney or curMoney)
    self.lastMoney = curMoney

    if delta <= 0 then
        return
    end

    local stats = self:GetCurrentLevelStats()
    stats.totalGold = (stats.totalGold or 0) + delta

    local remaining = delta
    if (self.pendingLootedCopper or 0) > 0 then
        local consumed = math.min(remaining, self.pendingLootedCopper)
        self.pendingLootedCopper = self.pendingLootedCopper - consumed
        remaining = remaining - consumed
    end
    if remaining > 0 and (self.pendingQuestCopper or 0) > 0 then
        local consumed = math.min(remaining, self.pendingQuestCopper)
        self.pendingQuestCopper = self.pendingQuestCopper - consumed
        remaining = remaining - consumed
    end

    if remaining > 0 then
        if self.merchantOpen then
            stats.vendorGold = (stats.vendorGold or 0) + remaining
        elseif self.mailOpen then
            stats.mailGold = (stats.mailGold or 0) + remaining
        else
            stats.otherGold = (stats.otherGold or 0) + remaining
            self.recentOtherCopper = (self.recentOtherCopper or 0) + remaining
            self.recentOtherTime = GetTime()
        end
    end

    self:SyncCurrentCharSummary()
    if ns.ProgressWindow and ns.ProgressWindow.IsShown and ns.ProgressWindow:IsShown() then
        ns.ProgressWindow:Refresh()
    end
end

function XPModule:PLAYER_LOGOUT()
    self:SyncCurrentCharSummary()
end

function XPModule:RecordEnemyKill()
    local stats = self:GetCurrentLevelStats()
    stats.kills = (stats.kills or 0) + 1

    if not (ns.Session and ns.Session:IsPaused()) then
        self.sessionKills = (self.sessionKills or 0) + 1
    end

    self:SyncCurrentCharSummary()
    if ns.StackManager then
        ns.StackManager:RefreshModuleValues(self.id)
    end
    if ns.ProgressWindow and ns.ProgressWindow.IsShown and ns.ProgressWindow:IsShown() then
        ns.ProgressWindow:Refresh()
    end
end

function XPModule:UNIT_HEALTH(unit)
    unit = Readable(unit)
    if unit ~= "target" then
        return
    end
    if not Readable(UnitExists("target")) or not Readable(UnitIsDead("target")) then
        return
    end
    if Readable(UnitIsPlayer("target")) or not Readable(UnitCanAttack("player", "target")) then
        return
    end
    if type(UnitIsTapDenied) == "function" and Readable(UnitIsTapDenied("target")) then
        return
    end

    local guid = SafeUnitGUID("target")
    if not guid or self.countedDeadGUIDs[guid] then
        return
    end

    local now = GetTime()
    self.countedDeadGUIDs[guid] = now

    -- Prune old GUIDs occasionally
    for g, ts in pairs(self.countedDeadGUIDs) do
        if (now - ts) > 120 then
            self.countedDeadGUIDs[g] = nil
        end
    end

    if (now - (self.lastXPKillTime or 0)) > 1.0 then
        self.lastTargetKillTime = now
        self:RecordEnemyKill()
    end
end

function XPModule:CHAT_MSG_COMBAT_XP_GAIN(msg)
    msg = Readable(msg)
    if type(msg) ~= "string" then
        return
    end
    if ns.XPTooltip and ns.XPTooltip.RecordCombatXPGain then
        ns.XPTooltip:RecordCombatXPGain(msg)
    end
    if not mobXPPattern then
        return
    end
    local xpStr = msg:match(mobXPPattern)
    local mobXP = tonumber(xpStr)
    if mobXP and mobXP > 0 then
        if not (ns.Session and ns.Session:IsPaused()) then
            self.lastMobXP = mobXP
        end
        local now = GetTime()
        -- Count XP kills if target death didn't already count this kill (e.g. AoE/DoT/party kill)
        if (now - (self.lastTargetKillTime or 0)) > 1.0 then
            self.lastXPKillTime = now
            self:RecordEnemyKill()
        elseif ns.StackManager then
            ns.StackManager:RefreshModuleValues(self.id)
        end
    end
end

ns:RegisterModule("xp", XPModule)
