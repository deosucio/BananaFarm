local _, ns = ...

local DailyProgress = {
    initialized = false,
    lastXP = 0,
    lastMaxXP = 0,
    lastLevel = 0,
    lastMoney = 0,
    lastLifetimeHK = nil,
    merchantOpen = false,
    mailOpen = false,
    pendingLootedCopper = 0,
    pendingQuestCopper = 0,
    recentOtherCopper = 0,
    recentOtherTime = 0,
    countedDeadGUIDs = {},
    countedDeadPvPGUIDs = {},
    engagedPvPGUIDs = {},
    petTargetPvPGUIDs = {},
    targetingMePlayers = {},
    seenEnemyPlayers = {},
    seenEnemyByName = {},
    seenEnemyCount = 0,
    recentDirectPvPKillTimes = {},
    recentKillRecords = {},
    lastHonorGainAmount = 0,
    lastHonorGainTime = 0,
    lastRecapID = nil,
    knownPetGUIDs = {},
    lastTargetKillTime = 0,
    lastXPKillTime = 0,
    lastDateStr = nil,
}
ns.DailyProgress = DailyProgress

local MAX_PVP_LOG_ENTRIES = 2000
local MAX_SEEN_ENEMIES = 500
local ENGAGED_WINDOW = 20
local PET_KILL_WINDOW = 6
local KILL_DEDUP_WINDOW = 5
local HK_DEDUP_WINDOW = 15
local HONOR_ATTACH_WINDOW = 4
local FEIGN_DEATH_SPELL_ID = 5384

local function IsSecret(val)
    if ns.Compat and ns.Compat.IsSecret then
        return ns.Compat.IsSecret(val)
    end
    return type(issecretvalue) == "function" and issecretvalue(val) == true
end

local function IsSecretTable(val)
    if ns.Compat and ns.Compat.IsSecretTable then
        return ns.Compat.IsSecretTable(val)
    end
    return type(issecrettable) == "function" and issecrettable(val) == true
end

local function Readable(val)
    if val == nil or IsSecret(val) then
        return nil
    end
    return val
end

local function SafeUnitGUID(unit)
    if ns.Compat and ns.Compat.SafeUnitGUID then
        return ns.Compat.SafeUnitGUID(unit)
    end
    if type(UnitGUID) ~= "function" then
        return nil
    end
    local ok, g = pcall(UnitGUID, unit)
    g = ok and Readable(g) or nil
    return (type(g) == "string" and g ~= "") and g or nil
end

local function ParseHonorMessageAmount(msg)
    msg = Readable(msg)
    if type(msg) ~= "string" or msg == "" then
        return 0
    end
    local amount = 0
    for numStr in msg:gmatch("(%d+)") do
        local n = tonumber(numStr)
        if n and n > 0 then
            amount = n
        end
    end
    return amount
end

local function GetCurrentRecapID()
    if not (C_DeathRecap and type(C_DeathRecap.GetRecapLink) == "function") then
        return nil
    end
    local ok, link = pcall(C_DeathRecap.GetRecapLink)
    link = ok and Readable(link) or nil
    if type(link) ~= "string" then
        return nil
    end
    return tonumber(link:match("death:(%d+)"))
end

local function IsPlayerFeigningDeath()
    if type(UnitIsFeignDeath) == "function" then
        local ok, feigning = pcall(UnitIsFeignDeath, "player")
        if ok and Readable(feigning) == true then
            return true
        end
    end
    if C_UnitAuras and type(C_UnitAuras.GetPlayerAuraBySpellID) == "function" then
        local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, FEIGN_DEATH_SPELL_ID)
        if ok and type(aura) == "table" and not IsSecretTable(aura) then
            return true
        end
    end
    return false
end

local FALLBACK_PALETTE = {
    { 0.55, 0.95, 0.45 }, -- Emerald
    { 1.00, 0.84, 0.28 }, -- Gold
    { 0.42, 0.76, 1.00 }, -- Sky Blue
    { 0.98, 0.52, 0.72 }, -- Rose
    { 0.74, 0.58, 1.00 }, -- Violet
    { 0.35, 0.92, 0.86 }, -- Teal
    { 1.00, 0.62, 0.32 }, -- Orange
    { 0.92, 0.92, 0.55 }, -- Pale Yellow
}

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
    if type(msg) ~= "string" then
        return 0
    end
    local g = (moneyGoldPat and tonumber(msg:match(moneyGoldPat))) or 0
    local s = (moneySilverPat and tonumber(msg:match(moneySilverPat))) or 0
    local c = (moneyCopperPat and tonumber(msg:match(moneyCopperPat))) or 0
    return (g * 10000) + (s * 100) + c
end

local function BuildMobXPPattern()
    local template = COMBATLOG_XPGAIN_FIRSTPERSON
    if type(template) ~= "string" then
        return nil
    end
    local pattern = template:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
    pattern = pattern:gsub("%%%%%d+%%%$s", ".+"):gsub("%%%%s", ".+")
    pattern = pattern:gsub("%%%%%d+%%%$d", "(%%d+)"):gsub("%%%%d", "(%%d+)")
    return pattern
end

local mobXPPattern = BuildMobXPPattern()

local function DateStringToDayNum(dateStr)
    if type(dateStr) ~= "string" then
        return 0
    end
    local y, m, d = dateStr:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
    if not y then
        return 0
    end
    local t = time({
        year = tonumber(y),
        month = tonumber(m),
        day = tonumber(d),
        hour = 12,
        min = 0,
        sec = 0,
    })
    return math.floor((t or 0) / 86400)
end

local function GetTodayDateString()
    if type(date) == "function" then
        return date("%Y-%m-%d")
    end
    return "1970-01-01"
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

local function EnsureDailyEntryFields(entry, dateStr, dayNum)
    entry.date = entry.date or dateStr
    entry.dayNum = entry.dayNum or dayNum
    entry.xpGained = entry.xpGained or 0
    entry.kills = entry.kills or 0
    entry.pvpKills = entry.pvpKills or 0
    entry.deaths = entry.deaths or 0
    entry.lootedGold = entry.lootedGold or 0
    entry.vendorGold = entry.vendorGold or 0
    entry.questGold = entry.questGold or 0
    entry.auctionGold = entry.auctionGold or 0
    entry.mailGold = entry.mailGold or 0
    entry.otherGold = entry.otherGold or 0
    entry.totalGoldEarned = entry.totalGoldEarned or 0
    return entry
