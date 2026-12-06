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

local XPTooltip = {
    rateMultiplier = 1.0,
    recentEnemies = {},
    exactMobCache = {},
    prevRested = 0,
    currRested = 0,
    lastRestedChangeAt = 0,
}
ns.XPTooltip = XPTooltip

-- Build localized pattern to capture (mobName, totalXP) from COMBATLOG_XPGAIN_FIRSTPERSON
local function BuildNameAndXPPattern(template)
    if not template then
        return nil
    end
    local pattern = template:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
    pattern = pattern:gsub("%%%%1%%%$s", "(.-)"):gsub("%%%%s", "(.-)", 1)
    pattern = pattern:gsub("%%%%2%%%$d", "(%%d+)"):gsub("%%%%d", "(%%d+)", 1)
    pattern = pattern:gsub("%%%%%d+%%%$[sd]", ".-"):gsub("%%%%[sd]", ".-")
    return pattern
end

local combatNameXPPattern = BuildNameAndXPPattern(COMBATLOG_XPGAIN_FIRSTPERSON)

-- Official WoW Zero-Difference (ZD) lookup by player level
local function GetZeroDifference(playerLevel)
    if playerLevel <= 7 then
        return 5
    elseif playerLevel <= 9 then
        return 6
    elseif playerLevel <= 11 then
        return 7
    elseif playerLevel <= 15 then
        return 8
    elseif playerLevel <= 19 then
        return 9
    elseif playerLevel <= 29 then
        return 11
    elseif playerLevel <= 39 then
        return 12
    elseif playerLevel <= 44 then
        return 13
    elseif playerLevel <= 49 then
        return 14
    elseif playerLevel <= 54 then
        return 15
    elseif playerLevel <= 59 then
        return 16
    end
    return 17
end

function XPTooltip:SyncRestedState()
    local cur = (GetXPExhaustion and GetXPExhaustion()) or 0
    if cur ~= self.currRested then
        self.prevRested = self.currRested
        self.currRested = cur
        self.lastRestedChangeAt = (GetTime and GetTime()) or 0
    end
end

function XPTooltip:CalculateFormulaBaseXP(playerLevel, mobLevel, classification)
    if not playerLevel or playerLevel <= 0 then
        return nil
    end

    local effectiveMobLevel = mobLevel
    if not effectiveMobLevel or effectiveMobLevel <= 0 then
        -- Skull / ?? level mobs
        effectiveMobLevel = playerLevel + 5
    end

    -- Base XP at equal level (Azeroth / Outland / Northrend progression)
    local baseConstant = 45
    if playerLevel >= 68 then
        baseConstant = 580
    elseif playerLevel >= 61 then
        baseConstant = 235
    end
    local equalXP = (playerLevel * 5) + baseConstant

    local xp
    if effectiveMobLevel >= playerLevel then
        local diff = math.min(effectiveMobLevel - playerLevel, 4)
        xp = equalXP * (1 + (0.05 * diff))
    else
        -- Use Zero-Difference (ZD) cutoff instead of client UnitIsTrivial/GetGrayLevel,
        -- since custom servers (e.g. WoW Forever) may still grant XP for low-level mobs (e.g. Lv 38 vs Lv 31)
        local zd = GetZeroDifference(playerLevel)
        local diff = playerLevel - effectiveMobLevel
        if diff >= zd then
            return nil
        end
        xp = equalXP * (1 - (diff / zd))
    end

    if classification == "elite" or classification == "rareelite" then
        xp = xp * 2.0
    elseif classification == "minus" then
        xp = xp * 0.2
    end

    return math.max(1, math.floor(xp + 0.5))
end

local function RememberUnitInfo(unit)
    if type(unit) ~= "string" or not UnitExists or not Readable(UnitExists(unit)) then
        return
    end
    if UnitIsPlayer and Readable(UnitIsPlayer(unit)) then
        return
    end
    if UnitCanAttack and not Readable(UnitCanAttack("player", unit)) then
        return
    end
    local rawName = UnitName and UnitName(unit)
    local name = Readable(rawName)
    local rawLvl = UnitLevel and UnitLevel(unit)
    local lvl = tonumber(Readable(rawLvl))
    local rawClassif = UnitClassification and UnitClassification(unit)
    local classification = Readable(rawClassif) or "normal"
    if type(name) == "string" and name ~= "" and lvl and lvl > 0 then
        XPTooltip.recentEnemies[name] = {
            level = lvl,
            classification = classification,
        }
    end
end

