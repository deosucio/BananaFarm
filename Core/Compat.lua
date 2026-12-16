local _, ns = ...

local tocVersion = 0
if type(GetBuildInfo) == "function" then
    local _, _, _, iface = GetBuildInfo()
    tocVersion = tonumber(iface) or 0
end

local isForever = (tocVersion >= 16000 and tocVersion < 20000)
local isRetail = (WOW_PROJECT_ID and WOW_PROJECT_MAINLINE and WOW_PROJECT_ID == WOW_PROJECT_MAINLINE)
    or (tocVersion >= 100000)
local isClassic = (not isRetail) and (not isForever)
local isMidnight = isRetail and (tocVersion >= 120000)

local Compat = {
    tocVersion = tocVersion,
    isForever = isForever,
    isRetail = isRetail,
    isClassic = isClassic,
    isMidnight = isMidnight,
    hasSecretValues = (type(issecretvalue) == "function"),
    features = {
        -- Forever-first: keep features enabled on Forever and compatible flavors.
        pvpDirectTracking = true,
        pvpDeathRecap = (C_DeathRecap ~= nil),
        sleepingBagTimer = (isForever or isClassic),
    },
}
ns.Compat = Compat

function Compat.GetMaxPlayerLevel()
    if isForever then
        return 60
    end
    if type(GetMaxLevelForPlayerExpansion) == "function" then
        local lvl = tonumber(Compat.Readable(GetMaxLevelForPlayerExpansion()))
        if lvl and lvl > 0 then
            return lvl
        end
    end
    if type(MAX_PLAYER_LEVEL) == "number" and MAX_PLAYER_LEVEL > 0 then
        return MAX_PLAYER_LEVEL
    end
    return 60
end

function Compat.IsSecret(value)
    return type(issecretvalue) == "function" and issecretvalue(value) == true
end

function Compat.IsSecretTable(value)
    return type(issecrettable) == "function" and issecrettable(value) == true
end

function Compat.Readable(value)
    if value == nil or Compat.IsSecret(value) then
        return nil
    end
    return value
end

function Compat.SafeUnitGUID(unit)
    if type(UnitGUID) ~= "function" or not unit then
        return nil
    end
    local ok, guid = pcall(UnitGUID, unit)
    if not ok then
        return nil
    end
    guid = Compat.Readable(guid)
    if type(guid) == "string" and guid ~= "" then
        return guid
    end
    return nil
end

function Compat.SafeUnitName(unit)
    if type(UnitName) ~= "function" or not unit then
        return nil, nil
    end
    local ok, name, realm = pcall(UnitName, unit)
    if not ok then
        return nil, nil
    end
    name = Compat.Readable(name)
    realm = Compat.Readable(realm)
    if type(name) ~= "string" or name == "" or name == UNKNOWNOBJECT then
        return nil, nil
    end
    if type(realm) ~= "string" or realm == "" then
        realm = nil
    end
    return name, realm
end

function Compat.FormatFullName(name, realm)
    if type(name) ~= "string" or name == "" then
        return nil
    end
    if type(realm) == "string" and realm ~= "" then
        return name .. "-" .. realm
    end
    return name
end

function Compat.GetPlayerPosition()
    local zone = nil
    if type(GetRealZoneText) == "function" then
        zone = Compat.Readable(GetRealZoneText())
    end
    if (not zone or zone == "") and type(GetZoneText) == "function" then
        zone = Compat.Readable(GetZoneText())
    end
    local subZone = nil
    if type(GetSubZoneText) == "function" then
        subZone = Compat.Readable(GetSubZoneText())
        if subZone == "" then
            subZone = nil
        end
    end

    local mapID, x, y = nil, nil, nil
    if C_Map and type(C_Map.GetBestMapForUnit) == "function" then
        local okMap, m = pcall(C_Map.GetBestMapForUnit, "player")
        if okMap then
            mapID = Compat.Readable(m)
        end
        if mapID and type(C_Map.GetPlayerMapPosition) == "function" then
            local okPos, pos = pcall(C_Map.GetPlayerMapPosition, mapID, "player")
            if okPos and type(pos) == "table" and not Compat.IsSecretTable(pos) and type(pos.GetXY) == "function" then
                local okXY, px, py = pcall(pos.GetXY, pos)
                if okXY then
                    px = Compat.Readable(px)
                    py = Compat.Readable(py)
                    if type(px) == "number" and type(py) == "number" then
                        x = math.floor(px * 1000 + 0.5) / 1000
                        y = math.floor(py * 1000 + 0.5) / 1000
                    end
                end
            end
        end
    end

    return zone, subZone, mapID, x, y
end

function ns:IsFeatureSupported(key)
    if Compat.isForever then
        return true
    end
    return Compat.features[key] ~= false
end