end

function DailyProgress:GetCharColor(classFile, index)
    if classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile] then
        local c = RAID_CLASS_COLORS[classFile]
        return { c.r or 0.8, c.g or 0.8, c.b or 0.8 }
    end
    local idx = ((index or 1) - 1) % #FALLBACK_PALETTE + 1
    return FALLBACK_PALETTE[idx]
end

function DailyProgress:GetDB()
    if ns.DB and ns.DB.Init then
        ns.DB:Init()
    end
    BananaFarmDB = BananaFarmDB or {}
    if type(BananaFarmDB.dailyProgress) ~= "table" then
        BananaFarmDB.dailyProgress = {}
    end
    local pdb = BananaFarmDB.dailyProgress
    if pdb.metric ~= "gold" and pdb.metric ~= "level" then
        pdb.metric = "gold"
    end
    if type(pdb.range) ~= "number" then
        pdb.range = 14
    end
    if type(pdb.selectedChar) ~= "string" or pdb.selectedChar == "" then
        pdb.selectedChar = "ALL"
    end
    if type(pdb.characters) ~= "table" then
        pdb.characters = {}
    end
    return pdb
end

function DailyProgress:NotifyUI()
    if ns.ProgressWindow and ns.ProgressWindow.IsShown and ns.ProgressWindow:IsShown() then
        ns.ProgressWindow:Refresh()
    end
end

function DailyProgress:GetMetric()
    return self:GetDB().metric
end

function DailyProgress:SetMetric(metric)
    if metric ~= "gold" and metric ~= "level" then
        return
    end
    self:GetDB().metric = metric
    self:NotifyUI()
end

function DailyProgress:GetRange()
    return self:GetDB().range
end

function DailyProgress:SetRange(days)
    self:GetDB().range = tonumber(days) or 14
    self:NotifyUI()
end

function DailyProgress:GetSelectedChar()
    return self:GetDB().selectedChar
end

function DailyProgress:SetSelectedChar(charKey)
    self:GetDB().selectedChar = charKey or "ALL"
    self:NotifyUI()
end

function DailyProgress:GetOrCreateTodayEntry()
    local pdb = self:GetDB()
    local charName, realm, charKey, classFile = GetCurrentCharMeta()
    if charName == "Unknown" then
        return nil
    end

    -- Migrate any legacy "Name-" key if realm is now known
    local brokenKey = charName .. "-"
    if brokenKey ~= charKey and type(pdb.characters[brokenKey]) == "table" then
        if type(pdb.characters[charKey]) ~= "table" then
            pdb.characters[charKey] = pdb.characters[brokenKey]
        elseif type(pdb.characters[brokenKey].days) == "table" then
            pdb.characters[charKey].days = pdb.characters[charKey].days or {}
            for dStr, dEnt in pairs(pdb.characters[brokenKey].days) do
                if not pdb.characters[charKey].days[dStr] then
                    pdb.characters[charKey].days[dStr] = dEnt
                end
            end
        end
        pdb.characters[brokenKey] = nil
    end

    local charDB = pdb.characters[charKey]
    if type(charDB) ~= "table" then
        charDB = {
            name = charName,
            realm = realm,
            classFile = classFile,
            days = {},
        }
        pdb.characters[charKey] = charDB
    else
        charDB.name = charName
        charDB.realm = realm
        if classFile then
            charDB.classFile = classFile
        end
        charDB.days = charDB.days or {}
    end

    local dateStr = GetTodayDateString()
    local dayNum = DateStringToDayNum(dateStr)
    local entry = charDB.days[dateStr]
    if type(entry) ~= "table" then
        entry = EnsureDailyEntryFields({}, dateStr, dayNum)
        charDB.days[dateStr] = entry
    else
        EnsureDailyEntryFields(entry, dateStr, dayNum)
    end
    return entry, charDB
end

function DailyProgress:AppendPvPLogEntry(record)
    if type(record) ~= "table" then
        return nil
    end
    local _, charDB = self:GetOrCreateTodayEntry()
    if not charDB then
        return nil
    end
    if type(charDB.pvpLog) ~= "table" then
        charDB.pvpLog = {}
    end
    table.insert(charDB.pvpLog, record)
    local overflow = #charDB.pvpLog - MAX_PVP_LOG_ENTRIES
    if overflow > 0 then
        for _ = 1, overflow do
            table.remove(charDB.pvpLog, 1)
        end
    end
    return record
end

function DailyProgress:GetPvPLog(charKey)
    local pdb = self:GetDB()
    local _, _, currentCharKey = GetCurrentCharMeta()
    local targetKey = charKey or currentCharKey
    local charDB = pdb.characters[targetKey]
    if not charDB or type(charDB.pvpLog) ~= "table" then
        return {}
    end
    return charDB.pvpLog
end

function DailyProgress:CaptureBaselines()
    self.lastXP = (type(UnitXP) == "function" and UnitXP("player")) or 0
    self.lastMaxXP = (type(UnitXPMax) == "function" and UnitXPMax("player")) or 0
    self.lastLevel = (type(UnitLevel) == "function" and UnitLevel("player")) or 1
    self.lastMoney = (type(GetMoney) == "function" and GetMoney()) or 0
    if type(GetPVPLifetimeStats) == "function" then
        local rawHK = GetPVPLifetimeStats()
        self.lastLifetimeHK = tonumber(Readable(rawHK)) or 0
    end
    self.merchantOpen = false
    self.mailOpen = false
    self.pendingLootedCopper = 0
    self.pendingQuestCopper = 0
    self.recentOtherCopper = 0
    self.engagedPvPGUIDs = {}
    self.petTargetPvPGUIDs = {}
    self.targetingMePlayers = {}
    self.lastRecapID = GetCurrentRecapID()
    self:TrackPlayerPet()
    self.lastDateStr = GetTodayDateString()
end