function XPTooltip:RecordCombatXPGain(msg)
    msg = Readable(msg)
    if type(msg) ~= "string" or not combatNameXPPattern then
        return
    end

    local mobName, totalXPStr = msg:match(combatNameXPPattern)
    local totalXP = tonumber(totalXPStr)
    if not mobName or not totalXP or totalXP <= 0 then
        return
    end

    self:SyncRestedState()

    -- 1) Try extracting rested bonus from chat message (supports "(+178...)" or "+178")
    local bonusStr = msg:match("%(%s*%+(%d+)")
    local bonusXP = tonumber(bonusStr) or 0

    -- 2) Robust fallback when client/server omits "(+X rested)" in combat log:
    --    check real GetXPExhaustion() drop or active rested pool so we NEVER double-count rested XP!
    if bonusXP <= 0 then
        local now = (GetTime and GetTime()) or 0
        if self.lastRestedChangeAt > 0 and (now - self.lastRestedChangeAt) <= 2.0 and self.prevRested > self.currRested then
            local drop = self.prevRested - self.currRested
            if drop > 0 and drop < totalXP then
                bonusXP = drop
            end
        elseif self.currRested > 0 then
            -- CHAT_MSG_COMBAT_XP_GAIN fired before GetXPExhaustion() decremented
            bonusXP = math.min(math.floor(totalXP / 2), self.currRested)
        end
    end

    local unrestedXP = math.max(1, totalXP - bonusXP)

    -- Ignore group-split kills for solo base caching/calibration
    if IsInGroup and IsInGroup() then
        return
    end

    local info = self.recentEnemies[mobName]
    if not info or not info.level or info.level <= 0 then
        return
    end

    local playerLevel = (UnitLevel and UnitLevel("player")) or 1
    local cacheKey = string.format("%d:%d:%s", playerLevel, info.level, mobName)
    self.exactMobCache[cacheKey] = unrestedXP

    local formulaXP = self:CalculateFormulaBaseXP(playerLevel, info.level, info.classification)
    if formulaXP and formulaXP > 0 then
        local ratio = unrestedXP / formulaXP
        if ratio >= 0.25 and ratio <= 10.0 then
            self.rateMultiplier = ratio
        end
    end
end

function XPTooltip:EstimateUnitXP(unit)
    local maxXP = (UnitXPMax and UnitXPMax("player")) or 0
    local currentXP = (UnitXP and UnitXP("player")) or 0
    local remainingXP = math.max(0, maxXP - currentXP)
    if maxXP <= 0 or remainingXP <= 0 then
        return nil
    end

    if type(unit) ~= "string" or not UnitExists or not Readable(UnitExists(unit)) then
        return nil
    end
    if (UnitIsPlayer and Readable(UnitIsPlayer(unit)))
        or (UnitIsDeadOrGhost and Readable(UnitIsDeadOrGhost(unit)))
        or (UnitIsDead and Readable(UnitIsDead(unit)))
    then
        return nil
    end
    if UnitCanAttack and not Readable(UnitCanAttack("player", unit)) then
        return nil
    end
    if UnitIsTapDenied and Readable(UnitIsTapDenied(unit)) then
        return nil
    end

    local playerLevel = (UnitLevel and tonumber(Readable(UnitLevel("player")))) or 1
    local rawMobLevel = UnitLevel and UnitLevel(unit)
    local mobLevel = tonumber(Readable(rawMobLevel)) or -1
    local rawMobName = UnitName and UnitName(unit)
    local mobName = Readable(rawMobName)
    if type(mobName) ~= "string" or mobName == "" then
        mobName = nil
    end
    local rawClassif = UnitClassification and UnitClassification(unit)
    local classification = Readable(rawClassif) or "normal"

    RememberUnitInfo(unit)

    local baseXP = nil
    local isExact = false

    if mobName and mobLevel > 0 then
        local cacheKey = string.format("%d:%d:%s", playerLevel, mobLevel, mobName)
        if self.exactMobCache[cacheKey] then
            baseXP = self.exactMobCache[cacheKey]
            isExact = true
        end
    end

    if not baseXP then
        local formulaXP = self:CalculateFormulaBaseXP(playerLevel, mobLevel, classification)
        if not formulaXP then
            return nil
        end
        baseXP = math.max(1, math.floor((formulaXP * self.rateMultiplier) + 0.5))
    end

    -- Adjust estimate if in a party (non-raid)
    if IsInGroup and IsInGroup() and not (IsInRaid and IsInRaid()) then
        local partyOthers = (GetNumSubgroupMembers and GetNumSubgroupMembers()) or 0
        if partyOthers > 0 then
            baseXP = math.max(1, math.floor((baseXP / (partyOthers + 1)) + 0.5))
            isExact = false
        end
    end

    local restedPool = (GetXPExhaustion and GetXPExhaustion()) or 0
    local restedBonus = math.min(baseXP, restedPool)
    local displayXP = math.max(1, math.floor(baseXP + restedBonus + 0.5))

    -- Exact Kills-to-Level accounting for partial Rested XP depletion
    local restedContribution = math.min(remainingXP / 2, restedPool)
    local effectiveBaseNeeded = remainingXP - restedContribution
    local killsToLevel = math.max(1, math.ceil(effectiveBaseNeeded / math.max(1, baseXP)))

    return displayXP, killsToLevel, (restedBonus > 0), isExact