function DailyProgress:RecordSnapshot(xpDelta, allowZeroGold)
    local entry = self:GetOrCreateTodayEntry()
    if not entry then
        return
    end

    local level = (type(UnitLevel) == "function" and tonumber(Readable(UnitLevel("player")))) or 0
    local xp = (type(UnitXP) == "function" and tonumber(Readable(UnitXP("player")))) or 0
    local maxXP = (type(UnitXPMax) == "function" and tonumber(Readable(UnitXPMax("player")))) or 0
    local gold = (type(GetMoney) == "function" and tonumber(Readable(GetMoney()))) or 0

    if level > 0 then
        local frac = 0
        if maxXP > 0 then
            frac = math.max(0, math.min(0.9999, xp / maxXP))
        end
        entry.level = level
        entry.xp = xp
        entry.maxXP = maxXP
        entry.levelFrac = level + frac
    end

    -- Protect against 0-gold reads during login/logout teardown unless explicitly from PLAYER_MONEY
    if gold > 0 or allowZeroGold or entry.gold == nil then
        entry.gold = gold
    end

    entry.updatedAt = (type(time) == "function" and time()) or 0
    if xpDelta and xpDelta > 0 then
        entry.xpGained = (entry.xpGained or 0) + xpDelta
    end

    self:NotifyUI()
end

function DailyProgress:OnXPUpdate()
    local curXP = (type(UnitXP) == "function" and UnitXP("player")) or 0
    local curMaxXP = (type(UnitXPMax) == "function" and UnitXPMax("player")) or 0
    local curLevel = (type(UnitLevel) == "function" and UnitLevel("player")) or 1

    local gained = 0
    if curLevel > self.lastLevel then
        gained = math.max(0, (self.lastMaxXP - self.lastXP) + curXP)
    elseif curXP > self.lastXP then
        gained = curXP - self.lastXP
    end

    self.lastXP = curXP
    self.lastMaxXP = curMaxXP
    self.lastLevel = curLevel

    self:RecordSnapshot(gained)
end

function DailyProgress:OnChatMoney(msg)
    local copper = ParseMoneyMessageCopper(msg)
    if copper <= 0 then
        return
    end
    local entry = self:GetOrCreateTodayEntry()
    if not entry then
        return
    end
    entry.lootedGold = (entry.lootedGold or 0) + copper
    local now = GetTime()
    if (self.recentOtherCopper or 0) > 0 and (now - (self.recentOtherTime or 0)) <= 2 then
        local moved = math.min(copper, self.recentOtherCopper)
        self.recentOtherCopper = self.recentOtherCopper - moved
        entry.otherGold = math.max(0, (entry.otherGold or 0) - moved)
        local leftover = copper - moved
        if leftover > 0 then
            self.pendingLootedCopper = (self.pendingLootedCopper or 0) + leftover
        end
    else
        self.pendingLootedCopper = (self.pendingLootedCopper or 0) + copper
    end
    self:NotifyUI()
end

function DailyProgress:RecordAuctionGold(copper)
    copper = tonumber(copper) or 0
    if copper <= 0 then
        return
    end
    local entry = self:GetOrCreateTodayEntry()
    if not entry then
        return
    end
    entry.auctionGold = (entry.auctionGold or 0) + copper
    -- If this mail gold was just counted under mailGold, move it cleanly to auctionGold
    if (entry.mailGold or 0) >= copper then
        entry.mailGold = entry.mailGold - copper
    end
    self:NotifyUI()
end

function DailyProgress:OnQuestTurnedIn(moneyReward)
    local rewardCopper = tonumber(moneyReward) or 0
    if rewardCopper <= 0 then
        return
    end
    local entry = self:GetOrCreateTodayEntry()
    if not entry then
        return
    end
    entry.questGold = (entry.questGold or 0) + rewardCopper
    local now = GetTime()
    if (self.recentOtherCopper or 0) > 0 and (now - (self.recentOtherTime or 0)) <= 2 then
        local moved = math.min(rewardCopper, self.recentOtherCopper)
        self.recentOtherCopper = self.recentOtherCopper - moved
        entry.otherGold = math.max(0, (entry.otherGold or 0) - moved)
        local leftover = rewardCopper - moved
        if leftover > 0 then
            self.pendingQuestCopper = (self.pendingQuestCopper or 0) + leftover
        end
    else
        self.pendingQuestCopper = (self.pendingQuestCopper or 0) + rewardCopper
    end
    self:NotifyUI()
end

function DailyProgress:OnPlayerMoney()
    local curMoney = (type(GetMoney) == "function" and GetMoney()) or 0
    local delta = curMoney - (self.lastMoney or curMoney)
    self.lastMoney = curMoney

    local entry = self:GetOrCreateTodayEntry()
    if entry and delta > 0 then
        entry.totalGoldEarned = (entry.totalGoldEarned or 0) + delta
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
                entry.vendorGold = (entry.vendorGold or 0) + remaining
            elseif self.mailOpen then
                entry.mailGold = (entry.mailGold or 0) + remaining
            else
                entry.otherGold = (entry.otherGold or 0) + remaining
                self.recentOtherCopper = (self.recentOtherCopper or 0) + remaining
                self.recentOtherTime = GetTime()
            end
        end
    end

    self:RecordSnapshot(0, true)
end

function DailyProgress:CacheEnemyPlayerUnit(unit)
    if type(unit) ~= "string" or type(UnitExists) ~= "function" then
        return nil
    end
    if not Readable(UnitExists(unit)) or not Readable(UnitIsPlayer(unit)) then
        return nil
    end
    local isEnemy = (type(UnitIsEnemy) == "function" and Readable(UnitIsEnemy("player", unit)))
        or (type(UnitCanAttack) == "function" and Readable(UnitCanAttack("player", unit)))
    if not isEnemy then
        return nil
    end

    local guid = SafeUnitGUID(unit)
    local name, realm = nil, nil
    if ns.Compat and ns.Compat.SafeUnitName then
        name, realm = ns.Compat.SafeUnitName(unit)
    elseif type(UnitName) == "function" then
        local ok, n, r = pcall(UnitName, unit)
        if ok then
            name = Readable(n)
            realm = Readable(r)
        end
    end
    local fullName = (ns.Compat and ns.Compat.FormatFullName and ns.Compat.FormatFullName(name, realm))
        or (name and realm and realm ~= "" and (name .. "-" .. realm))
        or name

    local level = (type(UnitLevel) == "function" and tonumber(Readable(UnitLevel(unit)))) or nil
    local classFile = nil
    if type(UnitClass) == "function" then
        local _, cf = UnitClass(unit)
        classFile = Readable(cf)
    end
    local race = (type(UnitRace) == "function" and Readable((UnitRace(unit)))) or nil
    local guild = (type(GetGuildInfo) == "function" and Readable((GetGuildInfo(unit)))) or nil

    local now = GetTime()
    local info = (guid and self.seenEnemyPlayers[guid]) or {}
    info.guid = guid or info.guid
    info.name = fullName or info.name
    if level ~= nil then
        info.level = level
    end
    info.classFile = classFile or info.classFile
    info.race = race or info.race
    info.guild = guild or info.guild
    info.seenAt = now

    if guid then
        if not self.seenEnemyPlayers[guid] then
            self.seenEnemyCount = (self.seenEnemyCount or 0) + 1
            if self.seenEnemyCount > MAX_SEEN_ENEMIES then
                self.seenEnemyPlayers = {}
                self.seenEnemyByName = {}
                self.seenEnemyCount = 1
            end
        end
        self.seenEnemyPlayers[guid] = info
    end
    if info.name then
        self.seenEnemyByName[info.name] = info
    end

    -- Track whether this hostile player is targeting us (for death attribution fallback)
    if guid and type(UnitIsUnit) == "function" then
        local ok, same = pcall(UnitIsUnit, unit .. "target", "player")
        if ok and Readable(same) == true then
            self.targetingMePlayers[guid] = now
        end
    end

    return info
end

function DailyProgress:GetEnemyInfoByGUID(guid)
    if type(guid) ~= "string" or guid == "" then
        return nil
    end
    local cached = self.seenEnemyPlayers[guid]
    if cached then
        return cached
    end
    if type(GetPlayerInfoByGUID) == "function" then
        local ok, _, englishClass, _, englishRace, _, name, realm = pcall(GetPlayerInfoByGUID, guid)
        if ok then
            name = Readable(name)
            realm = Readable(realm)
            englishClass = Readable(englishClass)
            englishRace = Readable(englishRace)
            local fullName = (ns.Compat and ns.Compat.FormatFullName and ns.Compat.FormatFullName(name, realm))
                or (name and realm and realm ~= "" and (name .. "-" .. realm))
                or name
            if fullName then
                return {
                    guid = guid,
                    name = fullName,
                    classFile = englishClass,
                    race = englishRace,
                }
            end
        end
    end
    return nil
end

function DailyProgress:MarkEnemyEngaged(guid, isPet)
    if type(guid) ~= "string" or guid == "" then
        return
    end
    local now = GetTime()
    self.engagedPvPGUIDs[guid] = now
    if isPet then
        self.petTargetPvPGUIDs[guid] = now
    end
    for g, ts in pairs(self.engagedPvPGUIDs) do
        if (now - ts) > 60 then
            self.engagedPvPGUIDs[g] = nil
        end
    end
    for g, ts in pairs(self.petTargetPvPGUIDs) do
        if (now - ts) > 60 then
            self.petTargetPvPGUIDs[g] = nil
        end
    end
end

function DailyProgress:BuildCombatLogRecord(recordType, info, opts)
    opts = opts or {}
    local zone, subZone, mapID, x, y = nil, nil, nil, nil, nil
    if ns.Compat and ns.Compat.GetPlayerPosition then
        zone, subZone, mapID, x, y = ns.Compat.GetPlayerPosition()
    elseif type(GetZoneText) == "function" then
        zone = Readable(GetZoneText())
    end
    local playerLevel = (type(UnitLevel) == "function" and tonumber(Readable(UnitLevel("player")))) or self.lastLevel or 1
    return {
        type = recordType,
        timestamp = (type(time) == "function" and time()) or 0,
        date = GetTodayDateString(),
        playerLevel = playerLevel,
        enemyName = info and info.name or opts.enemyName or nil,
        enemyGUID = info and info.guid or opts.enemyGUID or nil,
        enemyLevel = info and info.level or opts.enemyLevel or nil,
        enemyClass = info and info.classFile or opts.enemyClass or nil,
        enemyRace = info and info.race or opts.enemyRace or nil,
        enemyGuild = info and info.guild or opts.enemyGuild or nil,
        zone = zone,
        subZone = subZone,
        mapID = mapID,
        x = x,
        y = y,
        honor = opts.honor or 0,
        killingBlow = opts.killingBlow and true or false,
        isPvP = (opts.isPvP ~= false),
        source = opts.source or "unknown",
    }
end

function DailyProgress:RecordPvPKill(destGUID, opts)
    opts = opts or {}
    local now = GetTime()
    if type(destGUID) == "string" and destGUID ~= "" then
        local prevTime = self.countedDeadPvPGUIDs[destGUID]
        if prevTime and (now - prevTime) <= KILL_DEDUP_WINDOW then
            return
        end
        self.countedDeadPvPGUIDs[destGUID] = now
        self.engagedPvPGUIDs[destGUID] = nil
        self.petTargetPvPGUIDs[destGUID] = nil
        for g, ts in pairs(self.countedDeadPvPGUIDs) do
            if (now - ts) > 30 then
                self.countedDeadPvPGUIDs[g] = nil
            end
        end
        table.insert(self.recentDirectPvPKillTimes, now)
    end

    local entry = self:GetOrCreateTodayEntry()
    if entry then
        entry.pvpKills = (entry.pvpKills or 0) + 1
        entry.updatedAt = (type(time) == "function" and time()) or 0
    end

    local info = destGUID and self:GetEnemyInfoByGUID(destGUID) or nil
    local honor = opts.honor or 0
    if honor == 0 and (self.lastHonorGainAmount or 0) > 0 and (now - (self.lastHonorGainTime or 0)) <= 2.0 then
        honor = self.lastHonorGainAmount
        self.lastHonorGainAmount = 0
    end

    local record = self:BuildCombatLogRecord("kill", info, {
        enemyGUID = destGUID,
        honor = honor,
        killingBlow = opts.killingBlow,
        isPvP = true,
        source = opts.source or "party_kill",
    })
    self:AppendPvPLogEntry(record)
    table.insert(self.recentKillRecords, { record = record, time = now })
    while #self.recentKillRecords > 10 do
        table.remove(self.recentKillRecords, 1)
    end

    self:NotifyUI()
end