end

local function TooltipAlreadyHasBrand(tooltip, brandText)
    local name = tooltip.GetName and Readable(tooltip:GetName())
    if type(name) ~= "string" or not tooltip.NumLines then
        return false
    end
    local numLines = tonumber(Readable(tooltip:NumLines())) or 0
    for i = 1, numLines do
        local leftLine = _G[name .. "TextLeft" .. i]
        local text = leftLine and leftLine.GetText and Readable(leftLine:GetText())
        if type(text) == "string" and text == brandText then
            return true
        end
    end
    return false
end

local function ResolveTooltipUnit(tooltip)
    if tooltip and type(tooltip.GetUnit) == "function" then
        local _, rawUnit = tooltip:GetUnit()
        local unit = Readable(rawUnit)
        if type(unit) == "string" and UnitExists and Readable(UnitExists(unit)) then
            return unit
        end
    end
    if UnitExists and Readable(UnitExists("mouseover")) then
        return "mouseover"
    end
    return nil
end

local useTooltipDataProcessor = (TooltipDataProcessor and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Unit) ~= nil

local function OnTooltipSetUnit(tooltip)
    if not tooltip or tooltip ~= GameTooltip then
        return
    end

    local xpDB = ns.DB and ns.DB:GetModuleDB("xp")
    if xpDB and xpDB.showMobTooltip == false then
        return
    end

    local L = ns.L
    local brand = L["ADDON_NAME"]
    if TooltipAlreadyHasBrand(tooltip, brand) then
        return
    end

    local unit = ResolveTooltipUnit(tooltip)
    local displayXP, killsToLevel, isRested, isExact = XPTooltip:EstimateUnitXP(unit)
    if not displayXP or not killsToLevel then
        return
    end

    local xpFmt = isExact and L["XP_TOOLTIP_XP_EXACT_FMT"] or L["XP_TOOLTIP_XP_EST_FMT"]
    local xpText = string.format(xpFmt, Format.Number(displayXP))
    if isRested then
        xpText = xpText .. L["XP_TOOLTIP_RESTED_SUFFIX"]
    end
    local killsText = string.format(L["XP_TOOLTIP_KILLS_FMT"], Format.Number(killsToLevel))

    local green = ns.Theme.COLORS.ACCENT_GREEN
    local gold = ns.Theme.COLORS.GOLD_YELLOW
    local restedBlue = ns.Theme.COLORS.RESTED_BLUE

    -- Line 1: Addon Name
    tooltip:AddLine(brand, green[1], green[2], green[3])
    -- Line 2: Estimated XP (left) and Kills to Level (right)
    if isRested then
        tooltip:AddDoubleLine(
            xpText,
            killsText,
            restedBlue[1],
            restedBlue[2],
            restedBlue[3],
            gold[1],
            gold[2],
            gold[3]
        )
    else
        tooltip:AddDoubleLine(xpText, killsText, 1, 1, 1, gold[1], gold[2], gold[3])
    end

    if not useTooltipDataProcessor and tooltip.Show then
        tooltip:Show()
    end
end

-- Track rested pool & targeted/hovered enemy levels for exact kill-XP calibration
ns:RegisterEvent("PLAYER_ENTERING_WORLD", function()
    local cur = (GetXPExhaustion and GetXPExhaustion()) or 0
    XPTooltip.prevRested = cur
    XPTooltip.currRested = cur
end)
ns:RegisterEvent("UPDATE_EXHAUSTION", function()
    XPTooltip:SyncRestedState()
end)
ns:RegisterEvent("PLAYER_TARGET_CHANGED", function()
    RememberUnitInfo("target")
end)
ns:RegisterEvent("UPDATE_MOUSEOVER_UNIT", function()
    RememberUnitInfo("mouseover")
end)

-- Attach to GameTooltip across both modern (TooltipDataProcessor) and classic clients
if TooltipDataProcessor and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Unit then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, OnTooltipSetUnit)
elseif GameTooltip and GameTooltip.HookScript then
    GameTooltip:HookScript("OnTooltipSetUnit", OnTooltipSetUnit)
end