function DailyProgress:OnHonorGain(msg)
    local amount = ParseHonorMessageAmount(msg)
    local now = GetTime()
    if amount > 0 then
        local entry = self:GetOrCreateTodayEntry()
        if entry then
            entry.honor = (entry.honor or 0) + amount
        end
        local attached = false
        for i = #self.recentKillRecords, 1, -1 do
            local item = self.recentKillRecords[i]
            if (now - item.time) <= HONOR_ATTACH_WINDOW and item.record and (item.record.honor or 0) == 0 then
                item.record.honor = amount
                attached = true
                break
            end
        end
        if not attached then
            self.lastHonorGainAmount = amount
            self.lastHonorGainTime = now
        end
    end
    self:SyncPvPKills(true)
end

function DailyProgress:ReadKillerFromDeathRecap()
    if not (C_DeathRecap and type(C_DeathRecap.GetRecapEvents) == "function") then
        return nil, "unavailable"
    end
    local id = GetCurrentRecapID()
    if id and id == self.lastRecapID then
        return nil, "stale"
    end
    self.lastRecapID = id

    local ok, events = pcall(C_DeathRecap.GetRecapEvents)
    if not ok or type(events) ~= "table" or IsSecretTable(events) then
        return nil, "unreadable"
    end
    local ev = events[1]
    if type(ev) ~= "table" or IsSecretTable(ev) then
        return nil, "empty"
    end

    local stamp = Readable(ev.timestamp)
    if type(stamp) == "number" and stamp > 1000000000 and type(time) == "function" and math.abs(time() - stamp) > 60 then
        return nil, "stale"
    end
    if Readable(ev.hideCaster) then
        return nil, "hidden"
    end

    local srcGUID = Readable(ev.sourceGUID)
    local srcName = Readable(ev.sourceName)
    if type(srcGUID) == "string" and srcGUID:match("^Player%-") then
        local info = self:GetEnemyInfoByGUID(srcGUID) or { guid = srcGUID, name = srcName }
        if not info.name and type(srcName) == "string" and srcName ~= "" then
            info.name = srcName
        end
        return info, "death_recap", true
    end
    if type(srcName) == "string" and srcName ~= "" then
        local byName = self.seenEnemyByName[srcName] or self.seenEnemyByName[(srcName:gsub("%s+", "-"))]
        if byName then
            return byName, "death_recap", true
        end
        return { name = srcName }, "death_recap", false
    end
    return nil, "no_killer", false
end

function DailyProgress:ResolveDeathLog(suspects, posSnapshot, playerLevel, attempt)
    if IsPlayerFeigningDeath() then
        return
    end
    local killerInfo, how, isPvP = self:ReadKillerFromDeathRecap()
    if not killerInfo and how == "stale" and attempt < 2 and C_Timer and type(C_Timer.After) == "function" then
        C_Timer.After(1.0, function()
            self:ResolveDeathLog(suspects, posSnapshot, playerLevel, attempt + 1)
        end)
        return
    end

    if not killerInfo and (how == "unavailable" or how == "unreadable" or how == "empty" or how == "stale" or how == "hidden") then
        if #suspects == 1 then
            killerInfo = self:GetEnemyInfoByGUID(suspects[1]) or { guid = suspects[1] }
            how = "death_target"
            isPvP = true
        else
            how = "death_unknown"
            isPvP = false
        end
    end

    local record = {
        type = "death",
        timestamp = posSnapshot.timestamp,
        date = posSnapshot.date,
        playerLevel = playerLevel,
        enemyName = killerInfo and killerInfo.name or nil,
        enemyGUID = killerInfo and killerInfo.guid or nil,
        enemyLevel = killerInfo and killerInfo.level or nil,
        enemyClass = killerInfo and killerInfo.classFile or nil,
        enemyRace = killerInfo and killerInfo.race or nil,
        enemyGuild = killerInfo and killerInfo.guild or nil,
        zone = posSnapshot.zone,
        subZone = posSnapshot.subZone,
        mapID = posSnapshot.mapID,
        x = posSnapshot.x,
        y = posSnapshot.y,
        honor = 0,
        killingBlow = false,
        isPvP = isPvP and true or false,
        source = how or "death_unknown",
    }
    self:AppendPvPLogEntry(record)
end

function DailyProgress:OnPlayerDead()
    if IsPlayerFeigningDeath() then
        return
    end
    local entry = self:GetOrCreateTodayEntry()
    if not entry then
        return
    end
    entry.deaths = (entry.deaths or 0) + 1
    entry.updatedAt = (type(time) == "function" and time()) or 0
    self:NotifyUI()

    local now = GetTime()
    local suspectSet = {}
    local suspects = {}
    for guid, ts in pairs(self.targetingMePlayers) do
        if (now - ts) <= 10 then
            suspectSet[guid] = true
            table.insert(suspects, guid)
        else
            self.targetingMePlayers[guid] = nil
        end
    end
    if #suspects == 0 then
        for guid, ts in pairs(self.engagedPvPGUIDs) do
            if (now - ts) <= 10 and not suspectSet[guid] then
                suspectSet[guid] = true
                table.insert(suspects, guid)
            end
        end
    end

    local zone, subZone, mapID, x, y = nil, nil, nil, nil, nil
    if ns.Compat and ns.Compat.GetPlayerPosition then
        zone, subZone, mapID, x, y = ns.Compat.GetPlayerPosition()
    elseif type(GetZoneText) == "function" then
        zone = Readable(GetZoneText())
    end
    local posSnapshot = {
        timestamp = (type(time) == "function" and time()) or 0,
        date = GetTodayDateString(),
        zone = zone,
        subZone = subZone,
        mapID = mapID,
        x = x,
        y = y,
    }
    local playerLevel = (type(UnitLevel) == "function" and tonumber(Readable(UnitLevel("player")))) or self.lastLevel or 1

    if C_Timer and type(C_Timer.After) == "function" then
        C_Timer.After(0.5, function()
            self:ResolveDeathLog(suspects, posSnapshot, playerLevel, 1)
        end)
    else
        self:ResolveDeathLog(suspects, posSnapshot, playerLevel, 2)
    end
end

function DailyProgress:TrackPlayerPet()
    local petGUID = SafeUnitGUID("pet")
    if petGUID then
        self.knownPetGUIDs[petGUID] = GetTime()
    end
    local petTargetInfo = self:CacheEnemyPlayerUnit("pettarget")
    if petTargetInfo and petTargetInfo.guid then
        local dead = (type(UnitIsDeadOrGhost) == "function" and Readable(UnitIsDeadOrGhost("pettarget")))
            or (type(UnitIsDead) == "function" and Readable(UnitIsDead("pettarget")))
        if not dead then
            self:MarkEnemyEngaged(petTargetInfo.guid, true)
        end
    end
end

function DailyProgress:OnPartyKill(attackerGUID, targetGUID)
    if IsSecret(attackerGUID) or IsSecret(targetGUID) then
        return
    end
    if type(attackerGUID) ~= "string" or type(targetGUID) ~= "string" or targetGUID == "" then
        return
    end
    if not targetGUID:match("^Player%-") then
        return
    end

    local playerGUID = SafeUnitGUID("player")
    if playerGUID and targetGUID == playerGUID then
        return
    end

    local petGUID = SafeUnitGUID("pet")
    local isMine = (playerGUID and attackerGUID == playerGUID)
        or (petGUID and attackerGUID == petGUID)
        or (self.knownPetGUIDs[attackerGUID] ~= nil)

    if isMine then
        self:RecordPvPKill(targetGUID, {
            killingBlow = true,
            source = "party_kill",
        })
        return
    end

    local engagedAt = self.engagedPvPGUIDs[targetGUID]
    if engagedAt and (GetTime() - engagedAt) <= ENGAGED_WINDOW then
        self:RecordPvPKill(targetGUID, {
            killingBlow = false,
            source = "assist",
        })
    end
end

function DailyProgress:OnUnitDied(guid)
    guid = Readable(guid)
    if type(guid) ~= "string" or guid == "" or not guid:match("^Player%-") then
        return
    end
    local playerGUID = SafeUnitGUID("player")
    if playerGUID and guid == playerGUID then
        return
    end

    local now = GetTime()
    local petAt = self.petTargetPvPGUIDs[guid]
    local engagedAt = self.engagedPvPGUIDs[guid]
    local isPetKill = petAt and (now - petAt) <= PET_KILL_WINDOW
    local isAssist = engagedAt and (now - engagedAt) <= ENGAGED_WINDOW
    if not isPetKill and not isAssist then
        return
    end

    local function finalize()
        local prevTime = self.countedDeadPvPGUIDs[guid]
        if prevTime and (GetTime() - prevTime) <= KILL_DEDUP_WINDOW then
            return
        end
        if isPetKill then
            self:RecordPvPKill(guid, {
                killingBlow = true,
                source = "pet_kill",
            })
        else
            self:RecordPvPKill(guid, {
                killingBlow = false,
                source = "assist",
            })
        end
    end

    -- Wait briefly so PARTY_KILL claims killingBlow=true first if it arrives for the same death
    if C_Timer and type(C_Timer.After) == "function" then
        C_Timer.After(0.35, finalize)
    else
        finalize()
    end
end

function DailyProgress:OnPlayerSpellCastSucceeded(unit)
    if unit ~= "player" then
        return
    end
    local info = self:CacheEnemyPlayerUnit("target")
    if not info or not info.guid then
        return
    end
    local dead = (type(UnitIsDeadOrGhost) == "function" and Readable(UnitIsDeadOrGhost("target")))
        or (type(UnitIsDead) == "function" and Readable(UnitIsDead("target")))
    if not dead then
        self:MarkEnemyEngaged(info.guid, false)
    end
end

function DailyProgress:OnUnitCombat(unit)
    if unit ~= "target" then
        return
    end
    local inCombat = (type(InCombatLockdown) == "function" and InCombatLockdown())
        or (type(UnitAffectingCombat) == "function" and Readable(UnitAffectingCombat("player")))
    if not inCombat then
        return
    end
    local info = self:CacheEnemyPlayerUnit("target")
    if not info or not info.guid then
        return
    end
    local dead = (type(UnitIsDeadOrGhost) == "function" and Readable(UnitIsDeadOrGhost("target")))
        or (type(UnitIsDead) == "function" and Readable(UnitIsDead("target")))
    if not dead then
        self:MarkEnemyEngaged(info.guid, false)
    end
end

function DailyProgress:SyncPvPKills(scheduleRetry)
    if type(GetPVPLifetimeStats) ~= "function" then
        return
    end
    local rawHK = GetPVPLifetimeStats()
    local hk = tonumber(Readable(rawHK)) or 0
    if self.lastLifetimeHK == nil then
        self.lastLifetimeHK = hk
        return
    end
    local delta = hk - self.lastLifetimeHK
    self.lastLifetimeHK = hk
    if delta <= 0 then
        if scheduleRetry and C_Timer and type(C_Timer.After) == "function" then
            C_Timer.After(1.5, function()
                self:SyncPvPKills(false)
            end)
        end
        return
    end

    local now = GetTime()
    local remaining = {}
    local consumed = 0
    for _, ts in ipairs(self.recentDirectPvPKillTimes) do
        if (now - ts) <= HK_DEDUP_WINDOW then
            if consumed < delta then
                consumed = consumed + 1
            else
                table.insert(remaining, ts)
            end
        end
    end
    self.recentDirectPvPKillTimes = remaining

    local extraDelta = delta - consumed
    if extraDelta > 0 then
        for _ = 1, extraDelta do
            self:RecordPvPKill(nil, {
                killingBlow = false,
                source = "hk_sync",
            })
        end
    end
end

function DailyProgress:OnUnitHealth(unit)
    if unit ~= "target" then
        return
    end
    if not Readable(UnitExists("target")) then
        return
    end
    if not Readable(UnitCanAttack("player", "target")) then
        return
    end

    if Readable(UnitIsPlayer("target")) then
        local info = self:CacheEnemyPlayerUnit("target")
        local guid = info and info.guid or SafeUnitGUID("target")
        if not guid then
            return
        end
        if Readable(UnitIsDead("target")) then
            if type(UnitIsFeignDeath) == "function" and Readable(UnitIsFeignDeath("target")) then
                return
            end
            local engagedAt = self.engagedPvPGUIDs[guid]
            if engagedAt and (GetTime() - engagedAt) <= ENGAGED_WINDOW then
                local function finalizeTargetDeath()
                    local prevTime = self.countedDeadPvPGUIDs[guid]
                    if prevTime and (GetTime() - prevTime) <= KILL_DEDUP_WINDOW then
                        return
                    end
                    self:RecordPvPKill(guid, {
                        killingBlow = false,
                        source = "assist",
                    })
                end
                if C_Timer and type(C_Timer.After) == "function" then
                    C_Timer.After(0.35, finalizeTargetDeath)
                else
                    finalizeTargetDeath()
                end
            end
        else
            local inCombat = (type(InCombatLockdown) == "function" and InCombatLockdown())
                or (type(UnitAffectingCombat) == "function" and Readable(UnitAffectingCombat("player")))
            if inCombat then
                self:MarkEnemyEngaged(guid, false)
            end
        end
        return
    end

    if not Readable(UnitIsDead("target")) then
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
    for g, ts in pairs(self.countedDeadGUIDs) do
        if (now - ts) > 120 then
            self.countedDeadGUIDs[g] = nil
        end
    end

    if (now - (self.lastXPKillTime or 0)) > 1.0 then
        self.lastTargetKillTime = now
        local entry = self:GetOrCreateTodayEntry()
        if entry then
            entry.kills = (entry.kills or 0) + 1
            self:NotifyUI()
        end
    end
end

function DailyProgress:OnCombatXPGain(msg)
    if type(msg) ~= "string" or not mobXPPattern then
        return
    end
    local xpStr = msg:match(mobXPPattern)
    local mobXP = tonumber(xpStr)
    if mobXP and mobXP > 0 then
        local now = GetTime()
        if (now - (self.lastTargetKillTime or 0)) > 1.0 then
            self.lastXPKillTime = now
            local entry = self:GetOrCreateTodayEntry()
            if entry then
                entry.kills = (entry.kills or 0) + 1
                self:NotifyUI()
            end
        end
    end
end

function DailyProgress:GetCharacterList()
    local pdb = self:GetDB()
    local list = {}
    for charKey, charDB in pairs(pdb.characters) do
        local dayCount = 0
        local lastDayNum = -1
        local lastEntry = nil
        if type(charDB.days) == "table" then
            for _, entry in pairs(charDB.days) do
                dayCount = dayCount + 1
                local dn = entry.dayNum or DateStringToDayNum(entry.date)
                if dn > lastDayNum then
                    lastDayNum = dn
                    lastEntry = entry
                end
            end
        end
        if dayCount > 0 then
            table.insert(list, {
                charKey = charKey,
                name = charDB.name or charKey,
                realm = charDB.realm or "",
                classFile = charDB.classFile,
                dayCount = dayCount,
                lastDate = lastEntry and lastEntry.date or "",
                lastLevel = lastEntry and lastEntry.level or 1,
                lastGold = lastEntry and lastEntry.gold or 0,
            })
        end
    end

    table.sort(list, function(a, b)
        if a.name == b.name then
            return a.charKey < b.charKey
        end
        return a.name < b.name
    end)

    for idx, item in ipairs(list) do
        item.color = self:GetCharColor(item.classFile, idx)
    end

    return list
end

function DailyProgress:GetCharacterDailySummary(charKey)
    local pdb = self:GetDB()
    local _, _, currentCharKey = GetCurrentCharMeta()
    local targetKey = charKey or currentCharKey
    local charDB = pdb.characters[targetKey]
    if not charDB then
        targetKey = currentCharKey
        charDB = pdb.characters[targetKey]
    end
    if not charDB then
        return nil
    end

    local todayStr = GetTodayDateString()
    local daysList = {}
    local todayEntry = nil
    if type(charDB.days) == "table" then
        for dateStr, entry in pairs(charDB.days) do
            local dn = entry.dayNum or DateStringToDayNum(dateStr)
            local item = {
                date = entry.date or dateStr,
                dayNum = dn,
                isToday = ((entry.date or dateStr) == todayStr),
                level = entry.level or 1,
                xpGained = entry.xpGained or 0,
                gold = entry.gold or 0,
                kills = entry.kills,
                pvpKills = entry.pvpKills,
                deaths = entry.deaths,
                lootedGold = entry.lootedGold,
                vendorGold = entry.vendorGold,
                questGold = entry.questGold,
                auctionGold = entry.auctionGold,
                mailGold = entry.mailGold,
                otherGold = entry.otherGold,
                totalGoldEarned = entry.totalGoldEarned,
            }
            if item.isToday then
                todayEntry = item
            end
            table.insert(daysList, item)
        end
    end

    table.sort(daysList, function(a, b)
        return (a.dayNum or 0) > (b.dayNum or 0)
    end)

    return {
        charKey = targetKey,
        name = charDB.name or targetKey,
        realm = charDB.realm or "",
        classFile = charDB.classFile,
        isCurrentChar = (targetKey == currentCharKey),
        today = todayEntry,
        days = daysList,
    }
end

function DailyProgress:GetSeriesForChart(metric, rangeDays, selectedChar)
    local pdb = self:GetDB()
    metric = metric or pdb.metric
    rangeDays = (rangeDays ~= nil) and rangeDays or pdb.range
    selectedChar = selectedChar or pdb.selectedChar

    local chars = self:GetCharacterList()
    local todayNum = DateStringToDayNum(GetTodayDateString())
    local cutoffDayNum = nil
    if rangeDays and rangeDays > 0 then
        cutoffDayNum = todayNum - (rangeDays - 1)
    end

    local seriesList = {}
    local globalMinDay, globalMaxDay = nil, nil
    local globalMinVal, globalMaxVal = nil, nil

    for idx, charInfo in ipairs(chars) do
        if selectedChar == "ALL" or selectedChar == charInfo.charKey then
            local charDB = pdb.characters[charInfo.charKey]
            local sortedDays = {}
            if charDB and type(charDB.days) == "table" then
                for dateStr, entry in pairs(charDB.days) do
                    local dn = entry.dayNum or DateStringToDayNum(dateStr)
                    if not cutoffDayNum or dn >= cutoffDayNum then
                        table.insert(sortedDays, {
                            date = entry.date or dateStr,
                            dayNum = dn,
                            level = entry.level or 1,
                            xp = entry.xp or 0,
                            maxXP = entry.maxXP or 0,
                            levelFrac = entry.levelFrac or (entry.level or 1),
                            xpGained = entry.xpGained or 0,
                            gold = entry.gold or 0,
                        })
                    end
                end
            end

            table.sort(sortedDays, function(a, b)
                return a.dayNum < b.dayNum
            end)

            if #sortedDays > 0 then
                local points = {}
                local prevGold = nil
                local prevLevelFrac = nil
                for _, d in ipairs(sortedDays) do
                    local val = (metric == "level") and d.levelFrac or d.gold
                    local pt = {
                        date = d.date,
                        dayNum = d.dayNum,
                        value = val,
                        level = d.level,
                        xp = d.xp,
                        maxXP = d.maxXP,
                        levelFrac = d.levelFrac,
                        xpGained = d.xpGained,
                        gold = d.gold,
                        prevGold = prevGold,
                        prevLevelFrac = prevLevelFrac,
                    }
                    prevGold = d.gold
                    prevLevelFrac = d.levelFrac
                    table.insert(points, pt)

                    if not globalMinDay or d.dayNum < globalMinDay then
                        globalMinDay = d.dayNum
                    end
                    if not globalMaxDay or d.dayNum > globalMaxDay then
                        globalMaxDay = d.dayNum
                    end
                    if not globalMinVal or val < globalMinVal then
                        globalMinVal = val
                    end
                    if not globalMaxVal or val > globalMaxVal then
                        globalMaxVal = val
                    end
                end

                table.insert(seriesList, {
                    charKey = charInfo.charKey,
                    name = charInfo.name,
                    realm = charInfo.realm,
                    classFile = charInfo.classFile,
                    color = self:GetCharColor(charInfo.classFile, idx),
                    points = points,
                })
            end
        end
    end

    if globalMinVal and globalMaxVal then
        if metric == "level" then
            globalMinVal = math.max(1, math.floor(globalMinVal))
            globalMaxVal = math.max(globalMinVal + 1, math.ceil(globalMaxVal))
        else
            if globalMinVal == globalMaxVal then
                if globalMaxVal == 0 then
                    globalMinVal = 0
                    globalMaxVal = 10000
                else
                    local pad = math.max(10000, math.floor(globalMaxVal * 0.15))
                    globalMinVal = math.max(0, globalMinVal - pad)
                    globalMaxVal = globalMaxVal + pad
                end
            else
                local span = globalMaxVal - globalMinVal
                globalMinVal = math.max(0, globalMinVal - math.floor(span * 0.08))
                globalMaxVal = globalMaxVal + math.floor(span * 0.08)
            end
        end
    end

    return {
        metric = metric,
        range = rangeDays,
        selectedChar = selectedChar,
        series = seriesList,
        minDayNum = globalMinDay,
        maxDayNum = globalMaxDay,
        minVal = globalMinVal or 0,
        maxVal = globalMaxVal or 1,
    }
end

function DailyProgress:DayNumToShortDate(dayNum)
    if not dayNum or type(date) ~= "function" then
        return ""
    end
    return date("%m/%d", dayNum * 86400 + 43200)
end

function DailyProgress:OnEnteringWorld()
    self:CaptureBaselines()
    self:RecordSnapshot(0)
end

function DailyProgress:Init()
    if self.initialized then
        return
    end
    self:GetDB()
    self.initialized = true

    ns:RegisterEvent("PLAYER_XP_UPDATE", function()
        self:OnXPUpdate()
    end)
    ns:RegisterEvent("PLAYER_LEVEL_UP", function()
        self:OnXPUpdate()
    end)
    ns:RegisterEvent("CHAT_MSG_MONEY", function(_, msg)
        self:OnChatMoney(msg)
    end)
    ns:RegisterEvent("QUEST_TURNED_IN", function(_, _, _, moneyReward)
        self:OnQuestTurnedIn(moneyReward)
    end)
    ns:RegisterEvent("PLAYER_MONEY", function()
        self:OnPlayerMoney()
    end)
    ns:RegisterEvent("MERCHANT_SHOW", function()
        self.merchantOpen = true
    end)
    ns:RegisterEvent("MERCHANT_CLOSED", function()
        self.merchantOpen = false
    end)
    ns:RegisterEvent("MAIL_SHOW", function()
        self.mailOpen = true
    end)
    ns:RegisterEvent("MAIL_CLOSED", function()
        self.mailOpen = false
    end)
    ns:RegisterEvent("PLAYER_DEAD", function()
        self:OnPlayerDead()
    end)
    ns:RegisterEvent("PLAYER_PVP_KILLS_CHANGED", function()
        self:SyncPvPKills(true)
    end)
    ns:RegisterEvent("CHAT_MSG_COMBAT_HONOR_GAIN", function(_, msg)
        self:OnHonorGain(msg)
    end)
    ns:RegisterEvent("PARTY_KILL", function(_, attackerGUID, targetGUID)
        self:OnPartyKill(attackerGUID, targetGUID)
    end)
    ns:RegisterEvent("UNIT_DIED", function(_, guid)
        self:OnUnitDied(guid)
    end)
    ns:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED", function(_, unit)
        self:OnPlayerSpellCastSucceeded(unit)
    end)
    ns:RegisterEvent("UNIT_COMBAT", function(_, unit)
        self:OnUnitCombat(unit)
    end)
    ns:RegisterEvent("UNIT_TARGET", function(_, unit)
        if unit == "pet" then
            self:TrackPlayerPet()
        end
    end)
    ns:RegisterEvent("UNIT_PET", function(_, unit)
        if unit == "player" then
            self:TrackPlayerPet()
        end
    end)
    ns:RegisterEvent("PLAYER_TARGET_CHANGED", function()
        self:CacheEnemyPlayerUnit("target")
    end)
    ns:RegisterEvent("UPDATE_MOUSEOVER_UNIT", function()
        self:CacheEnemyPlayerUnit("mouseover")
    end)
    ns:RegisterEvent("NAME_PLATE_UNIT_ADDED", function(_, unit)
        self:CacheEnemyPlayerUnit(unit)
    end)
    ns:RegisterEvent("UNIT_HEALTH", function(_, unit)
        self:OnUnitHealth(unit)
    end)
    ns:RegisterEvent("CHAT_MSG_COMBAT_XP_GAIN", function(_, msg)
        self:OnCombatXPGain(msg)
    end)
    ns:RegisterEvent("PLAYER_LOGOUT", function()
        self:SyncPvPKills()
    end)
end
